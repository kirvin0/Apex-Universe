"""Probe the public HTTPS route and the game's WebSocket upgrade through the tunnel."""
import base64
import gzip
import hashlib
import json
import os
import secrets
import socket
import ssl
import struct
import sys

sys.path.insert(0, os.path.dirname(__file__))
from socks5_connect import connect_socks

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


def read_until(sock, marker, limit=16384):
    data = bytearray()
    while marker not in data:
        part = sock.recv(2048)
        if not part:
            raise OSError("tunnel closed before the HTTP response completed")
        data.extend(part)
        if len(data) > limit:
            raise OSError("HTTP response headers are too large")
    head, tail = bytes(data).split(marker, 1)
    return head, tail


def open_tls(host, proxy_port):
    if proxy_port:
        os.environ["APEX_SOCKS_PORT"] = str(proxy_port)
        raw = connect_socks(host, 443)
    else:
        raw = socket.create_connection((host, 443), timeout=8)
    # TLS through the local SOCKS relay can take several seconds during a fresh tunnel start.
    # Keep a finite timeout, but do not reject a healthy route just because its first handshake
    # takes longer than a direct-network connection.
    raw.settimeout(18)
    return ssl.create_default_context().wrap_socket(raw, server_hostname=host)


def read_chunked(sock, initial):
    data = bytearray(initial)
    body = bytearray()

    def line():
        while b"\r\n" not in data:
            part = sock.recv(65536)
            if not part:
                raise OSError("tunnel closed inside a chunked HTTP body")
            data.extend(part)
        value, _, rest = data.partition(b"\r\n")
        data[:] = rest
        return value

    while True:
        size_line = line().split(b";", 1)[0].strip()
        try:
            size = int(size_line, 16)
        except ValueError:
            raise OSError("public response has an invalid chunk length")
        if size == 0:
            # Consume the final CRLF or trailers, if any.
            if data.startswith(b"\r\n"):
                del data[:2]
            else:
                while b"\r\n\r\n" not in data:
                    part = sock.recv(65536)
                    if not part:
                        break
                    data.extend(part)
                if b"\r\n\r\n" in data:
                    _, _, rest = data.partition(b"\r\n\r\n")
                    data[:] = rest
            return bytes(body)
        while len(data) < size + 2:
            part = sock.recv(65536)
            if not part:
                raise OSError("public response ended before a chunk was complete")
            data.extend(part)
        body.extend(data[:size])
        if data[size:size + 2] != b"\r\n":
            raise OSError("public response has malformed chunk framing")
        del data[:size + 2]


def http_get(host, proxy_port, path, sock=None):
    owns_socket = sock is None
    if owns_socket:
        sock = open_tls(host, proxy_port)
    try:
        request = (f"GET {path} HTTP/1.1\r\nHost: {host}\r\n"
                   "Accept-Encoding: gzip\r\n"
                   f"Connection: {'close' if owns_socket else 'keep-alive'}\r\n\r\n")
        sock.sendall(request.encode("ascii"))
        head, body = read_until(sock, b"\r\n\r\n")
        lines = head.decode("latin1").split("\r\n")
        status = lines[0] if lines else ""
        headers = {}
        for line in lines[1:]:
            if ":" in line:
                name, value = line.split(":", 1)
                headers[name.strip().lower()] = value.strip()
        if "chunked" in headers.get("transfer-encoding", "").lower():
            payload = read_chunked(sock, body)
        elif "content-length" in headers:
            try:
                length = int(headers["content-length"])
            except ValueError:
                raise OSError("public response has an invalid Content-Length")
            while len(body) < length:
                part = sock.recv(min(65536, length - len(body)))
                if not part:
                    raise OSError("public response was truncated (%d/%d bytes)" % (len(body), length))
                body += part
            if len(body) != length:
                raise OSError("public response exceeded Content-Length (%d/%d bytes)" % (len(body), length))
            payload = body
        else:
            payload = bytearray(body)
            while True:
                part = sock.recv(65536)
                if not part:
                    break
                payload.extend(part)
            payload = bytes(payload)
        if "gzip" in headers.get("content-encoding", "").lower():
            try:
                payload = gzip.decompress(payload)
            except (OSError, EOFError) as exc:
                raise OSError("public gzip response is incomplete or invalid: %s" % exc)
        return status, headers, payload
    finally:
        if owns_socket:
            sock.close()


def check_health(host, proxy_port, sock=None):
    status, _, body = http_get(host, proxy_port, "/healthz", sock)
    if " 200 " not in status:
        raise OSError("public health endpoint returned " + status)
    if body != b"ok":
        raise OSError("public health endpoint returned an unexpected body")


def check_game_page(host, proxy_port, sock=None):
    # A tunnel provider can return its own 200 trust/interstitial page at /. If the launcher only
    # checks static assets and WebSocket, it can show a QR code that opens a warning instead of the
    # game. Confirm that the public root is the actual APEX document before advertising the URL.
    status, _, body = http_get(host, proxy_port, "/", sock)
    if " 200 " not in status:
        raise OSError("public game page returned " + status)
    if b'<canvas id="scene"></canvas>' not in body or b'src/main.js' not in body:
        if b"pinggy.io" in body.lower() or b"caution" in body.lower():
            raise OSError("public root is showing a tunnel trust interstitial, not the game")
        raise OSError("public root did not return the APEX game page")


def check_static_assets(host, proxy_port, sock=None):
    # A tiny /healthz and a successful WebSocket handshake can still advertise a broken link:
    # the free SSH tunnels sometimes truncate larger responses. Validate the actual boot path and
    # a representative medium-quality phone texture before the game tells friends to join.
    probes = (
        ("/src/main.js", 250, b"window.apex"),
        ("/vendor/three.module.js", 1_000_000, b"WebGLRenderer"),
        ("/assets/graphics/pbr/leafy_grass_normal_1k.jpg", 500_000, b"\xff\xd8\xff"),
    )
    for path, minimum, marker in probes:
        status, headers, body = http_get(host, proxy_port, path, sock)
        if " 200 " not in status:
            raise OSError("%s returned %s" % (path, status))
        if len(body) < minimum or marker not in body:
            raise OSError("%s was incomplete (%d decoded bytes)" % (path, len(body)))
        content_type = headers.get("content-type", "").lower()
        if path.endswith(".js") and "javascript" not in content_type:
            raise OSError("%s returned an unexpected content type: %s" % (path, content_type))
        if path.endswith(".jpg") and "image/jpeg" not in content_type:
            raise OSError("%s returned an unexpected content type: %s" % (path, content_type))

    # Every selectable car has its own recorded engine loop. Make sure the public route can deliver
    # those recordings too, so a room is not advertised with the procedural toy-like fallback.
    for car in ("aurora", "veloce", "nord", "tempest", "pinnacle", "kerbside"):
        path = "/assets/audio/engines/%s.wav" % car
        status, headers, body = http_get(host, proxy_port, path, sock)
        if " 200 " not in status:
            raise OSError("%s returned %s" % (path, status))
        if len(body) < 100_000 or body[:4] != b"RIFF" or body[8:12] != b"WAVE":
            raise OSError("%s was incomplete or not a WAV file (%d decoded bytes)" % (path, len(body)))
        if not headers.get("content-type", "").lower().startswith("audio/"):
            raise OSError("%s returned an unexpected content type: %s" % (path, headers.get("content-type", "")))


def check_websocket(host, proxy_port):
    def connect():
        sock = open_tls(host, proxy_port)
        try:
            key = base64.b64encode(os.urandom(16)).decode("ascii")
            request = (f"GET /ws HTTP/1.1\r\nHost: {host}\r\nUpgrade: websocket\r\n"
                       "Connection: Upgrade\r\n"
                       f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n"
                       "Sec-WebSocket-Protocol: apex-v1\r\n\r\n").encode("ascii")
            sock.sendall(request)
            head, _ = read_until(sock, b"\r\n\r\n")
            headers = head.decode("latin1").split("\r\n")
            if not headers or " 101 " not in headers[0]:
                raise OSError("public WebSocket returned " + (headers[0] if headers else "no status"))
            values = {}
            for line in headers[1:]:
                if ":" in line:
                    name, value = line.split(":", 1)
                    values[name.strip().lower()] = value.strip()
            expected = base64.b64encode(hashlib.sha1((key + WS_GUID).encode("ascii")).digest()).decode("ascii")
            if values.get("sec-websocket-accept") != expected:
                raise OSError("public WebSocket returned an invalid accept key")
            if values.get("sec-websocket-protocol") != "apex-v1":
                raise OSError("public WebSocket did not negotiate apex-v1")
            return sock
        except Exception:
            sock.close()
            raise

    def send_text(sock, value):
        payload = json.dumps(value, separators=(",", ":")).encode("utf-8")
        mask = os.urandom(4)
        size = len(payload)
        if size < 126:
            head = bytes((0x81, 0x80 | size))
        elif size < 65536:
            head = bytes((0x81, 0x80 | 126)) + struct.pack(">H", size)
        else:
            head = bytes((0x81, 0x80 | 127)) + struct.pack(">Q", size)
        sock.sendall(head + mask + bytes(byte ^ mask[i & 3] for i, byte in enumerate(payload)))

    def receive_text(sock):
        def exact(size):
            data = bytearray()
            while len(data) < size:
                part = sock.recv(size - len(data))
                if not part:
                    raise OSError("public WebSocket closed before the room check completed")
                data.extend(part)
            return bytes(data)

        while True:
            first, second = exact(2)
            opcode = first & 0x0F
            size = second & 0x7F
            if size == 126:
                size = struct.unpack(">H", exact(2))[0]
            elif size == 127:
                size = struct.unpack(">Q", exact(8))[0]
            mask = exact(4) if second & 0x80 else None
            payload = exact(size) if size else b""
            if mask:
                payload = bytes(byte ^ mask[i & 3] for i, byte in enumerate(payload))
            if opcode == 0x9:
                # The server should not ping this short-lived probe, but remain RFC-compliant.
                pong_mask = os.urandom(4)
                pong = bytes(byte ^ pong_mask[i & 3] for i, byte in enumerate(payload))
                sock.sendall(bytes((0x8A, 0x80 | len(payload))) + pong_mask + pong)
                continue
            if opcode == 0x8:
                raise OSError("public WebSocket closed during room setup")
            if opcode == 0x1:
                try:
                    return json.loads(payload.decode("utf-8"))
                except (UnicodeDecodeError, ValueError):
                    raise OSError("public room relay returned malformed JSON")

    host_sock = None
    client_sock = None
    room = "QA" + secrets.token_hex(3).upper()
    token = secrets.token_hex(4)
    try:
        host_sock = connect()
        send_text(host_sock, {"t": "hello", "role": "host", "room": room,
                              "name": "APEX check", "title": "APEX connection check"})
        host_welcome = receive_text(host_sock)
        if host_welcome.get("t") != "welcome" or host_welcome.get("role") != "host":
            raise OSError("public room rejected the host handshake: " + repr(host_welcome))

        client_sock = connect()
        send_text(client_sock, {"t": "hello", "role": "client", "room": room, "name": "phone check"})
        client_welcome = receive_text(client_sock)
        if client_welcome.get("t") != "welcome" or client_welcome.get("role") != "client":
            raise OSError("public room rejected the phone handshake: " + repr(client_welcome))
        peer = receive_text(host_sock)
        if peer.get("t") != "peer" or peer.get("ev") != "join":
            raise OSError("the host was not notified when the phone joined: " + repr(peer))

        send_text(client_sock, {"t": "send", "to": "all", "d": {"t": "probe", "id": token}})
        from_client = receive_text(host_sock)
        if from_client.get("t") != "recv" or from_client.get("d", {}).get("id") != token:
            raise OSError("public room did not relay phone game data to the host")
        send_text(host_sock, {"t": "send", "to": client_welcome.get("id"),
                              "d": {"t": "probe", "id": token}})
        from_host = receive_text(client_sock)
        if from_host.get("t") != "recv" or from_host.get("d", {}).get("id") != token:
            raise OSError("public room did not relay host game data to the phone")
    finally:
        if client_sock:
            client_sock.close()
        if host_sock:
            host_sock.close()


def main():
    if len(sys.argv) not in (2, 3):
        print("usage: check_public_tunnel.py HOST [SOCKS_PORT]", file=sys.stderr)
        return 2
    host = sys.argv[1]
    proxy_port = int(sys.argv[2]) if len(sys.argv) == 3 else 0
    try:
        # Reuse one HTTPS connection for the page and its larger assets. Reopening TLS for every
        # WAV/texture made free relays intermittently time out even when the tunnel itself worked.
        # Keep checking every asset; the same socket avoids handshaking for each individual file.
        with open_tls(host, proxy_port) as http_sock:
            check_health(host, proxy_port, http_sock)
            check_game_page(host, proxy_port, http_sock)
            check_static_assets(host, proxy_port, http_sock)
        check_websocket(host, proxy_port)
    except Exception as exc:
        print("Public tunnel check failed: %s" % exc, file=sys.stderr)
        return 1
    print("External HTTPS check: APEX page, game files, phone texture, all six engine recordings, public host/phone join and bidirectional game relay: PASS.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
