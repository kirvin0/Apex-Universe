#!/usr/bin/python3
"""Installed, administrator-owned controller. Bundle programs ONLY run in sandboxed units."""
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import re
import socket
import ssl
import subprocess
import tempfile
import time
import urllib.request
import zipfile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

PUB = Ed25519PublicKey.from_public_bytes(base64.b64decode("LY6VkppHelaSWZb8T3zFemXq7U9tN82AEM5zQal6Vak="))
SPOOL = Path("/var/lib/apex-mirror")
STATE = Path("/var/lib/apex-rollout")
SITE = Path("/home/caspian2/edge-gateway/html/apex")
RENDER = "apex-grand-prix-ojc8.onrender.com"
RELAY = ("server.py", "qr.py", "valley_ground.py", "relay.py")
UNITS = {"apex-relay": RELAY, "apex-cloud": ("cloud.py",)}
LIB = Path("/usr/local/lib")
LIVE = STATE / "active.json"


def verified(signed):
    record = json.loads(signed)
    raw = base64.b64decode(record["payload"], validate=True)
    PUB.verify(base64.b64decode(record["signature"], validate=True), raw)
    return json.loads(raw)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def write(path, data, mode=0o644):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
        if hasattr(os,"fchmod"):
            os.fchmod(f.fileno(), mode)
    os.replace(f.name, path)


def fetch(url, timeout=12):
    with urllib.request.urlopen(url,timeout=timeout) as response:
        return json.loads(response.read(4096))


def pong(host, port=443):
    # Application ping only. Does not join, create or enumerate rooms.
    sock = socket.create_connection((host, port), timeout=8)
    if port == 443:
        sock = ssl.create_default_context().wrap_socket(sock, server_hostname=host)
    with sock, sock.makefile("rb") as stream:
        key = base64.b64encode(os.urandom(16)).decode()
        sock.sendall((f"GET /ws HTTP/1.1\r\nHost: {host}\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n"
                      f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Protocol: apex-v1\r\n\r\n").encode())
        if b" 101 " not in stream.readline(512):
            raise ValueError("websocket rejected")
        for _ in range(60):
            if stream.readline(8192) == b"\r\n":
                break
        data = b'{"t":"ping","k":37}'
        mask = os.urandom(4)
        sock.sendall(bytes([129,128+len(data)])+mask+bytes(v ^ mask[i%4] for i,v in enumerate(data)))
        op,n = stream.read(2)
        if op != 129 or n>125:
            raise ValueError("unexpected relay frame")
        answer=json.loads(stream.read(n))
        if answer.get("t")!="pong" or answer.get("k")!=37:
            raise ValueError("relay not ready")


def connected():
    return bool(subprocess.check_output(["ss","-Htn","state","established","( sport = :18695 )"],timeout=5).strip())


def restart(name):
    if name not in UNITS:
        raise ValueError("unit not allowlisted")
    subprocess.run(["systemctl","restart",name+".service"],timeout=35,check=True)
    time.sleep(.65)


def health(expected, cloud):
    last = None
    for _ in range(10):
        try:
            if fetch("http://127.0.0.1:18695/online/health",2).get("build")!=expected:
                raise RuntimeError("local relay version")
            if fetch("http://127.0.0.1:18696/pilot/v1/health",2).get("build")!=cloud:
                raise RuntimeError("save API version")
            pong("127.0.0.1",18695)
            return
        except (OSError,ValueError,RuntimeError) as error:
            last = error
            time.sleep(.4)
    raise RuntimeError("service health failed") from last


def unpack(data, meta):
    if digest(data)!=meta["bundle"]:
        raise ValueError("bundle hash")
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        if sum(item.file_size for item in z.infolist()) > 44<<20:
            raise ValueError("oversized package")
        code = {name:z.read(name) for names in UNITS.values() for name in names}
        exe = z.read("APEX-Launcher.exe")
        descriptor = json.loads(z.read("release.json"))
    if any(descriptor[k]!=meta[k] for k in ("revision","build","launcher")) or digest(exe)!=meta["sha"] or len(exe)!=meta["size"]:
        raise ValueError("release mismatch")
    if any(not (0<len(body)<=3<<20) for body in code.values()):
        raise ValueError("invalid source")
    return code, exe


def promote(meta, signed, code, exe):
    protocol = digest(b"".join(code[n] for n in RELAY[:3]))
    cloud = digest(code["cloud.py"])
    candidate = {}
    for unit, names in UNITS.items():
        for name in names:
            path = LIB/unit/name
            if path.read_bytes()!=code[name]:
                candidate[path] = code[name]
    relay_changed = any(p.parent.name=="apex-relay" for p in candidate)
    if relay_changed and connected():
        print("Waiting for players to leave the dedicated server")
        return
    if fetch(f"https://{RENDER}/online/health",85).get("build")!=protocol:
        print("Waiting for matching Render deployment")
        return
    pong(RENDER)
    current = verified((SITE/"launcher.json").read_bytes())
    launcher_changed = current.get("launcher")!=meta["launcher"]
    if launcher_changed and current["build"]>=meta["build"]:
        raise ValueError("launcher downgrade")
    if relay_changed and connected():
        return
    touched = []
    replaced = []
    try:
        # Keep a disk rollback copy and put old files back on any failing probe.
        for unit in UNITS:
            paths = [p for p in candidate if p.parent.name==unit]
            if not paths:
                continue
            for path in paths:
                previous = path.read_bytes()
                write(STATE/("previous-"+path.name),previous,0o600)
                touched.append((path,previous))
                write(path,candidate[path])
            if unit=="apex-relay" and connected():
                raise RuntimeError("new connection before restart")
            replaced.append(unit)
            restart(unit)
        health(protocol, cloud)
        if launcher_changed:
            downloads = [("APEX-Launcher.exe", exe)]
            for filename in ("APEX-Launcher.exe", "MOTERRAIN-Launcher.exe"):
                downloads.append((filename+".sha256", (meta["sha"]+"  "+filename+"\n").encode()))
            for name,data in downloads + [("launcher.json", signed)]:
                path=SITE/name
                old=None if name=="MOTERRAIN-Launcher.exe.sha256" and not path.exists() else path.read_bytes()
                if old is not None:
                    write(STATE/("previous-"+name),old,0o600)
                touched.append((path,old))
                write(path,data)
        write(LIVE,json.dumps(dict(bundle=meta["bundle"],revision=meta["revision"],
              issued=meta["issued"],protocol=protocol,cloud=cloud)).encode())
        print("Healthy",meta["revision"],"restarted",replaced,"launcher",launcher_changed)
    except Exception:
        for path,previous in reversed(touched):
            if previous is None:
                path.unlink(missing_ok=True)
            else:
                write(path,previous)
        for unit in reversed(replaced):
            restart(unit)
        raise


def main():
    desired=SPOOL/"desired.json"
    if not desired.exists():
        return
    signed=desired.read_bytes()
    meta=verified(signed)
    previous=json.loads(LIVE.read_bytes()) if LIVE.exists() else {}
    if previous.get("bundle")==meta["bundle"]:
        return
    if meta["issued"]<previous.get("issued",0) or not re.fullmatch("[a-f0-9]{40}",meta["revision"]):
        raise ValueError("stale release")
    with open(SPOOL/"services.zip","rb") as f:
        code,exe=unpack(f.read((40<<20)+1),meta)
    promote(meta,signed,code,exe)


if __name__=="__main__":
    main()
