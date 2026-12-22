"""Bake linear material planes for the Blackstone roadside kits.

Periodic FBM, formwork and wood grain adapted from Cinematic City Blender
(source/lib/textures.py, Prithvi-Web/cinematic-city-blender). See
CINEMATIC_CITY_LICENSE.txt for the MIT notice. No runtime Python/Blender.
Channels store tone, relief, dirt and a soft, multiscale wear mask.
"""
from pathlib import Path
import zlib
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets/blackstone"
F32 = np.float32
SIZE = 512
def rng(s): return np.random.default_rng(zlib.crc32(str(s).encode()))
def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return (t * t * (3 - 2 * t)).astype(F32)
def mix(a, b, t): return a + (b - a) * t
def fbm(n, seed, beta=2.0, lo=1, hi=None, ax=1.0, ay=1.0):
    """Spectral noise, zero mean, unit std. Power ~ f^-beta between lo and hi cycles per tile. ax > 1 stretches along x."""
    w = np.fft.rfft2(rng(seed).standard_normal((n, n), dtype=F32))
    fx = np.fft.rfftfreq(n, 1 / n)[None] * ax; fy = np.fft.fftfreq(n, 1 / n)[:, None] * ay
    f = np.sqrt(fx * fx + fy * fy); hi = n / 2 if hi is None else hi
    a = np.where(f > 0, np.maximum(f, .5) ** (-beta / 2), 0) * np.exp(-(lo * .6 / np.maximum(f, 1e-6)) ** 4) * np.exp(-(f / hi) ** 2)
    x = np.fft.irfft2((w * a).astype(np.complex64), s=(n, n)).astype(F32)
    return (x - x.mean()) / (x.std() + 1e-9)

def grid(n, tile):
    a = ((np.arange(n, dtype=F32) + .5) * (tile / n)).astype(F32); return np.broadcast_to(a[None], (n, n)), np.broadcast_to(a[:, None], (n, n))

def sheet(name, tone, height, grime):
    wear = .5 + fbm(SIZE, name, 1.8, 3, 80) * .17
    data = np.stack((tone, height, grime, wear), axis=2)
    (OUT / ("yard_" + name + ".bsv")).write_bytes(np.clip(data*255+.5, 0, 255).astype("u1").tobytes())


def formwork(n=SIZE):
    x, y = grid(n, 3.)
    boards = (x / .15).astype(int) % 20
    lines = sstep(.070, .075, np.abs(x % .15 - .075))
    grain = fbm(n, "cast", 1.3, 36, ax=.065)
    pores = sstep(1.7, 2.65, fbm(n, "void", .45, 50))
    clouds = fbm(n, "c1", 2.2, 1, 120)
    grain = grain*.029 + rng("boards").normal(0, .036, 20)[boards]
    aggregate = .045*fbm(n, "mix", 1.4, 10)
    sheet("cast", .55+clouds*.075+aggregate+grain-pores*.27-lines*.105,
          .61+grain+aggregate-lines*.15-pores*.37, pores*.8+sstep(.35,2.4, clouds)*.65)


def timber(n=SIZE):
    x, y = grid(n, 2.4)
    r = rng("wood")
    p = (x / .15).astype(int) % 16
    yy = (y + r.random(16)[p]*2.4) % 2.4
    grain = fbm(n, "o1", 1.5, 40, ax=.05)
    grain = grain[(np.arange(n)[:,None] + r.integers(0,n,16)[p])%n, np.arange(n)[None]]
    joint = np.minimum(x%.15,.15-x%.15)
    gap = 1-sstep(.001, .007, np.minimum(joint,np.minimum(yy,2.4-yy)))
    knots = sstep(1.7,2.4,fbm(n, "knots", 2.3, 9, 20, ax=.6))
    sheet("wood", .54+r.normal(0,.09,16)[p]+grain*.07-gap*.38-knots*.22,
          .55+joint*1.8+grain*.035-gap*.53-knots*.13, gap*.86+knots*.5+.14)


def steel(n=SIZE):
    dots = fbm(n,"z1",.9,100)
    dents = fbm(n,"z2",2.3,1,18)
    scars = sstep(1.65,2.7,fbm(n,"scratches",1.3,62,ax=5))
    oxide = sstep(.9,2.5,fbm(n,"oxide",1.86,3,200)+dots*.22)
    sheet("alloy", .49+.042*dots+.044*dents-.1*oxide+scars*.17,
          .55+.063*dents+.03*dots-.18*scars+.09*oxide,oxide)


if __name__ == "__main__":
    formwork()
    timber()
    steel()
