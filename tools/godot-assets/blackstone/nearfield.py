"""Directional colour return around freight rows and drive-through halls.

The 4 m terrain bake sweeps sixteen sectors and treats solid industrial
occluders as concrete. This 1 m residual only replaces the neutral wall term.
No second set of roads, collision boxes or dynamic lights is exported.
"""
from pathlib import Path
import json
import math
import numpy as np
import zstandard as zstd

PROJECT = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot"
ROOT = PROJECT / "assets/blackstone"
# Intermodal and warehouse dimensions / coatings in foundry.py.
FINISH = {"FreightRed": "ad3927", "FreightIvory": "e3e1d6",
          "FreightBlue": "2b577b", "FreightTeal": "266268"}
HALL = {"JetBay": (29.5, 27.5), "BlueHall": (15.5, 27.)}
SUN = np.array([.690841, .644220], dtype="f")
# Atlas origin table 128 x 128. Each 32 m patch has a one-sample apron
# on every side. The second plane is the incoming direction, local datum
# and fraction of open sky lost at the two ends of a covered hall.
ATLAS = 1024
TILE = 32
PAD = TILE + 2
BEARINGS = 24
REACH = 11.
RAYS = np.linspace(.0, math.tau, BEARINGS, endpoint=False, dtype="f") + math.pi / BEARINGS
U = np.cos(RAYS)[None, None]
V = np.sin(RAYS)[None, None]


def local_axes(x, z, item):
    px, _, pz, yaw, _ = item
    co, si = math.cos(yaw), math.sin(yaw)
    return (x - px) * co + (z - pz) * si, (z - pz) * co - (x - px) * si


def walls(boxes, x, z, floor):
    # Intersect 24 rays with *oriented* vertical panels. Stop at the first
    # row. Upper crates in the same footprint contribute by projected area.
    # No colour leaking through a stack from the far side of the depot.
    shape = x.shape + (BEARINGS,)
    hit = np.full(shape, REACH, "f")
    solid = np.zeros(shape, "f")
    light = np.zeros(shape + (3,), "f")
    inside = np.zeros_like(floor, bool)
    for name, item in boxes:
        _, y, _, yaw, tint = item
        a, b = local_axes(x, z, item)
        band = (abs(a) < 1.195) & (abs(b) < 6.02)
        inside |= band & (np.abs(y - floor) < 1.35)
        co, si = math.cos(yaw), math.sin(yaw)
        dx, dz = U * co + V * si, V * co - U * si
        ix, iz = 1. / np.where(abs(dx) < 1e-6, 1e-6, dx), 1. / np.where(abs(dz) < 1e-6, 1e-6, dz)
        tx, tz = -a[..., None] * ix, -b[..., None] * iz
        r, s = 1.195 * abs(ix), 6.02 * abs(iz)
        lo_x, lo_z = tx - r, tz - s
        enter = np.maximum(lo_x, lo_z)
        leave = np.minimum(tx + r, tz + s)
        use = (enter > .0) & (enter < REACH) & (enter < leave)
        if not np.any(use):
            continue
        front = use & (enter < hit - .2)
        hit[front] = enter[front]
        light[front] = 0.
        solid[front] = 0.
        use &= abs(enter - hit) < .20
        # Integrate the visible arc above the driver's waist. The panel
        # itself receives direct sun in proportion to its incident angle.
        h = np.maximum(.0, y - floor[..., None] - .83)
        top = np.maximum(.0, y + 2.56 - floor[..., None] - .83)
        theta = np.arctan2(top, hit) - np.arctan2(h, hit)
        projected = np.maximum(.0, theta) * (2. / math.pi) * (1. - (hit / REACH)**2)**2
        w = np.where(use, projected, .0)
        nx = -np.sign(dx) * (SUN[0] * co + SUN[1] * si)
        nz = -np.sign(dz) * (SUN[1] * co - SUN[0] * si)
        incident = np.maximum(.0, np.where(lo_x > lo_z, nx, nz))
        pigment = (np.array(list(bytes.fromhex(FINISH[name])), dtype="f") / 255. * tint)**2.2
        # Replace the achromatic wall in the low-frequency irradiance,
        # preserving the existing terrain/sky response outside this arc.
        difference = pigment - np.float32([.243, .241, .233])
        light += (w * (.32 + .85 * incident))[..., None] * difference
        solid += w
    colour = light.mean(axis=2)
    centre = np.stack([(solid * U).sum(axis=2), (solid * V).sum(axis=2)], axis=-1)
    centre /= np.maximum(solid.sum(axis=2, keepdims=True), .001)
    colour[inside], centre[inside] = .0, .0
    return colour, centre


def patch(index, nearby, height):
    x0, z0 = index
    z, x = np.mgrid[-1:TILE + 1, -1:TILE + 1].astype("f")
    x += x0 * TILE
    z += z0 * TILE
    floor = height[z.astype(int) + 2048, x.astype(int) + 2048]
    crates = [(k, v) for k, v in nearby if k in FINISH]
    colour, centre = walls(crates, x, z, floor)
    covered = np.zeros_like(x)
    for name, item in nearby:
        if name not in HALL:
            continue
        w, d = HALL[name]
        a, b = local_axes(x, z, item)
        # Fraction of a 9.6 x 6.5 m entrance visible to a ground-level
        # receiver. Keep the low bounce from the roof strips in the centre.
        edge = np.clip(np.minimum(w - abs(a), d - abs(b)) + .2, 0., 1.)
        door = np.clip(1. - np.maximum(0., abs(a) - 3.) / 6., 0., 1.)
        aperture = door / (1. + ((d - abs(b)) / 5.)**2)
        covered = np.maximum(covered, edge * (1. - .86 * aperture))
    return np.dstack((np.clip(colour, -.19, .19), np.ones_like(x))), np.dstack((centre, floor, covered))


def bake():
    levels = json.loads((PROJECT / "data/blackstone_sites.json").read_text("utf8"))
    terrain = zstd.ZstdDecompressor().decompress((ROOT / "altitude.bsv").read_bytes(), 4096**2 * 4)
    height = np.frombuffer(terrain, "<f4").reshape(4096, 4096)
    nearby = {}
    for kind in (*FINISH, *HALL):
        for record in levels[kind]:
            x, _, z, _, _ = record
            span = 19. if kind in FINISH else 2. + math.hypot(*HALL[kind])
            for i in range(math.floor((x - span) / TILE), math.floor((x + span) / TILE) + 1):
                for j in range(math.floor((z - span) / TILE), math.floor((z + span) / TILE) + 1):
                    nearby.setdefault((i, j), []).append((kind, record))
    atlas = np.zeros((ATLAS, ATLAS, 4), dtype=np.uint8)
    tiles = 0
    for index, group in sorted(nearby.items()):
        c, m = patch(index, group, height)
        if np.max(abs(c[..., :3])) < .001 and not m[..., 3].any():
            continue
        tx, tz = tiles % 30, tiles // 30
        assert tz < 13, "Repack transport atlas before adding new districts"
        origin = 128 + tz * PAD * 2
        x = tx * PAD
        atlas[index[1] + 64, index[0] + 64] = tx, tz, 0, 255
        first = atlas[origin:origin+PAD, x:x+PAD]
        first[..., :3] = np.rint(c[..., :3] * 640. + 128.)
        first[..., 3] = np.rint(np.clip(m[..., 2] * 4., 0., 255.))
        second = atlas[origin+PAD:origin+2*PAD, x:x+PAD]
        second[..., :2] = np.rint(m[..., :2] * 127. + 128.)
        second[..., 2] = np.rint(m[..., 3] * 255.)
        tiles += 1
    packed = zstd.ZstdCompressor(level=10).compress(atlas.tobytes())
    (ROOT / 'nearfield.bsv').write_bytes(packed)
    print(f'{tiles} pages, {len(packed)} bytes, max transport {np.max(atlas[128:,:,0])}')


if __name__ == "__main__":
    bake()