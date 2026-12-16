"""04/A. Tempest X. Surface stations in mm relative to the original wheel rig."""

from math import sin, cos, pi, tau, sqrt
from functools import lru_cache
from mathutils import Quaternion
from veloce_form import (
    V,
    X,
    Y,
    Z,
    SIDES,
    PIGMENTS,
    grid,
    plate,
    pipe,
    lathe,
    rounded,
    rod,
    arc,
    ring,
    screw,
)
from nord_coachwork import badge

PIGMENTS.update(
    Sun="ffb30a",
    Ivory="fff4da",
    Ruby="7d0713",
    Lock="ffc122",
    BrakeL="e3b557",
    BrakeR="e3b557",
    Bay="40434a",
    Intake="0a0a0c",
)

# station, outer half breadth, arch peak, inner crown, screen edge, pearl stripe half breadth
SECTIONS = [
    (-2280, 958, 805, 764, 739, 142),
    (-2120, 996, 829, 793, 740, 143),
    (-1710, 1020, 840, 802, 739, 145),
    (-1530, 1029, 841, 788, 736, 145),
    (-1275, 1030, 837, 772, 733, 145),
    (-1010, 1017, 817, 764, 725, 145),
    (-845, 991, 784, 758, 718, 145),
    (-400, 963, 754, 750, 715, 145),
    (0, 946, 722, 741, 712, 144),
    (530, 948, 707, 731, 711, 144),
    (845, 968, 758, 722, 710, 142),
    (1030, 998, 793, 699, 680, 138),
    (1275, 1018, 820, 654, 627, 131),
    (1460, 1010, 793, 610, 585, 121),
    (1650, 986, 720, 554, 536, 109),
    (1880, 953, 619, 482, 493, 97),
    (2140, 910, 487, 403, 476, 87),
    (2245, 880, 423, 373, 462, 83),
    (2280, 860, 400, 365, 454, 81),
]


def slope(prev, middle, nxt, col):
    # Shape preserving cubic slopes allow the reflections to cross stations.
    d0, d1 = middle[0] - prev[0], nxt[0] - middle[0]
    a, b = (middle[col] - prev[col]) / d0, (nxt[col] - middle[col]) / d1
    if a * b <= 0:
        return 0
    return 3 * (d0 + d1) / ((2 * d1 + d0) / a + (2 * d0 + d1) / b)


SLOPES = [
    [
        slope(SECTIONS[i - 1], row, SECTIONS[i + 1], j)
        if 0 < i < len(SECTIONS) - 1
        else (row[j] - SECTIONS[i + step][j]) / (row[0] - SECTIONS[i + step][0])
        for j in range(1, 6)
    ]
    for i, row in enumerate(SECTIONS)
    for step in (1 if i == 0 else -1,)
]


@lru_cache(maxsize=4096)
def sample(z):
    for i, (a, b) in enumerate(zip(SECTIONS, SECTIONS[1:])):
        if z <= b[0]:
            dz = b[0] - a[0]
            t = max(0, (z - a[0]) / dz)
            f = t * t * (3 - 2 * t)
            return tuple(
                x + (y - x) * f + dz * t * (1 - t) * ((1 - t) * m - t * n)
                for x, y, m, n in zip(a[1:], b[1:], SLOPES[i], SLOPES[i + 1])
            )
    return SECTIONS[-1][1:]


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def arch(z):
    d = abs(abs(z) - 1275)
    if d > 396:
        return 119 if z < 0 else 114
    return 360 + sqrt(max(0, 396**2 - d * d))


def rail(s, z):
    w, y, _, _, _ = sample(z)
    return V((s * w, y - 36, z))


@lru_cache(maxsize=4096)
def profile(z):
    w, h, c, m, b = sample(z)
    crown = ease((z - 770) / 325) * ease((2280 - z) / 830)
    # Continuous radius from the hood centre, past the fender peak to
    # a vertical tangent at the belt. The internal vents use the same edges.
    return [
        V((0, c + 4)),
        V((b, c + 3)),
        V((m * 0.635, c + 1)),
        V((m * 0.745, c + 4)),
        V((m * (0.99 - 0.118 * crown), c + 7 + (h - c) * 0.88 * crown)),
        V((m + 0.445 * (w - m), h - 5)),
        V((m + 0.682 * (w - m), h)),
        V((w - 30, h - 5)),
        V((w - 7, h - 18)),
        V((w, h - 36)),
    ]


def upper(s, z):
    return profile(z)


def curve(pts, j, t):
    a, b = pts[j : j + 2]
    d = (b - a).length
    m = V((1, 0)) if j == 0 else ((a - pts[j - 1]).normalized() + (b - a).normalized()).normalized()
    n = (
        V((-0.036, -1)).normalized()
        if j == len(pts) - 2
        else ((b - a).normalized() + (pts[j + 2] - b).normalized()).normalized()
    )
    return a + (b - a) * (t * t * (3 - 2 * t)) + ((1 - t) * m - t * n) * (d * t * (1 - t))


def deck(s, z, j, t):
    x, h = curve(profile(z), j, t)
    return V((s * x, h, z))


def skin(s, z, h, offset=0):
    a = rail(s, z)
    depth = max(0, a.y - h)
    waist = ease((z + 400) / 240) * ease((880 - z) / 250)
    radius = depth * (0.036 + 0.056 * ease(depth / 246))
    # Broad shoulder and a tighter return from the shoulder to the sill.
    radius += waist * 6 * ease(depth / 252) * ease((610 - depth) / 246)
    return V((s * (abs(a.x) + offset - radius), h, z))


def panel_grid(name, group, rows, normal, flip):
    ob = grid(name, group, 6, rows, flip=flip)
    # The stripe, deck and lacquer have separate materials but must carry
    # the exact same derivative on both sides of their shared boundary.
    ob.data.normals_split_custom_set_from_vertices([(v.x, -v.z, v.y) for v in normal])
    return ob


def fixed_skin(s):
    # Build each patch with its own aperture, without any overlapping paint
    # behind the intake. Sample both lips and wheel wells at the same stations.
    zs = sorted(
        set(
            round(z, 3)
            for z in (
                [v[0] for v in SECTIONS]
                + [i * 22 for i in range(-103, 104)]
                + [s0 * 1275 + 396 * cos(i * pi / 64) for i in range(65) for s0 in SIDES]
                + [-2090, -1640, -855, -890, -376, -320, 796, 938, 1468]
            )
        )
    )
    bounds = (-2280, -2090, -855, 845, 938, 1468, 2280)
    for lo, hi in zip(bounds, bounds[1:]):
        line = [z for z in zs if lo <= z <= hi]
        for j, count in enumerate((2, 4, 3, 7, 6, 4, 4, 5, 5)):
            if (lo == -855 and j < 4) or (lo == -2090 and j < 3) or (lo == 938 and j == 4):
                continue
            normals = []
            rows = []
            for z in line:
                row = []
                for k in range(count + 1):
                    t = k / count
                    p = deck(s, z, j, t)
                    row.append(p)
                    du = deck(s, z, j, t + 0.001) - deck(s, z, j, t - 0.001)
                    dv = deck(s, min(2280, z + 1), j, t) - deck(s, max(-2280, z - 1), j, t)
                    normals.append(s * dv.cross(du).normalized())
                rows.append(row)
            panel_grid("Sculpted aluminium", "Ivory" if j == 0 else "Sun", rows, normals, s > 0)

    # A true louvred extractor, inset between two longitudinal ridges.
    def mouth(z, t, offset):
        return deck(s, z, 4, t) + Y * offset

    for h in (938, 1468):
        grid(
            "Extractor return",
            "Vanes",
            9,
            [[mouth(h, k / 6, d) for k in range(7)] for d in (-48, 0.3)],
            flip=(s > 0) == (h == 938),
        )
    for t in (0, 1):
        grid(
            "Extractor channel",
            "Shadow",
            9,
            [[mouth(z, t, d) for d in (0, -48)] for z in [x for x in zs if 938 <= x <= 1468]],
            flip=(s > 0) == (t == 1),
        )
    grid(
        "Extractor bed",
        "Back",
        9,
        [[mouth(z, k / 6, -44) for k in range(7)] for z in zs if 938 <= z <= 1468],
        flip=s > 0,
    )
    for i in range(5):
        h = 940 + 103 * i
        grid(
            "Vented blade",
            "Vanes",
            4,
            [
                [mouth(h + k, t, d) for t in (-0.02, 1.02)]
                for k, d in ((0, -28), (63, 5), (93, 8), (96, 2), (58, -5), (0, -34))
            ],
            loop=True,
            flip=s > 0,
        )
    # Wheel arch opening, rolled paint, and a continuous inner wheelhouse.
    for sign in SIDES:
        mid = 1275 * sign
        line = [(mid - 396, 115), (mid - 396, 360)]
        line += [(mid - 396 * cos(i * pi / 64), 360 + 396 * sin(i * pi / 64)) for i in range(1, 65)]
        line += [(mid + 396, 115)]

        def pt(z, y):
            return skin(s, z, y, 2)

        pts = [pt(z, y) for z, y in line]
        pipe("Rolled arch lip", "Sun", 5, pts, 6, 16)
        grid(
            "Sealed wheel well",
            "Shadow",
            4,
            [[p - X * s * 4, V((s * 683, p.y - 4, p.z))] for p in pts],
            flip=s > 0,
        )
        plate("Inner wheelhouse", "Back", 9, (s * 681, 0, mid), [(z - mid, y) for z, y in line], 12, Z, Y)
    for lo, hi in [
        (-2280, -1671),
        (-1671, -879),
        (-879, -855),
        (-855, -376),
        (-376, 879),
        (879, 1671),
        (1671, 2280),
    ]:
        line = sorted(set([lo, hi] + [v for v in zs if lo + 0.001 < v < hi - 0.001]))
        bottom_is_arch = arch((lo + hi) * 0.5) > 300
        rows = []
        for z in line:
            bot = arch(z) if bottom_is_arch else 116
            top = rail(s, z).y
            heights = [bot + (top - bot) * t for t in (0, 0.15, 0.29, 0.45, 0.6, 0.72, 0.81, 0.9, 0.95, 1)]
            if lo == -855:
                heights = [116, 200, top - 29, top]
            rows.append([skin(s, z, h) for h in heights])
        for a, b in [(0, 2), (2, 4)] if lo == -855 else [(0, 10)]:
            patch = [r[a:b] for r in rows]
            normals = []
            for row in patch:
                for p in row:
                    du = skin(s, p.z, p.y + 1) - skin(s, p.z, p.y - 1)
                    dv = skin(s, min(2280, p.z + 1), p.y) - skin(s, max(-2280, p.z - 1), p.y)
                    normals.append(s * du.cross(dv).normalized())
            panel_grid("Quarter skin", "Sun", patch, normals, s < 0)

    # Large side intake with a real throat and four swept blades.
    def inlet(t, f, d=0):
        z = -855 + 479 * t
        return skin(s, z, 200 + (rail(s, z).y - 229) * f, d)

    def tunnel(t, f):
        return inlet(0.11 + 0.76 * t, 0.09 + 0.82 * f, -137)

    grid("Radiator mesh", "Louvres", 4, [[tunnel(t, f) for f in (0, 1)] for t in (0, 1)], flip=s < 0)
    corners = [(0, 0), (1, 0), (1, 1), (0, 1)]
    grid("Inlet reveal", "Vanes", 4, [[inlet(*v, 1), tunnel(*v)] for v in corners], loop=True, flip=s < 0)
    for j in range(4):
        h = 0.19 + j * 0.203
        grid(
            "Carbon gill",
            "Bumper",
            4,
            [
                [
                    inlet(t, h + 0.046 * t + dh, d)
                    for d, dh in [(-105, -0.022), (-2, -0.01), (3, 0.001), (-1, 0.015), (-112, 0.02)]
                ]
                for t in (0, 0.36, 0.78, 1)
            ],
            wrap=True,
            flip=s > 0,
        )
    for g, lo, hi in [("Vanes", 116, 320), ("Ivory", 320, 497)]:
        rows = []
        for i in range(32):
            z = -376 + 1254 * i / 31
            rows.append([skin(s, z, lo + (hi - lo) * k / 6 + 0.085 * (z + 376), 2.3) for k in range(7)])
        grid("Diagonal door graphic", g, 6, rows, flip=s < 0)
    for g, x0, x1, y0, y1, d in [("Ivory", 81, 492, 174, 637, 4.0), ("Shadow", 90, 483, 184, 628, 5.3)]:
        grid(
            "Race placard",
            g,
            4,
            [
                [skin(s, x0 + (x1 - x0) * t, y0 + (y1 - y0) * k / 16, d) for k in range(17)]
                for t in [i * 0.05 for i in range(21)]
            ],
            flip=s < 0,
        )
    # Glyphs are seated on a tangent to the door mid-surface.
    up = V((0.109 * s, 1, 0)).normalized()
    plate(
        "Racing number",
        "Ivory",
        6,
        skin(s, 285, 404, 10.1),
        [
            (-77, -156),
            (59, -156),
            (59, -118),
            (28, -117),
            (61, 150),
            (7, 150),
            (-67, 109),
            (-73, 62),
            (-16, 83),
            (-45, -117),
            (-77, -118),
        ],
        1.2,
        -s * Z,
        up,
    )
    badge("Ivory", 6, skin(s, -182, 207, 8), -Z * s, up, 85, 1.5)
    for z in (-376, 795):
        pipe(
            "Panel gap", "Shadow", 9, [skin(s, z, y, 2) for y in (145, 266, 440, 510, rail(s, z).y)], 1.7, 7
        )
    rounded("Door release", "Vanes", 4, skin(s, -136, 625, 6), 113, 16, 10, 6, 2, Z, up)
    rounded("Door release insert", "Bright", 7, skin(s, -136, 628, 11), 87, 3, 3, 1, 0, Z, up)
    plate(
        "Skirt",
        "Vanes",
        4,
        (0, 106, 0),
        [
            (s * x, z)
            for x, z in [(711, -891), (990, -891), (1022, -812), (993, 730), (1002, 884), (638, 884)]
        ],
        65,
        X,
        Z,
        7,
    )
    for d, th, g in [(75, 21, "Shadow"), (84, 4, "Bright")]:
        rounded("Floor blade", g, 10, (s * 855, d, 0), 292, 1820, th, 29, 2, X, Z)
    for z in range(-820, 834, 213):
        screw((s * 998, 101, z), X * s, "Bright", 3.9)


def nose():
    plate(
        "Splitter",
        "Vanes",
        4,
        (0, 88, 0),
        [
            (-985, 1664),
            (-939, 2215),
            (-858, 2310),
            (-362, 2295),
            (0, 2308),
            (362, 2295),
            (858, 2310),
            (939, 2215),
            (985, 1664),
        ],
        28,
        X,
        Z,
        5,
    )
    plate(
        "Leading edge",
        "Wing",
        7,
        (0, 76, 0),
        [
            (-954, 2010),
            (-931, 2210),
            (-857, 2312),
            (-361, 2299),
            (0, 2310),
            (361, 2299),
            (857, 2312),
            (931, 2210),
            (954, 2010),
        ],
        7,
        X,
        Z,
        2,
    )
    plate(
        "Duct core",
        "Louvres",
        4,
        (0, 0, 2080),
        [(-865, 102), (865, 102), (720, 403), (-720, 403)],
        15,
        X,
        Y,
    )
    plate(
        "Nose bridge",
        "Sun",
        5,
        (0, 0, 2260),
        [
            (-860, 363),
            (-757, 355),
            (-403, 337),
            (-86, 336),
            (86, 336),
            (403, 337),
            (757, 355),
            (860, 363),
            (860, 399),
            (790, 399),
            (637, 396),
            (451, 371),
            (85, 368),
            (0, 369),
            (-85, 368),
            (-451, 371),
            (-637, 396),
            (-790, 399),
            (-860, 399),
        ],
        42,
        X,
        Y,
        3,
    )
    plate(
        "Pearl turn", "Ivory", 6, (0, 0, 2282), [(-82, 337), (82, 337), (82, 368), (-82, 368)], 3, X, Y, 1
    )
    for k in range(-3, 4):
        plate(
            "Venturi strake",
            "Bumper",
            10,
            (k * 190, 0, 0),
            [(2060, 101), (2285, 101), (2241, 349), (2060, 369)],
            11,
            Z,
            Y,
            2,
        )
        rod("Knife edge", "Wing", 8, (k * 190, 107, 2282), (k * 190, 339, 2241), 2.6, 6)
    for s in SIDES:
        outline = [(694, 340), (743, 281), (838, 98), (872, 98), (860, 364), (782, 392)]
        plate("Fang", "Sun", 5, (0, 0, 2187), [(s * x, y) for x, y in outline], 184, X, Y, 6)
        # The outer skin already covers this area. Add the inward returns
        # only; a second coplanar cheek would flicker through the highlight.
        grid(
            "Nose return",
            "Sun",
            5,
            [[skin(s, z, 116), V((s * 806, 116, z))] for z in range(1860, 2281, 14)],
            flip=s > 0,
        )
        plate(
            "Mouth side",
            "Vanes",
            4,
            (0, 0, 2157),
            [(s * x, y) for x, y in [(680, 337), (810, 101), (846, 101), (696, 353)]],
            223,
            X,
            Y,
            2,
        )
        plate(
            "Fender winglet",
            "Vanes",
            4,
            (s * 928, 0, 0),
            [(1916, 98), (2176, 98), (2022, 224)],
            12,
            Z,
            Y,
            3,
        )
        # Turn each canard into the side panel instead of an isolated fin.
        grid(
            "Splitter ramp",
            "Vanes",
            4,
            [
                [skin(s, z, 118, -15), V((s * 970, 102, z)), V((s * 969, 84, z)), V((s * 835, 84, z))]
                for z in range(1850, 2181, 15)
            ],
            wrap=True,
            cap=True,
            flip=s < 0,
        )
        plate(
            "Canard return", "Sun", 5, (s * 942, 0, 0), [(1916, 105), (2131, 105), (2012, 210)], 12, Z, Y, 5
        )
        for z in (1948, 2102):
            screw((s * 950, 115, z), s * X, "Bright", 3.7)
        # Recessed smoked headlamp with five individual projector elements.
        shape = [(337, 350), (797, 364), (848, 410), (805, 416), (415, 381)]
        plate("Lens recess", "Shadow", 9, (0, 0, 2276), [(s * x, y) for x, y in shape], 23, X, Y, 4)
        along = V((s, 0.041, 0)).normalized()
        for i in range(5):
            p = V((s * (467 + i * 71), 369 + i * 3.4, 2288))
            rounded("Projector bezel", "Bumper", 10, p, 69, 21 + i * 1.6, 7, 5, 1.3, along, Y)
            rounded("LED optics", "Leds", 8, p + Z * 5, 60, 10 + i * 1.4, 5, 4, 1, along, Y)
        pipe(
            "Running light",
            "Leds",
            6,
            [(s * 400, 358, 2290), (s * 782, 371, 2290), (s * 801, 378, 2290)],
            4.7,
            10,
        )
        rod("Direction indicator", "Amber", 11, (s * 804, 380, 2290), (s * 825, 403, 2290), 6, 9)
        for z in [1695, 1956, 2180]:
            screw((s * 902, 104, z), Y, "Bright", 4)


def back():
    rounded("Transom", "Shadow", 4, (0, 480, -2271), 1748, 586, 68, 84, 16, X, Y, 10)
    rounded("Black light panel", "Vanes", 4, (0, 622, -2291), 1788, 226, 32, 55, 11, X, Y, 10)
    rounded("Lower grille", "Louvres", 9, (0, 352, -2301), 1593, 305, 11, 45, 2)
    badge("Ivory", 6, V((0, 580, -2312)), -X, Y, 61, 6)
    rounded("Exhaust inset", "Vanes", 9, (0, 401, -2303), 377, 203, 26, 67, 6)
    ring("Tail finisher", "Bright", 7, (0, 402, -2310), 292, 131, 38, 18, 16, -X, Y)
    ring("Heated tip", "Bumper", 10, (0, 402, -2318), 272, 111, 30, 18, 11, -X, Y)
    rounded("Tail outlet", "Back", 19, (0, 402, -2314), 259, 101, 11, 32, 2)
    for s in SIDES:
        # Continue each fender around the tail on a quarter ellipse. The
        # black lamp mask seats over this return, with no slab at the corner.
        rows = []
        for i in range(19):
            a = i * pi / 36
            row = []
            for j in range(14):
                h = 116 + 653 * j / 13
                q = skin(s, -2280, h)
                row.append(q + V((-s * 110 * (1 - cos(a)), 0, -25 * sin(a))))
            rows.append(row)
        grid("Rear haunch", "Sun", 5, rows, flip=s > 0)
        rim = [deck(s, -2280, j, k / 6) for j in range(9) for k in range(6)] + [rail(s, -2280)]
        grid(
            "Deck edge",
            "Sun",
            5,
            [
                rim,
                [V((p.x * 0.91, p.y - 15, -2299)) for p in rim],
                [V((p.x * 0.87, 714, -2300)) for p in rim],
            ],
            flip=s < 0,
        )

        # Curved wheelhouse extractors, aerodynamic fence and carbon skirt.
        def flank(t, v, d):
            z = -2221 + t * 442 + v * 52
            h = 138 + 345 * v + t * 8
            return skin(s, z, h, d)

        grid(
            "Quarter outlet",
            "Vanes",
            4,
            [[flank(i / 22, v, 9) for v in (0, 0.25, 0.5, 0.75, 1)] for i in range(23)],
            flip=s < 0,
        )
        for k in range(4):
            h = 0.12 + 0.22 * k
            grid(
                "Quarter louvre",
                "Bumper",
                10,
                [
                    [
                        flank(i / 21, h + dy, d)
                        for dy, d in [
                            (-0.042, 8.0),
                            (-0.012, 19.0),
                            (0.004, 20.0),
                            (0.023, 17.0),
                            (0.09, 8.0),
                        ]
                    ]
                    for i in range(22)
                ],
                wrap=True,
                flip=s > 0,
            )
        grid(
            "Quarter cap",
            "Vanes",
            4,
            [
                [
                    skin(s, z, 116, -55),
                    skin(s, z, 135, 13),
                    skin(s, z, 117, 43),
                    skin(s, z, 91, 43),
                    skin(s, z, 88, -192),
                ]
                for z in range(-2280, -1678, 10)
            ],
            wrap=True,
            flip=s > 0,
            cap=True,
        )
        for col in range(5):
            for row in range(2):
                if (col + row) % 2 == 0:
                    rounded(
                        "Wing checks",
                        "Vanes",
                        4,
                        (s * 1031, 1130 + row * 21, -2176 + col * 20 + 7 * row),
                        20,
                        20,
                        2,
                        2,
                        0.8,
                        Z,
                        Y,
                    )
        outline = [(295, 575), (754, 568), (831, 588), (807, 658), (400, 653), (297, 613)]
        plate("Twin ribbon recess", "Ruby", 9, (0, 0, -2309), [(x * s, h) for x, h in outline], 14, X, Y, 5)
        for i in (0, 1):
            p = V((s * (556 + 35 * i), 596 + 31 * i, -2316))
            rounded("Tail ribbon", "Stop", 11, p, 497 - 72 * i, 14, 12, 6, 2)
        rounded("Reverse lens", "Reverse", 8, (s * 768, 547, -2309), 122, 10, 8, 4, 1)
        rounded("Rear turn signal", "Amber", 8, (s * 825, 618, -2313), 13, 51, 9, 6, 1)
        grid(
            "Underwing",
            "Vanes",
            4,
            [
                [V((s * x, h, z)) for x, h in [(0, 273), (241, 288), (667, 218), (870, 111)]]
                for z in (-2340, -2054, -1700)
            ],
            flip=s > 0,
        )
        for x in (185, 384, 594, 791):
            y = 290 - (x - 185) * 0.182
            plate(
                "Diffuser fence",
                "Bumper",
                10,
                (s * x, 0, 0),
                [(-2366, 90), (-2341, y + 30), (-2217, y + 91), (-1800, 127), (-1800, 90)],
                16,
                Z,
                Y,
                3,
            )
        pipe(
            "Frame rail",
            "Wing",
            7,
            [
                (s * 150, 311, -2315),
                (s * 381, 296, -2315),
                (s * 647, 245, -2315),
                (s * 810, 197, -2315),
                (s * 822, 110, -2315),
            ],
            6,
            10,
        )
        plate(
            "Pylon",
            "Vanes",
            4,
            (s * 442, 0, 0),
            [(-2100, 758), (-1896, 771), (-2044, 1153), (-2221, 1153)],
            59,
            Z,
            Y,
            8,
        )
        rounded("Pylon foot", "Bumper", 10, (s * 442, 778, -1995), 94, 264, 42, 19, 6, X, Z)
        for z in [-1930, -2075]:
            for dx in [-35, 35]:
                screw((s * 442 + dx, 798, z), Y, "Bright", 5)
        plate(
            "Wing tip",
            "Sun",
            5,
            (s * 1021, 0, 0),
            [(-2307, 1136), (-2246, 1202), (-2090, 1192), (-1968, 1154), (-1995, 1097), (-2241, 1097)],
            18,
            Z,
            Y,
            6,
        )
        for z in (-2224, -2034):
            screw((s * 1030, 1144, z), s * X, "Bright", 5)
    plate(
        "Inverted aerofoil",
        "Vanes",
        15,
        (0, 0, 0),
        [
            (-2287, 1186),
            (-2173, 1152),
            (-1994, 1157),
            (-1990, 1142),
            (-2067, 1117),
            (-2159, 1118),
            (-2287, 1169),
        ],
        2039,
        Z,
        Y,
        5,
    )
    rod("Gurney strip", "Wing", 8, (-1022, 1186, -2282), (1022, 1186, -2282), 5, 12)
    # Glass engine cover is retained above this banked V10.
    rounded("Engine room", "Back", 9, (0, 558, -1440), 1164, 1330, 144, 61, 9, X, Z)
    for s in SIDES:
        rounded("V10 cam housing", "Bay", 10, (s * 225, 663, -1456), 235, 926, 106, 38, 14, X, Z)
        for j in range(5):
            z = -1137 - j * 153
            lathe(
                "Trumpet",
                "Wing",
                7,
                (s * 113, 687, z),
                Y,
                [(0, 51), (42, 45), (62, 52), (66, 58), (71, 58), (72, 50), (56, 44), (4, 39)],
                26,
                True,
            )
            rod("Plug well", "Bright", 8, (s * 282, 710, z), (s * 282, 724, z), 31, 14, 3)
            pipe(
                "Exhaust primary",
                "Bumper",
                7,
                [(s * 267, 679, z), (s * 335, 699, z), (s * 388, 675, z - 52), (s * 412, 631, z - 125)],
                22,
                9,
            )
        rod("Diagonal brace", "Bright", 7, (s * 377, 788, -975), (-s * 308, 766, -1756), 17)
        rounded("Strut top", "Vanes", 9, (s * 366, 756, -977), 136, 180, 69, 19, 5, X, Z)
        for j in range(3):
            rounded("Valve cover rib", "Wing", 7, (s * (197 + 16 * j), 719, -1456), 7, 822, 8, 3, 1, X, Z)
    for z in range(-2080, -1653, 61):
        rounded("Heat relief", "Vanes", 10, (0, 768, z), 1130, 46, 22, 10, 3, X, Z)
    rounded("Engine bridge", "Vanes", 4, (0, 761, -862), 1160, 112, 39, 14, 6, X, Z)


def canopy():
    for s in SIDES:
        rows = []
        for i in range(35):
            t = i / 34
            a = 527 + 31 * t
            rows.append(
                [
                    (s * x, 1139 - 12 * (x / a) ** 2 + 15 * sin(pi * t), 87 - 855 * t)
                    for x in [141 * k / 5 for k in range(5)] + [141 + (a - 141) * k / 16 for k in range(17)]
                ]
            )
        for k, stop in [(0, 6), (5, 22)]:
            grid("Crowned roof", "Ivory" if k == 0 else "Sun", 5, [r[k:stop] for r in rows], flip=s < 0)
        pipe("Drip edge", "Sun", 5, [r[-1] for r in rows], 16)
        rod("Reveal trim", "Vanes", 4, (s * 527, 1121, 91), (s * 556, 1112, -770), 19)
        rod("Windscreen pillar", "Vanes", 4, (s * 710, 722, 845), (s * 527, 1124, 87), 24, 14)
        rod("Quarter pillar", "Vanes", 4, (s * 711, 745, -665), (s * 558, 1119, -594), 26, 14)
        rod("Flying buttress", "Sun", 5, (s * 707, 775, -1660), (s * 560, 1110, -751), 40, 15)
        rod("Flying buttress seal", "Shadow", 4, (s * 698, 771, -1630), (s * 545, 1100, -756), 30, 12)
        pipe(
            "Door waist",
            "Shadow",
            4,
            [(s * 710, 722, 850), (s * 711, 744, 0), (s * 711, 758, -845), (s * 707, 785, -1550)],
            18,
            10,
        )
        # Fill the triangular sail and rear shoulder against the side quarter glass.
        grid(
            "Sail vent",
            "Vanes",
            4,
            [
                [(s * x, y, z) for x, y, z in row]
                for row in [
                    [(558, 1124, -580), (558, 1111, -765)],
                    [(635, 958, -616), (649, 942, -1192)],
                    [(719, 753, -666), (724, 793, -1626)],
                ]
            ],
            flip=s < 0,
        )
        grid(
            "Cowl shoulder",
            "Sun",
            5,
            [[V((s * 535, 758, z)), V((s * 707, 789, z))] for z in (-1675, -1410, -851)],
            flip=s > 0,
        )
        # A hemmed aluminium rail encloses the upper seal.
        grid(
            "Window cant",
            "Shadow",
            9,
            [
                [V((s * (a + dx), h + dh, z)) for dx, dh in [(0, 0), (12, -4), (18, -29), (-4, -30)]]
                for a, h, z in [(527, 1128, 87), (549, 1140, -404), (559, 1127, -763)]
            ],
            wrap=True,
            flip=s < 0,
        )
        # Mirror geometry is defined in the same pivot frame as the live
        # glass. The carrier runs beneath the aperture, never through it.
        basis = Quaternion(
            (0.9895171, 0.03689756, 0.13962264, 0) if s > 0 else (0.97376657, 0.02901377, -0.2256921, 0)
        ).to_matrix()
        a, u, n = (basis @ v for v in (X, Y, Z))
        p = V((s * 1004, 882, 485))

        def local(dx, dy, dz):
            return p + s * dx * a + dy * u + dz * n

        sections = [
            (4, 204, 91, 29, 0),
            (8, 210, 96, 31, 0),
            (16, 214, 99, 32, 1),
            (32, 211, 97, 32, 3),
            (58, 193, 85, 32, 8),
            (80, 161, 65, 28, 12),
            (94, 118, 48, 21, 15),
            (100, 70, 30, 14, 18),
            (103, 27, 17, 8, 19),
        ]
        grid(
            "Swept mirror cowling",
            "Vanes",
            4,
            [[local(shift + x, y, d) for x, y in arc(w, h, r, 9)] for d, w, h, r, shift in sections],
            True,
            cap=True,
            flip=s < 0,
        )
        ring("Mirror gasket", "Shadow", 4, p - n * 4, 206, 93, 30, 11, 14, a, u, 9)
        ring("Silver reveal", "Bumper", 10, p - n * 4.5, 184, 71, 22, 6, 3, a, u, 9)
        rounded("Door mirror pad", "Vanes", 9, (s * 776, 733, 423), 112, 129, 24, 36, 8, X, Z, 8)
        # A tapered aerofoil section against a reinforced swivel underneath.
        root = V((s * 773, 728, 423))
        end = local(-44, -43, 37)
        arm = (end - root).normalized()
        cross = arm.cross(Z).normalized()
        fore = arm.cross(cross).normalized()
        grid(
            "Mirror pedestal",
            "Vanes",
            4,
            [
                [
                    root.lerp(end, t) + cross * x + fore * y - Y * (6 * sin(pi * t))
                    for x, y in arc(w, h, r, 6)
                ]
                for t, w, h, r in [
                    (0, 44, 86, 17),
                    (0.12, 36, 68, 16),
                    (0.38, 23, 48, 10),
                    (0.72, 20, 43, 9),
                    (0.94, 24, 49, 10),
                    (1, 25, 48, 11),
                ]
            ],
            True,
            cap=True,
        )
        rod("Pedestal foot", "Vanes", 4, (s * 781, 737, 426), (s * 781, 752, 426), 35, 32, 5)
        rod("Mirror swivel", "Bumper", 10, local(-44, -50, 37), local(-44, -35, 37), 23, 32, 4)
        for z in (374, 472):
            screw((s * 763, 745, z), Y, "Bright", 4)
    for z, y, width in [(87, 1119, 1092), (-766, 1110, 1124), (842, 721, 1456), (-1646, 784, 1425)]:
        rounded("Glass frame", "Vanes", 4, (0, y, z), width, 32, 49, 11, 5)
    rounded("Belly tray", "Shadow", 4, (0, 105, 0), 1388, 4145, 32, 42, 6, X, Z)
    for z in (-1931, 1970):
        rounded("Aero belly", "Shadow", 4, (0, 110, z), 1771, 530, 18, 44, 4, X, Z)


def wheels():
    for s, g, b in [(1, "RimL", "BrakeL"), (-1, "RimR", "BrakeR")]:
        n = s * X
        lathe(
            "Barrel",
            g,
            19,
            (0, 0, 0),
            n,
            [(-113, 274), (-112, 298), (89, 300), (101, 294), (96, 267), (-112, 263)],
            72,
            True,
        )
        lathe(
            "Milled lip",
            g,
            8,
            (0, 0, 0),
            n,
            [(87, 296), (102, 301), (111, 296), (114, 287), (113, 277), (104, 274), (93, 269)],
            80,
            True,
        )
        lathe(
            "Silver return",
            g,
            7,
            (0, 0, 0),
            n,
            [(95, 278), (111, 282), (107, 263), (47, 248), (26, 254)],
            64,
            True,
        )
        lathe(
            "Vented disc",
            g,
            7,
            (0, 0, 0),
            n,
            [(-8, 203), (-6, 209), (17, 209), (21, 202), (21, 90), (32, 76)],
            64,
        )
        lathe("Raised hat", g, 10, (0, 0, 0), n, [(20, 104), (30, 99), (44, 84), (82, 76), (93, 62)], 48)
        lathe(
            "Gold centre lock",
            g,
            3,
            (0, 0, 0),
            n,
            [(83, 55), (99, 53), (102, 41), (108, 39), (110, 32)],
            30,
        )
        rod("Hex spindle", g, 3, n * 108, n * 116, 31, 6, 2)
        for j in range(5):
            phi = tau * j / 5
            u = Y * cos(phi) + s * Z * sin(phi)
            a = n.cross(u)
            rows = []
            for h, w, d, k in [
                (54, 37, 77, -1),
                (88, 33, 86, 0),
                (146, 29, 100, 2),
                (220, 31, 103, 7),
                (259, 38, 96, 10),
                (282, 46, 90, 9),
            ]:
                rows.append([u * h + a * (k + v) + n * (d + y) for v, y in arc(w * 2, 31, 5, 3)])
            grid("Forged five spoke", g, 10, rows, True, cap=True)
            v = Y * cos(phi + pi / 5) + s * Z * sin(phi + pi / 5)
            rod("Bolt hole", g, 19, v * 62 + n * 90, v * 62 + n * 95, 10, 12)
            rod("Bolt", g, 8, v * 62 + n * 93, v * 62 + n * 102, 7, 6, 1)
            for i in range(6):
                t = phi + i * tau / 30
                for lane in (0, 1):
                    q = (Y * cos(t + lane * 0.04) + Z * sin(t + lane * 0.04)) * (189 - lane * 24)
                    rod("Drilled disc", g, 19, q + n * 20.8, q + n * 21.6, 4, 6)
        p = V((s * 25, 0, -184))
        rounded("Monobloc", b, 10, p, 82, 232, 54, 32, 10, Z, Y)
        for j in [-1, 0, 1]:
            lathe("Piston boss", b, 10, p + Y * j * 66, n, [(20, 32), (25, 32), (29, 27)], 20)


def body():
    for s in SIDES:
        fixed_skin(s)
    nose()
    back()
    canopy()
    wheels()
