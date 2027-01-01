"""APEX Grand Prix -- party server.

Two jobs in one process, both on the local network:

  1. serve the game files (no cache headers, so an edited module never arrives stale);
  2. relay WebSocket messages between the race host (the desktop tab) and the phones.

The relay forwards game envelopes. Native Blackstone Valley sessions may also
negotiate room-owned terrain, with a separate cursor for each seated driver.

Standard library only: no `pip install`, no node, no build step.

    python server.py [port]        (default 8123)
"""

import base64
import functools
import hashlib
import hmac
import http.server
import ipaddress
import json
import os
import posixpath
import queue
import re
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request
import webbrowser

import valley_ground
import qr as qrlib           # the stdlib encoder that ships with the game; see qr.py

PORT = int(os.environ.get("PORT") or (sys.argv[1] if len(sys.argv) > 1 else 8123))
ROOT = os.path.dirname(os.path.abspath(__file__))


def protocol_build():
    h = hashlib.sha256()
    for name in ("server.py", "qr.py", "valley_ground.py"):
        with open(os.path.join(ROOT, name), "rb") as source:
            h.update(source.read().replace(b"\r\n", b"\n"))
    return h.hexdigest()


PROTOCOL_BUILD = protocol_build()
INSTANCE_KEY = hashlib.sha256(os.path.normcase(ROOT).encode("utf-8")).hexdigest()[:16]
INSTANCE_LOCK_FILE = os.path.join(tempfile.gettempdir(), f"apex-grand-prix-{INSTANCE_KEY}.lock")
APP_STATE_DIR = os.path.join(os.environ.get("LOCALAPPDATA") or tempfile.gettempdir(), "APEX Grand Prix")
LAUNCH_PORT_FILE = os.path.join(APP_STATE_DIR, f"server-port-{INSTANCE_KEY}.txt")
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
MAX_MSG = 256 * 1024          # a snapshot is a few hundred bytes; anything huge is a bug or an attack
OUT_QUEUE = 512               # bounded, so a stalled phone costs memory, never the host's loop
IDLE_CLOSE = 75.0             # seconds of silence before a socket is considered dead
ROOM_CAP = 8                  # clients per room
ROOM_CODE_LEN = 8
PUBLIC_TUNNEL = os.environ.get("APEX_PUBLIC_TUNNEL") == "1"
# Render supplies the assigned hostname; an explicit override also supports custom domains.
PUBLIC_HOST = (os.environ.get("APEX_PUBLIC_HOST") or os.environ.get("RENDER_EXTERNAL_HOSTNAME") or "").strip().lower()
TUNNEL_STATUS_FILE = os.path.join(tempfile.gettempdir(), f"apex-grand-prix-{PORT}-tunnel.json")
TUNNEL_STOP_FILE = os.path.join(tempfile.gettempdir(), f"apex-grand-prix-{PORT}-tunnel.stop")
_tunnel_lock = threading.Lock()
_tunnel_process = None
_tunnel_started_at = 0.0
_tunnel_was_ready = False
_tunnel_retry_delay = 5
_tunnel_retry_at = 0.0
_instance_lock_handle = None


def acquire_launch_lock():
    """Keep the desktop launcher single-instance; direct Python runs remain unrestricted."""
    global _instance_lock_handle
    if os.name != "nt" or os.environ.get("APEX_SINGLE_INSTANCE") != "1":
        return True
    import msvcrt

    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        try:
            try:
                handle = open(INSTANCE_LOCK_FILE, "r+b")
            except FileNotFoundError:
                try:
                    handle = open(INSTANCE_LOCK_FILE, "x+b")
                except FileExistsError:
                    handle = open(INSTANCE_LOCK_FILE, "r+b")
            if os.fstat(handle.fileno()).st_size == 0:
                handle.write(b"\0")
                handle.flush()
            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            try:
                handle.close()
            except (UnboundLocalError, OSError):
                pass
            if os.environ.get("APEX_OPEN_BROWSER") == "1" and _open_existing_launch():
                return False
            time.sleep(0.25)
            continue
        _instance_lock_handle = handle
        return True
    print("Эта игра уже запускается в другом окне.", flush=True)
    return False


def _open_existing_launch():
    """Wait briefly for the first launcher to publish its port, then focus that game."""
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        try:
            with open(INSTANCE_LOCK_FILE, "rb") as lock_file:
                lock_file.seek(1)
                port = int(lock_file.readline().decode("ascii").strip())
            url = f"http://127.0.0.1:{port}/"
            with urllib.request.urlopen(url, timeout=1) as response:
                if response.status == 200:
                    webbrowser.open(url, new=2)
                    print("Игра уже запущена; открываю существующий сервер.", flush=True)
                    return True
        except (OSError, ValueError, UnicodeDecodeError):
            time.sleep(0.25)
    return False


def _record_launch_port(port):
    handle = _instance_lock_handle
    if handle is None:
        return
    try:
        handle.seek(1)
        handle.write(f"{port}\n".encode("ascii"))
        handle.truncate()
        handle.flush()
    except OSError:
        pass
    try:
        os.makedirs(APP_STATE_DIR, exist_ok=True)
        with open(LAUNCH_PORT_FILE, "w", encoding="ascii") as state_file:
            state_file.write(f"{port}\n")
    except OSError:
        pass


def _previous_launch_port():
    """Reuse the last launcher port so browser saves keep the same local origin."""
    try:
        with open(LAUNCH_PORT_FILE, "r", encoding="ascii") as state_file:
            port = int(state_file.read().strip())
        if 1024 <= port <= 65535:
            return port
    except (OSError, ValueError, UnicodeDecodeError):
        pass
    handle = _instance_lock_handle
    if handle is None:
        return 0
    try:
        handle.seek(1)
        port = int(handle.readline().decode("ascii").strip())
        return port if 1024 <= port <= 65535 else 0
    except (OSError, ValueError, UnicodeDecodeError):
        return 0


def _release_launch_lock():
    global _instance_lock_handle
    handle = _instance_lock_handle
    if handle is None:
        return
    try:
        import msvcrt
        handle.seek(0)
        msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
    except OSError:
        pass
    finally:
        handle.close()
        _instance_lock_handle = None


def _write_tunnel_status(state, message="", origin=""):
    payload = {"state": state, "message": message, "origin": origin}
    temporary = TUNNEL_STATUS_FILE + ".tmp"
    try:
        with open(temporary, "w", encoding="utf-8") as status_file:
            json.dump(payload, status_file, ensure_ascii=False)
        os.replace(temporary, TUNNEL_STATUS_FILE)
    except OSError:
        pass
    return payload


def _read_tunnel_status():
    try:
        with open(TUNNEL_STATUS_FILE, "r", encoding="utf-8") as status_file:
            status = json.load(status_file)
        if not isinstance(status, dict):
            raise ValueError("bad tunnel status")
    except (OSError, ValueError, json.JSONDecodeError):
        status = {"state": "idle", "message": "интернет-туннель пока не запускался", "origin": ""}
    process = _tunnel_process
    if process is not None and process.poll() is not None and status.get("state") in ("starting", "waiting", "ready"):
        status = _write_tunnel_status("failed", "процесс интернет-туннеля завершился неожиданно")
    return status


def start_public_tunnel(automatic=False):
    global _tunnel_process, _tunnel_started_at, _tunnel_was_ready, _tunnel_retry_delay, _tunnel_retry_at
    if os.name != "nt":
        return _write_tunnel_status("failed", "автоматический запуск туннеля доступен через ярлык Windows")
    with _tunnel_lock:
        if automatic and os.path.exists(TUNNEL_STOP_FILE):
            return _write_tunnel_status("stopped", "автоматическое переподключение отменено")
        if _tunnel_process is not None and _tunnel_process.poll() is None:
            current = _read_tunnel_status()
            if current.get("state") != "stopping":
                return current
            try:
                _tunnel_process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                return current
            _tunnel_process = None
        if not automatic:
            _tunnel_was_ready = False
            _tunnel_retry_delay = 5
            _tunnel_retry_at = 0.0
        try:
            os.remove(TUNNEL_STATUS_FILE)
        except FileNotFoundError:
            pass
        try:
            os.remove(TUNNEL_STOP_FILE)
        except FileNotFoundError:
            pass
        script = os.path.join(ROOT, "start-online.ps1")
        if not os.path.isfile(script):
            return _write_tunnel_status("failed", "не найден сценарий запуска интернет-туннеля")
        powershell = os.path.join(os.environ.get("SystemRoot", r"C:\Windows"),
                                  "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
        if not os.path.isfile(powershell):
            return _write_tunnel_status("failed", "в Windows не найден PowerShell")
        args = [powershell, "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script,
                "-ServerPort", str(PORT), "-TunnelStatusFile", TUNNEL_STATUS_FILE,
                "-TunnelStopFile", TUNNEL_STOP_FILE]
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 0
        try:
            _tunnel_process = subprocess.Popen(
                args, cwd=ROOT, stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                startupinfo=startup, creationflags=subprocess.CREATE_NO_WINDOW,
            )
        except OSError as error:
            _tunnel_process = None
            _tunnel_started_at = 0.0
            return _write_tunnel_status("failed", f"не удалось запустить PowerShell: {error}")
        _tunnel_started_at = time.monotonic()
        _tunnel_retry_at = 0.0
        return _write_tunnel_status("starting", "запускаю проверяемый туннель для онлайн-комнаты")


def stop_public_tunnel(wait=False):
    global _tunnel_was_ready, _tunnel_retry_at
    with _tunnel_lock:
        process = _tunnel_process
        try:
            status = _read_tunnel_status()
        except Exception:
            status = {"state": "idle"}
        if process is None and status.get("state") not in (
            "starting", "waiting", "ready", "reconnecting", "failed", "stopping"
        ):
            return
        try:
            with open(TUNNEL_STOP_FILE, "w", encoding="ascii") as stop_file:
                stop_file.write("stop")
        except OSError:
            pass
        _tunnel_was_ready = False
        _tunnel_retry_at = 0.0
        if process is None or process.poll() is not None:
            _write_tunnel_status("stopped", "интернет-туннель остановлен")
            return
        _write_tunnel_status("stopping", "закрываю интернет-туннель")
    if wait:
        try:
            process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            process.terminate()
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                process.kill()


def tunnel_watchdog():
    """Retry a public route that worked once but later died, until the host closes the room.

    Do not retry an initial failed setup: that would create a public tunnel after the player has
    already been told that room creation failed. `everVerified` is set by PowerShell only after the
    outside-in browser and room relay checks succeed.
    """
    global _tunnel_process, _tunnel_was_ready, _tunnel_retry_delay, _tunnel_retry_at
    handled_process = None
    while True:
        time.sleep(1)
        retry_now = False
        with _tunnel_lock:
            process = _tunnel_process
            if process is None:
                retry_now = (
                    _tunnel_was_ready
                    and _tunnel_retry_at > 0
                    and time.monotonic() >= _tunnel_retry_at
                    and not os.path.exists(TUNNEL_STOP_FILE)
                )
            elif process.poll() is None:
                try:
                    with open(TUNNEL_STATUS_FILE, "r", encoding="utf-8") as status_file:
                        status = json.load(status_file)
                except (OSError, ValueError, json.JSONDecodeError):
                    status = {}
                if status.get("verified") or status.get("everVerified"):
                    _tunnel_was_ready = True
                    _tunnel_retry_delay = 5
                    _tunnel_retry_at = 0.0
                if _tunnel_started_at and time.monotonic() - _tunnel_started_at >= 300:
                    _tunnel_retry_delay = 5
            elif process is not handled_process:
                handled_process = process
                status = _read_tunnel_status()
                if os.path.exists(TUNNEL_STOP_FILE) or status.get("state") in ("idle", "stopping", "stopped"):
                    _tunnel_was_ready = False
                    continue
                if status.get("verified") or status.get("everVerified"):
                    _tunnel_was_ready = True
                if _tunnel_was_ready:
                    delay = _tunnel_retry_delay
                    _tunnel_retry_delay = min(60, delay * 2)
                    _tunnel_retry_at = time.monotonic() + delay
                    _write_tunnel_status(
                        "reconnecting",
                        f"Публичный туннель оборвался. Автоматически проверю новый адрес через {delay} сек.",
                    )
                    _tunnel_process = None
        if retry_now:
            result = start_public_tunnel(automatic=True)
            if result.get("state") != "starting" and _tunnel_was_ready:
                with _tunnel_lock:
                    delay = _tunnel_retry_delay
                    _tunnel_retry_at = time.monotonic() + delay
                    _tunnel_retry_delay = min(60, delay * 2)
                    _write_tunnel_status(
                        "reconnecting",
                        f"Не удалось перезапустить туннель: {result.get('message', 'ошибка запуска')}. Повтор через {delay} сек.",
                    )

OP_CONT, OP_TEXT, OP_BINARY, OP_CLOSE, OP_PING, OP_PONG = 0x0, 0x1, 0x2, 0x8, 0x9, 0xA

# the console's own code page is not Cyrillic, so the banner would arrive as mojibake
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")


# --------------------------------------------------------------------- framing

def encode_frame(payload, opcode=OP_TEXT, fin=True):
    n = len(payload)
    out = bytearray([0x80 | opcode if fin else opcode])
    if n < 126:
        out.append(n)
    elif n < 0x10000:
        out.append(126)
        out += struct.pack(">H", n)
    else:
        out.append(127)
        out += struct.pack(">Q", n)
    out += payload
    return bytes(out)


class FrameError(Exception):
    pass


def read_frame(rfile):
    """Return (fin, opcode, bytes). Blocking; raises on a malformed or oversized frame."""
    hdr = rfile.read(2)
    if len(hdr) < 2:
        raise FrameError("closed")
    b0, b1 = hdr[0], hdr[1]
    fin = bool(b0 & 0x80)
    opcode = b0 & 0x0F
    if b0 & 0x70:                      # reserved bits / rsv1: this server does not negotiate extensions
        raise FrameError("reserved bits set")
    length = b1 & 0x7F
    if length == 126:
        length = struct.unpack(">H", rfile.read(2))[0]
    elif length == 127:
        length = struct.unpack(">Q", rfile.read(8))[0]
    if length > MAX_MSG:
        raise FrameError("message too big")
    key = rfile.read(4) if (b1 & 0x80) else None
    payload = rfile.read(length) if length else b""
    if len(payload) != length:
        raise FrameError("truncated")
    if key is not None:
        if len(key) != 4:
            raise FrameError("bad mask")
        payload = bytes(b ^ key[i & 3] for i, b in enumerate(payload))
    return fin, opcode, payload


# ---------------------------------------------------------------------- relay

class Conn:
    """One WebSocket peer: a reader thread (this class is used from it) and a writer thread."""

    def __init__(self, sock, rfile, wfile, addr, public=False):
        self.sock = sock
        try:
            self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        except (AttributeError, OSError):
            pass
        self.rfile = rfile
        self.wfile = wfile
        self.addr = addr
        self.public = public
        self.id = Registry.next_id()
        self.out = queue.Queue(maxsize=OUT_QUEUE)
        self.alive = True
        self.last_seen = time.time()
        self.room = None
        self.role = None              # 'host' | 'client'
        self.name = ""
        self.dropped = 0
        self.writer = threading.Thread(target=self._write_loop, daemon=True)
        self.writer.start()

    # -- outbound -----------------------------------------------------------
    def send(self, obj):
        if not self.alive:
            return
        try:
            data = encode_frame(json.dumps(obj, separators=(",", ":")).encode("utf-8"))
        except (TypeError, ValueError):
            return
        stream = None
        payload = obj.get("d")
        if obj.get("t") == "valley-frame":
            stream = ("valley-frame",)
        elif obj.get("t") == "recv" and isinstance(payload, dict):
            if payload.get("k") == "snap":
                stream = ("snap", obj.get("from"))
            elif payload.get("k") == "valley-civil" and payload.get("full") is False:
                # Absolute pose updates may be replaced. Rosters, keyframes
                # and impact confirmations always keep their place in line.
                stream = ("valley-civil",)
            elif payload.get("k") == "valley-pose":
                slot = payload.get("i")
                if isinstance(slot, (int, float)) and slot in (1, 2, 3, 4):
                    stream = ("valley-pose", obj.get("from"), slot)
        if stream is not None:
            # One complete pending pose per sender and car. Append at the
            # tail so a paint/vehicle change still arrives before its pose.
            with self.out.mutex:
                for index in range(len(self.out.queue) - 1, -1, -1):
                    item = self.out.queue[index]
                    if item is not None and item[1] == stream:
                        del self.out.queue[index]
                        self.out._put((data, stream))
                        self._count_dropped()
                        return
                if self.out.maxsize > 0 and len(self.out.queue) >= self.out.maxsize:
                    self._count_dropped()
                    return
                self.out._put((data, stream))
                self.out.unfinished_tasks += 1
                self.out.not_empty.notify()
            return
        try:
            self.out.put_nowait((data, False))
            return True
        except queue.Full:
            self._count_dropped()
            return False

    def _count_dropped(self):
        self.dropped += 1
        if self.dropped == 1 or self.dropped % 200 == 0:
            log(f"! {self.name or self.id}: устаревших кадров заменено/пропущено {self.dropped}")

    def send_raw(self, data):
        try:
            self.out.put_nowait((data, False))
        except queue.Full:
            pass

    def _write_loop(self):
        while True:
            try:
                item = self.out.get(timeout=1.0)
            except queue.Empty:
                # a dead connection stops here, but only after the queue has gone dry, so a
                # refusal reason written just before close() still reaches the phone
                if not self.alive and self.out.empty():
                    break
                continue
            if item is None:
                break
            try:
                data = item[0] if isinstance(item, tuple) else item
                self.wfile.write(data)
                self.wfile.flush()
            except (OSError, ValueError):
                self.close()
                break

    # -- control frames -----------------------------------------------------
    def ping(self):
        self.send_raw(encode_frame(b"", OP_PING))

    def pong(self, payload=b""):
        self.send_raw(encode_frame(payload, OP_PONG))

    def close(self, code=1000, reason=""):
        if not self.alive:
            return
        self.alive = False
        try:
            self.out.put_nowait((encode_frame(struct.pack(">H", code) + reason.encode()[:60], OP_CLOSE), False))
        except (queue.Full, TypeError):
            pass
        try:
            self.out.put_nowait(None)
        except queue.Full:
            pass
        if threading.current_thread() is not self.writer:
            # let the writer push what it already holds before the socket is pulled from under it
            self.writer.join(0.6)
        try:
            self.sock.shutdown(socket.SHUT_WR)      # the refusal itself is on the wire now
        except OSError:
            pass
        # Anything still unread in our receive queue turns the close() below into an RST, and the RST
        # discards the reason frame we just sent. A phone pings once a second, so this happens on
        # nearly every rejected join -- drain, then close quietly.
        try:
            self.sock.settimeout(0.25)
            while True:
                if not self.sock.recv(4096):
                    break
        except (OSError, ValueError):
            pass
        try:
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        try:
            self.sock.close()
        except OSError:
            pass


class Room:
    def __init__(self, code):
        self.code = code
        self.host = None
        self.resume = None
        self.clients = {}
        self.title = ""
        self.terrain = None
        self.managed = False
        self.fleet = None
        self.slots = {}
        self.until = 0.
        self.former = []

    def migration_id(self):
        # A domain-separated fingerprint proves continuity on a second relay.
        # It is not a resume credential and changes on every leadership change.
        if not self.managed or not self.resume:
            return ""
        return hashlib.sha256(b"apex-follow-v1:" + self.code.encode("utf-8", "replace") + self.resume).hexdigest()

    def seat_pilot(self, peer, data):
        # Only the authoritative host's targeted roster can admit a successor.
        slot = data.get("you")
        if data.get("k") != ("valley-list" if self.terrain else "ros"):
            return
        lo, hi = (2, 4) if self.terrain else (1000, 1899)
        if not valley_ground.integer(slot, lo, hi):
            return
        for cid, other in list(self.slots.items()):
            if slot == other:
                del self.slots[cid]
        self.slots[peer.id] = slot

    def elect(self):
        # Called under Registry.lock. The new host keeps the original socket,
        # bank, invitation and sequence of deliveries. No new public room.
        peers = [p for p in self.clients.values() if p.alive and p.id in self.slots]
        if not peers:
            return False
        leader = peers[0]
        if self.resume:
            self.former = self.former[-7:] + [self.resume]
        self.host = leader
        self.until = 0.
        self.resume = leader.successor
        leader.role = "host"
        self.clients.pop(leader.id)
        slot = self.slots.pop(leader.id)
        if leader.terrain:
            leader.terrain.slot = 1
        members = [[p.id, self.slots[p.id]] for p in peers[1:]]
        leader.send({"t":"leader", "role":"host", "room":self.code, "seat":slot, "peers":members})
        for peer in self.clients.values():
            peer.send({"t":"leader", "role":"client", "room":self.code})
        return True

    def admit(self, peer, hello, seat):
        peer.terrain = None
        if self.terrain and hello.get("terrain") == 1:
            peer.terrain = valley_ground.Cursor(seat)
            return {"terrain": self.terrain.token, "terrainHistory": "room",
                    **({"civil":1} if self.fleet and self.fleet.civil else {}),
                    "drive": 1 if self.fleet else 0}
        return {}

    def seat(self, peer, data):
        if not peer.terrain:
            return
        slot = data.get("you")
        if data.get("go") is not True or not valley_ground.integer(slot, 2, 4):
            peer.terrain.slot = 0
            return
        # A rejoining player can get their seat before the stale socket
        # receives its close. Revoke that transport's access immediately.
        for other in self.clients.values():
            if other is not peer and other.terrain and other.terrain.slot == slot:
                other.terrain.slot = 0
        peer.terrain.slot = slot

    @property
    def empty(self):
        return self.host is None and not self.clients

    def info(self):
        return {
            "code": self.code,
            "title": self.title,
            "players": len(self.clients),
            "cap": ROOM_CAP,
            "host": bool(self.host),
        }


class Registry:
    _ids = 0
    _id_lock = threading.Lock()
    rooms = {}
    lock = threading.Lock()
    returning = {}
    drive_worker = None

    @classmethod
    def drive_loop(cls):
        # A single scheduler for both public and local servers. Only take the
        # registry lock for the connection-to-seat map, never for simulation.
        due = time.monotonic()
        while True:
            with cls.lock:
                active = []
                for room in cls.rooms.values():
                    if room.fleet:
                        drivers = {p.id:(p, p.terrain.slot) for p in (room.host, *room.clients.values())
                                   if p and p.alive and p.terrain and p.terrain.slot}
                        active.append((room.fleet, drivers))
                if not active:
                    cls.drive_worker = None
                    return
            now = time.monotonic()
            for fleet, drivers in active:
                outgoing = fleet.advance(now, {uid:s for uid, (_,s) in drivers.items()})
                for target, packet in outgoing:
                    for uid, (peer, slot) in drivers.items():
                        if (target is None or uid == target) and peer.terrain and peer.terrain.slot == slot:
                            peer.send(packet)
            due = max(due+valley_ground.STEP, now)
            time.sleep(max(0., due-time.monotonic()))

    @classmethod
    def expire_terrain(cls, now):
        for code, (until, _, _) in list(cls.returning.items()):
            if now >= until:
                del cls.returning[code]

    @classmethod
    def open_terrain(cls, room, resume, msg):
        cls.expire_terrain(time.monotonic())
        prior = cls.returning.pop(room.code, None)
        if (not room.code.startswith("V-") or msg.get("terrain") != 1
                or msg.get("title") != "Blackstone Valley"):
            return None
        if resume and room.resume == resume and room.terrain:
            return room.terrain
        if resume and prior and hmac.compare_digest(prior[1], resume):
            return prior[2]
        return valley_ground.Bank()

    @classmethod
    def next_id(cls):
        with cls._id_lock:
            cls._ids += 1
            return cls._ids

    @classmethod
    def room(cls, code, create=True):
        code = code.upper()[:12]
        r = cls.rooms.get(code)
        if r is None and create:
            r = cls.rooms[code] = Room(code)
        return r

    @classmethod
    def promote_due(cls, now):
        with cls.lock:
            for room in list(cls.rooms.values()):
                if room.until and now >= room.until and room.host is None:
                    if not room.elect():
                        cls.rooms.pop(room.code, None)
                        for peer in room.clients.values():
                            peer.send({"t":"hostgone", "room":room.code})

    @classmethod
    def expire_silent(cls, now):
        # Native peers send one ping per second even in the lobby. A silent
        # network loss has no close frame and must not strand the other pilots
        # for the full phone timeout. Socket I/O stays outside the room lock.
        with cls.lock:
            stale = []
            for room in cls.rooms.values():
                if not room.managed:
                    continue
                for peer in (room.host, *room.clients.values()):
                    limit = 8. if peer is room.host and room.slots else 16.
                    if peer and (not peer.alive or now - peer.last_seen > limit):
                        stale.append((peer, limit))
        for peer, limit in stale:
            # A failed writer may leave its socket reader blocked on the proxy.
            if not peer.alive or now - peer.last_seen > limit:
                cls.drop(peer)
                if peer.alive:
                    peer.close(1001, "idle")

    @classmethod
    def drop(cls, conn, leaving=False):
        """Remove a connection from its room and tell whoever needs to know."""
        departed_clients = []
        with cls.lock:
            r = cls.rooms.get(conn.room) if conn.room else None
            if not r:
                return
            if conn is r.host:
                r.host = None
                if r.managed and any(p.alive and p.id in r.slots for p in r.clients.values()):
                    if leaving:
                        r.elect()
                    else:
                        # Give a reconnecting host a short chance to resume its lease.
                        r.until = time.monotonic() + 2.5
                        for peer in r.clients.values():
                            if peer.id in r.slots:
                                peer.send({"t":"leader_wait", "room":r.code, "follow":r.migration_id()})
                    return
                if not leaving and r.resume and r.terrain and r.terrain.version:
                    cls.expire_terrain(time.monotonic())
                    if len(cls.returning) >= 12:
                        del cls.returning[next(iter(cls.returning))]
                    cls.returning[r.code] = time.monotonic()+60., r.resume, r.terrain
                departed_clients = list(r.clients.values())
                left = len(departed_clients)
                for c in departed_clients:
                    c.send({"t": "hostgone", "room": r.code})
                r.clients.clear()
                log(f"- комната {r.code}: хост отключился, клиентов ({left}) отцепил")
                del cls.rooms[r.code]
            elif conn.id in r.clients:
                r.clients.pop(conn.id, None)
                r.slots.pop(conn.id, None)
                if r.host:
                    r.host.send({"t": "peer", "ev": "leave", "id": conn.id, "name": conn.name})
                log(f"- {conn.name or conn.id} вышел из {r.code}")
                if r.empty:
                    del cls.rooms[r.code]
        # The room is already out of the registry, so close its old guests after releasing the
        # lock. They will reconnect through NetLink and either find a returning host or show the
        # actionable "host not found" state instead of hanging on a dead room socket.
        for client in departed_clients:
            client.close(1001, "host gone")


def traccia_seat(token, resume):
    folder = os.environ.get("CREDENTIALS_DIRECTORY")
    if not folder or not isinstance(token, str) or not re.fullmatch(r"[12]\.[0-9]{10}\.[0-9a-f]{64}", token):
        return 0
    if not isinstance(resume, str) or not re.fullmatch("[a-f0-9]{48}", resume):
        return 0
    seat, expires, proof = token.split(".")
    if not time.time() <= int(expires) <= time.time()+185:
        return 0
    try:
        with open(os.path.join(folder, "traccia.key"), "rb") as stream:
            secret = stream.read(33)
    except OSError:
        return 0
    if len(secret) != 32:
        return 0
    mac = hmac.digest(secret, f"traccia.v1.{seat}.{expires}.{resume}".encode(), "sha256")
    return int(seat) if hmac.compare_digest(mac.hex(), proof) else 0


def handle_hello(conn, msg):
    role = msg.get("role")
    code = str(msg.get("room") or "").strip().upper()[:12]
    name = str(msg.get("name") or "")[:24]
    conn.name = name or ("хост" if role == "host" else "игрок")
    if role not in ("host", "client") or not code:
        conn.send({"t": "error", "why": "bad hello"})
        conn.close()
        return
    # A host may briefly own two TCP sockets when one end has lost Wi-Fi.
    # Only the original ephemeral client can replace its own live session.
    # This value never goes in a roster, handshake response, room list or log.
    key = msg.get("resume")
    resume = (hashlib.sha256(key.encode("ascii")).digest()
              if isinstance(key, str) and re.fullmatch(r"[a-f0-9]{48}", key)
              else None)
    if conn.room is not None:
        return
    conn.traccia = traccia_seat(msg.get("traccia"), key) if msg.get("terrain") == 1 else 0
    if "traccia" in msg and not conn.traccia:
        conn.send({"t": "error", "why":"traccia denied"})
        conn.close()
        return
    conn.successor = resume if msg.get("handoff") == 1 else None
    replaced = None
    detached = []
    error = None
    with Registry.lock:
        if conn.room is not None:
            return
        room = Registry.room(code, create=role == "host")
        if role == "host":
            prior = room.host
            if ((room.until or (prior is not None and (room.managed or prior.alive))) and
                    (not resume or not room.resume or not hmac.compare_digest(resume, room.resume))):
                error = "leadership transferred" if resume and resume in room.former else "room busy"
            else:
                if prior is not None or room.until:
                    # Invalidate the old transport before accepting any new
                    # traffic. Clients will repeat the normal join handshake.
                    replaced = prior
                    if room.managed and conn.successor:
                        # Keep admitted peers on their sockets during a short
                        # host outage. Their next hello rebinds the simulation.
                        for peer in room.clients.values():
                            peer.send({"t":"leader", "role":"client", "room":code, "resumed":True})
                    else:
                        detached = list(room.clients.values())
                        room.clients.clear()
                        room.slots.clear()
                        for peer in detached:
                            peer.send({"t": "hostgone", "room": code})
                room.terrain = Registry.open_terrain(room, resume, msg)
                if room.terrain and msg.get("drive") == 1 and conn.successor:
                    if room.fleet is None:
                        room.fleet = valley_ground.Fleet(civil=msg.get("civil") == 1)
                    if not Registry.drive_worker or not Registry.drive_worker.is_alive():
                        Registry.drive_worker = threading.Thread(target=Registry.drive_loop, daemon=True)
                        Registry.drive_worker.start()
                else:
                    room.fleet = None
                room.host = conn
                room.until = 0.
                room.managed = bool(conn.successor)
                room.resume = resume
                room.title = str(msg.get("title") or "")[:40]
                conn.role = "host"
                conn.room = code
                conn.send({
                    **room.admit(conn, msg, 1),
                    **({"traccia":conn.traccia} if conn.traccia else {}),
                    "t": "welcome", "id": conn.id, "role": "host", "room": code,
                    "handoff": int(room.managed),
                    "players": len(room.clients), "cap": ROOM_CAP, "server": int(time.time() * 1000),
                })
        elif room is None or room.host is None or not room.host.alive:
            error = "no host"
        elif "follow" in msg and (not room.managed or msg["follow"] != room.migration_id()):
            error = "no host"
        elif room.fleet and (msg.get("drive") != 1 or msg.get("terrain") != 1):
            error = "update required"
        elif room.fleet and room.fleet.civil and msg.get("civil") != 1:
            error = "update required"
        elif room.managed and not conn.successor:
            error = "update required"
        elif len(room.clients) >= ROOM_CAP:
            error = "room full"
        else:
            room.clients[conn.id] = conn
            conn.role = "client"
            conn.room = code
            conn.send({
                **room.admit(conn, msg, 0),
                **({"traccia":conn.traccia} if conn.traccia else {}),
                **({"follow": True} if "follow" in msg else {}),
                "t": "welcome", "id": conn.id, "role": "client", "room": code,
                "handoff": int(room.managed), "hasHost": True, "title": room.title, "players": len(room.clients), "cap": ROOM_CAP,
                "server": int(time.time() * 1000),
            })
            room.host.send({"t": "peer", "ev": "join", "id": conn.id, "name": conn.name})

    # close() can block until a slow peer drains its socket. Never let a
    # refused join or reconnect delay forwarding in unrelated rooms.
    if error:
        conn.send({"t": "error", "why": error, "room": code})
        if conn.successor:
            # TLS reverse proxies can collapse the rejection and close frames.
            # Give native clients a chance to read the reason before teardown.
            # No room lock is held and successful admissions never wait.
            time.sleep(.2)
        conn.close(1000, error)
    elif role == "host":
        log(f"+ хост '{room.title}' открыл комнату {code} ({conn.addr[0]})")
        for peer in detached:
            peer.close(1001, "host reconnected")
        if replaced is not None:
            replaced.close(1001, "reconnected")
    else:
        log(f"+ {conn.name} зашёл в {code} с {conn.addr[0]}")


def route(conn, msg):
    """Only negotiated Valley rooms use seats and poses to scope deformation."""
    kind = msg.get("t")
    if kind == "leave":
        Registry.drop(conn, leaving=True)
        conn.room = None
        conn.close()
        return
    if kind == "rooms":
        with Registry.lock:
            # Public tunnel rooms are joined by private invite link; do not publish codes globally.
            rooms = [] if (PUBLIC_TUNNEL or conn.public) else [r.info() for r in Registry.rooms.values() if r.host]
        conn.send({"t": "roomlist", "rooms": rooms, "server": int(time.time() * 1000)})
        return
    if kind == "ping":
        conn.send({"t": "pong", "k": msg.get("k"), "s": int(time.time() * 1000)})
        return
    if kind == "status":
        with Registry.lock:
            me = Registry.rooms.get(conn.room)
            conn.send({
                "t": "status", "id": conn.id, "role": conn.role, "room": conn.room,
                "players": len(me.clients) if me else 0,
                "host": bool(me and me.host),
            })
        return
    if kind in ("terrain", "drive", "civil-contact"):
        with Registry.lock:
            room = Registry.rooms.get(conn.room)
            cursor = getattr(conn, "terrain", None)
            if (not room or not room.terrain or not cursor or not cursor.slot or not conn.alive or
                    (conn is not room.host and room.clients.get(conn.id) is not conn)):
                return
            bank = room.terrain
            fleet = room.fleet
            if kind == "civil-contact" and conn is not room.host:
                return
        if kind == "civil-contact":
            if fleet and fleet.civil:
                fleet.civil_hit(conn.id, msg)
            return
        if kind == "drive":
            if fleet:
                fleet.submit(conn, msg, time.monotonic())
            return
        # Never hold the global relay lock for compression, paging or I/O.
        bank.exchange(conn, cursor, msg)
        return
    if kind != "send":
        return
    d = msg.get("d")
    if d is None:
        return
    with Registry.lock:
        room = Registry.rooms.get(conn.room)
        if not room:
            return
        if isinstance(d, dict):
            if d.get("k") == "valley-civil":
                if (conn is not room.host or not room.fleet or not room.fleet.civil
                        or not isinstance(d.get("data"), str) or len(d["data"]) > 15360):
                    return
            if d.get("k") == "valley-civil-hit" and room.fleet and room.fleet.civil:
                return  # No unacknowledged fallback impacts on a negotiated room.
            if d.get("k") in ("valley", "valley-car") and d.get("c") == "traccia":
                if not room.fleet or not getattr(conn, "traccia", 0):
                    return
                d["owner"] = conn.traccia
            if d.get("k") == "hey" and d.get("c") == "traccia":
                return  # Circuit entry requires the race authority.
            if d.get("k") in ("ros", "valley-list") and isinstance(d.get("s"), list):
                for member in d["s"]:
                    if not isinstance(member, dict) or member.get("c") != "traccia":
                        continue
                    if d["k"] != "valley-list" or not room.fleet or conn is not room.host:
                        return
                    # A new guest's first roster precedes room.seat(). Verify
                    # the addressed guest, then pin every slot on later lists.
                    index = member.get("i")
                    peer = room.host if index == 1 else next((p for p in room.clients.values()
                                if room.slots.get(p.id) == index and index is not None), None)
                    if index == d.get("you") and index != 1:
                        peer = room.clients.get(msg.get("to")) if isinstance(msg.get("to"), (int, float)) else None
                    if not peer or not getattr(peer,"traccia",0):
                        return
                    member["owner"] = peer.traccia
        if room.fleet and isinstance(d, dict) and d.get("k") == "valley-pose":
            return  # No second pose stream through the organiser.
        if conn.role == "client":
            if room.clients.get(conn.id) is not conn:
                return
            if room.terrain and conn.terrain and isinstance(d, dict):
                if d.get("k") == "valley-pose":
                    conn.terrain.observe(d)
                elif d.get("k") == "valley-leave":
                    conn.terrain.slot = 0
                    room.slots.pop(conn.id, None)
            if room.host and room.host.alive:
                room.host.send({"t": "recv", "from": conn.id, "name": conn.name, "d": d})
            return
        if conn is not room.host:
            return
        if room.terrain and isinstance(d, dict) and d.get("k") == "valley-pose":
            conn.terrain.observe(d)
        target = msg.get("to")
        if target == "all" or target is None:
            for c in list(room.clients.values()):
                if (isinstance(d, dict) and d.get("k") == "valley-civil"
                        and not (c.terrain and c.terrain.slot)):
                    continue
                c.send({"t": "recv", "from": "host", "d": d})
        else:
            c = room.clients.get(target)
            if c:
                if room.managed and isinstance(d, dict):
                    room.seat_pilot(c, d)
                if room.terrain and isinstance(d, dict) and d.get("k") == "valley-list":
                    room.seat(c, d)
                c.send({"t": "recv", "from": "host", "to": target, "d": d})


def serve_ws(conn):
    """Read frames until the peer goes away. Runs on the request thread."""
    buf = b""
    while conn.alive:
        try:
            fin, opcode, payload = read_frame(conn.rfile)
        except (FrameError, OSError, ValueError):
            break
        # A proxy can answer transport pings after the game disappeared.
        # Native rooms already have an application heartbeat every second.
        if opcode == OP_TEXT or not getattr(conn, "successor", None):
            conn.last_seen = time.time()
        if opcode == OP_CLOSE:
            Registry.drop(conn, leaving=payload[2:] == b"leave")
            conn.close()
            break
        if opcode == OP_PING:
            conn.pong(payload)
            continue
        if opcode == OP_PONG:
            continue
        if opcode == OP_BINARY:
            continue
        if not fin:
            buf += payload
            if len(buf) > MAX_MSG:
                break
            continue
        data = buf + payload
        buf = b""
        if not data:
            continue
        try:
            msg = json.loads(data.decode("utf-8", "replace"))
        except (ValueError, UnicodeDecodeError):
            continue
        if not isinstance(msg, dict):
            continue
        if msg.get("t") == "hello":
            handle_hello(conn, msg)
        else:
            route(conn, msg)
    Registry.drop(conn)
    conn.close()


def keepalive():
    """Ping idle peers so a phone that silently dropped off the Wi-Fi is noticed."""
    seen = {}
    next_sweep = 0.
    while True:
        time.sleep(.5)
        tick = time.monotonic()
        Registry.promote_due(tick)
        Registry.expire_silent(time.time())
        if tick < next_sweep:
            continue
        next_sweep = tick + 20.
        now = time.time()
        with Registry.lock:
            Registry.expire_terrain(time.monotonic())
            conns = [c.host for c in Registry.rooms.values() if c.host]
            for r in Registry.rooms.values():
                conns.extend(r.clients.values())
        for c in conns:
            if not c.alive:
                continue
            if now - c.last_seen > IDLE_CLOSE:
                log(f"! {c.name or c.id}: молчит {int(now - c.last_seen)} с, закрываю")
                c.close(1001, "idle")
                continue
            if now - seen.get(c.id, 0) > 20:
                c.ping()
                seen[c.id] = now


# ---------------------------------------------------------------------- http


def is_public_host(host):
    try:
        name = (urllib.parse.urlsplit("//" + (host or "")).hostname or "").lower()
    except ValueError:
        return False
    return (
        (bool(PUBLIC_HOST) and name == PUBLIC_HOST)
        or name == "trycloudflare.com" or name.endswith(".trycloudflare.com")
        or name == "lhr.life" or name.endswith(".lhr.life")
        or name == "free.pinggy.net" or name.endswith(".free.pinggy.net")
        or name == "run.pinggy-free.link" or name.endswith(".run.pinggy-free.link")
    )


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "APEX/1"

    def end_headers(self):
        if getattr(self, "_ws", False):
            return                                  # the 101 response writes its own headers
        self.send_header("Cache-Control", "no-store, max-age=0")
        super().end_headers()

    def log_message(self, *args):
        pass

    def is_public_request(self):
        return PUBLIC_TUNNEL or is_public_host(self.headers.get("Host"))

    def local_control_allowed(self):
        # These endpoints can start an OS process; they are only for the game running on this PC.
        # The Host check also blocks a public tunnel request whose local TCP hop appears loopback.
        if self.is_public_request():
            return False
        try:
            if not ipaddress.ip_address(self.client_address[0]).is_loopback:
                return False
        except ValueError:
            return False
        origin = self.headers.get("Origin")
        if origin:
            try:
                origin_host = urllib.parse.urlsplit(origin).hostname or ""
            except ValueError:
                return False
            if origin_host != "localhost" and origin_host != "::1" and not origin_host.startswith("127."):
                return False
        return True

    @staticmethod
    def public_asset_allowed(path):
        path = urllib.parse.unquote(path).replace("\\", "/")
        path = posixpath.normpath("/" + path.lstrip("/"))
        if path.endswith("/") and path != "/":
            return False                         # never expose directory listings
        return (
            path in ("/", "/index.html", "/styles.css", "/ui.css", "/ui-refresh.css", "/interface.css", "/race-weekend.css", "/league-feedback.css", "/workshop.css", "/apex-ui.css", "/factory-studio.css", "/arcade-visual.css", "/apex-universe.css", "/qr.png", "/qr.json")
            or path.startswith(("/src/", "/vendor/", "/assets/"))
        )

    def do_GET(self):
        upgrade = (self.headers.get("Upgrade") or "").lower()
        if upgrade == "websocket" and self.path.startswith("/ws"):
            self.open_ws()
            return
        request_path = urllib.parse.urlsplit(self.path).path
        if request_path == "/control.json":
            if not self.local_control_allowed():
                self.send_error(403)
                return
            control_origin = f"http://127.0.0.1:{self.server.control_port}"
            self.send_blob("application/json; charset=utf-8", json.dumps({"origin": control_origin}).encode())
            return
        # /r/CODE is the short address a QR can carry. It has to be a real redirect: rewriting the
        # path on the server side would serve the page but leave the browser's own address -- and so
        # the game's only view of the room code -- as /r/CODE, where nothing reads it.
        if request_path.startswith("/r/"):
            code = request_path[3:].split("/")[0].strip().upper()
            if not _room_code.match(code):
                self.send_error(404, "bad room code")
                return
            self.send_response(302)
            self.send_header("Location", f"/?room={code}&qr=1")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if request_path == "/online/health":
            self.send_blob("application/json", json.dumps({"ok": True, "protocol": "apex-v1",
                           "build": PROTOCOL_BUILD, "revision": os.getenv("RENDER_GIT_COMMIT", "")}).encode())
            return
        if request_path == "/healthz":
            body = b"ok"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if request_path == "/rooms.json":
            with Registry.lock:
                rooms = [] if self.is_public_request() else [r.info() for r in Registry.rooms.values() if r.host]
                body = json.dumps({"rooms": rooms}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if request_path == "/network.json":
            body = json.dumps({"addresses": [] if self.is_public_request() else lan_addresses()}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if request_path in ("/qr.png", "/qr.json"):
            self.qr_request(request_path)
            return
        if self.is_public_request() and not self.public_asset_allowed(request_path):
            self.send_error(404)
            return
        super().do_GET()

    def do_HEAD(self):
        if self.is_public_request():
            request_path = urllib.parse.urlsplit(self.path).path
            if request_path not in ("/healthz", "/rooms.json", "/network.json") and not self.public_asset_allowed(request_path):
                self.send_error(404)
                return
        super().do_HEAD()

    def send_blob(self, content_type, body):
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def qr_request(self, request_path):
        """`/qr.png?c=CODE&s=8` draws the invite link, `/qr.json?c=CODE` describes it.

        The URL inside the symbol is composed here and nowhere else, so the picture a phone scans and
        the address a person reads under it are the same string.
        """
        query = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
        code = (query.get("c") or [""])[0].strip().upper()
        if not _room_code.match(code):
            self.send_error(400, "bad room code")       # the reason phrase goes on the status line, so: ASCII
            return
        try:
            scale = int((query.get("s") or [str(QR_SCALE)])[0])
        except ValueError:
            scale = QR_SCALE
        if scale not in QR_SCALES:
            scale = QR_SCALE
        requested_origin = (query.get("o") or [""])[0]
        origin = room_origin(self.headers.get("Host"), requested_origin)
        if not origin:
            self.send_error(503, "no address for this network")
            return
        url = f"{origin}/r/{code}"
        if request_path == "/qr.json":
            body = json.dumps({
                "code": code,
                "url": url,
                "image": f"/qr.png?{urllib.parse.urlencode({'c': code, 's': scale, 'o': origin})}",
            }).encode()
            self.send_blob("application/json; charset=utf-8", body)
            return
        self.send_blob("image/png", qr_png(url, scale))

    def open_ws(self):
        key = self.headers.get("Sec-WebSocket-Key")
        if not key:
            self.send_error(400, "missing Sec-WebSocket-Key")
            return
        accept = base64.b64encode(hashlib.sha1((key.strip() + WS_GUID).encode()).digest()).decode()
        self._ws = True
        # send_response() would call end_headers() here, and end_headers() is the one that appends
        # Cache-Control -- so the 101 is written header by header and terminated by hand
        self.send_response_only(101, "Switching Protocols")
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", accept)
        if self.headers.get("Sec-WebSocket-Protocol"):
            self.send_header("Sec-WebSocket-Protocol", self.headers["Sec-WebSocket-Protocol"].split(",")[0].strip())
        # send_response() would call end_headers(), and end_headers() is the one that appends
        # Cache-Control. The headers are still sitting in the buffer, so the blank line that closes
        # them has to go into that buffer too -- writing it straight to the socket would put the
        # terminator in front of the status line.
        self._headers_buffer.append(b"\r\n")
        self.flush_headers()
        # The upgraded stream belongs to Conn until it closes. Returning
        # from this handler must not start another HTTP read on that socket.
        self.close_connection = True
        conn = Conn(self.connection, self.rfile, self.wfile, self.client_address, public=self.is_public_request())
        serve_ws(conn)


class ControlHandler(http.server.BaseHTTPRequestHandler):
    """Loopback-only control plane, intentionally not reachable through the public game tunnel."""

    def log_message(self, *args):
        pass

    def allowed_origin(self):
        origin = self.headers.get("Origin", "")
        expected = {
            f"http://127.0.0.1:{PORT}",
            f"http://localhost:{PORT}",
        }
        try:
            loopback = ipaddress.ip_address(self.client_address[0]).is_loopback
        except ValueError:
            loopback = False
        return origin in expected and loopback

    def send_control(self, status):
        body = json.dumps(status).encode()
        self.send_response(200)
        self.send_header("Access-Control-Allow-Origin", self.headers.get("Origin", ""))
        self.send_header("Vary", "Origin")
        self.send_header("Cache-Control", "no-store, max-age=0")
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        if not self.allowed_origin():
            self.send_error(403)
            return
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", self.headers.get("Origin", ""))
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Vary", "Origin")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        if urllib.parse.urlsplit(self.path).path != "/tunnel/status" or not self.allowed_origin():
            self.send_error(403)
            return
        self.send_control(_read_tunnel_status())

    def do_POST(self):
        path = urllib.parse.urlsplit(self.path).path
        if path not in ("/tunnel/start", "/tunnel/stop") or not self.allowed_origin():
            self.send_error(403)
            return
        status = start_public_tunnel() if path.endswith("/start") else None
        if path.endswith("/stop"):
            stop_public_tunnel()
            status = _read_tunnel_status()
        self.send_control(status or _read_tunnel_status())


def log(text):
    print(text, flush=True)



def wifi_rank(ip):
    """How much a phone on the Wi-Fi is likely to reach this address: smaller is better.

    The routing table answers with whatever interface holds the default route, which on a machine
    with Docker, WSL or a VPN is usually a virtual adapter no phone will ever see. 192.168/10.x is
    where a home network lives, and 172.16..31 is where the virtual ones almost always are.
    """
    parts = ip.split(".")
    first = int(parts[0])
    second = int(parts[1]) if len(parts) > 1 and parts[1].isdigit() else 0
    if first == 10:
        return 0
    if first == 192 and second == 168:
        return 1
    if first == 172 and 16 <= second <= 31:
        return 3
    if first in (127, 169):
        return 9
    return 2


def lan_addresses():
    """Best-effort list of addresses a phone could actually reach this machine on, most likely first."""
    found = []
    try:
        info = socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET)
        for item in info:
            ip = item[4][0]
            if ip not in found and not ip.startswith("127."):
                found.append(ip)
    except OSError:
        pass
    probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        probe.connect(("10.255.255.255", 1))        # no packet leaves; it only asks the routing table
        ip = probe.getsockname()[0]
        if ip not in found:
            found.insert(0, ip)
    except OSError:
        pass
    finally:
        probe.close()
    usable = [ip for ip in found if not ip.startswith("169.254.")]
    return sorted(usable, key=wifi_rank) or ["127.0.0.1"]


# ---------------------------------------------------------------------- qr


QR_SCALES = (4, 6, 8, 10, 12)          # module size in pixels; the quiet zone is always four modules
QR_SCALE = 8
_host_header = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,119}(:\d{1,5})?$")
_room_code = re.compile(r"^[A-Z0-9]{1,%d}$" % ROOM_CODE_LEN)
_qr_cache = {}
_qr_lock = threading.Lock()
_own_cache = []
_own_lock = threading.Lock()


def is_local_host(host):
    """True for an address that only ever means "this same machine"."""
    name = host.split("]")[0].lstrip("[") if host.startswith("[") else host.split(":")[0]
    return name in ("localhost", "::1", "0.0.0.0") or name.startswith("127.")


def own_addresses():
    """The addresses this machine owns right now, remembered for a few seconds."""
    now = time.time()
    with _own_lock:
        if not _own_cache or now - _own_cache[0] > 20:
            _own_cache[:] = [now, lan_addresses()]
        return _own_cache[1]


def room_origin(host, requested_origin=""):
    """The address a phone should use, taken from the address the asking browser used.

    A tab on 192.168.68.102 got there through an address a phone can reach, so the QR repeats it.
    Anything else -- localhost, a mDNS name, a Host header somebody typed -- is replaced by our own
    best address, because a symbol is only ever read by a camera pointed at this network, and a
    hostname we do not own would send a person somewhere else with no warning at all.
    """
    # A hosted deployment has one canonical relay; legacy launcher hints must not redirect guests.
    if PUBLIC_HOST:
        return f"https://{PUBLIC_HOST}"
    requested_origin = (requested_origin or "").strip()
    if requested_origin:
        try:
            requested = urllib.parse.urlsplit(requested_origin)
            name = (requested.hostname or "").lower()
            is_public_origin = is_public_host(name)
            if (
                requested.scheme == "https"
                and is_public_origin
                and not requested.username
                and not requested.password
                and requested.port in (None, 443)
                and requested.path in ("", "/")
                and not requested.query
                and not requested.fragment
            ):
                return f"https://{name}"
        except ValueError:
            pass
    host = (host or "").strip()
    if _host_header.match(host):
        if is_public_host(host):
            name = urllib.parse.urlsplit("//" + host).hostname
            return f"https://{name}"
        name = host.split(":")[0]
        if is_local_host(name):
            pass                                     # falls through: a phone cannot use loopback
        elif name in own_addresses():
            return f"http://{host}"
    if PUBLIC_TUNNEL:
        return None                    # the tunnel hands out its own domain; nothing to guess here
    ip = own_addresses()[0]
    if is_local_host(ip):
        return None                    # no network of its own, so no phone could ever join
    return f"http://{ip}:{PORT}"


def qr_png(url, scale):
    """The PNG for one URL, kept in a small cache: encoding is milliseconds, but a browser asks repeatedly."""
    key = (url, scale)
    with _qr_lock:
        data = _qr_cache.get(key)
        if data is None:
            data = qrlib.png_for(url, scale=scale)
            if len(_qr_cache) >= 64:
                _qr_cache.clear()
            _qr_cache[key] = data
    return data


class RoomServer(http.server.ThreadingHTTPServer):
    daemon_threads = True
    if os.name == "nt":
        # On Windows SO_REUSEADDR means "take over this port", so a second copy of this launcher
        # binds 8123 happily and the OS then hands incoming phones to whichever copy does not know
        # their room -- they see a bare connection drop with no reason. Ask the system for the port
        # instead, so the second launch fails where a person can read it.
        allow_reuse_address = False

    def server_bind(self):
        if os.name == "nt":
            try:
                self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            except OSError:
                pass
        super().server_bind()


def main():
    global PORT, TUNNEL_STATUS_FILE, TUNNEL_STOP_FILE
    if not acquire_launch_lock():
        return
    handler = functools.partial(Handler, directory=os.path.normpath(ROOT))
    previous_port = _previous_launch_port() if PORT == 0 else 0
    port_candidates = [previous_port or 8123, 0] if PORT == 0 else [PORT]
    httpd = None
    bind_error = None
    for candidate in port_candidates:
        try:
            httpd = RoomServer(("0.0.0.0", candidate), handler)
            break
        except OSError as err:
            bind_error = err
    if httpd is None:
        print("=" * 58)
        print(f"  Не удалось запустить сервер на порту {PORT}.")
        print("  Закройте то окно (Ctrl+C) или запустите этот файл только один раз.")
        print(f"  ({bind_error})")
        print("=" * 58, flush=True)
        _release_launch_lock()
        sys.exit(1)
    # Keep the selected port across launches: browser saves are scoped to origin, and a random
    # localhost port would make the career look reset every time the desktop shortcut is opened.
    PORT = httpd.server_address[1]
    _record_launch_port(PORT)
    TUNNEL_STATUS_FILE = os.path.join(tempfile.gettempdir(), f"apex-grand-prix-{PORT}-tunnel.json")
    TUNNEL_STOP_FILE = os.path.join(tempfile.gettempdir(), f"apex-grand-prix-{PORT}-tunnel.stop")
    control_server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), ControlHandler)
    control_server.daemon_threads = True
    httpd.control_port = control_server.server_address[1]
    threading.Thread(target=control_server.serve_forever, daemon=True).start()
    threading.Thread(target=keepalive, daemon=True).start()
    threading.Thread(target=tunnel_watchdog, name="apex-tunnel-watchdog", daemon=True).start()
    _write_tunnel_status("idle", "интернет-туннель запускается только при создании онлайн-комнаты")

    print("=" * 58)
    print("  APEX GRAND PRIX -- локальная игра и сервер комнаты")
    print("=" * 58)
    print(f"  на этом компьютере : http://127.0.0.1:{PORT}/")
    for ip in lan_addresses():
        print(f"  с телефона (Wi-Fi) : http://{ip}:{PORT}/")
    print()
    print("  Одиночная гонка работает без Интернета.")
    print("  Чтобы играть из Интернета: в меню выберите Онлайн → Открыть комнату.")
    print("  Публичный туннель запускается только по этому запросу и проверяется до создания комнаты.")
    print()
    print("  Ctrl+C -- остановить.")
    print("-" * 58, flush=True)
    if os.environ.get("APEX_OPEN_BROWSER") == "1":
        def open_game():
            try:
                webbrowser.open(f"http://127.0.0.1:{PORT}/", new=2)
            except Exception:
                pass
        threading.Timer(0.8, open_game).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nостанавливаюсь")
    finally:
        stop_public_tunnel(wait=True)
        control_server.shutdown()
        control_server.server_close()
        for path in (TUNNEL_STATUS_FILE, TUNNEL_STOP_FILE):
            try:
                os.remove(path)
            except FileNotFoundError:
                pass
        httpd.server_close()
        _release_launch_lock()


if __name__ == "__main__":
    main()
