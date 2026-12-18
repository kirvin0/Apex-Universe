"""Observe the public rollout after publication, not just the GitHub upload."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import urllib.request
import urllib.error

SITE = "https://moterrain.ru"
RENDER = "https://apex-grand-prix-ojc8.onrender.com"
ROOT = Path(__file__).resolve().parents[2]


def get(url, timeout=15):
    with urllib.request.urlopen(url,timeout=timeout) as r:
        return json.load(r)


def encoded(path):
    return json.loads(base64.b64decode(get(SITE+path)["payload"]))


def verify(revision):
    global SITE
    try:
        get(SITE+"/online/health")
    except urllib.error.HTTPError:
        raise
    except urllib.error.URLError:
        # Newly delegated domains can return cached NXDOMAIN on CI runners.
        SITE = "https://apex.138-124-99-171.sslip.io"
        print("Using the original signed delivery host during DNS migration")
    game=encoded("/windows/channel.json")
    if game["revision"]!=revision:
        raise ValueError("waiting for mirror")
    data=(ROOT/"games/apex-grand-prix")
    digest=hashlib.sha256(b"".join((data/f).read_bytes().replace(b"\r\n",b"\n")
                                for f in ("server.py","qr.py","valley_ground.py"))).hexdigest()
    for origin in [RENDER,SITE]:
        if get(origin+"/online/health",95).get("build")!=digest:
            raise ValueError("relay build mismatch")
    if get(SITE+"/pilot/v1/health")["build"] != hashlib.sha256(Path(__file__).with_name("cloud.py").read_bytes().replace(b"\r\n",b"\n")).hexdigest():
        raise ValueError("pilot build mismatch")
    with urllib.request.urlopen(SITE+"/APEX-Launcher.exe",timeout=30) as r:
        if hashlib.sha256(r.read(32<<20)).hexdigest()!=encoded("/launcher.json")["sha"]:
            raise ValueError("installer mismatch")
    if sys.platform=="win32":
        worker=ROOT/"tools/windows-update/launcher/build/ApexTransfer.exe"
        with tempfile.TemporaryDirectory() as tmp:
            for action in ("self-check","check"):
                result=subprocess.run([str(worker),action,tmp],env=dict(os.environ,LOCALAPPDATA=tmp),
                                      stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,timeout=40,check=True)
                final=json.loads(result.stdout.splitlines()[-1])
                if action=="check" and final.get("revision")!=revision:
                    raise ValueError("unexpected signed revision")
    print("Both services, profiles, launcher and Windows channel verified:",revision)


if __name__=="__main__":
    sha=os.environ["GITHUB_SHA"]
    for attempt in range(24):
        if subprocess.check_output(["gh","api","repos/kirvin0/Apex-Universe/git/ref/heads/main","--jq",".object.sha"],text=True).strip()!=sha:
            print("Superseded by another main commit")
            break
        try:
            verify(sha)
            break
        except (ValueError, KeyError, OSError, subprocess.SubprocessError) as err:
            print(type(err).__name__, "Rollout pending (active sessions may delay activation)",flush=True)
            time.sleep(30)
    else:
        sys.exit("Public rollout not confirmed. Inspect apex-mirror and active rooms. Do not force a relay restart.")
