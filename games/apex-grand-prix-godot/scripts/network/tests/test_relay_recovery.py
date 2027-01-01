"""Deterministic tests for the shared relay under congested or half-open connections."""
from pathlib import Path
import importlib.util
import base64
import struct
import zlib
import io
import json
import queue
import sys
import unittest
from unittest.mock import patch
import time

source = Path(__file__).resolve().parents[4] / "apex-grand-prix"
sys.path.insert(0, str(source))
argv = sys.argv
try:
    sys.argv = ["server.py", "0"]
    spec = importlib.util.spec_from_file_location("apex_relay_checks", source / "server.py")
    relay = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(relay)
finally:
    sys.argv = argv
    sys.path.pop(0)


class Peer:
    """No writer thread. Inspect frames that would be pending in a slow connection."""

    send = relay.Conn.send
    _count_dropped = relay.Conn._count_dropped

    def __init__(self):
        self.id = relay.Registry.next_id()
        self.room = self.role = None
        self.alive = True
        self.last_seen = relay.time.time()
        self.dropped = 0
        self.name = ""
        self.addr = ("127.0.0.1", self.id)
        self.out = queue.Queue(64)
        self.closed_locked = False
        self.public = False

    def close(self, *_):
        self.closed_locked = relay.Registry.lock.locked()
        self.alive = False

    def frames(self):
        return [json.loads(relay.read_frame(io.BytesIO(frame))[2]) for frame, _ in self.out.queue]


def connect(role, key=None, code="V-QATEST", handoff=False):
    peer = Peer()
    hello = {"role": role, "name": "Пилот", "room": code}
    if handoff:
        hello["handoff"] = 1
    if key is not None:
        hello["resume"] = key
    relay.handle_hello(peer, hello)
    return peer


class Recovery(unittest.TestCase):
    def setUp(self):
        relay.Registry.rooms.clear()

    def test_authority_follows_admitted_pilots_only(self):
        host = connect("host", "a"*48, handoff=True)
        room = relay.Registry.rooms[host.room]
        self.assertEqual(connect("client").frames()[0]["why"], "update required")
        stranger = connect("client", "f"*48, handoff=True)
        seat = {"k":"ros", "you":1001}
        relay.route(stranger, {"t":"send", "to":stranger.id, "d":seat})
        relay.route(host, {"t":"send", "to":stranger.id, "d":{"k":"ros", "you":True}})
        self.assertFalse(room.slots)
        first = connect("client", "b"*48, handoff=True)
        other = connect("client", "c"*48, handoff=True)
        relay.route(host, {"t":"send", "to":first.id, "d":seat})
        relay.route(host, {"t":"send", "to":other.id, "d":{"k":"ros", "you":1002}})
        relay.route(host, {"t":"leave"})
        relay.Registry.drop(host)
        self.assertIs(room.host, first)
        self.assertEqual(first.frames()[-1]["peers"], [[other.id, 1002]])
        self.assertNotIn("b"*48, repr((room.info(), first.frames(), stranger.frames())))
        self.assertEqual(connect("host", "a"*48, handoff=True).frames()[0]["why"], "leadership transferred")
        relay.route(first, {"t":"leave"})
        self.assertIs(room.host, other)
        relay.route(other, {"t":"leave"})
        self.assertFalse(relay.Registry.rooms)
        self.assertFalse(stranger.alive)

    def test_grace_then_silent_host_timeout(self):
        host = connect("host", "a"*48, handoff=True)
        guest = connect("client", "b"*48, handoff=True)
        room = relay.Registry.rooms[host.room]
        relay.route(host, {"t":"send", "to":guest.id, "d":{"k":"ros", "you":1001}})
        relay.Registry.drop(host)
        relay.Registry.promote_due(room.until - .1)
        self.assertIsNone(room.host)
        self.assertEqual(connect("host", "c"*48, handoff=True).frames()[0]["why"], "room busy")
        again = connect("host", "a"*48, handoff=True)
        self.assertIs(room.host, again)
        self.assertTrue(guest.alive)
        self.assertTrue(guest.frames()[-1]["resumed"])
        again.last_seen -= 20.
        relay.Registry.expire_silent(relay.time.time())
        self.assertFalse(again.closed_locked)
        self.assertFalse(again.alive)
        self.assertIsNone(room.host)
        relay.Registry.promote_due(room.until + .1)
        self.assertIs(room.host, guest)
        relay.Registry.drop(again)
        self.assertIs(room.host, guest)
        relay.route(guest, {"t":"leave"})
        self.assertFalse(relay.Registry.rooms)

    def test_backup_checks_same_leader_before_admitting_followers(self):
        host = connect("host", "a"*48, handoff=True)
        guest = connect("client", "b"*48, handoff=True)
        relay.route(host, {"t":"send", "to":guest.id, "d":{"k":"ros", "you":1001}})
        relay.Registry.drop(host)
        proof = guest.frames()[-1]["follow"]
        self.assertNotEqual(proof, "a"*48)
        hello = {"role":"client", "room":host.room, "handoff":1, "resume":"b"*48, "follow":proof}
        relay.Registry.rooms.clear()  # a second, independent registry
        impostor = connect("host", "c"*48, handoff=True)
        wrong = Peer()
        relay.handle_hello(wrong, hello)
        self.assertEqual(wrong.frames()[-1]["why"], "no host")
        self.assertFalse(relay.Registry.rooms[impostor.room].clients)
        relay.route(impostor, {"t":"leave"})
        actual = connect("host", "a"*48, handoff=True)
        follower = Peer()
        relay.handle_hello(follower, hello)
        self.assertTrue(follower.frames()[0]["follow"])
        self.assertIs(relay.Registry.rooms[actual.room].host, actual)

    def test_only_game_traffic_keeps_a_managed_leader_alive(self):
        for managed, frame, should_refresh in (
            (True, relay.encode_frame(b"pong", relay.OP_PONG), False),
            (True, relay.encode_frame(b'{"t":"ping"}'), True),
            (False, relay.encode_frame(b"pong", relay.OP_PONG), True),
        ):
            pilot = connect("host", "a"*48, handoff=managed)
            pilot.rfile = io.BytesIO(frame)
            pilot.last_seen = 1.
            relay.serve_ws(pilot)
            self.assertEqual(pilot.last_seen > 1., should_refresh)

    def test_dead_writer_does_not_block_promotion(self):
        host = connect("host", "a"*48, handoff=True)
        client = connect("client", "b"*48, handoff=True)
        room = relay.Registry.rooms[host.room]
        relay.route(host, {"t":"send", "to":client.id, "d":{"k":"ros", "you":1001}})
        host.alive = False
        relay.Registry.expire_silent(relay.time.time())
        self.assertIsNone(room.host)
        relay.Registry.promote_due(room.until + .1)
        self.assertIs(room.host, client)
        relay.Registry.drop(host)
        self.assertIs(room.host, client)

    def test_denial_cannot_hold_all_rooms_while_closing(self):
        connect("host")
        rejected = connect("host")
        self.assertEqual(rejected.frames()[-1]["why"], "room busy")
        self.assertFalse(rejected.closed_locked)
        self.assertFalse(connect("client", code="V-DENIED").closed_locked)
        self.assertNotIn("V-DENIED", relay.Registry.rooms)

    def test_existing_protocol(self):
        host = connect("host")
        pilot = connect("client")
        self.assertEqual(pilot.frames()[0]["t"], "welcome")
        self.assertEqual(host.frames()[-1]["ev"], "join")
        relay.route(pilot, {"t": "send", "d": {"k": "input"}})
        self.assertEqual(host.frames()[-1]["d"]["k"], "input")
        relay.route(host, {"t": "send", "d": {"k": "snap"}})
        self.assertEqual(pilot.frames()[-1]["d"]["k"], "snap")
        self.assertEqual(connect("host", "a" * 48).frames()[0]["why"], "room busy")
        relay.Registry.drop(pilot)
        self.assertEqual(host.frames()[-1]["ev"], "leave")
        relay.Registry.drop(host)
        self.assertFalse(relay.Registry.rooms)

    def test_match_only_same_in_memory_session(self):
        key = "a" * 48
        old = connect("host", key)
        pilot = connect("client")
        room = relay.Registry.rooms[old.room]
        for other in (None, "", "a", "b"*48, [key], "Я"*48):
            self.assertEqual(connect("host", other).frames()[0]["why"], "room busy")
        self.assertTrue(old.alive)
        self.assertTrue(pilot.alive)
        new = connect("host", key)
        self.assertEqual(new.frames()[0]["t"], "welcome")
        self.assertIs(relay.Registry.rooms[new.room].host, new)
        self.assertFalse(old.alive)
        self.assertFalse(old.closed_locked)
        self.assertEqual(pilot.frames()[-1]["t"], "hostgone")
        self.assertFalse(pilot.closed_locked)
        self.assertNotIn(key, repr((room.info(), old.frames(), pilot.frames(), new.frames())))
        joined = connect("client")
        for conn in [old, pilot, Peer()]:
            relay.route(conn, {"t": "send", "d": {"k": "stale"}})
            relay.Registry.drop(conn)
        self.assertEqual(len(joined.frames()), 1)
        self.assertEqual(new.frames()[-1]["ev"], "join")
        self.assertIs(relay.Registry.rooms[new.room].host, new)
        relay.route(new, {"t": "send", "d": {"k": "ok"}})
        self.assertEqual(joined.frames()[-1]["d"]["k"], "ok")

    def test_coalesce_per_car_and_keep_control_order(self):
        guest = Peer()
        for seq in range(500):
            for slot in (1, 2, 4):
                guest.send({"t": "recv", "from": "host", "d": {"k":"valley-pose", "i":slot, "q":seq}})
            if seq == 273:
                guest.send({"t":"recv", "from":"host", "d":{"k":"valley-list"}})
        frames = [f["d"] for f in guest.frames()]
        self.assertEqual(len(frames), 4)
        self.assertEqual(frames[0]["k"], "valley-list")
        self.assertEqual([(f["i"],f["q"]) for f in frames[1:]], [(1,499), (2,499), (4,499)])
        self.assertEqual(guest.dropped, 1497)
        host = Peer()
        for value in range(30):
            for peer in (301,302):
                host.send({"t":"recv","from":peer,"d":{"k":"valley-pose","i":1,"q":value}})
            host.send({"t":"recv","from":301,"d":{"k":"input","q":value}})
            host.send({"t":"recv","from":"host","d":{"k":"snap","q":value}})
        self.assertEqual(len(host.frames()), 33)
        self.assertEqual([p["d"]["q"] for p in host.frames() if p["d"]["k"]=="input"], list(range(30)))
        self.assertEqual([p["from"] for p in host.frames() if p["d"]["k"]=="valley-pose"],[301,302])
        self.assertEqual(host.frames()[-1]["d"],{"k":"snap","q":29})


class SharedGround(unittest.TestCase):
    key = "a"*48

    def setUp(self):
        relay.Registry.rooms.clear()
        relay.Registry.returning.clear()
        self.host = self.join("host")
        self.pilot = self.join("client")
        self.seat(self.pilot)
        self.bank = relay.Registry.rooms[self.host.room].terrain

    def join(self, role, code="V-QATEST", key=None, version=1):
        peer = Peer()
        relay.handle_hello(peer, {"role": role, "name": "driver", "room": code,
                                 "title": "Blackstone Valley", "terrain": version,
                                 "resume": key or self.key})
        return peer

    def seat(self, peer, slot=2):
        relay.route(self.host, {"t": "send", "to": peer.id,
                                "d": {"k": "valley-list", "go": True, "you": slot}})

    @staticmethod
    def cell(x, z, depth, compaction=205, age=0):
        return struct.pack("<hhhh8BH", x, z, depth, 0, compaction, 22, 132, 61,
                           53, 176, 236, 218, age)

    @staticmethod
    def packet(q, data=b"", base=0):
        return {"t": "terrain", "q": q, "base": base, "n": len(data),
                "d": base64.b64encode(zlib.compress(data)).decode() if data else ""}

    @staticmethod
    def pose(peer, x=0, z=0, seat=0):
        slot = seat or (1 if peer.role == "host" else 2)
        relay.route(peer, {"t": "send", "to": "all" if slot == 1 else "host",
                           "d": {"k": "valley-pose", "i": slot, "p": [x*10, 0, z*10]+[0]*51}})

    def transfer(self, peer, q, data=b"", base=0, x=0, z=0):
        self.pose(peer, x, z)
        relay.route(peer, self.packet(q, data, base))
        reply = peer.frames()[-1]
        self.assertEqual((reply["t"], reply["q"]), ("terrain", q))
        self.assertFalse(reply.get("retry"), "relay rejected this terrain packet")
        raw = zlib.decompress(base64.b64decode(reply["d"])) if reply["n"] else b""
        self.assertEqual(len(raw), reply["n"])
        return reply, {v[:2]:v[2:] for v in struct.iter_unpack("<hhhh8BH", raw)}

    def test_driver_to_server_to_others_including_absent_driver(self):
        self.assertEqual(self.pilot.frames()[0]["terrainHistory"], "room")
        self.assertEqual(self.pilot.frames()[0]["terrain"], self.host.frames()[0]["terrain"])
        self.assertNotIn("terrain", self.join("client", version=0).frames()[0])
        mark = self.cell(-33, 2, -1234, age=750)
        self.transfer(self.pilot, 1, mark)
        relay.Registry.drop(self.pilot)
        # Another driver's pose relayed by the leader is not the leader's own location.
        self.pose(self.host, 15000, -5000)
        self.pose(self.host, -33, 2, seat=2)
        relay.route(self.host, self.packet(1))
        self.assertEqual(self.host.frames()[-1]["n"], 0)
        _, near = self.transfer(self.host, 2)
        self.assertEqual(near[-33, 2][:-1], (-1234, 0, 205, 22, 132, 61, 53, 176, 236, 218))
        self.assertGreaterEqual(near[-33, 2][-1], 750)
        self.assertFalse(self.transfer(self.host, 3)[1])
        late = self.join("client")
        self.seat(late)
        self.assertEqual(self.transfer(late, 1)[1][-33, 2][0], -1234)
        other = self.join("host", "V-OTHER1")
        self.assertFalse(self.transfer(other, 1)[1])

    def test_simultaneous_tracks_and_replay(self):
        ack, own = self.transfer(self.host, 1, self.cell(0, -1, -1780)+self.cell(-2, -1, 200))
        self.assertEqual((ack["rev"], own), (1, {}))
        _, values = self.transfer(self.pilot, 1, self.cell(0, -1, -200)+self.cell(1, -1, -813))
        self.assertEqual({k:v[0] for k,v in values.items()}, {(0,-1):-1780, (-2,-1):200})
        rev = self.bank.version
        relay.route(self.pilot, self.packet(1, self.cell(1, -1, -999)))
        self.assertEqual(self.bank.version, rev)
        self.assertEqual(self.transfer(self.host, 2)[1][1,-1][0], -813)
        self.transfer(self.pilot, 2, self.cell(0, -1, -1821), rev)
        self.assertEqual(self.transfer(self.host, 3)[1][0,-1][0], -1821)

    def test_permissions_bounds_and_all_or_none(self):
        outsider = self.join("client")
        bad = self.cell(0,0,-6536)
        self.pose(outsider)
        relay.route(outsider, self.packet(1, self.cell(0,0,-300)))
        relay.route(self.host, self.packet(1, self.cell(0,0,-300)))  # no pose yet
        self.pose(self.host)
        for q, corrupt in enumerate((bad, self.cell(-20000,0,-1), b"x", self.cell(1,1,1081)), 2):
            relay.route(self.host, self.packet(q, self.cell(0,0,-417)+corrupt))
        relay.route(self.host, dict(self.packet(6, bytes(200000)), n=18))
        relay.route(self.host, dict(self.packet(7), q=True))
        relay.route(self.host, dict(self.packet(8), d="!", n=18))
        self.assertEqual(self.bank.version, 0)
        self.seat(outsider)
        relay.route(self.pilot, self.packet(2, self.cell(0,0,-300)))
        self.assertEqual(self.bank.version, 0)

    def test_deep_material_layer(self):
        self.transfer(self.host, 1, self.cell(0,0,-5500))
        self.assertEqual(self.transfer(self.pilot, 1)[1][0,0][0], -5500)

    def test_resume_only_for_matching_leader_and_lifetime(self):
        self.transfer(self.host, 1, self.cell(-3,-8,-1010))
        old = self.host
        self.host = self.join("host")
        self.assertEqual(self.transfer(self.host, 1)[1][-3,-8][0], -1010)
        relay.route(old, self.packet(2, self.cell(-3,-8,-2200)))
        self.assertEqual(self.bank.version, 1)
        relay.Registry.drop(self.host)
        self.host = self.join("host")
        self.assertEqual(self.transfer(self.host, 1)[1][-3,-8][0], -1010)
        relay.Registry.drop(self.host)
        self.host = self.join("host", key="b"*48)
        self.assertFalse(self.transfer(self.host, 1)[1])
        self.transfer(self.host, 2, self.cell(-3,-8,-32))
        relay.Registry.drop(self.host)
        relay.Registry.expire_terrain(float("inf"))
        self.host = self.join("host", key="b"*48)
        self.assertFalse(self.transfer(self.host, 1)[1])

    def test_session_outlives_65536_distinct_tiles(self):
        # Exercise the actual compressed store, not just the hot dictionary.
        # Cover negative tiles and cross both chunk boundaries and the old cap.
        bank = self.bank
        driver = self.pilot
        cell = self.cell(0, 0, -1170)[4:-2]
        old_time = time.monotonic() - 12 * 3600.
        for x in range(-128, 128):
            for z in range(-128, 128, 16):
                pages = {(x, k): {(32*x, 32*k): (cell, 0)} for k in range(z, z+16)}
                bank._merge(driver.terrain, driver.id, bank.version, pages, old_time)
        self.assertNotIn((-128, -128), bank.hot)
        self.assertEqual(len(bank.revisions), 16*16)
        self.assertLessEqual(len(bank.hot), bank.hot_limit)
        relay.Registry.drop(driver)
        # A different pilot keeps driving into completely new ground.
        x, z = 21000, -21000
        reply, _ = self.transfer(self.host, 1, self.cell(x, z, -2130), x=x, z=z)
        self.assertNotIn("retry", reply)
        late = self.join("client")
        self.seat(late)
        _, recent = self.transfer(late, 1, x=x, z=z)
        self.assertEqual(recent[x,z][0], -2130)
        _, old = self.transfer(late, 2, x=-4096, z=-4096)
        self.assertEqual(old[-4096,-4096][0], -1170)
        self.assertEqual(old[-4096,-4096][-1], 65535)
        self.assertLessEqual(len(bank.hot), bank.hot_limit)

    def test_low_disk_preserves_previous_tracks_and_retry_recovers(self):
        self.bank.hot_limit = 1
        self.transfer(self.host, 1, self.cell(-1, -1, -970))
        # Simulate the free-space guard, without filling a developer's drive.
        with patch.object(relay.valley_ground.shutil, "disk_usage") as usage:
            usage.return_value.free = 0
            self.pose(self.host)
            relay.route(self.host, self.packet(2, self.cell(1, 1, -450)))
            self.assertTrue(self.host.frames()[-1].get("retry"))
            self.assertIn((-1, -1), self.bank.dirty)
        self.transfer(self.host, 3, self.cell(1, 1, -450))
        _, values = self.transfer(self.pilot, 1)
        self.assertEqual({k:v[0] for k,v in values.items()}, {(-1,-1):-970, (1,1):-450})

    def test_cold_pages_bounded_packets_and_slow_receiver(self):
        self.bank.hot_limit = 1
        for offset in range(4):
            block = b"".join(self.cell(x+32*offset, z, -210) for z in range(32) for x in range(32))
            self.transfer(self.host, offset+1, block)
        self.assertLessEqual(len(self.bank.hot), 1)
        self.pose(self.pilot)
        while not self.pilot.out.full():
            self.pilot.send({"t":"pong"})
        relay.route(self.pilot, self.packet(1))
        while not self.pilot.out.empty():
            self.pilot.out.get_nowait()
        first, a = self.transfer(self.pilot, 2)
        self.assertTrue(first["more"])
        last, b = self.transfer(self.pilot, 3)
        self.assertFalse(last["more"])
        self.assertEqual(len(a)+len(b), 4096)
        self.assertEqual(len(set(a) | set(b)), 4096)


class ValleyMotion(unittest.TestCase):
    def setUp(self):
        self.fleet = relay.valley_ground.Fleet()
        self.peers = [Peer(), Peer()]
        for i, peer in enumerate(self.peers):
            peer.terrain = relay.valley_ground.Cursor(i+1)
        self.slots = {p.id:i+1 for i,p in enumerate(self.peers)}

    def drive(self, i, tick, z, speed=0., parked=0, placement=0, model="aurora",
              height=0, trial=0, ack=0):
        pose = [0]*54
        pose[1], pose[2], pose[5] = height, round(z*100), round(speed*100)
        pose[20:22] = placement, parked
        msg = dict(c=model, p=pose, q=tick+1, ms=round(tick*1000/60), w=0,
                   trial=trial, ack=ack)
        return self.fleet.submit(self.peers[i], msg, tick/60)

    def step(self, tick):
        return [p for i,p in self.fleet.advance(tick/60, self.slots) if i is not None]

    def test_civil_van_contact_two_seats_one_ack_each(self):
        self.fleet = relay.valley_ground.Fleet(civil=True)
        third = Peer()
        third.terrain = relay.valley_ground.Cursor(3)
        self.peers.append(third)
        self.slots[third.id] = 3
        for tick in range(40):
            self.drive(0, tick, 45.)
            self.drive(1, tick, 4.9)
            self.drive(2, tick, -4.9)
            self.assertFalse(self.step(tick))
        leader = self.peers[0].id
        first = dict(uid=self.peers[1].id, id=2, ticket=1, q=40, tick=self.fleet.tick, c="aurora",
                     placement=0, other=1101, offset=125, v=[0,-2000,0,1000,0,-4100,0,200,0,4300000])
        second = dict(first, uid=third.id, id=3, ticket=2, v=[-x for x in first["v"]])
        for invalid in [dict(first, other=1), dict(first, id=1), dict(first, offset=900),
                        dict(first, v=[0]*10), dict(first, v=[True]*10)]:
            self.assertFalse(self.fleet.civil_hit(leader, invalid))
        for sender, hit in [(third.id,first), (leader,first), (leader,first), (leader,second)]:
            self.assertTrue(self.fleet.civil_hit(sender,hit))
        hits = self.step(40)
        self.assertEqual([p["other"] for p in hits], [1101,1101])
        self.assertEqual([p["event"] for p in hits], [1,2])
        self.assertEqual(hits[0]["v"], first["v"])
        self.assertEqual(hits[1]["v"], second["v"])
        self.assertFalse(self.drive(1,41,4.9))
        self.assertTrue(self.drive(1,41,4.91,ack=1))
        self.assertTrue(self.drive(2,41,-4.91,ack=2))
        self.fleet.civil_hit(leader,dict(first,ticket=3))
        self.assertFalse(self.step(41))
        for tick in range(42,80):
            self.drive(1,tick,4.91,ack=1)
            self.assertFalse(self.step(tick))
        for i, stale in enumerate([{}, {"placement":1}, {"q":1}, {"c":"volt"}]):
            msg = dict(first,ticket=i+4,tick=self.fleet.tick,q=80)
            msg.update(stale if stale else {"tick":40})
            self.assertTrue(self.fleet.civil_hit(leader,msg))
        self.assertFalse(self.step(80))
        self.assertTrue(self.fleet.civil_hit(leader,dict(first,ticket=9,tick=self.fleet.tick,q=80)))
        self.slots[third.id], self.slots[leader] = 1, 3
        self.assertFalse(self.step(81))

    def test_civil_key_survives_backpressure(self):
        peer = self.peers[0]
        def send(q, full):
            peer.send({"t":"recv","from":"host","d":{"k":"valley-civil","full":full,"seq":q}})
        send(1, True)
        send(2, False)
        send(3, False)
        send(4, True)
        send(5, False)
        self.assertEqual([p["d"]["seq"] for p in peer.frames()], [1,4,5])

    def test_bad_motion_does_not_move_ground_origin(self):
        self.assertTrue(self.drive(0,0,0))
        for args in [(0,0,1),(0,1,250),(0,2,1,98),(0,3,2001)]:
            self.assertFalse(self.drive(*args))
        self.assertEqual(list(self.peers[0].terrain.positions),[(0,0)])
        self.assertTrue(self.drive(0,4,500,placement=1))
        self.step(4)
        car = self.fleet.bodies[self.peers[0].id]
        self.assertFalse(car.solid)
        self.assertAlmostEqual(car.pos.imag,500.)

    def test_one_equal_opposite_impulse_for_two_seats(self):
        hits = []
        for tick in range(90):
            if tick%2 == 0:
                self.assertTrue(self.drive(0,tick,0))
                self.assertTrue(self.drive(1,tick,-12.+tick*.10,6.,model="volt"))
            hits = self.step(tick)
            if hits:
                break
        self.assertEqual(len(hits),2)
        self.assertEqual({p['event'] for p in hits},{1})
        self.assertEqual({p['other'] for p in hits},{1,2})
        self.assertEqual(hits[0]['v'][8:],[-x for x in hits[1]['v'][8:]])
        self.assertGreater(abs(hits[0]['v'][9]),1000000)
        self.assertFalse(self.drive(0,tick+2,0))  # stale pre-hit pose
        self.assertTrue(self.drive(0,tick+3,.1,3.,ack=1))
        for t in range(tick+3,tick+40):
            self.assertFalse(self.step(t))

    def test_spawn_and_pause_stay_ghosted_until_clear(self):
        for tick in range(130):
            self.assertTrue(self.drive(0,tick,0,parked=int(30<tick<55)))
            self.assertTrue(self.drive(1,tick,-3.95,.2))
            self.assertFalse(self.step(tick))
        self.assertTrue(self.fleet.ghosts)
        self.slots.pop(self.peers[0].id)
        self.step(130)
        self.assertFalse(self.fleet.ghosts)

    def test_bridge_trial_stall_and_parked_do_not_hit(self):
        for opt in [{"height":450},{"trial":1},{"parked":1},{}]:
            self.fleet = relay.valley_ground.Fleet()
            for tick in range(100):
                if opt or tick<40:
                    self.assertTrue(self.drive(0,tick,0,**opt))
                self.assertTrue(self.drive(1,tick,-12.+tick*.1,6.))
                self.assertFalse(self.step(tick))

    def test_only_motion_coalesces(self):
        a = self.peers[0]
        a.send(dict(t="valley-frame",seq=1))
        a.send(dict(t="valley-contact",event=1))
        a.send(dict(t="valley-frame",seq=2))
        self.assertEqual(a.frames(),[dict(t="valley-contact",event=1),dict(t="valley-frame",seq=2)])

    def test_jittered_room_clock_and_short_silence(self):
        snapshots = []
        for tick in range(120):
            if tick%2 == 0 and not 30<=tick<38:
                self.assertTrue(self.drive(0,tick,tick*.4,24.))
            wall = tick/60 + (.0005 if tick%2 else -.0005)
            for dest, frame in self.fleet.advance(wall,self.slots):
                self.assertIsNone(dest)
                self.assertEqual(frame["rows"][0][4][4:6],[0,2400])
                snapshots.append(frame["seq"])
        self.assertEqual(snapshots,list(range(2,121,2)))
        self.fleet.advance(2.5,self.slots)
        self.assertFalse(self.fleet.bodies[self.peers[0].id].solid)


if __name__ == "__main__":
    unittest.main()
