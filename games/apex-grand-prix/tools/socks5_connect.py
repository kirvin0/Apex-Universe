import os
import socket
import struct
import sys
import threading

PROXY_HOST = "127.0.0.1"
PROXY_PORT = int(os.environ.get("APEX_SOCKS_PORT", "10808"))


def recv_exact(sock, size):
    chunks = bytearray()
    while len(chunks) < size:
        part = sock.recv(size - len(chunks))
        if not part:
            raise OSError("SOCKS proxy closed the connection")
        chunks.extend(part)
    return bytes(chunks)


def connect_socks(host, port):
    sock = socket.create_connection((PROXY_HOST, PROXY_PORT), timeout=15)
    sock.settimeout(15)
    sock.sendall(b"\x05\x01\x00")
    if recv_exact(sock, 2) != b"\x05\x00":
        raise OSError("Happ SOCKS5 proxy does not allow unauthenticated connections")
    try:
        packed = socket.inet_pton(socket.AF_INET, host)
        address_type = 1
    except OSError:
        try:
            packed = socket.inet_pton(socket.AF_INET6, host)
            address_type = 4
        except OSError:
            encoded = host.encode("idna")
            if len(encoded) > 255:
                raise OSError("SSH proxy hostname is too long")
            address_type, packed = 3, bytes((len(encoded),)) + encoded
    sock.sendall(b"\x05\x01\x00" + bytes((address_type,)) + packed + struct.pack("!H", int(port)))
    header = recv_exact(sock, 4)
    if header[0] != 5 or header[1] != 0:
        raise OSError("Happ SOCKS5 proxy could not connect to the SSH tunnel service (status %d)" % header[1])
    if header[3] == 1:
        recv_exact(sock, 4)
    elif header[3] == 4:
        recv_exact(sock, 16)
    elif header[3] == 3:
        recv_exact(sock, recv_exact(sock, 1)[0])
    else:
        raise OSError("Happ SOCKS5 proxy returned an invalid address")
    recv_exact(sock, 2)
    sock.settimeout(None)
    return sock


def main():
    if len(sys.argv) != 3:
        print("usage: socks5_connect.py HOST PORT", file=sys.stderr)
        return 2
    try:
        import msvcrt
        msvcrt.setmode(0, os.O_BINARY)
        msvcrt.setmode(1, os.O_BINARY)
        sock = connect_socks(sys.argv[1], sys.argv[2])
        def send_stdin():
            try:
                while True:
                    data = os.read(0, 65536)
                    if not data:
                        break
                    sock.sendall(data)
            except OSError:
                pass
            try:
                sock.shutdown(socket.SHUT_WR)
            except OSError:
                pass
        threading.Thread(target=send_stdin, daemon=True).start()
        while True:
            data = sock.recv(65536)
            if not data:
                break
            view = memoryview(data)
            while view:
                written = os.write(1, view)
                view = view[written:]
        sock.close()
        return 0
    except Exception as exc:
        print("SOCKS5 tunnel connection failed: %s" % exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
