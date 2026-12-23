"""Private save slots for the native game. No names or secrets in paths or logs."""
import hashlib
import hmac
import json
import math
import os
import re
import secrets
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

    def access(self, key, revision, raw=None):
        digest = hashlib.sha256(raw).hexdigest() if raw else None
        packed = zlib.compress(raw, 3) if raw else None
        with closing(sqlite3.connect(self.path, timeout=4)) as db, db:
            if raw:
                db.execute("BEGIN IMMEDIATE")
            pilot = resolve_pilot(db,key)
            row = db.execute("SELECT rev,digest FROM saves WHERE pilot=? ORDER BY rev DESC LIMIT 1",
                             (pilot,)).fetchone()
            rev, old = row or (0, "")
            if raw is None:
                if not rev:
                    return 404, 0, ""
                if revision == rev:
                    return 304, rev, old
                body = db.execute("SELECT body FROM saves WHERE pilot=? AND rev=?", (pilot, rev)).fetchone()
                return 200, rev, old, zlib.decompress(body[0]), pilot.hex()
            if digest == old:
                return 200, rev, old  # lost acknowledgement, identical bytes
            if revision != rev:
                return 409, rev, old
            if shutil.disk_usage(self.path.parent).free < (720 << 20) or self.path.stat().st_size >= (768 << 20):
                return 507, rev, old
            db.execute("INSERT INTO saves VALUES(?,?,?,?,?)", (pilot, rev+1, digest, packed, int(time.time())))
            db.execute("DELETE FROM saves WHERE pilot=? AND rev<=?", (pilot, rev-2))
            return 200, rev+1, digest


# Account ids, friend tags and room invites are separate namespaces. Only
# hashes of save credentials can be associated with the durable friend graph.
SOCIAL = "/pilot/v1/social"
PAIR = "/pilot/v1/pair"
ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
TAG = re.compile(r"[A-HJ-NP-Z2-9]{8}")
ROOM = re.compile(r"(?:V-[A-HJ-NP-Z2-9]{6}|[A-HJ-NP-Z2-9]{8})")
PRESENCE_TTL = 36
INVITE_TTL = 180
PAIR_TTL = 180
LIMIT = 80


def identifier(length):
    return "".join(secrets.choice(ALPHABET) for _ in range(length))


def safe_name(name):
    if not isinstance(name, str):
        return ""
    name = " ".join(name.split())
    return name if 1 <= len(name) <= 28 and name.isprintable() else ""


class SocialError(Exception):
    pass


# Existing 256-bit recovery keys remain authoritative. New per-device keys use
# a reserved namespace within the same wire format, so clients can still pair.
# A revoked key must never create a fresh slot on a revision-zero PUT.
DEVICE_PREFIX = "6d74646576696365"
ACCOUNT = "/pilot/v1/account"
LOGIN = re.compile(r"[a-zа-яё0-9][a-zа-яё0-9._-]{2,31}")


class Unauthorized(Exception):
    pass


def credential_id(key):
    return hashlib.sha256(bytes.fromhex(key)).digest()


def resolve_pilot(db, key):
    digest = credential_id(key)
    if not key.startswith(DEVICE_PREFIX):
        return digest
    row = db.execute("SELECT pilot FROM pilot_devices WHERE key_hash=?", (digest,)).fetchone()
    if row:
        return row[0]
    # Honour even a legacy key that happened to start with the marker.
    if db.execute("SELECT 1 FROM saves WHERE pilot=? LIMIT 1", (digest,)).fetchone():
        return digest
    raise Unauthorized()


def login_name(value):
    name = value.strip().lower() if isinstance(value, str) else ""
    if not LOGIN.fullmatch(name):
        raise SocialError("bad_login")
    return name


def password_hash(password, salt):
    return hashlib.scrypt(password.encode("utf8"), salt=salt, n=32768, r=8, p=3,
                          maxmem=48 << 20, dklen=32)


def traccia_pass(seat, nonce):
    # Only the official relay and authority can verify this short-lived pass.
    # Neither gets the pilot credential. No rights are accepted from a save.
    folder = os.environ.get("CREDENTIALS_DIRECTORY")
    if not folder or seat not in (1, 2) or not isinstance(nonce, str) or not re.fullmatch("[a-f0-9]{48}", nonce):
        return ""
    try:
        secret = (Path(folder)/"traccia.key").read_bytes()
    except OSError:
        return ""
    if len(secret) != 32:
        return ""
    claim = f"{seat}.{int(time.time())+180}"
    mac = hmac.digest(secret, f"traccia.v1.{claim}.{nonce}".encode(), "sha256")
    return claim+"."+mac.hex()


class Accounts:
    def __init__(self, path):
        self.path = path
        self.workers = threading.BoundedSemaphore(2)
        self.dummy_salt = secrets.token_bytes(16)
        with closing(sqlite3.connect(path)) as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS traccia_owners(
                    pilot BLOB PRIMARY KEY NOT NULL, seat INTEGER NOT NULL UNIQUE CHECK(seat IN (1,2)));
                CREATE TABLE IF NOT EXISTS pilot_accounts(
                    pilot BLOB PRIMARY KEY, login TEXT UNIQUE NOT NULL, nickname TEXT NOT NULL,
                    salt BLOB NOT NULL, verifier BLOB NOT NULL);
                CREATE TABLE IF NOT EXISTS pilot_devices(
                    key_hash BLOB PRIMARY KEY, pilot BLOB NOT NULL, issued INTEGER NOT NULL);
                CREATE INDEX IF NOT EXISTS pilot_devices_by_pilot ON pilot_devices(pilot,issued);
            """)

    def call(self, server, ip, key, data):
        action = data.get("action")
        if action not in ("login", "info", "setup", "change", "reset", "traccia"):
            raise SocialError("invalid")
        with closing(sqlite3.connect(self.path, timeout=4)) as db, db:
            if action != "login":
                if not HEX.fullmatch(key):
                    raise Unauthorized()
                pilot = resolve_pilot(db, key)
                if not db.execute("SELECT 1 FROM saves WHERE pilot=? LIMIT 1", (pilot,)).fetchone():
                    raise SocialError("missing")
                if action == "traccia":
                    # The client may only inspect its own tester seat. No purchase or write API.
                    try:
                        seat = db.execute("SELECT seat FROM traccia_owners WHERE pilot=?", (pilot,)).fetchone()
                    except sqlite3.Error:
                        raise SocialError("unavailable")
                    number = seat[0] if seat and seat[0] in (1,2) else 0
                    reply = {"vehicle":"traccia", "test_seat":number}
                    if number and "nonce" in data:
                        reply["pass"] = traccia_pass(number, data["nonce"])
                    return reply
                row = db.execute("SELECT login,salt,verifier FROM pilot_accounts WHERE pilot=?", (pilot,)).fetchone()
                owner = pilot == credential_id(key)
                if action == "info":
                    return {"login":row[0] if row else "", "owner":owner}
                if action == "setup" and row:
                    raise SocialError("already_setup")
                if action in ("change", "reset") and (not row or (action == "reset" and not owner)):
                    raise SocialError("need_owner")
            if server.limited(("account", ip), 15):
                raise Throttled()
            login = login_name(data.get("login")) if action in ("login", "setup") else row[0]
            password = data.get("password")
            if not isinstance(password, str) or not 1 <= len(password) <= 128:
                raise SocialError("weak_password")
            if action != "login" and (len(password) < 15 or not password.strip() or password.lower() == login):
                raise SocialError("weak_password")
            if (server.limited(("password",login), 8) or server.limited("account:all", 100)
                    or not self.workers.acquire(blocking=False)):
                raise Throttled()
            # No write transaction or friends lock during password processing.
            try:
                if action == "login":
                    return self.sign_in(db, login, password)
                if action == "change":
                    current = data.get("current")
                    if (not isinstance(current, str) or not 1 <= len(current) <= 128
                            or not secrets.compare_digest(password_hash(current,row[1]),row[2])):
                        raise SocialError("bad_current")
                salt = secrets.token_bytes(16)
                verifier = password_hash(password, salt)
            finally:
                self.workers.release()
            with server.social.lock:
                db.execute("BEGIN IMMEDIATE")
                if resolve_pilot(db,key) != pilot:
                    raise Unauthorized()
                if action == "setup":
                    nickname = safe_name(data.get("name")) or "Пилот"
                    try:
                        db.execute("INSERT INTO pilot_accounts VALUES(?,?,?,?,?)",
                                   (pilot,login,nickname,salt,verifier))
                    except sqlite3.IntegrityError:
                        if db.execute("SELECT 1 FROM pilot_accounts WHERE pilot=?", (pilot,)).fetchone():
                            raise SocialError("already_setup")
                        raise SocialError("login_taken")
                else:
                    # Compare and swap prevents simultaneous password changes.
                    changed = db.execute("""UPDATE pilot_accounts SET salt=?,verifier=?
                        WHERE pilot=? AND salt=?""", (salt,verifier,pilot,row[1]))
                    if not changed.rowcount:
                        raise SocialError("stale_account")
                    db.execute("DELETE FROM pilot_devices WHERE pilot=? AND key_hash<>?",
                               (pilot,credential_id(key)))
                    for code, entry in list(server.social.pairs.items()):
                        if entry[1] == pilot:
                            del server.social.pairs[code]
                db.commit()
            return {"login":login}

    def sign_in(self, db, login, password):
        row = db.execute("SELECT pilot,salt,verifier,nickname FROM pilot_accounts WHERE login=?",
                         (login,)).fetchone()
        actual = password_hash(password, row[1] if row else self.dummy_salt)
        if not secrets.compare_digest(actual, row[2] if row else bytes(32)) or not row:
            raise SocialError("bad_credentials")
        pilot, salt, _, nickname = row
        db.execute("BEGIN IMMEDIATE")
        if not db.execute("SELECT 1 FROM pilot_accounts WHERE pilot=? AND salt=?", (pilot,salt)).fetchone():
            raise SocialError("bad_credentials")
        name = db.execute("SELECT nickname FROM friends_pilots WHERE pilot=?", (pilot,)).fetchone()
        device_key = DEVICE_PREFIX + secrets.token_hex(24)
        db.execute("INSERT INTO pilot_devices VALUES(?,?,?)",
                   (credential_id(device_key),pilot,time.time_ns()))
        db.execute("""DELETE FROM pilot_devices WHERE pilot=? AND rowid NOT IN
                      (SELECT rowid FROM pilot_devices WHERE pilot=? ORDER BY issued DESC,rowid DESC LIMIT 32)""",
                   (pilot,pilot))
        return {"key":device_key,"name":name[0] if name else nickname}


class Throttled(Exception):
    pass


class Social:
    """Short lived presence, pairing and invites. Durable mutual consent in SQLite."""
    def __init__(self, path):
        self.path = path
        self.lock = threading.Lock()
        self.sessions = {}
        self.invites = {}
        self.pairs = {}
        self.cooldown = {}
        with closing(sqlite3.connect(path)) as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS friends_pilots(
                  pilot BLOB PRIMARY KEY, tag TEXT UNIQUE NOT NULL, nickname TEXT NOT NULL, folded TEXT NOT NULL);
                CREATE INDEX IF NOT EXISTS friends_names ON friends_pilots(folded);
                CREATE TABLE IF NOT EXISTS friends_edges(
                  a TEXT NOT NULL, b TEXT NOT NULL, asker TEXT NOT NULL, accepted INTEGER NOT NULL,
                  PRIMARY KEY(a,b), CHECK (a<b));
                CREATE INDEX IF NOT EXISTS friends_reverse ON friends_edges(b);
                CREATE TABLE IF NOT EXISTS friends_blocks(
                  owner TEXT NOT NULL, target TEXT NOT NULL, PRIMARY KEY(owner,target));
            """)

    def expire(self, now):
        for store in (self.sessions, self.invites, self.pairs, self.cooldown):
            for key, entry in list(store.items()):
                if entry[0] <= now:
                    del store[key]
        for pair, (_, _, device, room, _) in list(self.invites.items()):
            if self.sessions.get((pair[0], device), (0, ""))[1] != room:
                del self.invites[pair]

    def redeem(self, value):
        with self.lock:
            self.expire(time.monotonic())
            if not isinstance(value, str) or not re.fullmatch(r"[A-HJ-NP-Z2-9]{12}", value):
                raise SocialError("expired_code")
            entry = self.pairs.pop(value, None)
            if entry is None:
                raise SocialError("expired_code")
            return {"key": entry[2], "name": entry[3]}

    def call(self, token, data, server):
        action = data.get("action")
        device = data.get("device")
        if not isinstance(action, str) or not isinstance(device, str) or not re.fullmatch("[0-9a-f]{32}", device):
            raise SocialError("invalid")
        with self.lock, closing(sqlite3.connect(self.path, timeout=3)) as db, db:
            pilot = resolve_pilot(db,token)
            if action not in ("poll","offline") and server.limited(pilot, 42):
                raise Throttled()
            if action == "pair" and server.limited(("pair",pilot), 5):
                raise Throttled()
            now = time.monotonic()
            self.expire(now)
            if not db.execute("SELECT 1 FROM saves WHERE pilot=? LIMIT 1", (pilot,)).fetchone():
                raise SocialError("missing")
            row = db.execute("SELECT tag,nickname FROM friends_pilots WHERE pilot=?", (pilot,)).fetchone()
            if action == "pair":
                # Never store a save token in SQLite. A new code invalidates
                # all previous ones, even on a second PC. Consumption is atomic.
                if len(self.pairs) >= 512:
                    raise SocialError("busy")
                for code, entry in list(self.pairs.items()):
                    if entry[1] == pilot:
                        del self.pairs[code]
                code = identifier(12)
                while code in self.pairs:
                    code = identifier(12)
                name = row[1] if row else safe_name(data.get("name")) or "Пилот"
                self.pairs[code] = (now+PAIR_TTL, pilot, token, name, device)
                return {"code": code, "ttl": PAIR_TTL}
            if action == "cancel_pair":
                for code, entry in list(self.pairs.items()):
                    if entry[1] == pilot:
                        del self.pairs[code]
                return {}
            if action == "enroll":
                name = safe_name(data.get("name"))
                if not name:
                    raise SocialError("bad_name")
                if not row:
                    tag = identifier(8)
                    while db.execute("SELECT 1 FROM friends_pilots WHERE tag=?", (tag,)).fetchone():
                        tag = identifier(8)
                    db.execute("INSERT INTO friends_pilots VALUES(?,?,?,?)", (pilot,tag,name,name.casefold()))
                    row = tag, name
            # Only the issuing device needs to hide a redeemed/replaced code.
            pairing = {}
            if action == "poll" and data.get("checking_pair") is True:
                pairing["pair_active"] = any(entry[1] == pilot and entry[4] == device
                                              for entry in self.pairs.values())
            if not row:
                if action not in ("poll", "offline"):
                    raise SocialError("register")
                return {"registered": False, **pairing}
            me, name = row
            if action == "offline":
                self.sessions.pop((me,device),None)
                self.expire(now)
                return {}
            room, track = data.get("room",""), data.get("track","")
            if not isinstance(room,str) or not isinstance(track,str) or (room and not ROOM.fullmatch(room)):
                raise SocialError("invalid")
            if not re.fullmatch(r"[a-z0-9-]{0,40}", track):
                raise SocialError("invalid")
            if len(self.sessions) >= 8192 and (me,device) not in self.sessions:
                raise SocialError("busy")
            self.sessions[me,device] = (now+PRESENCE_TTL,room)
            self.expire(now)
            extra = pairing
            if action == "search":
                term = safe_name(data.get("query"))
                if not term:
                    raise SocialError("bad_name")
                code = term.upper().replace("-","").replace(" ","")
                if len(code)==10 and code.startswith("MT"):
                    code=code[2:]
                matches = db.execute("""SELECT tag,nickname FROM friends_pilots p
                    WHERE (tag=? OR folded=?) AND tag<>? AND NOT EXISTS
                    (SELECT 1 FROM friends_blocks WHERE (owner=? AND target=p.tag)
                    OR (target=? AND owner=p.tag)) ORDER BY tag<>?,tag LIMIT 8""",
                    (code,term.casefold(),me,me,me,code))
                extra["matches"] = [{"id":t,"name":n} for t,n in matches]
            elif action == "rename":
                name = safe_name(data.get("name"))
                if not name:
                    raise SocialError("bad_name")
                db.execute("UPDATE friends_pilots SET nickname=?,folded=? WHERE tag=?",(name,name.casefold(),me))
            elif action not in ("enroll","poll"):
                other = data.get("target")
                if not isinstance(other,str) or not TAG.fullmatch(other) or other == me or not db.execute(
                        "SELECT 1 FROM friends_pilots WHERE tag=?", (other,)).fetchone():
                    raise SocialError("not_found")
                edge = tuple(sorted((me,other)))
                row = db.execute("SELECT asker,accepted FROM friends_edges WHERE a=? AND b=?",edge).fetchone()
                blocked = db.execute("SELECT 1 FROM friends_blocks WHERE (owner=? AND target=?) OR (owner=? AND target=?)",
                                     (me,other,other,me)).fetchone()
                if blocked and action not in ("block","unblock"):
                    raise SocialError("not_found")
                if action == "request":
                    if not row:
                        for who in edge:
                            if db.execute("SELECT COUNT(*) FROM friends_edges WHERE a=? OR b=?",(who,who)).fetchone()[0] >= LIMIT:
                                raise SocialError("limit")
                        if (me,other,"ask") in self.cooldown:
                            raise SocialError("slow")
                        db.execute("INSERT INTO friends_edges VALUES(?,?,?,0)",(*edge,me))
                        self.cooldown[me,other,"ask"] = (now+30,)
                    elif row == (other,0):
                        db.execute("UPDATE friends_edges SET accepted=1 WHERE a=? AND b=?",edge)
                elif action == "accept":
                    if row != (other,0):
                        raise SocialError("stale")
                    db.execute("UPDATE friends_edges SET accepted=1 WHERE a=? AND b=?",edge)
                elif action in ("decline","cancel","remove","block"):
                    if action == "block":
                        if db.execute("SELECT COUNT(*) FROM friends_blocks WHERE owner=?",(me,)).fetchone()[0] >= LIMIT:
                            raise SocialError("limit")
                        db.execute("INSERT OR IGNORE INTO friends_blocks VALUES(?,?)",(me,other))
                    elif (action == "remove" and (not row or not row[1])) or (action == "decline" and row != (other,0)) or (action == "cancel" and row != (me,0)):
                        raise SocialError("stale")
                    db.execute("DELETE FROM friends_edges WHERE a=? AND b=?",edge)
                    self.invites.pop((me,other),None)
                    self.invites.pop((other,me),None)
                elif action == "unblock":
                    db.execute("DELETE FROM friends_blocks WHERE owner=? AND target=?", (me,other))
                elif not row or not row[1]:
                    raise SocialError("not_friends")
                elif action == "invite":
                    if not room:
                        raise SocialError("no_room")
                    if (me,other,"invite",room) in self.cooldown:
                        raise SocialError("slow")
                    self.invites[me,other] = (now+INVITE_TTL, secrets.token_hex(10),device,room,track)
                    self.cooldown[me,other,"invite",room] = (now+10,)
                elif action in ("join","dismiss","withdraw"):
                    pair = (me,other) if action=="withdraw" else (other,me)
                    invite = self.invites.get(pair)
                    if not invite or invite[1] != data.get("invite"):
                        raise SocialError("expired_invite")
                    if action=="join":
                        if room:
                            raise SocialError("leave_first")
                        extra["join"] = {"room":invite[3],"track":invite[4]}
                    del self.invites[pair]
                else:
                    raise SocialError("invalid")
            result = {"registered":True, "self":{"id":me,"name":name}, "friends":[], "incoming":[],
                      "outgoing":[], "invites":[], "blocked":[], **extra}
            online = {tag for tag,_ in self.sessions}
            rows = db.execute("""SELECT p.tag,p.nickname,e.asker,e.accepted FROM friends_edges e
                JOIN friends_pilots p ON p.tag=CASE WHEN e.a=? THEN e.b ELSE e.a END
                WHERE e.a=? OR e.b=? ORDER BY p.folded,p.tag""",(me,me,me))
            for t,n,asker,accepted in rows:
                item = {"id":t,"name":n}
                if not accepted:
                    result["outgoing" if asker==me else "incoming"].append(item)
                    continue
                item["online"] = t in online
                if (me,t) in self.invites:
                    item["sent"] = self.invites[me,t][1]
                result["friends"].append(item)
                if (t,me) in self.invites:
                    until, iid, _, rid, loc = self.invites[t,me]
                    result["invites"].append({"id":t,"name":n,"invite":iid,"track":loc,
                        "valley":rid.startswith("V-"),"seconds":math.ceil(until-now)})
            result["friends"].sort(key=lambda obj:not obj["online"])
            result["blocked"] = [{"id":t,"name":n} for t,n in db.execute(
                "SELECT tag,nickname FROM friends_blocks JOIN friends_pilots ON tag=target WHERE owner=?",(me,))]
            return result



class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 32

    def __init__(self, path, port=0):
        self.slots = Slots(path)
        self.social = Social(self.slots.path)
        self.accounts = Accounts(self.slots.path)
        self.workers = threading.BoundedSemaphore(12)
        self.lock = threading.Lock()
        self.requests = defaultdict(deque)
        self.expire_at = time.monotonic() + 5
        super().__init__(("127.0.0.1", port), Handler)

    def service_actions(self):
        # Also retire unused, sensitive codes when the server is idle.
        now = time.monotonic()
        if now >= self.expire_at:
            with self.social.lock:
                self.social.expire(now)
            self.expire_at = now + 5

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

    def reply(self, status, rev=0, digest="", body=b"", slot=""):
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "private, no-store")
        self.send_header("X-Save-Revision", str(rev))
        if slot:
            self.send_header("X-Pilot-Slot", slot)
        if digest:
            self.send_header("X-Save-SHA256", digest)
        if status != 304:
            self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_POST(self):
        if self.path not in (SOCIAL, PAIR, ACCOUNT):
            return self.reply(404)
        ip = self.headers.get("X-Apex-IP", self.client_address[0])
        if self.server.limited("friends:"+ip, 240):
            return self.reply(429)
        if self.headers.get_content_type() != "application/json" or "Transfer-Encoding" in self.headers:
            return self.reply(415)
        length = self.headers.get("Content-Length", "")
        if not re.fullmatch("[0-9]{1,4}",length) or not 1 <= int(length) <= (4096 if self.path == ACCOUNT else 1024):
            return self.reply(413)
        try:
            data = json.loads(self.rfile.read(int(length)).decode("utf8"))
            if not isinstance(data, dict):
                return self.reply(400)
            if self.path == ACCOUNT:
                auth = self.headers.get("Authorization", "")
                key = auth[7:] if auth.startswith("Bearer ") else ""
                result = self.server.accounts.call(self.server,ip,key,data)
            elif self.path == PAIR:
                if self.server.limited("redeem:"+ip, 8) or self.server.limited("redeem:all", 160):
                    return self.reply(429)
                result = self.server.social.redeem(data.get("code"))
            else:
                auth = self.headers.get("Authorization", "")
                if not auth.startswith("Bearer ") or not HEX.fullmatch(auth[7:]):
                    return self.reply(401)
                result = self.server.social.call(auth[7:],data,self.server)
            self.reply(200,body=json.dumps(result,ensure_ascii=False,separators=(",",":")).encode())
        except Unauthorized:
            self.reply(401)
        except Throttled:
            self.reply(429)
        except SocialError as error:
            self.reply(409,body=json.dumps({"error":str(error)}).encode())
        except (ValueError,TypeError,RecursionError):
            self.reply(400)
        except (sqlite3.Error,OSError):
            self.reply(503)

    def do_GET(self):
        if self.path == "/pilot/v1/health" and self.command == "GET":
            with closing(sqlite3.connect(self.server.slots.path)) as db:
                db.execute("SELECT rev FROM saves LIMIT 1").fetchone()
            return self.reply(200, body=json.dumps({"ok": True, "api": 1, "social": 1, "account": 1, "build": _version}).encode())
        if self.path != PATH:
            return self.reply(404)
        ip = self.headers.get("X-Apex-IP", self.client_address[0])
        if self.server.limited(ip, 180):
            return self.reply(429)
        token = self.headers.get("Authorization", "")
        if not token.startswith("Bearer ") or not HEX.fullmatch(token[7:]):
            return self.reply(401)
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
            self.reply(*self.server.slots.access(token[7:], int(revision), raw))
        except Unauthorized:
            self.reply(401)
        except (sqlite3.Error, OSError, zlib.error):
            self.reply(503)

    do_PUT = do_GET


if __name__ == "__main__":
    os.umask(0o077)
    state = Path(os.environ["STATE_DIRECTORY"])
    with Server(state/"pilots.sqlite3", int(os.environ.get("PORT", "18696"))) as api:
        api.serve_forever()
