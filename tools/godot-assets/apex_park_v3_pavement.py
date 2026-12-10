"""Bake an asphalt aggregate/normal data atlas with Blender's image pipeline.

R: dry mineral luminance; G/B: tangent-space normal X/Y, centered at 0.5.
Wrapped features and derivatives preserve tiling. The atlas never affects grip.
Run: blender -b --python tools/godot-assets/apex_park_v3_pavement.py
"""
from pathlib import Path
import math

import bpy
import numpy as np


SIDE = 512
OUT = (
    Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot"
    / "assets/tracks/apex-park-v3-aggregate.png"
)


def smooth(lower, upper, values):
    f = np.clip((values - lower) / (upper - lower), 0.0, 1.0)
    return f * f * (3.0 - 2.0 * f)


def lattice(rng, x, y, period):
    grid = rng.random((period, period), dtype=np.float32)
    i = np.floor(x * period).astype(np.int32)
    j = np.floor(y * period).astype(np.int32)
    u = smooth(0, 1, x * period - i)
    v = smooth(0, 1, y * period - j)
    a = grid[j % period, i % period] * (1 - u) + grid[j % period, (i + 1) % period] * u
    b = grid[(j + 1) % period, i % period] * (1 - u) + grid[(j + 1) % period, (i + 1) % period] * u
    return a * (1 - v) + b * v


def stone_field(rng, x, y, period):
    jitter = rng.uniform(.14, .86, (period, period, 2))
    tints = rng.random((period, period), dtype=np.float32)
    sx, sy = x * period, y * period
    cx, cy = np.floor(sx).astype(np.int32), np.floor(sy).astype(np.int32)
    nearest = np.full(x.shape, 4.)
    second = np.full(x.shape, 4.)
    mineral = np.zeros(x.shape)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            ix, iy = cx + dx, cy + dy
            jx, jy = jitter[iy % period, ix % period].transpose(2, 0, 1)
            dist = ((sx - ix - jx) * 1.08)**2 + (sy - iy - jy)**2
            changed = dist < nearest
            second = np.where(changed, nearest, np.minimum(second, dist))
            nearest = np.minimum(nearest, dist)
            mineral = np.where(changed, tints[iy % period, ix % period], mineral)
    core = 1 - smooth(.12, .43, nearest)
    ridge = smooth(.018, .15, np.sqrt(second) - np.sqrt(nearest))
    return core * ridge, mineral


def save_data(name, path, channels):
    pixels = np.dstack((*channels, np.ones_like(channels[0])))
    image = bpy.data.images.new(name, width=SIDE, height=SIDE, alpha=False, float_buffer=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(np.asarray(np.clip(pixels, 0, 1), dtype=np.float32).reshape(-1))
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()


def main():
    rng = np.random.default_rng(744259)
    uv = np.arange(SIDE, dtype=np.float32) / SIDE
    x, y = np.meshgrid(uv, uv)
    fine = lattice(rng, x, y, 172)
    micro = lattice(rng, x, y, 239)
    grout = lattice(rng, x, y, 12)
    dust = lattice(rng, x, y, 45)
    stones, mineral = stone_field(rng, x, y, 112)
    coarse, chalk = stone_field(rng, x, y, 47)
    aggregate = (.36 + .10 * (fine-.5) + .065 * (grout-.5) +
                 stones * (.10 + .33*mineral) + coarse * (.03 + .10*chalk) +
                 .075 * dust + .055 * micro)
    heights = stones * (.49 + mineral*.13) + coarse*.23 + .20*fine + .06*dust
    gx = np.roll(heights, -1, axis=1) - np.roll(heights, 1, axis=1)
    gy = np.roll(heights, -1, axis=0) - np.roll(heights, 1, axis=0)
    nx, ny = -gx*.96, -gy*.96
    norm = np.sqrt(nx*nx + ny*ny + 1)
    save_data("APEX Dry Aggregate", OUT, (aggregate, .5 + .5*nx/norm, .5 + .5*ny/norm))

    # One repeatable linear-data map for stone pores, rolled-metal grain and
    # fine dirt. Channels are independent so they can be sampled together.
    pores = smooth(.33, .77, fine * .46 + dust * .31 + coarse * .23)
    rolled = lattice(rng, x, y, 146)
    grain = .63 * rolled + .37 * micro
    patina = dust * .32 + grout * .53 + fine * .15
    save_data("APEX Venue Surface Data", OUT.with_name("apex-park-surface-data.png"), (pores, grain, patina))
    print("Baked seamless 512 px asphalt and venue data atlases")

if __name__ == "__main__":
    main()