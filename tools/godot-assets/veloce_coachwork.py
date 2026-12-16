"""Veloce GT 02/A. Continuous station surfaces, four lined cut arches,
paired stripes, sill printing, spun rims and separate working light guides."""

import bpy
from math import sin, cos, pi, tau, sqrt
from mathutils import Vector as V
from veloce_form import X, Y, Z, SIDES, grid, pipe, plate, rod, rounded, ring, screw, lathe, arc

# Z, overall half beam, shoulder height, crown and shoulder inset.
STATIONS = [
    (-2330, 794, 716, 742, 85),
    (-2260, 846, 758, 778, 107),
    (-2100, 881, 787, 811, 122),
    (-1710, 907, 827, 862, 120),
    (-1500, 925, 842, 853, 129),
    (-1350, 930, 848, 846, 145),
    (-1060, 906, 817, 839, 137),
    (-765, 878, 812, 837, 112),
    (-180, 851, 805, 834, 105),
    (420, 863, 791, 824, 113),
    (890, 898, 811, 833, 158),
    (1150, 924, 833, 788, 217),
    (1350, 930, 848, 781, 349),
    (1580, 922, 819, 749, 360),
    (1830, 889, 738, 648, 367),
    (2100, 833, 606, 530, 334),
    (2240, 777, 518, 461, 266),
    (2310, 736, 468, 439, 145),
]


def station(z):
    i = next((k for k in range(len(STATIONS) - 1) if z <= STATIONS[k + 1][0]), len(STATIONS) - 2)
    a, b = STATIONS[i : i + 2]
    p = STATIONS[max(0, i - 1)]
    q = STATIONS[min(len(STATIONS) - 1, i + 2)]
    d = b[0] - a[0]
    t = (z - a[0]) / d
    return [
        a[j]
        + (b[j] - a[j]) * t * t * (3 - 2 * t)
        + d * t * (1 - t) * ((b[j] - p[j]) / (b[0] - p[0]) * (1 - t) - (q[j] - a[j]) / (q[0] - a[0]) * t)
        for j in range(1, 5)
    ]


def lower(z):
    radius = 391
    k = abs(abs(z) - 1350)
    if k <= radius:
        return 350 + sqrt(max(0, radius * radius - k * k))
    return max(175, 350 - (k - radius) * 10)


def flank(s, z, h, offset=0):
    w, top, _, _ = station(z)
    base = lower(z)
    t = max(0, min(1, (h - base) / (top - base)))
    lip = 1 - min(1, abs((abs(z) - 1350) / 455) ** 6)
    return V((s * (w - 28 * (1 - t) ** 3 * (1 - lip) - 38 * t**6 + offset), h, z))


def crown(s, z, t):
    w, h, y, inset = station(z)
    x = w - inset
    return V(
        (
            s * (x + (inset - 38) * t),
            h
            + (1 - t) ** 0.92 * (y - h + 34 * t)
            + 124 * t * (1 - t) * min(1, max(0, (z - 890) / 380)) * min(1, (2310 - z) / 300),
            z,
        )
    )


def hood(s, z, x):
    w, h, y, i = station(z)
    return V((s * x, y + 4.0 * (1 - (x / (w - i)) ** 2), z))


def stripe(s, z, point):
    return [point(s, z, x) for x in (9, 92, 181)]


def coachwork():
    # The upper sheet is continuous in the two end clips. Between the screens
    # only a turned rail runs along the door opening.
    zones = (-2330, -1670, 890, 2310)
    zz = set([r[0] for r in STATIONS] + [-1670] + list(range(-2300, 2301, 40)))
    for s in SIDES:
        for i in range(43):
            zz.add(round(s * 1350 + 391 * cos(pi * i / 42), 4))
        for t in SIDES:
            for d in [392, 395, 400, 404, 410]:
                zz.add(s * 1350 + t * d)
    zz = sorted(zz)
    for s in SIDES:
        for k in range(3):
            rs = [z for z in zz if zones[k] <= z <= zones[k + 1]]
            if k != 1:
                grid(
                    "Bonnet" if k else "Engine cover",
                    "Rosso",
                    5,
                    [
                        [hood(s, z, x) for x in (0, 9, 92, 181, 300, 415, station(z)[0] - station(z)[3])]
                        for z in rs
                    ],
                    flip=s > 0,
                )
                grid(
                    "Twin enamel band",
                    "Pearl",
                    6,
                    [[p + Y * 1.35 for p in stripe(s, z, hood)] for z in rs],
                    flip=s > 0,
                )
            else:
                grid(
                    "Belt pinch weld",
                    "Rosso",
                    5,
                    [[V((s * 680, station(z)[2], z)), crown(s, z, 0)] for z in rs],
                    flip=s > 0,
                )
        grid(
            "Rolled wing shoulders",
            "Rosso",
            5,
            [[crown(s, z, t) for t in (0, 0.12, 0.27, 0.46, 0.65, 0.79, 0.9, 0.964, 1)] for z in zz],
            flip=s > 0,
        )
        rows = []
        for z in zz:
            base = lower(z)
            high = station(z)[1]
            rows.append(
                [
                    flank(s, z, base + (high - base) * t)
                    for t in [0, 0.02, 0.07, 0.17, 0.35, 0.55, 0.69, 0.78, 0.85, 0.9, 0.94, 0.97, 0.99, 1]
                ]
            )
        grid("Flank skin", "Rosso", 5, rows, flip=s < 0)
        grid(
            "Folded lower return", "Shadow", 9, [[row[0], row[0] - X * 104 * s] for row in rows], flip=s > 0
        )
        for ax in SIDES:
            path = [r[0] for r in rows if abs(r[0].z - ax * 1350) <= 410]
            pipe("Rolled arch edge", "Rosso", 5, path, 4, 7)
            grid("Wheelhouse", "Shadow", 9, [[p - X * s * 4, p - X * s * 305] for p in path], flip=s > 0)
            plate(
                "Wheel tub",
                "Shadow",
                9,
                (s * 632, 340, ax * 1350),
                [(-410, -163), (410, -163)]
                + [(404 * cos(pi * i / 20), 408 * sin(pi * i / 20) + 15) for i in range(21)],
                12,
                Z,
                Y,
            )
        grid(
            "Carbon rocker",
            "Bumper",
            10,
            [
                [flank(s, z, h, o) for h, o in ((230, -20), (220, 17), (164, 31), (154, 35), (152, -102))]
                for z in range(-936, 937, 24)
            ],
            flip=s > 0,
        )
        pipe("Sill highlight", "Wing", 7, [flank(s, z, 161, 34) for z in range(-936, 937, 24)], 3)
        for z in range(-870, 910, 210):
            screw(flank(s, z, 184, 30), X * s, "Bright", 3.7)
        door = [
            flank(s, z, y, 1.9)
            for z, y in (
                (752, 802),
                (756, 774),
                (736, 682),
                (710, 520),
                (703, 364),
                (670, 258),
                (647, 227),
                (580, 224),
                (-576, 224),
                (-685, 232),
                (-709, 265),
                (-756, 430),
                (-773, 620),
                (-770, 713),
                (-758, 810),
            )
        ]
        # Follow the same station function at intermediate positions.
        seam = []
        for a, b in zip(door, door[1:]):
            n = max(1, int((b - a).length / 16))
            for j in range(n):
                p = a.lerp(b, j / n)
                seam.append(flank(s, p.z, p.y, 3.8))
        pipe("Door shutline", "Vanes", 4, seam, 1.85, 6)
        center = flank(s, -588, 742, 4)
        along = (flank(s, -538, 742) - flank(s, -638, 742)).normalized()
        rounded("Finger pocket", "Shadow", 9, center, 172, 33, 10, 14, 2, along, Y)
        rounded("Inset handle", "Rosso", 5, center + X * (s * 6), 148, 17, 14, 7, 3, along, Y)
        graphics(s)
    rounded("Aero floor", "Shadow", 9, (0, 157, -15), 1490, 4290, 30, 190, 7, X, Z)
    for z, front in [(890, True), (-1670, False)]:
        rounded("Glass base", "Vanes", 9, (0, 832 if front else 858, z), 1515, 24, 51, 10, 4)
    for x in (12, -660):
        lathe("Wiper grommet", "Vanes", 4, (x, 843, 852), Y, [(-13, 23), (5, 21), (11, 12)], 20)
    for s in SIDES:
        for z0, z1 in [(931, 2243), (-2300, -1680)]:
            path = []
            for j in range(55):
                z = z0 + (z1 - z0) * j / 54
                path.append(crown(s, z, 0) + Y * 0.8)
            pipe("Wing seam", "Vanes", 4, path, 1.45, 6)
        for x in (635, 699):
            z = 1630

            # Swept slots in both rising wings.
            def vent(i, j, dy):
                zv = z + j
                w, _, _, inset = station(zv)
                xp = x + i - 0.105 * j
                p = hood(s, zv, xp) if xp <= w - inset else crown(s, zv, (xp - (w - inset)) / (inset - 38))
                return p + Y * dy

            grid(
                "Wing louvre",
                "Shadow",
                9,
                [[vent(t, j, 4) for t in (-19, 0, 19)] for j in range(-102, 103, 17)],
                flip=s > 0,
            )
            pipe("Intake lip", "Rosso", 5, [vent(x0, y0, 4.7) for x0, y0 in arc(40, 208, 6)], 2.3, 6, True)
            for j in (-78, -39, 0, 39, 78):
                rod("Vent crossrib", "Vanes", 9, vent(-18, j, 5), vent(18, j, 5), 2.6, 6)


def graphics(s):
    # Printed white sweep above graphite, in contact with the actual flank.
    def band(z):
        k = z / 925
        return 487 - 64 * k - 53 * k * k, 234 + 32 * abs(k) + 102 * max(0, k) ** 1.5

    for region in [0, 1]:
        out = []
        for j in range(65):
            z = -935 + 1870 * j / 64
            h, b = band(z)
            span = min(1, (935 - z) / 138, (z + 935) / 110)
            low = h - (h - b) * span if region == 0 else h
            high = h if region == 0 else h + 154 * span
            out.append([flank(s, z, low + (high - low) * i / 7, 2.0) for i in range(8)])
        grid("Sweep", ["Bumper", "Pearl"][region], 4 if region == 0 else 6, out, flip=s < 0)
    for width, h, o, g in [(442, 430, 4, "Pearl"), (428, 417, 5.6, "Shadow")]:
        grid(
            "GT door plate",
            g,
            6,
            [
                [flank(s, 148 + width * i / 14 - width / 2, 539 + h * (j / 24 - 0.5), o) for j in range(25)]
                for i in range(15)
            ],
            flip=s < 0,
        )

    # Vector lettering reads in the correct direction on both doors.
    def letter(name, z, y, segments, h, w, offset):
        for x1, y1, x2, y2 in segments:
            unit = V((x2 - x1, y2 - y1)).normalized()
            a = V((-unit.y, unit.x)) * w * 0.5
            strip = []
            for i in range(8):
                pt = V((x1, y1)).lerp(V((x2, y2)), i / 7) * h
                strip.append(
                    [
                        flank(s, z - s * (pt.x + sign * a.x + pt.y * 0.11), y + pt.y + sign * a.y, offset)
                        for sign in (-1, 1)
                    ]
                )
            grid(name, "Pearl", 6, strip, flip=True)

    chars = {
        "A": [(0, 0, 0.38, 1), (0.38, 1, 0.76, 0), (0.13, 0.35, 0.63, 0.35)],
        "P": [(0, 0, 0, 0.99), (0, 0.93, 0.59, 0.93), (0.59, 0.93, 0.59, 0.48), (0.59, 0.48, 0, 0.48)],
        "E": [(0, 0, 0, 1), (0, 0.92, 0.6, 0.92), (0, 0.51, 0.5, 0.51), (0, 0.08, 0.6, 0.08)],
        "X": [(0, 0, 0.64, 1), (0.64, 0, 0, 1)],
    }
    for i, c in enumerate("APEX"):
        letter(c, -595 - s * (i - 1.98) * 97, 317, chars[c], 112, 18, 4.0)
    letter(
        "Race number",
        148 + s * 10,
        371,
        [(0, 0, 0, 1), (-0.28, 0.72, 0.01, 0.916), (-0.183, 0.069, 0.17, 0.069)],
        277,
        58,
        8,
    )
    chars.update(
        {
            "G": [
                (0.65, 0.94, 0, 0.94),
                (0, 1, 0, 0),
                (0, 0.08, 0.63, 0.08),
                (0.57, 0.05, 0.57, 0.53),
                (0.3, 0.48, 0.64, 0.48),
            ],
            "R": chars["P"] + [(0.26, 0.48, 0.65, 0)],
            "N": [(0, 0, 0, 1), (0, 0.95, 0.62, 0.06), (0.62, 0, 0.62, 1)],
            "D": [
                (0, 0, 0, 1),
                (0, 0.93, 0.49, 0.93),
                (0.43, 0.93, 0.62, 0.76),
                (0.61, 0.76, 0.61, 0.22),
                (0.64, 0.25, 0.44, 0.07),
                (0.45, 0.07, 0, 0.07),
            ],
            "I": [(0.28, 0, 0.28, 1)],
        }
    )
    for i, c in enumerate("GRAND PRIX"):
        if c != " ":
            letter("Grand Prix", 148 - s * (i - 4.1) * 34, 676, chars[c], 38, 7.3, 8)


def nose():
    # The return of each intake runs back to a perforated core. No decals.
    plate("Recess", "Back", 9, (0, 0, 2228), [(-665, 158), (665, 158), (435, 441), (-435, 441)], 30)
    plate("Inlet cells", "Louvres", 9, (0, 0, 2260), [(-597, 165), (597, 165), (419, 418), (-419, 418)], 5)
    for s in SIDES:
        profile = [
            (0, 444),
            (386, 443),
            (470, 447),
            (646, 475),
            (699, 480),
            (735, 466),
            (737, 411),
            (736, 180),
            (587, 175),
            (419, 403),
            (0, 406),
        ]
        plate("Nose surround", "Rosso", 5, (0, 0, 2270), [(s * x, y) for x, y in profile], 82, bevel=5)
        plate(
            "Entry sidewall",
            "Vanes",
            9,
            (0, 0, 2280),
            [(s * x, y) for x, y in [(560, 174), (601, 174), (415, 412), (391, 410)]],
            77,
            bevel=3,
        )
        p = V((s * 570, 441, 2310))
        a = V((1, 0.052 * s, 0)).normalized()
        u = V((-s * 0.052, 1, 0)).normalized()
        rounded("Headlight cove", "Shadow", 9, p, 292, 55, 29, 25, 7, a, u)
        ring("Polished lip", "Bright", 7, p + Z * 11, 281, 48, 21, 6, 3, a, u)
        rounded("Phosphor strip", "Leds", 20, p + Z * 16, 256, 26, 10, 12, 4, a, u)
        rounded("Turn guide", "Amber", 11, p + X * s * 107 - Y * 18 + Z * 16, 41, 5, 4, 2, 1, a, u)
        for t in (0, 1):
            a = V((1, -0.46 * s, 0)).normalized()
            u = V((0.46 * s, 1, 0)).normalized()
            p = V((s * (628 + 47 * t), 262, 2312))
            rounded("Air curtain channel", "Shadow", 9, p, 33, 155, 12, 13, 4, a, u)
            rounded("Air curtain inside", "Vanes", 4, p + X * s * 6 + Z * 6, 7, 139, 3, 3, 1, a, u)
        pipe(
            "Brake cooling lip",
            "Vanes",
            4,
            [(s * 425, 403, 2311), (s * 556, 209, 2312), (s * 580, 177, 2313), (s * 743, 177, 2313)],
            5,
        )
        for x in range(90, 710, 136):
            screw((x * s, 167, 2339), Y, "Bright", 3.7)
    contour = [
        (-802, 2083),
        (-788, 2298),
        (-738, 2350),
        (-540, 2352),
        (-482, 2339),
        (482, 2339),
        (540, 2352),
        (738, 2350),
        (788, 2298),
        (802, 2083),
    ]
    plate("Carbon splitter", "Bumper", 10, (0, 153, 0), contour, 24, X, Z, 5)
    pipe("Splitter lip", "Bright", 7, [(x, 158, z) for x, z in contour], 2.7)


def tail():
    rounded("Tail surround", "Rosso", 5, (0, 470, -2265), 1596, 551, 132, 90, 25, N=7)
    rounded("Blackout panel", "Shadow", 9, (0, 590, -2324), 1555, 187, 39, 42, 11)
    rounded("Perforated tail", "Louvres", 4, (0, 590, -2344), 1523, 147, 7, 34, 2)
    ring("Edge reveal", "Bumper", 10, (0, 590, -2353), 1538, 164, 37, 11, 8)
    plate(
        "Apron",
        "Shadow",
        9,
        (0, 0, -2291),
        [(-731, 157), (-642, 427), (642, 427), (731, 157)],
        131,
        bevel=14,
    )
    rounded("Lower mesh", "Louvres", 9, (0, 316, -2356), 1226, 174, 6, 35, 2)
    for s in SIDES:
        p = V((s * 474, 593, -2349))
        rounded("Ruby guide", "Vanes", 4, p, 497, 49, 15, 23, 5)
        rounded("Seamless light bar", "Stop", 11, p - Z * 9, 447, 17, 8, 7.8, 3)
        rounded("Rear turn guide", "Amber", 11, p + X * s * 176 - Y * 18 - Z * 8, 84, 6, 6, 2, 1)
        rounded("Reverse slit", "Reverse", 6, p - X * s * 172 - Y * 18 - Z * 8, 75, 5, 5, 2, 1)
        for x in [166, 535, 712]:
            screw((x * s, 463, -2331), -Z, "Wing", 4)
        for x in [280, 518, 681]:
            plate(
                "Extractor strake",
                "Bumper",
                10,
                (s * x, 0, 0),
                [(-2377, 122), (-2383, 350), (-2340, 409), (-2240, 416), (-2020, 148)],
                12,
                Z,
                Y,
                3,
            )
        pipe(
            "Apron edging",
            "Wing",
            7,
            [(s * 737, 155, -2352), (s * 657, 409, -2354), (s * 635, 430, -2354), (s * 0, 430, -2354)],
            4,
        )
        # Wing with closed section and drilled stays.
        p = V((s * 561, 785, -2091))
        rounded("Rear plinth", "Vanes", 4, p, 103, 179, 42, 22, 6, X, Z)
        rounded("Pedestal", "Wing", 7, p + Y * 23, 90, 151, 14, 21, 5, X, Z)
        for i in SIDES:
            for j in SIDES:
                screw(p + V((i * 33, 30, j * 59)), Y, "Bright", 4)
        plate(
            "Raked pylon",
            "Wing",
            7,
            (s * 561, 0, 0),
            [(-2028, 802), (-2148, 802), (-2235, 1244), (-2164, 1249)],
            26,
            Z,
            Y,
            7,
        )
        rounded("Upper saddle", "Bumper", 10, (s * 561, 1243, -2190), 76, 158, 28, 21, 5, X, Z)
        rounded("End fence", "Wing", 7, (s * 929, 1273, -2180), 281, 104, 19, 23, 6, Z, Y)
        for j in (-2241, -2117):
            screw((s * 939, 1276, j), X * s, "Bright", 5)
    rounded("Exhaust throat", "Shadow", 9, (0, 308, -2366), 254, 117, 43, 35, 9)
    ring("Inconel tailpipe", "Bright", 8, (0, 308, -2411), 246, 115, 31, 53, 18)
    ring("Exhaust sleeve", "Wing", 7, (0, 308, -2408), 210, 78, 16, 30, 3)
    section = [
        (-115, 5),
        (-110, 13),
        (-71, 19),
        (-25, 20),
        (35, 15),
        (95, 6),
        (117, 1),
        (117, -6),
        (16, -19),
        (-65, -14),
        (-108, -9),
    ]
    grid(
        "Incidence foil",
        "Wing",
        7,
        [
            [V((x, 1271 + y + 0.000012 * x * x, z - 2180)) for z, y in section]
            for x in [-924, -730, -420, 0, 420, 730, 924]
        ],
        True,
        cap=True,
    )
    rounded("Gurney tab", "Vanes", 10, (0, 1292, -2294), 1839, 27, 6, 2, 1)


def canopy():
    roof = [
        (-965, 598, 1269),
        (-916, 605, 1283),
        (-735, 611, 1303),
        (-360, 616, 1318),
        (35, 608, 1320),
        (185, 599, 1305),
        (215, 593, 1293),
    ]

    def top(z, w, h, x):
        return V((x, h - 29 * (x / w) ** 2, z))

    grid(
        "Roof panel",
        "Rosso",
        5,
        [[top(z, w, h, w * i / 16) for i in range(-16, 17)] for z, w, h in roof],
        flip=True,
    )
    for s in SIDES:
        grid(
            "Roof paint",
            "Pearl",
            6,
            [[top(z, w, h, x * s) + Y * 1.35 for x in (9, 92, 181)] for z, w, h in roof],
            flip=s > 0,
        )
        edge = [top(z, w, h, w * s) - Y * 8 for z, w, h in roof]
        pipe("Drip edge", "Rosso", 5, edge, 19, 14)
        pipe("Weatherstrip", "Vanes", 4, [p - 12 * Y for p in edge], 13)
        for tag, p0, p1, r in [
            ("A", (742, 831, 891), (591, 1264, 215), 21),
            ("B", (753, 854, -760), (606, 1261, -755), 17),
            ("Quarter", (766, 867, -1670), (598, 1241, -965), 28),
        ]:
            p = V((p0[0] * s, *p0[1:]))
            q = V((p1[0] * s, *p1[1:]))
            d = (q - p).normalized()
            rod(tag + " seal", "Vanes", 4, p - d * 24, q + d * 12, r + 3)
            if tag != "B":
                rod(tag + " pillar", "Rosso", 5, p + X * s * 13 - d * 12, q + X * s * 13 + d * 8, r, 20)
        start = V((742 * s, 833, 890))
        end = V((766 * s, 867, -1670))
        rod("Lower seal", "Vanes", 4, start, end, 16)
        rod("Belt moulding", "Bright", 7, start + s * X * 15, end + s * X * 15, 4)
        a = V((-0.018 * s, -0.013, 1)).normalized()
        u = V((-0.38 * s, 0.925, 0)).normalized()
        p = V((s * 768, 864, -1670))
        plate("Sail panel", "Rosso", 5, p, [(0, -9), (472, -9), (377, 212)], 23, a, u, bevel=4)
        pin = p + a * 310 + u * 77
        normal = u.cross(a).normalized() * s
        lathe("Filler recess", "Vanes", 4, pin, normal, [(4, 45), (14, 45), (16, 44)], 32)
        lathe(
            "Quick fill cap",
            "Bright",
            7,
            pin,
            normal,
            [(14, 41), (17, 41), (18, 37), (18, 25), (16, 23)],
            32,
        )
        lathe("Bayonet", "Wing", 7, pin, normal, [(16, 23), (17, 22)], 28)
        for k in range(6):
            phi = k * tau / 6
            screw(pin + normal * 18 + 31 * (a * cos(phi) + u * sin(phi)), normal, "Vanes", 2.5)
        # Work from the physical door mirror face transforms. Leave the live
        # reflection meshes and their UVs on the original mirror nodes.
        m = bpy.data.objects["left-door-mirror" if s == 1 else "right-door-mirror"].matrix_world
        p = V((987 * s, 918, 527))

        def car(axis):
            v = m.to_3x3() @ axis
            return V((v.x, v.z, -v.y)).normalized()

        a, u = car(X), car(Z)
        rounded("Head fairing", "Rosso", 5, p + a.cross(u) * 54, 210, 98, 100, 43, 33, a, u, 7)
        ring("Mirror seal", "Shadow", 9, p - a.cross(u) * 4, 193, 85, 32, 10, 12, a, u, 7)
        rounded("Mount foot", "Shadow", 9, (s * 839, 812, 640), 113, 26, 93, 12, 4)
        rod("Mirror stay", "Rosso", 5, (s * 834, 814, 644), (s * 967, 902, 563), 21, 18)
        rod("Lower brace", "Vanes", 4, (s * 834, 810, 647), (s * 965, 884, 568), 12)
    for z, w, h in (roof[0], roof[-1]):
        pipe("Header", "Vanes", 4, [top(z, w, h, w * i / 14) - Y * 16 for i in range(-14, 15)], 16)


def rims():
    for s in SIDES:
        # Stored around zero in game. Each shared mesh runs on two axles.
        name = "RimL" if s > 0 else "RimR"
        p = V((0, 0, 0))
        lathe(
            "Flow formed lip",
            name,
            7,
            p,
            s * X,
            [
                (-101, 254),
                (-92, 259),
                (96, 259),
                (103, 264),
                (108, 260),
                (108, 250),
                (103, 247),
                (97, 248),
                (90, 244),
                (-93, 244),
                (-101, 249),
            ],
            72,
            True,
        )
        lathe("Hub", name, 7, p, s * X, [(42, 75), (73, 73), (83, 58), (85, 31), (94, 27)], 40)
        for i in range(5):
            phi = tau * i / 5
            top = Y * cos(phi) + Z * sin(phi)
            across = Z * cos(phi) - Y * sin(phi)
            for k in SIDES:
                path = []
                for rr, ax, spread, w in [
                    (57, 63, 8, 36),
                    (79, 72, 16, 29),
                    (112, 83, 33, 23),
                    (173, 96, 50, 21),
                    (228, 101, 66, 21),
                    (247, 99, 71, 29),
                ]:
                    path.append(
                        [
                            top * rr + across * (k * spread + t) + X * s * (ax + z)
                            for t, z in arc(w, 22, 4, 2)
                        ]
                    )
                grid("Y spoke", name, 7, path, True, cap=True, flip=s < 0)
            q = p + top * 45
            lathe("Wheel stud", name, 8, q, X * s, [(76, 12), (86, 12), (90, 9)], 6, smooth=False)
        # Paired brake drillings on the rotating disc, fixed red calipers behind the spokes.
        for j in range(14):
            phi = j * tau / 14
            for rr, phase in ((145, -0.079), (182, 0.073), (194, 0.133)):
                mid = (Y * cos(phi + phase) + Z * sin(phi + phase)) * rr
                rod("Drilling", name, 19, mid + s * X * 23, mid + s * X * 24.4, 4, 8)
        lathe("Hub ring", name, 8, p, X * s, [(94, 26), (96, 24), (96, 21), (94, 19)], 36, True)
        rod("Valve", name, 10, Y * 241 - Z * 15 + X * s * 72, Y * 222 - Z * 15 + X * s * 84, 4.7)


def body():
    coachwork()
    nose()
    tail()
    canopy()
    rims()
