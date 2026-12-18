"""Rebuild unbranded fallback material maps for the 07 rig, AI and dyno LODs.

The high detail shell uses inlaid geometry. The compact fleet exports still
use a legacy UV layout. Rewrite only known livery slots, retaining every
geometry buffer, pivot, material reference and node index verbatim.
"""
from functools import lru_cache
from hashlib import sha256
import json
from pathlib import Path
import struct
import zlib

ASSETS = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets"
SLOTS = {
    "312eaaf550": "left", "01db605f38": "right", "9b94183f39": "blank",
    "2a031e6f0f": "horn", "cd16ed8009": "monitor", "555ddd015c": "sidewall",
}


def key(data):
    return sha256(data).hexdigest()[:10]


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


def png(w, h, fn):
    header = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    rows = bytearray()
    for y in range(h):
        rows.append(0)
        for x in range(w):
            rows.extend(fn(x, y))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
            chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


def quarter(x, y, side):
    # Both islands run nose to tail. Y points down from the rocker seam.
    base = (232, 92, 52, 255)
    white = (246, 245, 240, 255)
    ink = (22, 23, 28, 255)
    u = (x - 536) * side + (y - 128) * .09
    v = y - 126 - .108 * (x - 536)
    if abs(u) < 41 and abs(v) < 59:
        if abs(u) >= 38 or abs(v) >= 56:
            return white
        if (-6 <= u <= 8 and abs(v) < 41 or -16 <= u <= 16 and -41 <= v < -33 or
                -21 <= u < -6 and 28 + .58*u < v < 45 + .62*u):
            return white
        return ink
    curve = y - 63 - .101*(x-350) - .00036*max(520-x, 0)**2
    if 314 + .17*curve < x < 773 - .22*curve:
        if 0 < curve < 6 or 33 < curve < 54:
            return white
        if 6 <= curve <= 33:
            return ink
        if 54 <= curve < 61:
            return (162, 162, 159, 255)
    return base


@lru_cache(None)
def make(slot):
    if slot in ("left", "right"):
        sign = 1 if slot == "left" else -1
        return png(1024, 256, lambda x, y: quarter(x, y, sign))
    if slot == "sidewall":
        return png(768, 192, lambda x, y: (32, 33, 37, 255)
                   if y in (8, 11, 180, 183) else (23, 24, 27, 255))
    if slot == "monitor":
        return png(384, 104, lambda x, y: (11, 18, 22, 255))
    return png(256 if slot == "horn" else 192, 64, lambda x, y: (0, 0, 0, 0))


def update(path, check=False):
    data = path.read_bytes()
    if path.suffix == ".png":
        slot = SLOTS.get(key(data))
        if not slot:
            return 0
        if not check:
            path.write_bytes(make(slot))
        return 1
    assert data[:4] == b"glTF" and data[16:20] == b"JSON"
    size, = struct.unpack_from("<I", data, 12)
    model = json.loads(data[20:20+size])
    assert len(model["buffers"]) == 1 and data[24+size:28+size] == b"BIN\0"
    binary = data[28+size:]
    views = model["bufferViews"]

    def content(view):
        start = view.get("byteOffset", 0)
        return binary[start:start+view["byteLength"]]

    slots = {}
    for image in model.get("images", []):
        if "bufferView" in image:
            i = image["bufferView"]
            slot = SLOTS.get(key(content(views[i])))
            if slot:
                assert image["mimeType"] == "image/png"
                slots[i] = slot
    if check or not slots:
        return len(slots)
    original = [content(view) for view in views]
    buffer = bytearray()
    for i, view in enumerate(views):
        raw = make(slots[i]) if i in slots else original[i]
        view.update(byteOffset=len(buffer), byteLength=len(raw))
        buffer += raw + b"\0" * (-len(raw) % 4)
    binary = buffer
    assert all(content(view) == original[i] for i, view in enumerate(views) if i not in slots)
    model["buffers"][0]["byteLength"] = len(buffer)
    header = json.dumps(model, separators=(",", ":"), ensure_ascii=False).encode()
    header += b" " * (-len(header) % 4)
    path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(buffer),
                                 len(header), b"JSON") + header +
                     struct.pack("<I4s", len(buffer), b"BIN\0") + buffer)
    return len(slots)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    files = [p for pattern in ("cars/cinder*", "assemblies/cinder/*", "interiors/cinder*")
             for p in ASSETS.glob(pattern) if p.suffix in (".png", ".glb")]
    assert len(files) >= 6
    count = sum(update(p, args.check) for p in files)
    print("Cinder V8:", len(files), "assets checked,", count, "legacy slots")
    if args.check and count:
        raise SystemExit(1)
