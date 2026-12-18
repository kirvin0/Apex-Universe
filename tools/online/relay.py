"""Production entry point for the native APEX relay, behind a TLS reverse proxy.

Package alongside server.py, valley_ground.py and qr.py from games/apex-grand-prix.
Do not start the desktop game, tunnel controller or a directory server here.
"""
import json
import os
import sys
import threading
from pathlib import Path

os.environ["APEX_PUBLIC_TUNNEL"] = "1"
os.environ.setdefault("PORT", "18695")
base = Path(__file__).resolve().parent
sys.path.insert(0, str(base if (base / "server.py").is_file() else
                       base.parents[1] / "games" / "apex-grand-prix"))
import server

# Avoid writing names, invitation codes or addresses to the journal.
server.log = lambda _message: None


class Handler(server.Handler):
    timeout = 30

    def do_GET(self):
        if self.path == "/online/health":
            self.send_blob("application/json", json.dumps({"ok": True, "protocol": "apex-v1", "build": server.PROTOCOL_BUILD}).encode())
            return
        if self.path != "/ws" or self.headers.get("Upgrade", "").lower() != "websocket":
            self.send_error(404)
            return
        if self.headers.get("Sec-WebSocket-Protocol", "").strip() != "apex-v1":
            self.send_error(400)
            return
        self.close_connection = True
        self.open_ws()

    def do_HEAD(self):
        self.send_error(404)

    def is_public_request(self):
        return True

    def log_message(self, *_):
        pass


class Relay(server.RoomServer):
    """Bound reader/writer threads so the other services keep headroom."""
    allow_reuse_address = os.name != "nt"
    daemon_threads = True
    request_queue_size = 64

    def __init__(self, address):
        self.clients = threading.BoundedSemaphore(48)
        super().__init__(address, Handler)

    def process_request(self, request, address):
        if not self.clients.acquire(False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, address)
        except Exception:
            self.clients.release()
            raise

    def process_request_thread(self, request, address):
        try:
            super().process_request_thread(request, address)
        finally:
            self.clients.release()

    def handle_error(self, request, address):
        if not isinstance(sys.exc_info()[1], (OSError, ConnectionError)):
            super().handle_error(request, address)


if __name__ == "__main__":
    with Relay(("127.0.0.1", server.PORT)) as service:
        threading.Thread(target=server.keepalive, daemon=True).start()
        print("APEX relay ready", flush=True)
        service.serve_forever()
