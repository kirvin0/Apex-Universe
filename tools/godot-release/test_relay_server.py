"""Ephemeral, loopback-only release-test relay using the unchanged browser protocol."""
import functools
import importlib.util
import json
from pathlib import Path
import sys

ready = Path(sys.argv[1])
source = Path(__file__).resolve().parents[2] / "games" / "apex-grand-prix"
sys.path.insert(0, str(source))
# server.py reads its optional port argument at import time. Do not invoke its desktop launcher.
sys.argv = [str(source / "server.py"), "0"]
spec = importlib.util.spec_from_file_location("apex_release_relay", source / "server.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
handler = functools.partial(module.Handler, directory=str(source))
with module.RoomServer(("127.0.0.1", 0), handler) as relay:
    relay.control_port = 0
    port = relay.server_address[1]
    ready.write_text(json.dumps({"url": f"ws://127.0.0.1:{port}/ws"}), encoding="utf-8")
    print(f"Release test relay: ws://127.0.0.1:{port}/ws", flush=True)
    relay.serve_forever()
