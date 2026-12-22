"""Run native WebSocketPeer peers against the production Python relay."""
from pathlib import Path
import functools
import importlib.util
import os
import subprocess
import sys
import threading
import tempfile

project = Path(__file__).resolve().parents[3]
legacy = project.parent / "apex-grand-prix"
sys.path.insert(0, str(legacy))
old_argv = sys.argv
sys.argv = ["server.py", "0"]
spec = importlib.util.spec_from_file_location("apex_native_relay_test", legacy / "server.py")
relay = importlib.util.module_from_spec(spec)
spec.loader.exec_module(relay)
sys.argv = old_argv
class TestRelay(relay.RoomServer):
    def handle_error(self, request, client_address):
        # SimpleHTTPRequestHandler tries another HTTP read after the WebSocket
        # closes. Windows reports this expected shutdown as a ConnectionError.
        if not isinstance(sys.exc_info()[1], ConnectionError):
            super().handle_error(request, client_address)

server = TestRelay(("127.0.0.1", 0), functools.partial(relay.Handler, directory=str(legacy)))
thread = threading.Thread(target=server.serve_forever, daemon=True)
thread.start()
engine = os.environ.get("GODOT_EXE", r"D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe")
rounds = "--rounds" in sys.argv
scenario = "test_valley_round" if rounds else "test_relay"
if "--motion" in sys.argv:
    scenario = "test_valley_motion"
try:
    with tempfile.TemporaryDirectory(prefix="valley-peer-") as home:
        env = dict(os.environ, APPDATA=home, LOCALAPPDATA=home, XDG_DATA_HOME=home, APEX_ISOLATED_ROOT=home)
        result = subprocess.run(
            [engine, "--headless", "--path", str(project), "--script", f"res://scripts/network/tests/{scenario}.gd", "--", f"ws://127.0.0.1:{server.server_port}/ws"],
            env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180 if rounds else 60,
        )
    print(result.stdout, end="")
    print(result.stderr, end="", file=sys.stderr)
    exit_code = result.returncode or int("ERROR:" in result.stderr or (rounds and "VALLEY ONLINE " not in result.stdout))
    if scenario == "test_valley_motion" and "VALLEY MOTION OK" not in result.stdout:
        exit_code = 1
finally:
    with relay.Registry.lock:
        for room in list(relay.Registry.rooms.values()):
            if room.host:
                room.host.close()
            for client in list(room.clients.values()):
                client.close()
    server.shutdown()
    server.server_close()
raise SystemExit(exit_code)
