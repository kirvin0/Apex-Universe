"""05/B racing cell. The datum for the three thermometers, gates and hinge
axes is shared with the Godot moving parts (millimetres, driver +X)."""

from math import sin, cos, pi, tau
from veloce_form import V, X, Y, Z, SIDES, grid, pipe, lathe, rod, rounded, plate, arc, ring, thread

T = "Tub"


def box(label, p, w, h, d, f=5, r=4, b=0, a=X, u=Y, n=2):
    return rounded(label, T, f, p, w, h, d, r, b, a, u, n)


def cell():
    box("Continuous cabin floor", (0, 154, -65), 1130, 52, 1748, 5, 21)
    box("Rear compartment", (0, 435, -813), 1095, 562, 79, 4, 36)
    box("Front footwell seal", (0, 390, 727), 1116, 478, 66, 9, 47)
    box("Rear helmet shelf", (0, 671, -848), 925, 207, 103, 4, 36)
    # Close liner follows the roof, with no slab projecting through the roof scoop.
    grid(
        "Roof headliner",
        T,
        14,
        [
            [(x, h - 59 * (abs(x) / 383) ** 3.2, z) for x in (-387, -335, -244, -141, 0, 141, 244, 335, 387)]
            for z, h in [(-701, 990), (-537, 1029), (-345, 1049), (-180, 1042), (-27, 1023), (17, 1017)]
        ],
    )
    box("Rear bulkhead seal", (0, 789, -742), 875, 166, 63, 5, 49, 6)
    box("Upper rear closeout", (0, 902, -719), 772, 103, 63, 14, 31, 5)
    box("Tunnel", (0, 315, -218), 207, 291, 1079, 5, 28, 5)
    box("Tunnel clearcoat", (0, 459, -233), 216, 16, 1018, 5, 7, 2)
    for s in SIDES:
        box("Floor mat", (s * 317, 184, -5), 389, 908, 7, 17, 26, 1, X, Z)
        pipe("Footwell piping", T, 12, [(s * 317 + x, 188, z - 5) for x, z in arc(373, 889, 42, 3)], 1.9, 5, True)
        box("Door inner panel", (s * 549, 374, -39), 1461, 398, 49, 5, 42, 4, Z, Y)
        box("Door sill", (s * 537, 554, -61), 1369, 54, 55, 5, 20, 5, Z, Y)
        box("Window return", (s * 540, 413, -721), 178, 276, 51, 5, 25, 4, Z, Y)
        bar = [
            (s * 490, 344, -570),
            (s * 491, 335, -296),
            (s * 492, 342, 80),
            (s * 509, 380, 278),
            (s * 529, 461, 461),
        ]
        pipe("Door pull", T, 5, bar, 18, 9)
        pipe("Inlaid turquoise sill", T, 12, [(x - s * 14, y + 11, z) for x, y, z in bar], 4, 6)
        pipe("Door upper welt", T, 10, [(s * 522, 488, -635), (s * 520, 494, 55), (s * 524, 525, 397)], 8, 7)
        thread("Door seam", T, 12, [(s * 516, 484, -570), (s * 515, 488, 127), (s * 516, 511, 403)], 0.8, 8)
        pipe("Centre tunnel bead", T, 10, [(s * 102, 466, -672), (s * 102, 466, 263)], 5, 6)
        thread("Centre tunnel stitch", T, 12, [(s * 93, 468, -619), (s * 93, 468, 257)], 0.75, 7)
        # Cockpit shoulder returns meet the frame even with either window down.
        pipe(
            "Canopy lining",
            T,
            14,
            [
                (s * 488, 548, 670),
                (s * 486, 676, 515),
                (s * 469, 790, 372),
                (s * 444, 891, 211),
                (s * 414, 936, 89),
                (s * 397, 954, -16),
                (s * 393, 955, -405),
                (s * 396, 935, -540),
                (s * 415, 898, -674),
                (s * 425, 841, -800),
            ],
            24,
            9,
        )
        pipe(
            "Cage rear stay",
            T,
            10,
            [(s * 469, 500, -707), (s * 417, 884, -641), (s * 327, 976, -632), (0, 1009, -632)],
            23,
            10,
        )
        rod("Door lock", T, 7, (s * 531, 455, 209), (s * 520, 455, 209), 7, 9)
    pipe(
        "Header",
        T,
        14,
        [(x, 1027 - 67 * (abs(x) / 393) ** 3.2, -26) for x in (-399, -360, -281, -188, 0, 188, 281, 360, 399)],
        16,
        7,
    )


def seats():
    for s in SIDES:
        c = 282 * s
        # Hollow harness apertures in a profiled shell and separate thigh bolsters.
        box("Seat slider", (c, 198, -347), 326, 31, 544, 10, 9)
        box("Seat cushion upholstered", (c, 244, -320), 315, 93, 603, 2, 43, 12, n=4)
        rb = [
            (-126, -98),
            (-185, -51),
            (-207, 119),
            (-174, 189),
            (-97, 244),
            (-78, 329),
            (-61, 348),
            (61, 348),
            (78, 329),
            (97, 244),
            (174, 189),
            (207, 119),
            (185, -51),
            (126, -98),
        ]
        up = (Y - Z * 0.216).normalized()
        center = V((c, 541, -580))
        slots = [[(t * 56 + x, 200 + y) for x, y in arc(69, 32, 12, 3)] for t in SIDES]
        plate("Seat shell", T, 5, center, rb, 57, X, up, 6, slots)
        for t in SIDES:
            ring(
                "Belt grommet",
                T,
                4,
                center + up * 200 + X * t * 56 + up.cross(X) * -27,
                81,
                44,
                16,
                8,
                7,
                X,
                up,
                3,
            )
            box("Seat rail", (c + t * 157, 223, -350), 17, 42, 495, 4)
        box("Head pad", center + up * 279 + Z * 40, 158, 113, 42, 14, 32, 11, X, up, 3)
        box("Quilted backrest", center - up * 46 + Z * 44, 246, 423, 71, 2, 47, 9, X, up, 4)
        for t in SIDES:
            points = [
                (192, 257, -30, 35, 54),
                (189, 267, -177, 38, 70),
                (182, 271, -397, 40, 77),
                (181, 314, -465, 38, 75),
                (174, 401, -472, 40, 74),
                (157, 513, -498, 40, 64),
                (149, 609, -524, 46, 74),
                (158, 673, -556, 41, 60),
                (141, 706, -584, 33, 36),
                (97, 746, -610, 21, 24),
                (84, 843, -622, 15, 19),
            ]
            rows = []
            for j, (x, y, z, w, h) in enumerate(points):
                tangent = (
                    V(points[min(len(points) - 1, j + 1)][1:3]) - V(points[max(j - 1, 0)][1:3])
                ).normalized()
                normal = V((0, -tangent.y, tangent.x))
                rows.append(
                    [
                        V((c + t * (x + w * cos(i * tau / 12)), y, z)) + normal * (h * sin(i * tau / 12))
                        for i in range(12)
                    ]
                )
            grid("Seat bolster", T, 2, rows, True, cap=True, flip=t > 0)
            pipe("Seat bound edge", T, 12, [r[2] for r in rows], 1.28, 5)
            thread("Seat twin stitch", T, 12, [r[4] + Z * 0.8 for r in rows], 0.75, 7)
            # Seat belts path through the grommet, over the pad and into the lap buckle.
            path = [
                (56, 727, -703),
                (56, 736, -617),
                (59, 723, -565),
                (72, 690, -517),
                (80, 605, -478),
                (67, 526, -449),
                (52, 414, -401),
                (34, 327, -323),
                (14, 295, -288),
            ]
            grid(
                "Woven shoulder web",
                T,
                3,
                [
                    [(c + t * x + u, y, z - d) for u, d in [(-22, 1), (-20, 0), (0, -1), (20, 0), (22, 1)]]
                    for x, y, z in path
                ],
                flip=True,
            )
            for x, y, z in [(70, 541, -452), (46, 386, -376)]:
                ring(
                    "Harness slide", T, 8, (c + t * x, y, z + 1), 59, 32, 6, 6, 4, X, (Y - Z * 0.4).normalized(), 2
                )
                rod("Belt retainer", T, 7, (c + t * x - 26, y, z + 6), (c + t * x + 26, y, z + 6), 3, 8)
            grid(
                "Lap harness",
                T,
                3,
                [
                    [(c + t * x, y, z + dz) for dz in (-21, 21)]
                    for x, y, z in [
                        (177, 219, -308),
                        (153, 283, -324),
                        (123, 305, -321),
                        (36, 306, -295),
                        (10, 296, -286),
                    ]
                ],
                flip=t > 0,
            )
        lathe("Cam lock", T, 7, (c, 308, -279), Y, [(0, 27), (10, 32), (19, 29), (22, 22)], 18)
        rod("Harness release", T, 11, (c, 328, -279), (c, 332, -279), 14, 12)


def fascia():
    # Project the dash down towards the base of the screen and seat each
    # instrument on the cabin-facing side. The centre is left clear for vents.
    rows = []
    for z, h in [(243, 706), (250, 717), (267, 722), (340, 722), (440, 705), (545, 682), (634, 638), (720, 589)]:
        rows.append([(x, h - 17 * (x / 539) ** 4, z) for x in (-537, -442, -216, 0, 216, 442, 537)])
    grid("Leather crash pad", T, 1, rows, flip=True)
    box("Carbon instrument beam", (0, 584, 395), 1090, 207, 298, 5, 39, 9)
    box("Upper carrier", (0, 655, 316), 1079, 102, 149, 5, 28, 5)
    box("Crash pad seam", (0, 700, 245), 1050, 5, 8, 12, 2)
    pipe("Lower rail", T, 10, [(x, 614, 239) for x in (-530, -373, -130, 126, 477, 530)], 4, 6)
    # Sculpted cowl wraps the display rather than a rectangular instrument box.
    grid(
        "Instrument hood",
        T,
        5,
        [
            [(282 + w * x, y + h * v, z) for x, v in arc(2, 2, 0.81, 4)]
            for z, y, w, h in [
                (211, 750, 142, 54),
                (216, 750, 151, 61),
                (239, 744, 158, 68),
                (292, 736, 168, 67),
                (390, 708, 171, 45),
                (463, 683, 152, 34),
            ]
        ],
        True,
    )
    box("Instrument recess", (282, 731, 281), 289, 108, 112, 4, 43, 9, n=5)
    ring("Instrument bezel", T, 5, (282, 750, 210), 294, 107, 48, 31, 11, N=5)
    ring("Instrument sealing strip", T, 10, (282, 750, 217), 263, 88, 36, 8, 4, N=5)
    box("Instrument ink", (282, 750, 224), 273, 97, 5, 19, 37, n=5)
    for x, w in [(477, 97), (0, 231), (-444, 137)]:
        box("Vent interior", (x, 655, 241), w, 56, 11, 19, 26, n=4)
        ring("Vent machined rim", T, 7, (x, 655, 228), w, 55, 22, 12, 3, N=4)
        for t in [-1, 0, 1]:
            box("Vent louvre", (x, 655 + t * 12, 232), w - 14 - abs(t) * 4, 3.8, 11, 10, 1.7)
        if x == 0:
            box("Vent partition", (x, 655, 232), 9, 49, 12, 7)
        for j in [-1, 1] if x == 0 else [0]:
            box("Vent tab", (x + 48 * j, 655, 225), 31, 5, 9, 7, 2, 1)
    # Live secondary strip integrated into the centre vent mount, below switches.
    box("Lower console", (-238, 511, 250), 222, 59, 23, 5, 14, 3)
    ring("Telltale rail", T, 10, (-238, 513, 231), 199, 48, 12, 11, 3, N=3)
    for i, key in enumerate(["lights", "wipers", "hazard", "dim", "lamp"]):
        p = V((84 - 42 * i, 573, 242))
        lathe("Switch base", T, 8, p, -Z, [(-8, 10), (0, 10), (4, 9), (6, 6)], 10)
        lathe("Toggle", key + "_lever", 8, p, -Z, [(3, 4), (24, 3), (29, 5), (33, 4)], 9)
        for y in (-21, 21):
            rod("Toggle stop", T, 7, p + Y * y + Z * 6, p + Y * y - Z * 1, 3, 7)
    for i, label in enumerate(["oil", "water", "brake"]):
        p = V((-168 - i * 70, 573, 246))
        lathe("Gauge housing", T, 10, p, -Z, [(-10, 30), (10, 30), (17, 28)], 24)
        lathe("Gauge dial", T, 19, p, -Z, [(15, 27), (18, 27)], 28)
        lathe("Gauge chrome ring", T, 8, p, -Z, [(16, 31), (21, 30), (23, 29), (23, 27), (19, 26)], 32, True)
        for k in range(25):
            a = pi * 0.75 * (2 * k / 24 - 1)
            u = Y * cos(a) - X * sin(a)
            rod(
                "Scale",
                T,
                11 if k >= 21 else 6,
                p + u * (20 if k % 3 == 0 else 23) - Z * 19,
                p + u * 25 - Z * 19,
                0.64,
                4,
            )
        rod("Hub", T, 7, p - Z * 19, p - Z * 23, 3, 9)
        plate("Needle", label + "_needle", 11, p - Z * 21, [(-1, -6), (1, -6), (0.6, 24), (-0.6, 24)], 1)
    for i, label in enumerate(["fan", "temperature", "distribution"]):
        p = V(((1 - i) * 68, 484, 180))
        # Three track adjustments are on the horizontal console in front of the gate.
        lathe("Encoder seat", T, 10, p, Y, [(-18, 26), (-14, 28), (-10, 27)], 18)
        lathe(
            "Detent ring", label + "_spindle", 7, p, Y, [(-11, 24), (1, 24), (3, 21), (3, 17), (-11, 17)], 24, True
        )
        lathe("Encoder inset", T, 4, p, Y, [(-10, 16), (2, 16)], 20)
        box("Encoder base", (p.x, 467, p.z), 55, 5, 57, 4)
        rod("Encoder mark", label + "_spindle", 12, p + 3 * Y + 17 * Z, p + 3 * Y + 24 * Z, 1.35, 5)


def wheel():
    p = V((282, 610, 91))
    u = Y * cos(0.31) + Z * sin(0.31)
    n = X.cross(u)
    rods = [p + x * X + y * u for x, y in arc(292, 217, 83, 8)]
    pipe("Wheel suede", "Rim", 2, rods, 17, 12, True)
    pipe("Wheel inner welt", "Rim", 12, [pt - (pt - p).normalized() * 12 - n * 11 for pt in rods], 0.94, 5, True)
    rod("Wheel datum", "Rim", 3, p - 8 * X + u * 108.5, p + 8 * X + u * 108.5, 17.7, 18)
    rod("Steering column", T, 4, p + n * 12, p + n * 226, 35, 18)
    for s in SIDES:
        plate(
            "Wheel spoke",
            "Rim",
            7,
            p,
            [(s * x, y) for x, y in [(43, 34), (112, 24), (139, 14), (139, -11), (53, -16)]],
            17,
            X,
            u,
            3,
        )
        plate(
            "Steering insert",
            "Rim",
            10,
            p - n * 9,
            [(s * x, y) for x, y in [(66, 18), (114, 16), (130, 8), (128, -4), (68, -9)]],
            4,
            X,
            u,
            1,
        )
        key = "paddle_up" if s < 0 else "paddle_down"
        plate(
            "Paddle",
            key,
            7,
            p + X * s * 104 + n * 48,
            [(-9, -54), (9, -52), (14, 56), (5, 69), (-14, 68)],
            6,
            X,
            u,
            1.5,
        )
        rod("Paddle hinge", T, 4, p + n * 50 + s * 27 * X, p + n * 50 + s * 106 * X, 7, 8)
        for i in range(-2, 4):
            rod(
                "Paddle grip",
                key,
                10,
                p + s * 104 * X + n * 44 + i * 16 * u,
                p + s * 104 * X + n * 45 + i * 16 * u,
                3.4,
                8,
            )
    plate(
        "Bottom spoke",
        "Rim",
        7,
        p,
        [(-38, -31), (38, -31), (20, -109), (-20, -109)],
        16,
        X,
        u,
        3,
        [[(-25, -39), (25, -39), (13, -96), (-13, -96)]],
    )
    rounded("Hub cushion", "Rim", 4, p - n * 9, 117, 112, 44, 26, 8, X, u, 4)
    rounded("Hub carbon", "Rim", 5, p - n * 31, 101, 95, 9, 18, 3, X, u, 4)
    for s in SIDES:
        for i in (-1, 0, 1):
            o = p + X * (40 - 5 * abs(i)) * s + u * 33 * i - n * 35
            rod("Hub bolt", "Rim", 8, o, o - n * 4, 4, 9, 1)
            rod("Socket", "Rim", 19, o - n * 4, o - n * 4.2, 2, 6)


def linkage():
    # Three machined lanes linked through the neutral channel. The centre
    # lane has an extended detent at both ends for 7 and R.
    gate = [
        (-9, 57),
        (9, 57),
        (9, 9),
        (23, 9),
        (23, 41),
        (41, 41),
        (41, -41),
        (23, -41),
        (23, -9),
        (9, -9),
        (9, -57),
        (-9, -57),
        (-9, -9),
        (-23, -9),
        (-23, -41),
        (-41, -41),
        (-41, 41),
        (-23, 41),
        (-23, 9),
        (-9, 9),
    ]
    box("Gate recess", (0, 468, 40), 137, 15, 168, 19, 7, 1)
    plate("Shifter guide", T, 7, (0, 482, 40), arc(130, 159, 11, 4), 11, X, Z, 1.4, [gate])
    for s in SIDES:
        for t in SIDES:
            p = V((s * 52, 487, 40 + t * 65))
            rod("Gate fastener", T, 8, p, p + Y * 2.5, 5, 9, 1)
            rod("Hex recess", T, 4, p + Y * 2, p + Y * 3, 2.4, 6)
    p = V((0, 470, 40))
    lathe("Shifter shaft", "shifter", 8, p, Y, [(-8, 6), (26, 6), (33, 10), (87, 10), (92, 14), (97, 14)], 16)
    lathe("Lever collar", "shifter", 10, p, Y, [(75, 10), (78, 11), (82, 11), (85, 10)], 16)
    lathe(
        "Polished alloy knob",
        "shifter",
        8,
        p,
        Y,
        [(119 + 29 * sin(i * pi / 20), 29 * cos(i * pi / 20)) for i in range(-9, 10)],
        24,
    )
    for x, w, h, key in [
        (421, 52, 127, "pedal_clutch"),
        (292, 91, 76, "pedal_brake"),
        (183, 46, 124, "pedal_throttle"),
    ]:
        up = (Y + Z * 0.30).normalized()
        c = V((x, 273, 531))
        rod("Pedal arm", key, 10, (x, 410, 609), c + Z * 11, 8, 9)
        rounded("Perforated footplate", key, 7, c, w, h, 13, 9, 2, X, up, 3)
        for row in range(int(h / 16)):
            for col in range(int(w / 15)):
                pos = c + up * (row - (int(h / 16) - 1) / 2) * 15 + X * (col - (int(w / 15) - 1) / 2) * 14
                rod("Pedal insert", key, 9, pos - up.cross(X) * -6, pos - up.cross(X) * -7.7, 4.7, 7)


def interior():
    cell()
    seats()
    fascia()
    wheel()
    linkage()
