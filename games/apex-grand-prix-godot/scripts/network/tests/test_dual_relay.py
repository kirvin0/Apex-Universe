"""Two independent loopback relays. Cut ONLY a process started by this test."""
import os
from pathlib import Path
import socket
import subprocess
import sys
import threading
import tempfile
import time
from urllib.request import urlopen


def run(mode):
    project = Path(__file__).resolve().parents[3]
    entry = project.parents[1] / "tools" / "online" / "relay.py"
    engine = os.environ.get("GODOT_EXE", "godot")
    servers = []
    endpoints = []
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    sandbox = tempfile.TemporaryDirectory() if mode == "ui" else None
    env = dict(os.environ)
    if sandbox:
        env.update(APEX_ISOLATED_ROOT=sandbox.name, APPDATA=sandbox.name, LOCALAPPDATA=sandbox.name, XDG_DATA_HOME=sandbox.name, HOME=sandbox.name)
    try:
        succession = mode in ("handoff", "ui")
        for _ in range(1 if succession else 2):
            with socket.socket() as sock:
                sock.bind(("127.0.0.1", 0))
                port = sock.getsockname()[1]
            relay = subprocess.Popen([sys.executable, "-I", "-B", "-u", str(entry)],
                                     env=dict(os.environ, PORT=str(port)), creationflags=flags,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            servers.append(relay)
            for _ in range(40):
                if relay.poll() is not None:
                    raise RuntimeError(relay.stdout.read().decode("utf-8", "replace"))
                try:
                    with urlopen(f"http://127.0.0.1:{port}/online/health", timeout=.2) as res:
                        assert b"apex-v1" in res.read()
                    break
                except OSError:
                    time.sleep(.05)
            else:
                raise TimeoutError("loopback relay failed to start")
            endpoints.append(f"ws://127.0.0.1:{port}/ws")
        script = {"handoff":"test_handoff", "ui":"test_room_exit"}.get(mode, "test_dual_relay")
        with subprocess.Popen([engine, "--headless", "--path", str(project), "--script",
                               f"res://scripts/network/tests/{script}.gd", "--", *endpoints, mode],
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, creationflags=flags,
                              text=True, encoding="utf-8", errors="replace", env=env) as game:
            timer = threading.Timer(55, game.kill)
            timer.start()
            passed = not succession
            errors = False
            shutdown_seen = succession
            try:
                for line in game.stdout:
                    print(line.rstrip(), flush=True)
                    errors |= "ERROR:" in line
                    if line.startswith(("ROOM EXIT ", "HANDOFF ")) and "0 failures" in line:
                        passed = True
                    if line.strip() in ("STOP_TEST_RELAY 0", "STOP_TEST_RELAY 1"):
                        servers[int(line.strip()[-1])].terminate()
                        shutdown_seen = True
                return game.wait() or int(errors or not shutdown_seen or not passed)
            finally:
                timer.cancel()
    finally:
        for relay in servers:
            if relay.poll() is None:
                relay.terminate()
            relay.wait(timeout=5)
        if sandbox:
            sandbox.cleanup()


if __name__ == "__main__":
    if sys.argv[1:] == ["ui"]:
        sys.exit(run("ui"))
    sys.exit(run("handoff") or run("circuit") or run("roam"))
