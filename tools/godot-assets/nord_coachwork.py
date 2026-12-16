"""Nord RS / sheet 03A. Parametric pressed panels on a 2720 mm wheelbase.
Axis convention is driver left, up, forward. Wheels are local to the uprights.
"""

from math import cos, sin, pi, tau, sqrt
from veloce_form import (
    V,
    X,
    Y,
    Z,
    SIDES,
    PIGMENTS,
    COLORS,
    arc,
    grid,
    rounded,
    plate,
    pipe,
    lathe,
    rod,
    ring,
    surround,
)

PIGMENTS.update(Lime="e3fc00", Chalk="fbfbf9", BrakeL="e3fc00", BrakeR="e3fc00")
COLORS.update({3: "eaf420", 5: "37383e", 6: "ddef08", 12: "b9bdbe", 18: "e8eb09"})

# Longitudinal stations: axle widths are driven by bolt-on overfenders.
# z, half width, wing crown, centreline, height of wheelhouse returns.
SECTIONS = [
    (-2280, 825, 784, 800, 195),
    (-2274, 841, 797, 810, 190),
    (-2248, 860, 810, 824, 183),
    (-2130, 870, 833, 849, 175),
    (-1770, 878, 854, 873, 162),
    (-1550, 880, 860, 879, 161),
    (-1360, 878, 861, 878, 161),
    (-956, 873, 860, 876, 161),
    (-485, 869, 854, 867, 161),
    (0, 869, 847, 862, 161),
    (640, 872, 842, 856, 161),
    (956, 877, 837, 837, 161),
    (1360, 881, 820, 797, 161),
    (1780, 878, 780, 738, 161),
    (2020, 868, 729, 698, 157),
    (2190, 850, 675, 659, 151),
    (2250, 831, 649, 644, 143),
    (2265, 816, 633, 635, 140),
]


def section(z):
    for a, b in zip(SECTIONS, SECTIONS[1:]):
        if z <= b[0]:
            f = max(0, (z - a[0]) / (b[0] - a[0]))
            return [i + (j - i) * f for i, j in zip(a[1:], b[1:])]
    return SECTIONS[-1][1:]


def flank(s, z, h, add=0):
    w, top, _, base = section(z)
    # Continuous sill return and a rolled highlight below the window seal.
    dim = w + add - 24 * max(0, (380 - h) / 230) ** 1.5 - 16 * max(0, (h - top + 144) / 144) ** 2
    return V((s * dim, h, z))


def crown(s, z, t):
    w, top, mid, _ = section(z)
    a = flank(s, z, top - 29)
    ribs = [
        (0, 0, mid),
        (0.37, w * 0.37, mid - 2),
        (0.44, w * 0.44, mid + 1),
        (0.53, w * 0.53, mid + 3),
        (0.72, w * 0.72, top + 3),
        (0.82, w * 0.82, top + 6),
        (0.864, w * 0.864, top + 5),
        (0.92, w * 0.92, top + 1),
        (0.968, w * 0.954, top - 4),
        (0.986, abs(a.x) - 6, top - 13),
        (1, abs(a.x), a.y),
    ]
    for (p, x, y), (q, b, c) in zip(ribs, ribs[1:]):
        if t <= q:
            u = (t - p) / (q - p)
            return V((s * (x + (b - x) * u), y + (c - y) * u, z))
    return a


def stud(p, n, r=6):
    lathe("Inox M8 captive washer", "Bright", 7, p, n, [(-4, r), (0, r), (1.2, r * 0.76)], 12)
    rod("Socket", "Shadow", 9, p + n, p + n * 1.6, r * 0.41, 6)


def quarter(s, z0):
    def point(a, r, d):
        return flank(s, z0 + cos(a) * r, 340 + sin(a) * r, d)

    # The lip turns back inside the arch, the rolled moulding touches
    # the skin at its outside edge. Same circular datum as the cut-out.
    profile = [
        (368, -14),
        (365, 12),
        (363, 40),
        (364, 46),
        (369, 49),
        (398, 48),
        (404, 46),
        (424, 19),
        (428, 8),
        (428, -8),
    ]

    def path(r, d):
        return (
            [flank(s, z0 + r, h, d) for h in (156, 220, 286)]
            + [point(i * pi / 42, r, d) for i in range(43)]
            + [flank(s, z0 - r, h, d) for h in (286, 220, 156)]
        )

    grid("Bolted extension", "Pearl", 6, [path(*rd) for rd in profile], flip=s < 0)
    grid("Sealed inner arch", "Back", 9, [path(369, 13), path(369, -366)], flip=s > 0)
    rounded("Wheel tub", "Back", 9, (s * 528, 423, z0), 835, 645, 69, 32, 8, Z, Y)
    for a in (0.06, 0.64, 1.27, 1.87, 2.50, 3.08):
        stud(point(a, 385, 49.5), s * X, 7)
    for j in SIDES:
        stud(flank(s, z0 + j * 385, 234, 50), s * X, 7)


# Closed vector outlines also supply the moulded lettering on the dash.
TYPE = [
    (
        [(0, 0), (0.337, 1), (0.62, 1), (0.98, 0), (0.734, 0), (0.667, 0.21), (0.288, 0.21), (0.221, 0)],
        [[(0.344, 0.39), (0.48, 0.83), (0.601, 0.39)]],
    ),
    (
        [
            (0, 0),
            (0, 1),
            (0.639, 1),
            (0.79, 0.95),
            (0.864, 0.78),
            (0.864, 0.55),
            (0.8, 0.40),
            (0.665, 0.34),
            (0.231, 0.34),
            (0.231, 0),
        ],
        [[(0.231, 0.52), (0.579, 0.52), (0.629, 0.573), (0.629, 0.757), (0.577, 0.81), (0.231, 0.81)]],
    ),
    (
        [
            (0, 0),
            (0, 1),
            (0.82, 1),
            (0.82, 0.81),
            (0.23, 0.81),
            (0.23, 0.595),
            (0.721, 0.595),
            (0.721, 0.41),
            (0.23, 0.41),
            (0.23, 0.19),
            (0.829, 0.19),
            (0.829, 0),
        ],
        [],
    ),
    (
        [
            (0, 0),
            (0.341, 0.51),
            (0.015, 1),
            (0.30, 1),
            (0.50, 0.67),
            (0.714, 1),
            (0.991, 1),
            (0.662, 0.51),
            (1, 0),
            (0.72, 0),
            (0.50, 0.34),
            (0.283, 0),
        ],
        [],
    ),
]


def badge(g, f, p, a, u, h, depth):
    for i, (outline, holes) in enumerate(TYPE):

        def shear(points):
            return [((x + y * 0.175) * h, y * h) for x, y in points]

        plate(
            "APEX"[i],
            g,
            f,
            p + a * (i - 2.09) * h * 1.025,
            shear(outline),
            depth,
            a,
            u,
            0,
            [shear(loop) for loop in holes],
        )


def decals(s):
    for g, zmin, zmax, lo, hi, d, slant in [
        ("Vanes", -989, 989, 157, 304, 1.8, 0),
        ("Lime", -990, -630, 185, 294, 3, 96),
        ("Chalk", -358, 83, 166, 735, 4.7, 0),
        ("Shadow", -351, 76, 174, 728, 6.1, 0),
    ]:
        rows = []
        for i in range(27):
            col = []
            for j in range(31):
                z = zmin + (zmax - zmin + slant * j / 30) * i / 26
                h = lo + (hi - lo) * j / 30
                if g == "Vanes":
                    h -= max(0, z - 769) * 0.21 * (j / 30)
                col.append(flank(s, z, h, d))
            rows.append(col)
        grid("Printed competition band", g, 6, rows, flip=s < 0)
    plate(
        "White numeral",
        "Chalk",
        6,
        flank(s, -137, 445, 8),
        [
            (-75, -157),
            (75, -157),
            (75, -111),
            (36, -111),
            (36, 154),
            (-22, 154),
            (-72, 115),
            (-72, 65),
            (-27, 83),
            (-27, -111),
            (-75, -111),
        ],
        1,
        -Z * s,
        Y,
    )
    badge("Shadow", 9, flank(s, -731, 419, 3.6), -Z * s, Y, 95, 1)
    for z in (-509, 644):
        pipe(
            "Door shut",
            "Vanes",
            4,
            [(flank(s, z, y, 2.5)) for y in range(160, 813, 18)]
            + [crown(s, z, i) for i in (1, 0.986, 0.968, 0.92, 0.89)],
            2.65,
            7,
        )
    path = [(-947, 157), (-950, 325), (-974, 488), (-1144, 744), (-1136, 820)]
    pipe("Rear door seam", "Vanes", 4, [flank(s, z, y, 1.8) for z, y in path], 2.65, 7)
    for z in (-1090, -365):
        p = flank(s, z, 776, 0)
        rounded("Cup", "Shadow", 4, p, 169, 44, 11, 14, 4, Z, Y)
        rounded("Latch", "Bumper", 10, p + X * s * 11, 151, 35, 22, 10, 5, Z, Y)
        rounded("Latch top", "Wing", 7, p + X * s * 21 + Y * 9, 146, 7, 3, 3, 1, Z, Y)
    rounded("Fender slot", "Vanes", 9, flank(s, 804, 747, 3), 108, 25, 9, 6, 2, Z, Y)
    rounded("Composite rocker", "Vanes", 4, (870 * s, 144, 0), 1970, 65, 118, 18, 6, Z, Y)
    rounded("Skirt", "Bumper", 10, (880 * s, 115, 0), 1994, 18, 100, 8, 4, Z, Y)
    rounded("Polished return", "Bright", 8, (928 * s, 126, 0), 1960, 4, 4, 1.9, 1, Z, Y)
    for z in (-829, -382, 44, 468, 861):
        stud(V((929 * s, 153, z)), s * X)


def panels():
    # Keep one shared list of stations at all adjoining sheet-metal edges.
    cuts = set(z for z, *_ in SECTIONS)
    for axle in (-1360, 1360):
        cuts.update(axle + 370 * cos(i * pi / 50) for i in range(51))
    cuts.update(range(-2250, 2260, 44))
    zs = sorted(cuts)
    for s in SIDES:
        side = []
        deck = []
        for z in zs:
            w, top, mid, lo = section(z)
            d = abs(abs(z) - 1360)
            if d <= 370.00001:
                lo = 340 + sqrt(max(0, 370**2 - d * d))
            side.append([flank(s, z, lo + (top - 29 - lo) * i / 15) for i in range(16)])
            deck.append(
                [crown(s, z, t) for t in (0, 0.37, 0.44, 0.53, 0.72, 0.82, 0.864, 0.92, 0.968, 0.986, 1)]
            )
        grid("Stamped flank", "Pearl", 6, side, flip=s < 0)
        for label, lo, hi in [("Bonnet", 640, 2265), ("Boot", -2280, -1550)]:
            grid(label, "Pearl", 6, [row for row in deck if lo <= row[0].z <= hi], flip=s > 0)
            pipe("Panel gap", "Vanes", 4, [crown(s, z, 0.82) + Y * 1.1 for z in zs if lo <= z <= hi], 2, 6)
        grid(
            "Window shoulder", "Pearl", 6, [row[6:] for row in deck if -1550 <= row[0].z <= 640], flip=s > 0
        )
        rounded("Sill foundation", "Back", 4, (668 * s, 158, 0), 1977, 56, 393, 9, 3, Z, Y)
        for j in SIDES:
            quarter(s, 1360 * j)
            rounded("End cap", "Back", 9, (760 * s, 150, 1983 * j), 476, 61, 163, 8, 2, Z, Y)
        decals(s)
        a = V((0, -0.093, 1)).normalized()
        p = V((411 * s, 828, 1108))
        rounded("Induction duct", "Vanes", 4, p, 213, 303, 23, 11, 5, X, a)
        ring("Duct lip", "Bumper", 10, p + Y * 11, 212, 303, 11, 6, 10, X, -a)
        for i in range(-4, 5):
            rounded(
                "Heat extractor",
                "Bumper",
                10,
                p + a * i * 29 + Y * 14,
                183,
                16,
                10,
                4,
                1.8,
                X,
                V((0, 0.25, 1)).normalized(),
            )
    rounded("Air dam", "Back", 9, (0, 157, 0), 1375, 4310, 65, 50, 6, X, Z)


def face():
    # A recessed trapezoidal tunnel from the splitter back to the grille.
    plate(
        "Front nose",
        "Pearl",
        6,
        (0, 0, 2228),
        [
            (-815, 132),
            (-844, 604),
            (-817, 636),
            (817, 636),
            (844, 604),
            (815, 132),
            (703, 132),
            (590, 463),
            (570, 475),
            (-570, 475),
            (-590, 463),
            (-703, 132),
        ],
        77,
        bevel=4,
    )
    tunnel = [(-700, 129), (-587, 455), (-567, 472), (567, 472), (587, 455), (700, 129)]
    grid(
        "Ram air duct",
        "Vanes",
        4,
        [
            [(x * w, y * h + off, z) for x, y in tunnel]
            for w, h, off, z in [
                (1.021, 1.04, -1, 2260),
                (1.016, 1.03, -1, 2272),
                (1, 1, 0, 2274),
                (0.954, 0.967, 2, 2263),
                (0.89, 0.936, 4, 2170),
            ]
        ],
        flip=True,
    )
    grid(
        "Ramp return",
        "Vanes",
        4,
        [[(-x, h, z), (x, h, z)] for x, h, z in [(695, 135, 2280), (681, 143, 2250), (620, 146, 2166)]],
    )
    plate("Matrix", "Louvres", 9, (0, 0, 2171), [(x * 0.91, y * 0.96) for x, y in tunnel], 8)
    rounded("Radiator", "Back", 9, (0, 345, 2094), 1320, 421, 120, 14, 4)
    plate(
        "Splitter",
        "Vanes",
        4,
        (0, 117, 0),
        [
            (-897, 1754),
            (-925, 2250),
            (-900, 2309),
            (-794, 2320),
            (794, 2320),
            (900, 2309),
            (925, 2250),
            (897, 1754),
        ],
        39,
        X,
        Z,
        5,
    )
    for x in (-801, -587, -299, 0, 299, 587, 801):
        stud(V((x, 135, 2293)), Y, 9)
    for s in SIDES:
        plate(
            "End fence",
            "Bumper",
            10,
            (s * 880, 0, 0),
            [(1778, 119), (1778, 231), (1977, 186), (2248, 133)],
            46,
            Z,
            Y,
            5,
        )
        plate(
            "Sulfur blade",
            "Lime",
            6,
            (s * 707, 300, 2269),
            [(-72 * s, 106), (-14 * s, 106), (79 * s, -162), (19 * s, -162)],
            14,
            bevel=4,
        )
        p = V((s * 508, 548, 2264))
        rounded("LED housing", "Vanes", 4, p, 497, 104, 30, 13, 6)
        ring("Stamped bezel", "Bumper", 10, p + Z * 11, 489, 93, 13, 14, 13)
        rounded("Black optical well", "Back", 9, p + Z * 16, 435, 60, 8, 7, 3)
        rounded("Light guide", "Bright", 8, p + Z * 21, 428, 42, 6, 6, 2)
        rounded("Dip beam", "Leds", 20, p + Z * 25, 412, 31, 9, 6, 2)
        rounded("Front repeater", "Amber", 11, p + Z * 20 + X * s * 222, 12, 51, 8, 4, 2)


def tail():
    rounded("Tail pressing", "Pearl", 6, (0, 524, -2202), 1683, 553, 158, 29, 10)
    rounded("Black fascia", "Vanes", 4, (0, 674, -2274), 1694, 130, 38, 12, 6)
    rounded("Bumper reinforcement", "Bumper", 10, (0, 229, -2247), 1695, 147, 117, 15, 7)
    plate(
        "Rear floor",
        "Vanes",
        4,
        (0, 154, 0),
        [
            (-923, -1768),
            (-562, -1768),
            (-502, -2225),
            (502, -2225),
            (562, -1768),
            (923, -1768),
            (923, -2280),
            (816, -2313),
            (-816, -2313),
            (-923, -2280),
        ],
        26,
        X,
        Z,
        5,
    )
    for i in (-3, -1, 1, 3):
        plate(
            "Diffuser vane",
            "Vanes",
            4,
            (108 * i, 0, 0),
            [(-2319, 249), (-2319, 88), (-2153, 101), (-1930, 154), (-1925, 213)],
            25,
            Z,
            Y,
            4,
        )
    for s in SIDES:
        p = V((s * 547, 681, -2293))
        rounded("Lens surround", "Back", 9, p, 520, 81, 18, 20, 6)
        rounded("Smoked ruby", "Ruby", 11, p - Z * 9, 479, 60, 14, 15, 6)
        rounded("Stop filament", "Stop", 11, p - Z * 17, 447, 32, 8, 12, 3)
        rounded("Flash", "Amber", 11, p - Z * 11 + X * s * 247, 11, 45, 6, 4, 2)
        rounded("Reverse", "Reverse", 20, p - Z * 11 - X * s * 247, 11, 45, 6, 4, 2)
        p = V((s * 606, 252, -2307))
        rounded("Outlet well", "Back", 9, p + Z * 37, 240, 149, 79, 15, 4)
        surround(
            "Twinwall stainless outlet",
            "Bright",
            8,
            p,
            208,
            113,
            19,
            [(-67, 0), (6, 0), (13, 5), (13, 13), (10, 16), (-61, 16)],
            -X,
            Y,
        )
        ring("Soot lip", "Vanes", 4, p, 178, 83, 9, 6, 4, -X, Y)
        p = V((s * 387, 396, -2281))
        lathe("Quarter lock", "Wing", 7, p, -Z, [(-4, 18), (2, 18), (3, 16), (3, 13), (1, 12)], 20)
        stud(p - Z * 2, -Z, 10)
        rounded("Spat", "Bumper", 10, (s * 867, 208, -2158), 297, 130, 103, 12, 5, Z, Y)
        for z in (-2117, -2282):
            stud(V((s * 919, 208, z)), X * s, 7)

    # Extruded airfoil on swept uprights. A separate heel plate on each side.
    profile = [
        (-151, -8),
        (-137, 2),
        (-74, 7),
        (-5, 12),
        (69, 16),
        (123, 16),
        (145, 9),
        (146, -4),
        (124, -16),
        (89, -20),
        (35, -21),
        (-30, -18),
        (-130, -11),
    ]
    plate("Rear aerofoil", "Bumper", 10, (0, 1390, -2041), profile, 1822, Z, Y, 4)
    rounded("Trailing edge", "Vanes", 4, (0, 1396, -2186), 1814, 25, 9, 4, 2)
    for s in SIDES:
        rounded("End plate", "Vanes", 4, (911 * s, 1380, -2044), 346, 147, 22, 18, 5, Z, Y)
        for z in (-2150, -2075, -1971):
            for h in (1345, 1413):
                stud(V((s * 922, h, z)), s * X, 6)
        rounded("Wing shoe", "Bumper", 10, (498 * s, 856, -1952), 101, 248, 39, 12, 4, X, Z)
        for z in (-2050, -1854):
            for i in SIDES:
                stud(V((498 * s + i * 38, 876, z)), Y, 6)
        plate(
            "Wing stanchion",
            "Vanes",
            4,
            (498 * s, 0, 0),
            [(-1873, 859), (-1966, 1369), (-2120, 1369), (-2016, 859)],
            55,
            Z,
            Y,
            6,
        )
        rounded("Clevis", "Bumper", 10, (498 * s, 1364, -2042), 77, 195, 36, 12, 4, X, Z)


def canopy():
    # Profiles share the six pieces of moving / fixed glazing in Nord-RS.blend.
    rows = []
    for i in range(19):
        t = i / 18
        rows.append(
            [
                ((646 + 9 * t) * k / 12, 1286 + 28 * (1 - (k / 12) ** 2) + 10 * sin(pi * t), -996 + 950 * t)
                for k in range(-12, 13)
            ]
        )
    grid("Rolled black roof", "Bumper", 10, rows, flip=True)
    for edge, flip in [(rows[0], False), (rows[-1], True)]:
        grid("Roof return", "Vanes", 4, [edge, [(x, 1277, z) for x, y, z in edge]], flip=flip)
    for z, wide in ((-981, 1291), (-62, 1315)):
        rounded("Header", "Vanes", 4, (0, 1283, z), wide, 42, 48, 13, 5)
    for z, h in ((640, 851), (-1550, 871)):
        rounded("Cowl seal", "Vanes", 4, (0, h, z), 1596, 29, 94, 12, 5)
    for s in SIDES:
        pipe(
            "Drip rail",
            "Bumper",
            10,
            [(s * 645, 1278, -989), (s * 653, 1282, -475), (s * 656, 1280, -53)],
            17,
            10,
        )
        pipe(
            "Weather strip",
            "Vanes",
            4,
            [(s * 785, 855, 646), (s * 791, 870, -490), (s * 790, 881, -1546)],
            21,
            9,
        )
        rod("A pillar", "Vanes", 4, (s * 781, 848, 643), (s * 647, 1283, -67), 33, 12)
        rod("B pillar", "Vanes", 4, (s * 790, 856, -490), (s * 647, 1281, -490), 39, 12)
        rod("C pillar", "Bumper", 10, (s * 790, 864, -1559), (s * 639, 1282, -969), 40, 12)
        grid(
            "Sail panel",
            "Vanes",
            4,
            [
                [(s * x, h, z), (s * (x - 3), h, z2)]
                for x, h, z, z2 in [
                    (796, 874, -1556, -1319),
                    (690, 1166, -1148, -1030),
                    (647, 1278, -1000, -893),
                ]
            ],
            flip=s > 0,
        )
        for z in (-464, -516):
            rod("Brightwork", "Bumper", 10, (s * 801, 869, z), (s * 661, 1284, z), 8, 8)
        # Rebuild the mirror cups in the optical plane of the actual cameras.
        side = s > 0
        a = V((0.954 if side else 0.889, 0.002 if side else -0.006, -0.299 if side else 0.458)).normalized()
        u = V((0.018 if side else -0.017, 0.998, 0.064 if side else 0.049)).normalized()
        n = a.cross(u).normalized()
        p = V((1030 * s, 965, 375))
        rounded("Mirror cowl", "Bumper", 10, p + n * 49, 198, 101, 83, 28, 21, a, u, 6)
        ring("Rubber bead", "Vanes", 4, p + n * 15, 194, 98, 28, 17, 14, -a, u)
        rounded("Mirror shoe", "Vanes", 4, (833 * s, 842, 432), 73, 105, 24, 11, 4, X, Z)
        rod(
            "Mirror support", "Bumper", 10, (831 * s, 844, 433), p - X * s * 56 + n * 39 - Y * 22, 19, 14, 3
        )
        rod("Wiper spindle", "Vanes", 4, (590 * s, 840, 675), (590 * s, 880, 675), 15, 14, 3)


def wheels():
    for s, g, b in [(1, "RimL", "BrakeL"), (-1, "RimR", "BrakeR")]:
        n = X * s
        lathe(
            "Forged well",
            g,
            19,
            (0, 0, 0),
            n,
            [(-112, 246), (-110, 261), (97, 261), (102, 246), (84, 234), (-105, 234)],
            64,
            True,
        )
        lathe(
            "Diamond-cut bead",
            g,
            8,
            (0, 0, 0),
            n,
            [(87, 245), (99, 256), (112, 254), (114, 249), (113, 243), (108, 240), (84, 234)],
            72,
            True,
        )
        lathe(
            "Inner flange",
            g,
            7,
            (0, 0, 0),
            n,
            [(57, 237), (80, 242), (89, 243), (94, 234), (79, 226), (54, 228)],
            56,
            True,
        )
        lathe(
            "Ventilated rotor",
            g,
            7,
            (0, 0, 0),
            n,
            [(1, 178), (3, 195), (24, 195), (27, 187), (27, 84), (37, 71)],
            56,
        )
        lathe("Hub", g, 10, (0, 0, 0), n, [(27, 98), (41, 86), (46, 71), (85, 68), (88, 55), (88, 29)], 32)
        lathe("Centre cap", g, 19, (0, 0, 0), n, [(86, 33), (92, 33), (94, 30)], 32)
        lathe("Spun cap", g, 10, (0, 0, 0), n, [(92, 28), (96, 26)], 24)
        # Leading edge of the caliper sits inside the wheel barrel but
        # outboard of the rotor. Never parent the caliper to the rotating hub.
        p = V((s * 37, 0, -174))
        rounded("RS calliper", b, 3, p, 70, 234, 43, 29, 10, Z, Y)
        for h in (-61, 61):
            lathe("Piston housing", b, 3, p + Y * h, n, [(14, 33), (22, 32), (25, 28)], 14)
        for i in range(5):
            phi = tau * i / 5
            v = Y * cos(phi) + Z * sin(phi) * s
            u = n.cross(v)
            rows = []
            for h, w, d, k in [
                (34, 36, 74, 0),
                (55, 40, 82, 1),
                (82, 30, 86, 3),
                (158, 28, 99, 5),
                (219, 34, 105, 8),
                (239, 44, 100, 10),
            ]:
                rows.append([v * h + u * (k + u0) + n * (d + v0) for u0, v0 in arc(w * 2, 35, 5, 3)])
            grid("Star spoke", g, 10, rows, True, cap=True)
            mid = phi + pi / 5
            point = Y * cos(mid) * 49 + Z * sin(mid) * 49 * s
            lathe("Nut pocket", g, 19, point, n, [(73, 12), (90, 13), (93, 11)], 14)
            rod("Lug", g, 8, point + n * 90, point + n * 98, 8, 6, 1)
            for k in range(6):
                t = phi + k * tau / 30
                for d in (0, 1):
                    c = (Y * cos(t + d * 0.042) + Z * sin(t + d * 0.042)) * (177 - d * 24)
                    rod("Drilling", g, 19, c + n * 26.6, c + n * 27.4, 4, 6)


def body():
    PIGMENTS["Ruby"] = "970820"
    panels()
    face()
    tail()
    canopy()
    wheels()
