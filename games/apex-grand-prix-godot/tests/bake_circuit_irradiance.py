"""Convolve the existing car-height sector panoramas for the body paint.

Run after tests/bake_venue_reflections.gd, not when loading a circuit.
Requires Pillow and NumPy only on the artist's machine. The game loads
the small coefficients, never the source pixels, from the CPU.
"""
from pathlib import Path
import math
import json
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PANORAMAS = ROOT / "assets" / "reflections"
OUTPUT = PANORAMAS / "body-irradiance.json"
CELL = (256, 128)
SCALE = 4


def decode(rgb):
    # Filmic 5.8, as used to bake the current display-referred cubemaps.
    # Limit clipped JPEG highlights, especially the hard solar disk: the
    # analytic sun is already a separate light. Don't add it a second time.
    v = np.where(rgb < .04045, rgb / 12.92, ((rgb + .055) / 1.055) ** 2.4)
    w = 5.8
    white = (w * (.88*w+.06)+.002) / (w*(.88*w+.6)+.06) - 1./30.
    y = white * v + 1./30.
    a, b, c = .88*(1-y), .06-.6*y, .002-.06*y
    radiance = (np.sqrt(np.maximum(0., b*b-4*a*c)) - b) / (2*a)
    luma = radiance @ np.array([.2126, .7152, .0722])
    return radiance / (1. + np.maximum(0., luma-1.08)[..., None] * .644)


def convolution():
    u, v = np.meshgrid((np.arange(CELL[0])+.5)/CELL[0], (np.arange(CELL[1])+.5)/CELL[1])
    phi, theta = (u-.5)*math.tau, v*math.pi
    x, y, z = np.cos(phi)*np.sin(theta), np.cos(theta), np.sin(phi)*np.sin(theta)
    # Real spherical harmonics through l=2. Include normalizations for both
    # projection and evaluation, with the cosine convolution divided by pi.
    weight = np.sin(theta)
    weight /= weight.sum()
    terms = [np.ones_like(x), 2*x, 2*y, 2*z,
             3.75*x*y, 3.75*y*z, 3.75*z*x, .9375*(x*x-z*z), .3125*(3*y*y-1)]
    kernel = (np.array(terms)*weight).reshape(9, -1)
    assert np.abs(kernel.sum(axis=1)-np.eye(9)[0]).max() < .00004
    return kernel


def bake():
    kernel = convolution()
    result = {}
    for track in ("apex-park", "sierra-alta", "port-aurora", "drag-strip"):
        with Image.open(PANORAMAS / (track+"-sectors.jpg")) as image:
            assert image.size == (4096, 2048)
            # Box average in linear light. The four by four cells are never
            # filtered across a seam. Pixel direction matches projected_cell.
            atlas = np.asarray(image.convert("RGB"))
        coefs = []
        for i in range(16):
            sx, sy = i % 4 * 1024, i // 4 * 512
            c = decode(atlas[sy:sy+512, sx:sx+1024].astype(np.float64) / 255.)
            c = c.reshape(CELL[1], SCALE, CELL[0], SCALE, 3).mean(axis=(1,3))
            diffuse = kernel @ c.reshape(-1, 3)
            assert np.isfinite(diffuse).all()
            coefs.append(diffuse.round(6).ravel().tolist())
        result[track] = coefs
    return result


if __name__ == "__main__":
    data = bake()
    records = []
    for name, cells in data.items():
        lines = ",\n".join("    "+json.dumps(row,separators=(",",":")) for row in cells)
        records.append('  "' + name + '": [\n' + lines + '\n  ]')
    OUTPUT.write_text("{\n" + ",\n".join(records) + "\n}\n", encoding="utf-8", newline="\n")
