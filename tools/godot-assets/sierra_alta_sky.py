"""Build Sierra Alta's seamless alpine cloud mask with Blender.

Run Blender --background --python tools/godot-assets/sierra_alta_sky.py.
The RG channels encode cloud coverage and lighting for Godot's shared sky
shader. Set APEX_SKY_OUTPUT to choose a custom cloud-mask output path.
"""
from pathlib import Path
import os

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUTPUT = ROOT / "games/apex-grand-prix-godot/assets/tracks/sierra-alta-cloud-mask.png"
OUTPUT = Path(os.environ.get("APEX_SKY_OUTPUT", str(DEFAULT_OUTPUT)))
STONE_OUTPUT = ROOT / "games/apex-grand-prix-godot/assets/tracks/sierra-alta-stone-grain.png"
WIDTH, HEIGHT = 1024, 512


def smooth(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smooth_noise(width: int, height: int, cells_x: int, cells_y: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    field = rng.random((cells_y, cells_x), dtype=np.float32)
    x = np.arange(width, dtype=np.float32) * (cells_x / width)
    y = np.arange(height, dtype=np.float32) * (cells_y / height)
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    tx = x - x0
    ty = y - y0
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    xx0 = x0 % cells_x
    xx1 = (x0 + 1) % cells_x
    yy0 = y0 % cells_y
    yy1 = (y0 + 1) % cells_y
    a = field[yy0[:, None], xx0[None, :]]
    b = field[yy0[:, None], xx1[None, :]]
    c = field[yy1[:, None], xx0[None, :]]
    d = field[yy1[:, None], xx1[None, :]]
    top = a * (1.0 - tx[None, :]) + b * tx[None, :]
    bottom = c * (1.0 - tx[None, :]) + d * tx[None, :]
    return top * (1.0 - ty[:, None]) + bottom * ty[:, None]


def main() -> None:
    # Broad, broken cumulus with medium-scale ragged edges; all noise fields
    # wrap at the azimuth seam, and coverage falls off toward the sky poles.
    broad = smooth_noise(WIDTH, HEIGHT, 7, 4, 521)
    medium = smooth_noise(WIDTH, HEIGHT, 15, 8, 864)
    small = smooth_noise(WIDTH, HEIGHT, 31, 16, 1109)
    fine = smooth_noise(WIDTH, HEIGHT, 63, 32, 2477)
    warp = smooth_noise(WIDTH, HEIGHT, 5, 3, 3803)
    field = 0.37 * broad + 0.34 * medium + 0.20 * small + 0.09 * fine
    field = np.clip(field + (warp - 0.5) * 0.105, 0.0, 1.0)

    v = np.linspace(0.0, 1.0, HEIGHT, dtype=np.float32)[:, None]
    latitude = np.broadcast_to(v, (HEIGHT, WIDTH))
    horizon_clouds = smooth(0.16, 0.32, latitude) * (1.0 - smooth(0.56, 0.74, latitude))
    high_wisps = smooth(0.13, 0.26, latitude) * (1.0 - smooth(0.44, 0.60, latitude))
    mask = smooth(0.43, 0.635, field) * horizon_clouds
    wisps = smooth(0.67, 0.86, 0.53 * medium + 0.47 * fine) * high_wisps * 0.20
    coverage = np.clip(mask * 0.96 + wisps, 0.0, 0.94)
    brightness = np.clip(0.22 + 0.40 * medium + 0.30 * fine + 0.08 * broad, 0.0, 1.0)
    # The existing sky shader reads R as cloud opacity and G as soft lighting.
    rgba = np.stack((coverage, brightness, np.zeros_like(coverage), np.ones_like(coverage)), axis=2).astype(np.float32)
    image = bpy.data.images.new("Sierra Alta / alpine cloud cover", WIDTH, HEIGHT, alpha=False, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    # Blender image pixels start at the lower-left; flip the top-down mask.
    image.pixels.foreach_set(np.flipud(rgba).reshape(-1))
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    image.filepath_raw = str(OUTPUT)
    image.file_format = "PNG"
    image.save()
    print("SIERRA ALTA CLOUD MASK", OUTPUT, WIDTH, HEIGHT, "cloud coverage", round(float(coverage.mean()), 3), flush=True)

    # A separate, tileable stone-frequency texture keeps rock shader detail
    # independent from the APEX Park pavement map. Broad mineral variation is
    # paired with small fractured grain, with no directional seams.
    size = 512
    broad = smooth_noise(size, size, 6, 6, 6311)
    medium = smooth_noise(size, size, 15, 15, 7109)
    fine = smooth_noise(size, size, 39, 39, 8123)
    micro = np.random.default_rng(9209).random((size, size), dtype=np.float32)
    stone = np.clip(.5 + (broad-.5)*.46 + (medium-.5)*.34 + (fine-.5)*.19 + (micro-.5)*.08, 0.0, 1.0)
    rgba = np.stack((stone, stone, stone, np.ones_like(stone)), axis=2).astype(np.float32)
    grain = bpy.data.images.new("Sierra Alta / weathered stone grain", size, size, alpha=False, float_buffer=True)
    grain.colorspace_settings.name = "Non-Color"
    grain.pixels.foreach_set(np.flipud(rgba).reshape(-1))
    grain.filepath_raw = str(STONE_OUTPUT)
    grain.file_format = "PNG"
    grain.save()
    print("SIERRA ALTA STONE GRAIN", STONE_OUTPUT, size, size, flush=True)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    main()
