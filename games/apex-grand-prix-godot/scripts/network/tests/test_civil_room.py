"""Run separate native pilots on a disposable Valley relay and measure its wire/step cost.

GODOT_EXE=<console> python test_civil_room.py OUTPUT --pilots 4 [--delay 60 --drop 7]
Delay and deterministic supersession affect outbound replaceable poses only.
"""
import argparse
import collections
import functools
import importlib.util
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import threading
import time

project = Path(__file__).resolve().parents[3]
legacy = project.parent / "apex-grand-prix"


def run(options):
    directory = options.output.resolve()
    directory.mkdir(parents=True, exist_ok=False)
    sys.path.insert(0, str(legacy))
    spec = importlib.util.spec_from_file_location("civil_relay", legacy / "server.py")
    module = importlib.util.module_from_spec(spec)
    argv, sys.argv = sys.argv, ["server.py", "0"]
    try:
        spec.loader.exec_module(module)
    finally:
        sys.argv = argv
    samples = []
    dropped = collections.Counter()
    sent = collections.Counter()
    timing = []
    pending = queue.Queue()
    start = float("inf")
    advance, send = module.valley_ground.Fleet.advance, module.Conn.send
    read, serve = module.read_frame, module.serve_ws
    local = threading.local()

    def step(fleet, now, slots):
        tick = time.perf_counter_ns()
        result = advance(fleet, now, slots)
        elapsed = (time.perf_counter_ns() - tick) / 1000
        if start <= time.time() < start+8:
            timing.append(elapsed)
        return result

    class CountedWriter:
        def __init__(self, peer):
            self.peer = peer
            self.writer = peer.wfile

        def write(self, data):
            written = self.writer.write(data)
            if start <= time.time() < start+8:
                civil = b"valley-civil" in data
                samples.append((time.time()-start,self.peer.name,"down",len(data),civil))
            return written

        def flush(self):
            self.writer.flush()

    def serve_counted(peer):
        local.peer = peer
        peer.wfile = CountedWriter(peer)
        serve(peer)

    def receive(reader):
        final, opcode, data = read(reader)
        if opcode == module.OP_TEXT and start <= time.time() < start+8:
            # Native WebSocketPeer text, header and four-byte client mask.
            size = len(data) + (6 if len(data)<126 else 8 if len(data)<65536 else 14)
            civil = b"valley-civil" in data or b"civil-contact" in data
            samples.append((time.time()-start, local.peer.name, "up", size, civil))
        return final, opcode, data

    def forward(peer, packet):
        payload = packet.get("d")
        civil = isinstance(payload, dict) and payload.get("k") == "valley-civil"
        if packet.get("t") == "valley-frame" or (civil and not payload["full"]):
            stream = (peer.id, civil)
            sent[stream] += 1
            if options.drop and sent[stream] % options.drop == 0:
                dropped["traffic" if civil else "pilot"] += 1
                return True
        # Apply latency to the entire ordered connection. Otherwise the host
        # handover overtakes the last keyframe and tests a non-TCP transport.
        if options.delay:
            pending.put((time.monotonic()+options.delay*.001, peer, packet))
            return True
        return send(peer, packet)

    def drain():
        while True:
            when, peer, packet = pending.get()
            time.sleep(max(0., when-time.monotonic()))
            if peer.alive:
                send(peer, packet)

    class Loopback(module.RoomServer):
        def handle_error(self, request, client_address):
            if not isinstance(sys.exc_info()[1], ConnectionError):
                super().handle_error(request, client_address)

    module.valley_ground.Fleet.advance = step
    module.Conn.send, module.read_frame, module.serve_ws = forward, receive, serve_counted
    server = Loopback(("127.0.0.1", 0), functools.partial(module.Handler, directory=str(legacy)))
    url = f"ws://127.0.0.1:{server.server_port}/ws"
    threading.Thread(target=drain, daemon=True).start()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    clients = []
    try:
        for i in range(options.pilots):
            home = directory / str(i)
            home.mkdir()
            env = dict(os.environ, APPDATA=str(home), LOCALAPPDATA=str(home),
                       XDG_DATA_HOME=str(home), APEX_ISOLATED_ROOT=str(home))
            with (directory / f"game{i}.log").open("wb") as log:
                clients.append(subprocess.Popen(
                    [os.environ["GODOT_EXE"], "--headless", "--path", str(project),
                     "--script", "res://scripts/network/tests/test_civil_room.gd",
                     "--", url, str(i), str(options.pilots), str(directory)],
                    env=env, stdout=log, stderr=subprocess.STDOUT))
        until = time.time()+55.
        while not (directory / f"ready{options.pilots-1}").exists():
            if time.time()>until or any(c.poll() is not None for c in clients):
                raise RuntimeError(f"Native clients did not join. See {directory}")
            time.sleep(.025)
        start = time.time()+.3
        (directory/"start").write_text(str(start), encoding="utf-8")
        (directory/"start").rename(directory/"go")
        for client in clients:
            if client.wait(timeout=35):
                raise RuntimeError(f"Native pilot exited early. See {directory}")
    finally:
        for client in clients:
            if client.poll() is None:
                client.terminate()
                client.wait(timeout=10)
        server.shutdown()
        server.server_close()
    results = [json.loads((directory / f"pilot{i}.json").read_text()) for i in range(options.pilots)]
    rates = {}
    for period, low, high in [("together",0,4), ("apart",4,8)]:
        data = collections.defaultdict(collections.Counter)
        for t, name, direction, amount, civil in samples:
            if low <= t < high:
                data[name][direction] += amount / (high-low)
                if civil:
                    data[name]["npc_"+direction] += amount / (high-low)
        rates[period] = data
    timing.sort()
    report = {"pilots":len(clients), "delay_ms":options.delay, "skipped":dropped, "bytes_per_second":rates,
              "advance_us":{str(p):timing[int(p*(len(timing)-1)/100)] for p in (50,95,99,100)},
              "calls":len(timing), "clients":[{k:v for k,v in c.items() if k != "camera"} for c in results]}
    output = json.dumps(report, indent=2)
    (directory/"report.json").write_text(output)
    print(output, flush=True)
    for i, c in enumerate(results):
        assert c["late"] and c["density"] and c["ack"] > 0 and not c["timeout"], c["slot"]
        assert len(c["contacts"]) == int(bool(c["side"])), (i,c["contacts"])
        if i:
            assert c["transfer"] and c["restored"] and c["off"], i
        else:
            assert c["remote_zones"] and c["max_peers"] == len(clients)-1
        assert "ERROR:" not in (directory/f"game{i}.log").read_text(errors="replace")
    assert results[-1]["rejoined"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--pilots", type=int, choices=[2,4], default=2)
    parser.add_argument("--delay", type=int, default=0)
    parser.add_argument("--drop", type=int, default=0)
    run(parser.parse_args())
