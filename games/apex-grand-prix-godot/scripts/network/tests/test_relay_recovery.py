"""Deterministic tests for the shared relay under congested or half-open connections."""
from pathlib import Path
import importlib.util
import io
import json
import queue
import sys
import unittest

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


def connect(role, key=None, code="V-QATEST"):
    peer = Peer()
    hello = {"role": role, "name": "Пилот", "room": code}
    if key is not None:
        hello["resume"] = key
    relay.handle_hello(peer, hello)
    return peer


class Recovery(unittest.TestCase):
    def setUp(self):
        relay.Registry.rooms.clear()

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


if __name__ == "__main__":
    unittest.main()
