"""Private save slots for the native game. No names or secrets in paths or logs."""
import hashlib
import json
import math
import os
import re
import shutil
import sqlite3
import threading
import time
import zlib
from collections import defaultdict, deque
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

MAX = 4 << 20
PATH = "/pilot/v1/save"
HEX = re.compile(r"[0-9a-f]{64}")
_version = hashlib.sha256(Path(__file__).read_bytes().replace(b"\r\n",b"\n")).hexdigest()


def valid(raw):
    try:
        data = json.loads(raw.decode("utf8"))
        if set(data) != {"format", "version", "career", "practice"}:
            return False
        c, p = data["career"], data["practice"]
        return (data["format"] == "apex-save" and data["version"] == 1
                and c["version"] == 10 and isinstance(c["ownedCars"], list)
                and "aurora" in c["ownedCars"] and isinstance(c["upgrades"], dict)
                and all(type(c[k]) in (float, int) and math.isfinite(c[k]) and c[k] >= 0
                        for k in ("xp", "credits", "wins", "podiums", "distanceKm", "races"))
                and p["version"] == 1 and isinstance(p["records"], list)
                and len(p["records"]) <= 8)
    except (ValueError, KeyError, TypeError, RecursionError, OverflowError):
        return False


class Slots:
    def __init__(self, path):
        self.path = Path(path)
        with closing(sqlite3.connect(self.path)) as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.execute("""CREATE TABLE IF NOT EXISTS saves (
                pilot BLOB NOT NULL, rev INTEGER NOT NULL, digest TEXT NOT NULL,
                body BLOB NOT NULL, stamp INTEGER NOT NULL, PRIMARY KEY(pilot, rev))""")
            db.commit()

    def access(self, pilot, revision, raw=None):
        digest = hashlib.sha256(raw).hexdigest() if raw else None
        packed = zlib.compress(raw, 3) if raw else None
        with closing(sqlite3.connect(self.path, timeout=4)) as db, db:
            if raw:
                db.execute("BEGIN IMMEDIATE")
            row = db.execute("SELECT rev,digest FROM saves WHERE pilot=? ORDER BY rev DESC LIMIT 1",
                             (pilot,)).fetchone()
            rev, old = row or (0, "")
            if raw is None:
                if not rev:
                    return 404, 0, ""
                if revision == rev:
                    return 304, rev, old
                body = db.execute("SELECT body FROM saves WHERE pilot=? AND rev=?", (pilot, rev)).fetchone()
                return 200, rev, old, zlib.decompress(body[0])
            if digest == old:
                return 200, rev, old  # lost acknowledgement, identical bytes
            if revision != rev:
                return 409, rev, old
            if shutil.disk_usage(self.path.parent).free < (720 << 20) or self.path.stat().st_size >= (768 << 20):
                return 507, rev, old
            db.execute("INSERT INTO saves VALUES(?,?,?,?,?)", (pilot, rev+1, digest, packed, int(time.time())))
            db.execute("DELETE FROM saves WHERE pilot=? AND rev<=?", (pilot, rev-2))
            return 200, rev+1, digest


class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 32

    def __init__(self, path, port=0):
        self.slots = Slots(path)
        self.workers = threading.BoundedSemaphore(12)
        self.lock = threading.Lock()
        self.requests = defaultdict(deque)
        super().__init__(("127.0.0.1", port), Handler)

    def limited(self, key, quota):
        now = time.monotonic()
        with self.lock:
            if len(self.requests) >= 4096:
                self.requests = defaultdict(deque, {k: q for k, q in self.requests.items() if q and q[-1] > now-60})
                if key not in self.requests and len(self.requests) >= 4096:
                    return True
            times = self.requests[key]
            while times and times[0] <= now-60:
                times.popleft()
            if len(times) >= quota:
                return True
            times.append(now)
            return False

    def process_request(self, sock, address):
        if not self.workers.acquire(blocking=False):
            self.shutdown_request(sock)
            return
        try:
            super().process_request(sock, address)
        except Exception:
            self.workers.release()
            raise

    def process_request_thread(self, *args):
        try:
            super().process_request_thread(*args)
        finally:
            self.workers.release()


class Handler(BaseHTTPRequestHandler):
    timeout = 15

    def log_message(self, *_):
        pass

    def reply(self, status, rev=0, digest="", body=b""):
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "private, no-store")
        self.send_header("X-Save-Revision", str(rev))
        if digest:
            self.send_header("X-Save-SHA256", digest)
        if status != 304:
            self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        if self.path == "/pilot/v1/health" and self.command == "GET":
            with closing(sqlite3.connect(self.server.slots.path)) as db:
                db.execute("SELECT rev FROM saves LIMIT 1").fetchone()
            return self.reply(200, body=json.dumps({"ok": True, "api": 1, "build": _version}).encode())
        if self.path != PATH:
            return self.reply(404)
        ip = self.headers.get("X-Apex-IP", self.client_address[0])
        if self.server.limited(ip, 180):
            return self.reply(429)
        token = self.headers.get("Authorization", "")
        if not token.startswith("Bearer ") or not HEX.fullmatch(token[7:]):
            return self.reply(401)
        pilot = hashlib.sha256(bytes.fromhex(token[7:])).digest()
        revision = self.headers.get("X-Save-Revision", "0")
        if not re.fullmatch(r"[0-9]{1,14}", revision):
            return self.reply(400)
        raw = None
        if self.command == "PUT":
            if "X-Save-Revision" not in self.headers:
                return self.reply(428)
            if revision == "0" and self.server.limited("new:"+ip, 12):
                return self.reply(429)
            if self.headers.get_content_type() != "application/json" or "Transfer-Encoding" in self.headers:
                return self.reply(415)
            n = self.headers.get("Content-Length", "")
            if not re.fullmatch("[0-9]{1,8}", n) or not 1 <= int(n) <= MAX:
                return self.reply(413)
            encoding = self.headers.get("Content-Encoding","identity").strip().lower()
            if encoding not in ("gzip", "identity"):
                return self.reply(415)
            raw = self.rfile.read(int(n))
            if len(raw) != int(n):
                return self.reply(422)
            if encoding == "gzip":
                try:
                    stream = zlib.decompressobj(16 + zlib.MAX_WBITS)
                    raw = stream.decompress(raw, MAX + 1)
                    if len(raw) > MAX or not stream.eof or stream.unused_data:
                        return self.reply(422)
                except zlib.error:
                    return self.reply(422)
            if not valid(raw):
                return self.reply(422)
        try:
            self.reply(*self.server.slots.access(pilot, int(revision), raw))
        except (sqlite3.Error, OSError, zlib.error):
            self.reply(503)

    do_PUT = do_GET


if __name__ == "__main__":
    os.umask(0o077)
    state = Path(os.environ["STATE_DIRECTORY"])
    with Server(state/"pilots.sqlite3", int(os.environ.get("PORT", "18696"))) as api:
        api.serve_forever()
