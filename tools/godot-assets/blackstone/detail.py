"""Build the periodic scalar fields sampled by the Blackstone ground shaders.

Run from anywhere with Python 3, numpy, scipy and zstandard. There are no
photographic inputs. Frequencies are integers on a torus, so edges join.
"""
from pathlib import Path
import numpy as np
from scipy import ndimage
import zstandard as zstd

DEST = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot/assets/blackstone"
N = 1024
Y, X = np.mgrid[0:N, 0:N].astype("f") / N
RNG = np.random.default_rng(3499)


def noise(scale):
    samples = RNG.standard_normal((scale, scale)).astype("f")
    return ndimage.map_coordinates(samples, (Y*scale, X*scale), mode="grid-wrap", order=3)


def voronoi(scale, x=X, y=Y):
    dx, dy = RNG.random((2, scale, scale)).astype("f")*.90+.05
    ix, iy = np.floor(x * scale).astype(int), np.floor(y * scale).astype(int)
    a = b = np.full_like(x, 20)
    for i in [-1, 0, 1]:
        for j in [-1, 0, 1]:
            u, v = (ix+i) % scale, (iy+j) % scale
            dist = ((x*scale - ix - i - dx[v, u])**2 + (y*scale - iy - j - dy[v, u])**2).astype("f")
            b = np.minimum(b, np.maximum(a, dist))
            a = np.minimum(a, dist)
    return np.sqrt(a), np.sqrt(b) - np.sqrt(a)


def save(name, *channels):
    data = (np.clip(np.stack(channels, axis=-1), 0, 1)*255+.5).astype("u1")
    path = DEST / (name+".bsv")
    path.write_bytes(zstd.ZstdCompressor(level=14).compress(data.tobytes()))
    print(path.name, path.stat().st_size)


def main():
    DEST.mkdir(parents=True, exist_ok=True)
    grain = RNG.standard_normal((N, N)).astype("f")
    b = [noise(2**i) for i in range(2, 10)]
    coarse = sum(v/(i+2)**.63 for i, v in enumerate(b))
    fine = sum(b[4:])*.1+grain*.08
    # Varied crest spacing, small crescent intersections and gritty lee slopes.
    wav = (Y*24+3*X)*np.pi*2 + b[0]*2.05 + b[1]*.83 + b[2]*.74 + b[4]*.16
    ripple = .35+.16*np.sin(wav)+.14*np.sin(wav+.7*np.sin(wav))+.13*b[1]+fine*.22
    stones, cracks = voronoi(38, X+b[4]*.0017, Y+b[5]*.001)
    gravel = .31+np.clip((.65-stones)*1.8, 0, 1)*np.clip(cracks*3, 0, 1)*.52+fine*.45
    _, faults = voronoi(7, X+coarse*.021, Y+noise(17)*.014+b[4]*.003)
    tar = np.clip(1.-faults*26., 0, 1)*np.clip(.19+.55*b[0]+b[3]*.28, 0, 1)
    save("strata", .5+coarse*.18, ripple, gravel, tar)
    _, splits = voronoi(16, X+b[2]*.004, Y+b[3]*.002)
    soil = .5+.17*b[1]+.31*fine-.25*np.exp(-splits*13)
    stone, gaps = voronoi(110)
    grit = np.clip(.45-stone, 0, 1)*np.clip(gaps*5, 0, 1)
    save("grains", .5+.15*grain, .47+fine*.51+grit*.45, soil, .47+.1*b[3]+fine*.67)


if __name__ == "__main__":
    main()
