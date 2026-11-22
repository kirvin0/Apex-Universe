"""Bake the APEX Park visual height field from the original route and sculpted ridges."""
import json

import numpy as np

from apex_park_surfaces import OUT, noise, png


LIMIT = 1792
STEP = 8
HEIGHT_BASE = -64.0
HEIGHT_RANGE = 256.0

# Centre, length/width, height and angle. Overlapping, elongated landforms
# give the venue a continuous skyline rather than identical isolated mounds.
RIDGES = [
    (-65, 420, 180, 82, 28, -.19), (142, 484, 228, 92, 42, -.32),
    (375, 426, 225, 116, 38, -.34), (608, 292, 176, 96, 42, -.68),
    (722, -3, 125, 220, 54, .25), (570, -343, 133, 193, 43, .71),
    (313, -481, 197, 91, 36, -.31), (62, -559, 173, 103, 50, -.10),
    (-239, -513, 231, 109, 44, .29), (-584, -374, 197, 105, 40, .63),
    (-671, -96, 143, 242, 55, .12), (-585, 245, 186, 98, 39, .49),
    (-362, 391, 177, 94, 27, .15),
    (-116, 55, 88, 71, 20, .26), (57, 115, 101, 64, 15, -.32),
    (-201, -85, 96, 85, 17, -.12), (194, 26, 115, 69, 15, -.48),
    (530, 887, 398, 175, 120, -.43), (-226, 875, 335, 166, 103, .28),
    (-352, 856, 91, 82, 41, .16), (-79, 929, 82, 70, 39, -.34),
    (-940, 391, 227, 285, 81, .38), (-939, -431, 255, 277, 96, -.33),
    (-411, -967, 311, 213, 89, .22), (258, -963, 340, 192, 82, -.38),
    (942, -591, 233, 316, 89, .31), (1182, 154, 219, 409, 74, -.42),
    (1050, 1128, 393, 344, 106, -.59), (1378, 770, 267, 354, 124, -.42),
    (443, 1510, 373, 269, 127, -.27), (-218, 1452, 279, 293, 133, .29),
    (-804, 1330, 362, 241, 142, .33), (-1332, 933, 304, 350, 132, .57),
    (-1472, 279, 251, 410, 117, .19), (-1444, -489, 279, 317, 149, -.35),
    (-1130, -1113, 330, 271, 126, -.63), (-449, -1470, 431, 286, 138, .26),
    (485, -1445, 320, 263, 152, -.26), (1207, -1165, 342, 306, 137, .43),
    (1495, -515, 311, 375, 122, .57),
]


def blend(a, b, value):
    t = np.clip((value-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def run():
    route = json.loads((OUT / "apex-park.json").read_text(encoding="utf-8"))
    axis = np.arange(-LIMIT, LIMIT + STEP, STEP, dtype=np.float32)
    x, z = np.meshgrid(axis, axis)
    size = len(axis)
    broad, broken, fine = (noise(size, freq) for freq in (17, 62, 133))
    relief = -16.5 + noise(size, 14)*9.6 + noise(size, 33)*4.5 + noise(size, 72)*1.7
    for cx, cz, rx, rz, height, angle in RIDGES:
        dx, dz = x-cx, z-cz
        u = (dx*np.cos(angle)-dz*np.sin(angle))/rx
        v = (dx*np.sin(angle)+dz*np.cos(angle))/rz
        relief += height*np.exp(-2.1*((u+.12*v*v)**2+v*v))
    distance = np.empty(size*size, dtype=np.float32)
    road_height = distance.copy()
    road_min = distance.copy()
    px, pz, py = (np.array(route[key], dtype=np.float32) for key in ("px", "pz", "py"))
    for begin in range(0, distance.size, 640):
        end = min(begin+640, distance.size)
        d2 = (x.ravel()[begin:end, None]-px)**2 + (z.ravel()[begin:end, None]-pz)**2
        closest = d2.argmin(axis=1)
        d = np.sqrt(d2[np.arange(end-begin), closest])
        distance[begin:end] = d
        road_height[begin:end] = py[closest]
        road_min[begin:end] = np.min(np.where(d2 <= (d[:, None]+9.5)**2, py, np.inf), axis=1)
    distance = distance.reshape(x.shape)
    road_height = road_height.reshape(x.shape)
    road_min = road_min.reshape(x.shape)
    # The visual ground starts below the intact road and the retained verge.
    # A short grass shoulder bridges the grid to the exact track boundary.
    bank = road_height - .48 - np.maximum(0, distance-17.3)*.067
    cap = road_min - .34
    bank = np.where(distance < 27, np.minimum(bank, cap), bank)
    influence = blend(23, 84, distance)
    rolling = broad*7.2 + broken*4.9 + fine*1.4
    mountains = blend(590, 1220, np.hypot(x,z))*(broken*13.2+fine*4.8)
    height = bank*(1-influence) + (relief+rolling*blend(29,69,distance)+mountains)*influence
    packed = np.rint(np.clip((height-HEIGHT_BASE)/HEIGHT_RANGE, 0, 1)*65535).astype(np.uint16)
    png("elevation", np.stack([packed >> 8, packed & 255, np.zeros_like(packed)], axis=2))
    dz, dx = np.gradient(height, STEP)
    slope = np.hypot(dx,dz)
    maintained = (1-blend(20,46,distance))*(.65+.35*blend(-.32,.35,broad))
    soil = blend(.13,.52,broad*.55+broken*.44+fine*.22)*blend(19,47,distance)
    rock = blend(.22,.68,slope+broken*.29)*blend(41,95,distance)
    png("terrain-cover", np.stack([maintained, soil, rock], axis=2)*255)
    # Macro colour zones follow the continuous terrain rather than using
    # randomly tinted individual tiles. The protected road corridor stays
    # free of the woodland mask; all physical height samples remain intact.
    woodland = np.clip((broad*.61+broken*.83
                        +np.sin(x*.009+z*.003)*.085
                        +np.sin(z*.014-x*.004)*.045+.095)*3.4,0,1)
    woodland *= blend(43,105,distance)*(1-rock*.45)
    meadow = np.clip((broad*.37+broken*.27
                      +np.sin(x*.006-z*.008)*.11+.035)*2.8,0,1)
    meadow *= (1-woodland*.74)*blend(19,64,distance)
    stone = np.clip(rock*.83+blend(65,165,height)*slope*.58,0,1)
    png("biomes", np.stack([woodland,meadow,stone],axis=2)*255)
    print(f"Baked {size} x {size} APEX Park elevation samples")


if __name__ == "__main__":
    run()
