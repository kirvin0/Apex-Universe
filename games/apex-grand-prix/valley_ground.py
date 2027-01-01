"""Room-owned Blackstone Valley deformation. Only the native co-op mode opts in.

Frames carry absolute 10 cm samples, never a request to simulate a tyre a
second time. Keep all active tracks, page cold terrain to a private temporary
database and send nearby changed cells first. The temporary file lives only
as long as this room (including its short leader reconnect grace period).
"""

import base64
import math
from array import array
from collections import OrderedDict, deque
import secrets
import shutil
import sqlite3
import struct
import tempfile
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
# A room lives until its last pilot leaves. Track touched pages in lazy
# 16 x 16 blocks of uint32 revisions, rather than one Python object per
# 3.2 m tile. All possible positions together need less than 7 MiB of
# counters. Only decoded tyre impressions compete for the hot cache.
BLOCK = 16
MIN_FREE = 512 * 1024 * 1024
CHECK_EVERY = 32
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
        self.spills_until_check = 0

    def _revision(self, key):
        x, z = key
        block = self.revisions.get((x // BLOCK, z // BLOCK))
        return 0 if block is None else block[(x % BLOCK)*BLOCK + z % BLOCK]

    def _touch(self, key):
        x, z = key
        region = x // BLOCK, z // BLOCK
        block = self.revisions.get(region)
        if block is None:
            block = self.revisions[region] = array("I", [0]) * (BLOCK * BLOCK)
        block[(x % BLOCK)*BLOCK + z % BLOCK] = self.version

    def _nearby(self, cx, cz, seen):
        # Skip unvisited regions. Do not query SQLite for the whole route
        # or scan the session history on each driver's position update.
        x0, x1 = cx-RADIUS, cx+RADIUS
        z0, z1 = cz-RADIUS, cz+RADIUS
        for bx in range(x0 // BLOCK, x1 // BLOCK + 1):
            for bz in range(z0 // BLOCK, z1 // BLOCK + 1):
                block = self.revisions.get((bx, bz))
                if block is None:
                    continue
                left, top = bx * BLOCK, bz * BLOCK
                for x in range(max(x0, left), min(x1+1, left+BLOCK)):
                    row = (x-left) * BLOCK - top
                    for z in range(max(z0, top), min(z1+1, top+BLOCK)):
                        rev = block[row+z]
                        if rev and rev > seen.get((x,z), 0):
                            yield (x-cx)**2+(z-cz)**2, (x,z), rev

    def _spill(self):
        key = next(iter(self.hot))
        if key not in self.dirty:
            del self.hot[key]
            return
        # A fixed SQLite page limit used to stop even an otherwise empty
        # server at 128 MiB. Check actual free space in batches instead.
        # On pressure keep the dirty page and ask the driver to retry.
        if self.spills_until_check == 0:
            try:
                free = shutil.disk_usage(tempfile.gettempdir()).free
            except OSError as exc:
                raise sqlite3.OperationalError("temporary storage unavailable") from exc
            if free < MIN_FREE:
                raise sqlite3.OperationalError("temporary storage reserve")
            self.spills_until_check = CHECK_EVERY
        if self.db is None:
            # Empty name => disposable private file, never a player's save.
            db = sqlite3.connect("", isolation_level=None, check_same_thread=False)
            db.execute("PRAGMA cache_size=-512")
            db.execute("PRAGMA synchronous=OFF")
            db.execute("CREATE TABLE pages (id INTEGER PRIMARY KEY, cells BLOB)")
            self.db = db
        data = b"".join(STORED.pack(x, z, *row) for (x,z), row in self.hot[key].items())
        self.db.execute("INSERT OR REPLACE INTO pages VALUES(?,?)",
                        (key[0]*2048+key[1], zlib.compress(data, 1)))
        self.spills_until_check -= 1
        self.dirty.remove(key)
        del self.hot[key]

    def _page(self, key):
        if key in self.hot:
            self.hot.move_to_end(key)
            return self.hot[key]
        if len(self.hot) >= self.hot_limit:
            self._spill()
        page = {}
        if self._revision(key):
            blob, = self.db.execute("SELECT cells FROM pages WHERE id=?",
                                    (key[0]*2048+key[1],)).fetchone()
            for x,z,data,rev,owner,stamp in STORED.iter_unpack(zlib.decompress(blob)):
                page[x,z] = data,rev,owner,stamp
        self.hot[key] = page
        return page

    def _merge(self, cursor, owner, base, pages, now):
        if not pages:
            return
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
            self._touch(key)

    def _read(self, cursor, now, owner):
        x,z = cursor.positions[-1]
        cx,cz = x>>5,z>>5
        seen = cursor.seen
        for key in list(seen):
            if abs(key[0]-cx)>RADIUS or abs(key[1]-cz)>RADIUS:
                del seen[key]
        todo = sorted(self._nearby(cx, cz, seen))
        data = bytearray()
        sent = {}
        # A page is atomic. Never advance the cursor past unsent cells.
        for _,key,revision in todo[:32]:
            since = seen.get(key, 0)
            # A driver's own absolute samples are already in their high
            # precision cache. Only corrections and other tyres cost traffic.
            rows = [(xy,d,t) for xy,(d,v,writer,t) in self._page(key).items()
                    if v>since and writer!=owner]
            if len(data)+len(rows)*ROW.size > MAX_OUT*ROW.size:
                break
            for (px,pz),d,t in rows:
                data.extend(ROW.pack(px, pz, d, min(65535, max(0, round((now-t)*1000)))))
            sent[key] = revision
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


# Native convoy motion. XZ metres, seconds, kg and radians internally. The
# existing wheel/soil model stays on the driver's machine. Each input supplies
# its predicted result. Contacts and the resulting change of momentum belong
# to the room, never to the driver who happens to own its invitation.
HULLS = {
    # Bumper length and half beam (physics/shell.gd), stock kg and wheelbase.
    "traccia": (4.02, .925, 1260, 2.56),
    "aurora": (4.09, .895, 1180, 2.50), "veloce": (4.58, .930, 1239, 2.70),
    "nord": (4.61, .930, 1274, 2.72), "tempest": (4.56, 1.030, 1121, 2.55),
    "pinnacle": (4.64, .980, 1086, 2.62), "kerbside": (4.28, .895, 1180, 2.46),
    "cinder": (4.88, .930, 1440, 2.84), "volt": (4.46, .960, 1392, 2.78),
    "stratos": (4.04, .820, 1015, 2.48), "apex-gt": (4.50, 1.005, 1156, 2.68),
}
STEP = 1. / 60.


def dot(a, b):
    return (a.conjugate() * b).real


def cross(a, b):
    return (a.conjugate() * b).imag


def limit(v, maximum):
    return v if abs(v) <= maximum else v * (maximum / abs(v))


def valid_drive(msg):
    p = msg.get("p")
    return (integer(msg.get("q"), 1) and integer(msg.get("ms")) and
            integer(msg.get("ack", 0)) and integer(msg.get("w"), -9000, 9000) and
            isinstance(msg.get("c"), str) and msg["c"] in HULLS and
            integer(msg.get("kg", 1000), 650, 2200) and
            integer(msg.get("trial", 0), 0, 1) and
            integer(msg.get("safe", 0), 0, 1) and
            isinstance(p, list) and len(p) == 54 and
            all(integer(n, -250000, 250000) for n in p) and
            max(abs(p[0]), abs(p[2])) <= 200200 and abs(p[1]) < 120000 and
            abs(p[3]) <= 31417 and p[4]**2 + p[5]**2 <= 14500**2 and
            -1 <= p[10] <= 16 and 0 <= p[11] <= 100 and 0 <= p[12] <= 100 and
            p[20] >= 0 and p[21] in (0, 1))


class Body:
    def __init__(self, msg, now):
        self.model = msg["c"]
        length, width, stock, wb = HULLS[self.model]
        self.mass = min(stock*1.25, max(stock*.70, msg.get("kg", stock)))
        self.half = (length * .5, width)
        self.inertia = self.mass * (.285*wb*wb+.32*width*width)
        self.q = self.hit = 0
        self.debt_until = 0.
        self.grace = now + .45
        self.last = self.at = now
        self.climb = 0.
        self.y = msg["p"][1]*.01
        self.pose = None
        self.accept(msg, now)

    def accept(self, msg, now):
        p = msg["p"]
        point = complex(p[0], p[2]) * .01
        velocity = complex(p[4], p[5]) * .01 if not p[21] else 0j
        if self.pose is not None:
            gap = now - self.last
            if msg.get("ack", 0) < self.hit and now < self.debt_until and not p[21]:
                # Ignore pre-impact samples, including their ground origins.
                return False
            elapsed = (msg["ms"] - self.stamp) * .001
            if elapsed <= 0 or elapsed > .5 or p[21] != self.pose[21]:
                elapsed = gap
            # Restore cadence for bunched inputs. The sender cannot purchase
            # extra travel or fast-forward the server by advancing its clock.
            expected = self.at+elapsed
            drift = limit((now-expected)*.01, elapsed*.005)
            when = min(now+.032, max(now-.14, expected+drift))
            dt = min(.55, max(.001, when-self.at))
            if gap < .55:
                reach = 1.05 + (max(abs(self.v), abs(velocity)) + 6.) * dt
                if abs(point-self.goal) > reach or abs(p[1]-self.pose[1]) > 120+5500*dt:
                    return False
                # Braking against a wall is immediate. Acceleration is bounded
                # separately from loss of speed and reversal of direction.
                if abs(velocity) > abs(self.v)+2.5+42*dt:
                    return False
            if msg.get("ack", 0) == self.hit:
                self.debt_until = 0.
            if gap >= .3 or p[21] != self.pose[21]:
                when = now
                self.grace = now+.30
                self.climb = 0.
            elif .01 <= elapsed <= .25:
                # Vertical motion follows the same clock as XZ on grades.
                slope = limit((p[1]-self.pose[1])*.01/elapsed, 30.)
                self.climb += .7*(slope-self.climb)
            self.at = when
        else:
            self.pos = point
            self.angle = p[3]*.0001
        self.q, self.stamp, self.last = msg["q"], msg["ms"], now
        self.goal, self.v = point, velocity
        self.trial = msg.get("trial", 0)
        self.safe = msg.get("safe", 0)
        self.yaw = p[3]*.0001
        self.spin = msg["w"]*.001 if not p[21] else 0.
        self.pose = p
        return True

    def advance(self, now):
        # Predict briefly between updates, then coast to rest. A silent
        # driver is non-solid well before heartbeat expiry.
        # A packet may arrive early relative to the recovered sender clock.
        # Evaluate at the tick even then to avoid periodic forward jumps.
        age = max(-.035, now-self.at)
        steady = (abs(self.spin)<.16 and abs(self.pose[8])<75 and
                  self.pose[12]<=8 and not self.pose[13] and not self.pose[21])
        horizon = .155 if steady else .085
        fade = math.exp(-max(0., age-horizon)/.065)
        lead = min(horizon, age) + .065*(1.-fade)
        target = self.goal + self.v*lead
        yaw = self.yaw + self.spin*lead
        self.speed = self.v*fade
        self.pos += self.speed*STEP
        self.angle += self.spin*STEP*fade
        self.pos += limit((target-self.pos)*.34, .42)
        self.y += self.climb*STEP*fade
        self.y += (self.pose[1]*.01 + self.climb*lead - self.y)*.5
        self.angle += limit(math.remainder(yaw-self.angle, math.tau)*.4, .14)
        forward = complex(-math.sin(self.angle), math.cos(self.angle))
        self.axes = forward, forward*1j
        self.solid = (not self.pose[21] and not self.trial and now >= self.grace and now-self.last < .16
                      and abs(self.pos-target)<.75
                      and max(abs(self.pose[6]), abs(self.pose[7])) < 900)

    def radius(self, axis):
        return sum(abs(dot(a, axis))*h for a, h in zip(self.axes, self.half))

    def packet(self, now):
        p = self.pose.copy()
        p[0], p[2] = round(self.pos.real*100), round(self.pos.imag*100)
        p[1] = round(self.y*100)
        p[3] = round(math.remainder(self.angle, math.tau)*10000)
        p[4], p[5] = round(self.speed.real*100), round(self.speed.imag*100)
        if now-self.last > .25:
            p[21] = 1
            p[4] = p[5] = p[11] = 0
        return p

    def impulse(self, event, now, other, arm, n, before, after, j, separation):
        self.hit = event
        self.debt_until = now+.32
        self.spin = limit(self.spin+cross(arm,j)/self.inertia, 4.5)
        self.speed += j/self.mass
        self.v = self.speed
        self.pos += n*separation
        self.goal, self.at, self.yaw = self.pos, now, self.angle
        values = [round(x*1000) for z in (arm,n,before,after,j) for x in (z.real,z.imag)]
        return dict(t="valley-contact", event=event, other=other, q=self.q,
                    placement=self.pose[20], c=self.model, offset=round(separation*1000), v=values)


class Fleet:
    """One clock and one pair solver per negotiated room, max four drivers."""
    def __init__(self, civil=False):
        self.bodies = {}
        self.contacts = {}
        self.civil = civil
        self.pending = []
        self.npc_contacts = {}
        self.leader = self.ticket = 0
        self.ghosts = set()
        self.tick = self.event = 0
        self.last = None
        self.lock = threading.Lock()

    def submit(self, conn, msg, now):
        if not valid_drive(msg) or (msg.get("c") == "traccia" and not getattr(conn, "traccia", 0)):
            return False
        with self.lock:
            old = self.bodies.get(conn.id)
            if old and msg["q"] <= old.q:
                return False
            if (not old or old.model != msg["c"] or old.pose[20] != msg["p"][20]):
                self.bodies[conn.id] = Body(msg, now)
            elif not old.accept(msg, now):
                return False
            # Ground writes and motion use precisely the same validated origin.
            cursor = conn.terrain
            if cursor:
                cursor.observe({"i": cursor.slot, "p": msg["p"]})
            return True

    def civil_hit(self, leader, msg):
        """Only the leader's lane solver sees civilian bodies. Commit its
        impulse at a room tick, in the same event/ACK stream as pilot pairs."""
        values = msg.get("v")
        if not (self.civil and integer(msg.get("id"), 2, 4)
                and integer(msg.get("uid"), 1) and integer(msg.get("ticket"), 1)
                and integer(msg.get("other"), 1001, 1999)
                and integer(msg.get("q"), 1) and integer(msg.get("tick"), 1)
                and integer(msg.get("placement")) and integer(msg.get("offset"), 0, 550)
                and isinstance(values, list) and len(values) == 10
                and all(integer(x, -62000000, 62000000) for x in values)):
            return False
        vectors = [complex(values[i], values[i+1])*.001 for i in range(0, 10, 2)]
        arm, normal, before, after, impulse = vectors
        if (abs(arm) > 3.5 or abs(abs(normal)-1.) > .005 or abs(impulse) > 62000.
                or max(abs(before), abs(after)) > 350. or dot(normal, impulse) < 0):
            return False
        with self.lock:
            if len(self.pending) >= 12:
                return False
            self.pending.append((leader, msg, vectors))
            return True

    def _commit_civil(self, slots, now, messages):
        for leader, msg, vectors in self.pending:
            uid = msg["uid"]
            if slots.get(leader) != 1 or slots.get(uid) != msg["id"]:
                continue  # Election, leave or seat reuse between receipt and step.
            if self.leader != leader:
                self.leader, self.ticket = leader, 0
            if msg["ticket"] <= self.ticket:
                continue
            self.ticket = msg["ticket"]
            driver = self.bodies.get(uid)
            pair = (uid, msg["other"])
            if (not driver or not driver.solid or driver.safe or driver.debt_until > now
                    or driver.model != msg.get("c") or driver.pose[20] != msg["placement"]
                    or not 0 <= self.tick-msg["tick"] <= 20 or not 0 <= driver.q-msg["q"] <= 10
                    or now < self.npc_contacts.get(pair, 0.)):
                continue
            self.event += 1
            hit = driver.impulse(self.event, now, pair[1], *vectors, msg["offset"]*.001)
            self.npc_contacts[pair] = now+.36
            messages.append((uid, hit))
        self.pending.clear()

    def _pair(self, a, b, sa, sb, key, now):
        delta = a.pos-b.pos
        if abs(delta) > 5.6 or abs(a.y-b.y) > 1.20:
            self.ghosts.discard(key)
            return
        depth = math.inf
        for axis in a.axes+b.axes:
            d = dot(delta, axis)
            overlap = a.radius(axis)+b.radius(axis)-abs(d)
            if overlap <= 0:
                self.ghosts.discard(key)
                return
            if overlap < depth:
                depth, n = overlap, axis if d >= 0 else -axis
        if not a.solid or not b.solid:
            # Cars spawned on top of each other stay ghosts until clear.
            self.ghosts.add(key)
            return
        if key in self.ghosts:
            return
        if now < self.contacts.get(key, 0.) or now < max(a.debt_until,b.debt_until):
            return
        tangent = n*1j
        # Midpoint of the common support interval, rather than a corner
        # chosen by array order. A centred rear-end hit creates no yaw kick.
        side = dot(delta,tangent)
        lo = max(side-a.radius(tangent),-b.radius(tangent))
        hi = min(side+a.radius(tangent),b.radius(tangent))
        rb = n*(b.radius(n)-depth*.5) + tangent*((lo+hi)*.5)
        ra = rb-delta
        before = a.speed+1j*ra*a.spin-b.speed-1j*rb*b.spin
        vn = dot(before,n)
        # A visual overlap may persist during the client's eased separation.
        # A pair already moving apart cannot generate another impact.
        if vn >= -.08:
            return
        def effective(axis):
            return 1/a.mass+1/b.mass+cross(ra,axis)**2/a.inertia+cross(rb,axis)**2/b.inertia
        def change(j):
            return (j*(1/a.mass+1/b.mass)+1j*ra*(cross(ra,j)/a.inertia)
                    +1j*rb*(cross(rb,j)/b.inertia))
        normal = min(38*min(a.mass,b.mass), max(0.,-vn)*(1.16-min(.10,abs(vn)*.005))/effective(n))
        j = n*normal
        j += tangent*limit(-dot(before+change(j),tangent)/effective(tangent),.31*normal)
        after = before+change(j)
        separation = min(.55,depth+.005)/(a.mass+b.mass)
        self.event += 1
        self.contacts[key] = now+.30
        return (a.impulse(self.event,now,sb,ra,n,before,after,j,separation*b.mass),
                b.impulse(self.event,now,sa,rb,-n,-before,-after,-j,separation*a.mass))

    def advance(self, now, slots):
        # No terrain I/O, socket writes or serialisation under either lock.
        messages = []
        with self.lock:
            for uid in list(self.bodies):
                if uid not in slots or now-self.bodies[uid].last > 3.8:
                    del self.bodies[uid]
            self.contacts = {k:v for k,v in self.contacts.items() if v>now}
            if self.npc_contacts:
                self.npc_contacts = {k:v for k,v in self.npc_contacts.items() if v>now}
            self.ghosts = {k for k in self.ghosts if k[0] in self.bodies and k[1] in self.bodies}
            if not self.bodies:
                self.last = None
                self.pending.clear()
                return messages
            if self.last is None:
                self.last = now-STEP
            # Microseconds of scheduler jitter must not alternate a missed
            # tick with two updates and turn a 30 Hz feed into bursts.
            count = round((now-self.last)/STEP)
            if count > 6:
                self.last = now-STEP*6
                count = 6
            ids = sorted(self.bodies)
            for _ in range(count):
                self.tick += 1
                self.last += STEP
                for uid in ids:
                    self.bodies[uid].advance(self.last)
                if self.pending:
                    self._commit_civil(slots, self.last, messages)
                for i, uid in enumerate(ids):
                    for other in ids[i+1:]:
                        pair = self._pair(self.bodies[uid], self.bodies[other], slots[uid],
                                          slots[other], (uid,other), self.last)
                        if pair:
                            messages.extend(zip((uid,other),pair))
            if count and (self.tick%2 == 0 or count > 1):
                rows = [[slots[i], i, self.bodies[i].model, self.bodies[i].q,
                         self.bodies[i].packet(now)] for i in ids]
                frame = dict(t="valley-frame", seq=self.tick, ms=round(self.tick*1000/60), rows=rows)
                if self.civil:
                    # Preserve the 54-field player poses. The adjacent metadata
                    # is in that same order, including for distant players.
                    frame["b"] = [[round(b.mass), round(b.inertia), round(b.spin*1000),
                                   int(b.solid and b.debt_until <= now and not b.safe), int(b.trial or b.safe)]
                                  for b in (self.bodies[i] for i in ids)]
                messages.append((None, frame))
        return messages
