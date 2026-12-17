"""Room-owned Blackstone Valley deformation. Only the native co-op mode opts in.

Frames carry absolute 10 cm samples, never a request to simulate a tyre a
second time. Keep all active tracks, page cold terrain to a private temporary
database and send nearby changed cells first. The temporary file lives only
as long as this room (including its short leader reconnect grace period).
"""

import base64
from collections import OrderedDict, deque
import secrets
import sqlite3
import struct
import threading
import time
import zlib


# x, z, height & remaining flow in tenths of a mm, 8 material/tread
# channels, age in ms on the wire. Internally use the server's steady clock.
ROW = struct.Struct("<hh12sH")
STORED = struct.Struct("<hh12sIId")
MAX_IN = 1792
MAX_OUT = 3072
RADIUS = 13  # 41.6 m, larger than the 25.6 m visible deformation atlas
MAX_HISTORY = 65536
# Up to 410 mm at a material layer scale of 255/160 in the map.
MIN_HEIGHT = -6535
MAX_WIRE = 44000
MAX_Q = 2147483647


def integer(x, lo=0, hi=MAX_Q):
    return type(x) is int and lo <= x <= hi


class Cursor:
    """One reader per admitted connection, independent of the selected car."""

    def __init__(self, slot):
        self.slot = slot
        self.positions = deque(maxlen=12)
        self.seen = {}
        self.sequence = 0
        self.tokens = 9.
        self.refill = time.monotonic()

    def observe(self, data):
        # The leader also forwards other people's poses. Only the owner's
        # own position is a valid interest centre or wheel-write origin.
        if not self.slot or data.get("i") != self.slot:
            return
        pose = data.get("p")
        if (isinstance(pose, list) and len(pose) == 54 and
                integer(pose[0], -210000, 210000) and integer(pose[2], -210000, 210000)):
            p = (pose[0]//10, pose[2]//10)
            if not self.positions or p != self.positions[-1]:
                self.positions.append(p)

    def decode(self, msg):
        n = msg.get("n")
        data = msg.get("d")
        if not integer(n, 0, MAX_IN*ROW.size) or n % ROW.size or not isinstance(data, str):
            raise ValueError("invalid cell count")
        if n == 0 and not data:
            return {}
        if not n or len(data) > MAX_WIRE:
            raise ValueError("invalid packet")
        dz = zlib.decompressobj()
        decoded = dz.decompress(base64.b64decode(data, validate=True), n+1)
        if len(decoded) != n or not dz.eof or dz.unused_data or dz.unconsumed_tail:
            raise ValueError("invalid compressed frame")
        pages = {}
        x0, z0 = self.positions[-1]
        for x, z, value, age in ROW.iter_unpack(decoded):
            # Reject the entire frame on any invalid record. Include earlier
            # anchors so a recovery/teleport doesn't erase the last wheel pass.
            if (abs(x) > 21000 or abs(z) > 21000 or
                    ((abs(x-x0)>240 or abs(z-z0)>240) and
                     not any(abs(x-px)<=240 and abs(z-pz)<=240 for px,pz in self.positions))):
                raise ValueError("outside recent footprint")
            h, flow = struct.unpack_from("<hh", value)
            if not MIN_HEIGHT <= h <= 1080 or not MIN_HEIGHT <= h+flow <= 1080 or abs(flow)>2050:
                raise ValueError("outside soil range")
            pages.setdefault((x>>5,z>>5), {})[x,z] = (value,age)
        if len(pages)>48:
            raise ValueError("too many dispersed wheels")
        return pages


class Bank:
    def __init__(self):
        self.token = secrets.token_hex(8)
        self.lock = threading.Lock()
        self.version = 0
        self.revisions = {}
        self.hot = OrderedDict()
        self.dirty = set()
        self.hot_limit = 24
        self.db = None

    def _spill(self):
        key = next(iter(self.hot))
        if key not in self.dirty:
            del self.hot[key]
            return
        if self.db is None:
            # Empty name => disposable private file, never a player's save.
            db = sqlite3.connect("", isolation_level=None, check_same_thread=False)
            db.execute("PRAGMA cache_size=-512")
            db.execute("PRAGMA synchronous=OFF")
            db.execute("PRAGMA max_page_count=32768")
            db.execute("CREATE TABLE pages (id INTEGER PRIMARY KEY, cells BLOB)")
            self.db = db
        data = b"".join(STORED.pack(x, z, *row) for (x,z), row in self.hot[key].items())
        self.db.execute("INSERT OR REPLACE INTO pages VALUES(?,?)",
                        (key[0]*2048+key[1], zlib.compress(data, 1)))
        self.dirty.remove(key)
        del self.hot[key]

    def _page(self, key):
        if key in self.hot:
            self.hot.move_to_end(key)
            return self.hot[key]
        if len(self.hot) >= self.hot_limit:
            self._spill()
        page = {}
        if key in self.revisions:
            blob, = self.db.execute("SELECT cells FROM pages WHERE id=?",
                                    (key[0]*2048+key[1],)).fetchone()
            for x,z,data,rev,owner,stamp in STORED.iter_unpack(zlib.decompress(blob)):
                page[x,z] = data,rev,owner,stamp
        self.hot[key] = page
        return page

    def _merge(self, cursor, owner, base, pages, now):
        if not pages:
            return
        if len(self.revisions) + sum(k not in self.revisions for k in pages) > MAX_HISTORY:
            raise ValueError("room capacity")
        self.version += 1
        for key, entries in pages.items():
            page = self._page(key)
            known = min(base, cursor.seen.get(key, 0))
            for xy, (values, age) in entries.items():
                previous = page.get(xy)
                if previous and previous[1] > known and previous[2] != owner:
                    # Two tyres worked from different snapshots. A stale
                    # shallow cut cannot fill a deeper one. Re-send the
                    # winning sample even if the driver predicted over it.
                    old = struct.unpack_from("<h", previous[0])[0]
                    new = struct.unpack_from("<h", values)[0]
                    if (old < 0 and old <= new) or (old >= new >= 0):
                        page[xy] = previous[0], self.version, previous[2], previous[3]
                        continue
                page[xy] = values, self.version, owner, now-age*.001
            self.dirty.add(key)
            self.revisions[key] = self.version

    def _read(self, cursor, now, owner):
        x,z = cursor.positions[-1]
        cx,cz = x>>5,z>>5
        seen = cursor.seen
        for key in list(seen):
            if abs(key[0]-cx)>RADIUS or abs(key[1]-cz)>RADIUS:
                del seen[key]
        todo = []
        for tx in range(cx-RADIUS, cx+RADIUS+1):
            for tz in range(cz-RADIUS, cz+RADIUS+1):
                key = tx,tz
                if self.revisions.get(key, 0) > seen.get(key, 0):
                    todo.append(((tx-cx)**2+(tz-cz)**2, key))
        data = bytearray()
        sent = {}
        # A page is atomic. Never advance the cursor past unsent cells.
        for _,key in sorted(todo)[:32]:
            since = seen.get(key, 0)
            # A driver's own absolute samples are already in their high
            # precision cache. Only corrections and other tyres cost traffic.
            rows = [(xy,d,t) for xy,(d,v,writer,t) in self._page(key).items()
                    if v>since and writer!=owner]
            if len(data)+len(rows)*ROW.size > MAX_OUT*ROW.size:
                break
            for (px,pz),d,t in rows:
                data.extend(ROW.pack(px, pz, d, min(65535, max(0, round((now-t)*1000)))))
            sent[key] = self.revisions[key]
        return data, sent, len(sent) < len(todo)

    def exchange(self, peer, cursor, msg):
        q, base = msg.get("q"), msg.get("base")
        if not integer(q, 1) or q <= cursor.sequence or not integer(base):
            return
        now = time.monotonic()
        cursor.sequence = q
        cursor.tokens = min(9., cursor.tokens + 16.*(now-cursor.refill))
        cursor.refill = now
        if not cursor.positions or cursor.tokens < 1. or peer.out.qsize() > 8:
            peer.send({"t":"terrain", "q":q, "retry":True})
            return
        cursor.tokens -= 1.
        try:
            pages = cursor.decode(msg)
            with self.lock:
                if base > self.version:
                    raise ValueError("future revision")
                self._merge(cursor, peer.id, base, pages, now)
                data, sent, more = self._read(cursor, now, peer.id)
                version = self.version
        except (ValueError, zlib.error, sqlite3.Error):
            peer.send({"t":"terrain", "q":q, "retry":True})
            return
        reply = {"t":"terrain", "q":q, "rev":version, "more":more, "n":len(data),
                 "d":base64.b64encode(zlib.compress(data, 1)).decode("ascii") if data else ""}
        if peer.send(reply):
            cursor.seen.update(sent)
