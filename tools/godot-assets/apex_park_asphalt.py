"""Generate a seamless stylized asphalt grain tile for APEX Park."""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path


SIZE = 512
OUTPUT = (
    Path(__file__).resolve().parents[2]
    / "games"
    / "apex-grand-prix-godot"
    / "assets"
    / "tracks"
    / "apex-park-asphalt-grain.png"
)
NORMAL_OUTPUT = OUTPUT.with_name("apex-park-asphalt-normal.png")


def _chunk(kind: bytes, payload: bytes) -> bytes:
    return (
        struct.pack(">I", len(payload))
        + kind
        + payload
        + struct.pack(">I", zlib.crc32(kind + payload) & 0xFFFFFFFF)
    )


def _lattice(x: int, y: int, period: int) -> float:
    x %= period
    y %= period
    value = (x * 374761393 + y * 668265263 + 1442695041) & 0xFFFFFFFF
    value = ((value ^ (value >> 13)) * 1274126177) & 0xFFFFFFFF
    value ^= value >> 16
    return (value & 0xFFFFFF) / 0xFFFFFF


def _value_noise(u: float, v: float, period: int) -> float:
    x = u * period
    y = v * period
    x0 = math.floor(x)
    y0 = math.floor(y)
    fx = x - x0
    fy = y - y0
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)
    top = _lattice(x0, y0, period) * (1.0 - fx) + _lattice(x0 + 1, y0, period) * fx
    bottom = _lattice(x0, y0 + 1, period) * (1.0 - fx) + _lattice(x0 + 1, y0 + 1, period) * fx
    return top * (1.0 - fy) + bottom * fy


def generate() -> None:
    rows = bytearray()
    heights: list[list[int]] = []
    for y in range(SIZE):
        rows.append(0)  # PNG filter: None
        height_row: list[int] = []
        for x in range(SIZE):
            u = x / SIZE
            v = y / SIZE
            # Periodic multi-scale noise gives the tile a natural aggregate grain
            # without visible seams, hard stains, or high-frequency shimmer.
            grain = (
                241.0
                + 9.0 * (_value_noise(u, v, 8) - 0.5)
                + 8.0 * (_value_noise(u, v, 32) - 0.5)
                + 7.0 * (_value_noise(u, v, 128) - 0.5)
                + 5.0 * (_lattice(x, y, SIZE) - 0.5)
            )
            value = max(0, min(255, round(grain)))
            height_row.append(value)
            rows.extend((value, value, value))
        heights.append(height_row)

    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", header)
        + _chunk(b"IDAT", zlib.compress(bytes(rows), level=9))
        + _chunk(b"IEND", b"")
    )
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes(png)
    print(f"Generated {OUTPUT} ({len(png)} bytes)")

    normal_rows = bytearray()
    strength = 8.0
    for y in range(SIZE):
        normal_rows.append(0)
        above = heights[(y - 1) % SIZE]
        below = heights[(y + 1) % SIZE]
        row = heights[y]
        for x in range(SIZE):
            left = row[(x - 1) % SIZE]
            right = row[(x + 1) % SIZE]
            nx = -(right - left) / 255.0 * strength
            ny = -(below[x] - above[x]) / 255.0 * strength
            inverse_length = 1.0 / math.sqrt(nx * nx + ny * ny + 1.0)
            red = round((nx * inverse_length * 0.5 + 0.5) * 255)
            green = round((ny * inverse_length * 0.5 + 0.5) * 255)
            blue = round((inverse_length * 0.5 + 0.5) * 255)
            normal_rows.extend((red, green, blue))

    normal_png = (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", header)
        + _chunk(b"IDAT", zlib.compress(bytes(normal_rows), level=9))
        + _chunk(b"IEND", b"")
    )
    NORMAL_OUTPUT.write_bytes(normal_png)
    print(f"Generated {NORMAL_OUTPUT} ({len(normal_png)} bytes)")


if __name__ == "__main__":
    generate()
