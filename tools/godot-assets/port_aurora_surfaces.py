"""Generate small seamless harbour asphalt and quay aggregate maps.

Run with the system Python: python tools/godot-assets/port_aurora_surfaces.py
Only stdlib modules are used so this remains reproducible on build machines.
"""
from __future__ import annotations

import math
import random
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "games/apex-grand-prix-godot/assets/tracks"
SIZE = 512


def periodic_noise(width: int, height: int, cells: int, seed: int) -> list[float]:
    rng = random.Random(seed)
    grid = [[rng.random() for _ in range(cells)] for _ in range(cells)]
    result: list[float] = []
    for y in range(height):
        gy = y * cells / height
        iy = math.floor(gy) % cells
        fy = gy - math.floor(gy)
        fy = fy * fy * (3.0 - 2.0 * fy)
        for x in range(width):
            gx = x * cells / width
            ix = math.floor(gx) % cells
            fx = gx - math.floor(gx)
            fx = fx * fx * (3.0 - 2.0 * fx)
            a = grid[iy][ix]
            b = grid[iy][(ix + 1) % cells]
            c = grid[(iy + 1) % cells][ix]
            d = grid[(iy + 1) % cells][(ix + 1) % cells]
            result.append((a + (b-a)*fx)*(1.0-fy) + (c + (d-c)*fx)*fy)
    return result


def png(path: Path, width: int, height: int, channels: int, pixels: bytes) -> None:
    color_type = {1: 0, 3: 2}[channels]
    raw = b"".join(b"\0" + pixels[y*width*channels:(y+1)*width*channels] for y in range(height))

    def chunk(name: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def main() -> None:
    layers = [periodic_noise(SIZE, SIZE, cells, 1801 + cells) for cells in (4, 17, 61, 193)]
    aggregate = bytearray(SIZE * SIZE)
    normal = bytearray(SIZE * SIZE * 3)
    water_normal = bytearray(SIZE * SIZE * 3)
    concrete = bytearray(SIZE * SIZE)
    asphalt_height = [0.0] * (SIZE * SIZE)
    water_height = [0.0] * (SIZE * SIZE)
    for i in range(SIZE * SIZE):
        coarse, mid, fine, grain = (layer[i] for layer in layers)
        x, y = i % SIZE, i // SIZE
        micro = math.sin(2.0*math.pi*(x*83.0 + y*17.0)/SIZE) * math.sin(2.0*math.pi*(y*71.0 - x*11.0)/SIZE)
        asphalt_height[i] = 0.50 + (coarse-.5)*.24 + (mid-.5)*.20 + (fine-.5)*.14 + (grain-.5)*.08 + micro*.016
        phase_a = 2.0*math.pi*(x*3.0+y*11.0)/SIZE
        phase_b = 2.0*math.pi*(x*8.0-y*5.0)/SIZE
        phase_c = 2.0*math.pi*(x*19.0+y*7.0)/SIZE
        water_height[i] = 0.5 + math.sin(phase_a)*.105 + math.sin(phase_b)*.055 + math.sin(phase_c)*.018
        aggregate[i] = max(0, min(255, round(255*(.28 + (asphalt_height[i]-.5)*.53))))
        concrete[i] = max(0, min(255, round(255*(.28 + (coarse-.5)*.22 + (fine-.5)*.13 + (grain-.5)*.05))))
    for y in range(SIZE):
        for x in range(SIZE):
            i = y*SIZE+x
            left = asphalt_height[y*SIZE+(x-1)%SIZE]
            right = asphalt_height[y*SIZE+(x+1)%SIZE]
            up = asphalt_height[((y-1)%SIZE)*SIZE+x]
            down = asphalt_height[((y+1)%SIZE)*SIZE+x]
            nx = -(right-left)*2.4
            ny = -(down-up)*2.4
            inv = 1.0 / math.sqrt(nx*nx + ny*ny + 1.0)
            normal[i*3] = round((nx*inv*.5+.5)*255)
            normal[i*3+1] = round((ny*inv*.5+.5)*255)
            normal[i*3+2] = round((inv*.5+.5)*255)
            wl = water_height[y*SIZE+(x-1)%SIZE]
            wr = water_height[y*SIZE+(x+1)%SIZE]
            wu = water_height[((y-1)%SIZE)*SIZE+x]
            wd = water_height[((y+1)%SIZE)*SIZE+x]
            wnx = -(wr-wl)*5.2
            wnz = -(wd-wu)*5.2
            winv = 1.0 / math.sqrt(wnx*wnx + wnz*wnz + 1.0)
            water_normal[i*3] = round((wnx*winv*.5+.5)*255)
            water_normal[i*3+1] = round((wnz*winv*.5+.5)*255)
            water_normal[i*3+2] = round((winv*.5+.5)*255)
    png(OUT / "port-aurora-asphalt-aggregate.png", SIZE, SIZE, 1, bytes(aggregate))
    png(OUT / "port-aurora-asphalt-normal.png", SIZE, SIZE, 3, bytes(normal))
    png(OUT / "port-aurora-water-normal.png", SIZE, SIZE, 3, bytes(water_normal))
    png(OUT / "port-aurora-concrete-grain.png", SIZE, SIZE, 1, bytes(concrete))
    print("Wrote seamless Port Aurora surface maps:", OUT)


if __name__ == "__main__":
    main()
