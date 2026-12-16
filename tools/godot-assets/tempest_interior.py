"""04/B carbon safety cell, bucket seats and driving hardware, in mm."""

from math import sin, cos, tau, pi
from veloce_form import (
    V,
    X,
    Y,
    Z,
    SIDES,
    COLORS,
    grid,
    plate,
    pipe,
    lathe,
    rounded,
    rod,
    arc,
    ring,
    screw,
    thread,
)
from veloce_interior import circle
from nord_coachwork import badge

T = "Tub"
F = -Z
COLORS.update({3: "ffc128", 5: "282831", 12: "e7a719", 18: "ffd836"})


def cell():
    rounded("Continuous cabin floor", T, 17, (0, 202, -101), 1430, 2000, 44, 31, 5, X, Z)
    rounded("Front footwell closure", T, 9, (0, 478, 871), 1446, 554, 68, 31, 8)
    rounded("Rear compartment firewall", T, 5, (0, 502, -958), 1434, 621, 62, 53, 12)
    rounded("Roof headliner", T, 2, (0, 1106, -345), 1100, 865, 38, 53, 8, X, Z)
    rounded("Inner header", T, 14, (0, 1104, 69), 1079, 49, 85, 18, 8)
    # Route the stalk over the top of the case, then down its back.
    rounded("Rearview socket", T, 4, (24, 1095, 125), 66, 29, 86, 13, 6)
    rod("Rearview stem", T, 10, (24, 1092, 134), (24, 1080, 246), 7, 24, 2)
    # This gimbal holds the original live mirror quad. The stalk ends
    # behind the reflective face, leaving its entire field unobstructed.
    n = V((0.96546, 0.00914, 0.26038)).normalized()
    up = V((0.00914, 0.99758, -0.06892)).normalized()
    c = V((24, 1028, 209))
    rounded("Mirror shell", T, 4, c + n.cross(up) * 11, 219, 64, 24, 13, 6, n, up, 9)
    ring("Mirror rim", T, 10, c - n.cross(up) * 4, 212, 58, 9, 6, 6, n, up, 9)
    rod("Mirror pivot", T, 4, (24, 1083, 244), (24, 1031, 237), 9, 24, 2)
    rod("Mirror swivel", T, 4, (24, 1032, 246), (24, 1032, 221), 13, 24, 3)
    for s in SIDES:
        rod("A pillar pad", T, 14, (s * 688, 707, 823), (s * 512, 1112, 76), 32, 18)
        rod("Inner cant rail", T, 2, (s * 525, 1105, 70), (s * 548, 1099, -758), 34, 16)
        rod("Cage roof hoop", T, 10, (s * 542, 1104, -735), (s * 634, 251, -930), 26, 14)
        rod("Cage rear stay", T, 10, (s * 578, 1063, -818), (-s * 535, 546, -894), 19, 14)
        p = V((s * 338, 227, 316))
        rounded("Floor mat", T, 17, p, 488, 958, 15, 51, 3, X, Z, 7)
        ring("Floor mat edge", T, 16, p + Y * 6, 477, 943, 49, 3, 4, X, -Z)

        # Recessed carbon door with diagonal suede insert and two rows of thread.
        def door(p):
            return V((p[0] * s, p[1], p[2]))

        rounded("Inner door moulding", T, 4, door((709, 472, -32)), 1778, 526, 85, 49, 15, Z, Y)
        rounded("Upper armrest rail", T, 14, door((691, 688, -25)), 1618, 106, 88, 32, 14, Z, Y)
        rounded("Window weatherstrip", T, 9, door((695, 728, -25)), 1632, 23, 51, 7, 5, Z, Y)
        profile = [(-740, 605), (-617, 660), (637, 650), (622, 438), (256, 374), (-587, 388)]
        plate("Door card", T, 2, door((666, 0, 0)), profile, 36, Z, Y, 11)
        plate(
            "Diagonal twill",
            T,
            5,
            door((647, 0, 0)),
            [(-661, 588), (627, 594), (624, 518), (-629, 449)],
            15,
            Z,
            Y,
            5,
        )
        for y in [638, 421]:
            thread(
                "Gold saddle seam",
                T,
                12,
                [door((645, y, -574)), door((645, y + 10, 201)), door((645, y - 4, 588))],
                0.87,
                6,
            )
        rounded("Window switch shelf", T, 14, door((654, 525, -207)), 653, 93, 136, 35, 16, Z, Y)
        rounded("Door grip", T, 4, door((652, 470, -80)), 338, 104, 121, 39, 16, Z, Y)
        thread("Door welt", T, 12, [door((585, 552, -485)), door((585, 552, 65))], 0.88, 5.5)
        p = door((627, 583, 264))
        rounded("Recess", T, 19, p, 194, 61, 34, 21, 5, Z, Y)
        ring("Pull surround", T, 7, p, 182, 55, 18, 21, 6, Z * s, Y)
        rounded("Machined lever", T, 8, p - X * s * 21, 138, 22, 18, 9, 4, Z, Y)
        for z in [155, 376]:
            screw(door((641, 585, z)), X * (-s), T, 4.3)
        rounded("Door bin", T, 5, door((660, 307, -76)), 1338, 138, 115, 41, 12, Z, Y)
        for k in range(14):
            rounded("Door grille", T, 9, door((601, 313, 259 + k * 16)), 7, 77, 5, 3, 1, Z, Y, 2)
    rod("Harness beam", T, 10, (-664, 843, -878), (664, 843, -878), 22, 16)


def buckets():
    for s in SIDES:
        x = 344 * s
        # The shoulder belts actually thread through the two seat openings.
        seat = V((x, 637, -630))
        u = V((0, 0.975, -0.222)).normalized()
        n = X.cross(u)
        slots = [[(a + j * 67, b + 165) for a, b in arc(84, 46, 16)] for j in SIDES]
        outline = [
            (-170, -306),
            (-198, 46),
            (-168, 142),
            (-128, 221),
            (-113, 345),
            (-92, 376),
            (-70, 384),
            (70, 384),
            (92, 376),
            (113, 345),
            (128, 221),
            (168, 142),
            (198, 46),
            (170, -306),
        ]
        plate("Carbon shell", T, 5, seat, outline, 64, X, u, 9, slots)
        rounded("Back insert", T, 2, seat + n * 46 - u * 52, 299, 388, 77, 40, 13, X, u)
        rounded("Head restraint", T, 14, seat + u * 284 + n * 41, 208, 177, 71, 41, 16, X, u)
        badge(T, 16, seat + u * 276 + n * 78, X, u, 18, 1)
        rounded("Seat slider", T, 10, (x, 257, -330), 386, 526, 78, 27, 6, X, Z)
        rounded("Squab frame", T, 5, (x, 309, -328), 457, 552, 87, 68, 15, X, Z)
        rounded("Squab", T, 2, (x, 356, -341), 321, 480, 88, 45, 17, X, Z)
        for k in range(4):
            rounded("Suede bolster", T, 14, (x, 389, -502 + 110 * k), 325, 110, 37, 18, 8, X, Z)
        for j in SIDES:
            path = [
                V((x + j * a, h, z))
                for a, h, z in [
                    (174, 380, -563),
                    (189, 436, -468),
                    (198, 455, -341),
                    (202, 440, -234),
                    (193, 419, -136),
                    (178, 361, -74),
                ]
            ]
            pipe("Lap bolster", T, 14, path, 52, 22)
            for d in [0, 5]:
                thread("Double stitching", T, 12, [p + Y * 51 + X * d * j for p in path[1:-1]], 0.96, 5)
            rows = []
            for h, z, c, w, d in [
                (348, -574, 181, 64, 76),
                (458, -503, 184, 64, 146),
                (580, -544, 189, 62, 122),
                (698, -570, 193, 51, 131),
                (769, -600, 184, 49, 101),
                (835, -652, 149, 48, 82),
                (896, -678, 122, 31, 62),
                (988, -709, 106, 17, 50),
                (1011, -715, 89, 13, 39),
            ]:
                rows.append([V((x + j * c + i * w, h, z + b * d)) for i, b in circle(0, 0, 1, 24)])
            grid("Acoustic shoulder", T, 14, rows, True, cap=True, flip=True)
            for k in [6, 7]:
                thread("Shoulder overlock", T, 12, [r[k] for r in rows], 0.9, 5.3)
            ring("Belt eye", T, 4, seat + u * 165 + j * X * 67 + n * 31, 98, 57, 20, 13, 9, X, u)
            belt = [
                (x + j * 67, 846, -877),
                (x + j * 67, 800, -719),
                (x + j * 67, 799, -647),
                (x + j * 73, 783, -583),
                (x + j * 82, 720, -558),
                (x + j * 79, 624, -538),
                (x + j * 78, 564, -516),
                (x + j * 59, 485, -435),
                (x + j * 39, 433, -324),
                (x + j * 21, 423, -266),
            ]
            grid(
                "Six point harness",
                T,
                3,
                [
                    [
                        V(p) + X * a + Y * (b if i < 2 or i > 6 else 0) + Z * (0 if i < 2 or i > 6 else b)
                        for a, b in arc(54, 4, 1.8, 2)
                    ]
                    for i, p in enumerate(belt)
                ],
                True,
                cap=True,
            )
            q = V(belt[5])
            ring("Belt adjuster", T, 8, q + Z * 6, 69, 32, 5, 9, 6, X, u)
            rod("Tension bar", T, 7, q - X * 30 + Z * 14, q + X * 30 + Z * 14, 4.1)
            rounded("Buckle tongue", T, 7, (x + j * 50, 429, -274), 57, 47, 19, 6, 3, X, Z)
            rod("Lap belt", T, 3, (x + j * 146, 395, -288), (x + j * 48, 427, -274), 17, 10, 2)
        lathe("Cam lock", T, 10, (x, 417, -274), Y, [(0, 42), (22, 42), (27, 37), (29, 25)], 26)
        rounded("Release key", T, 7, (x, 452, -274), 69, 20, 14, 6, 2, X, Z)


def fascia():
    # The underside ends before the pedal box, leaving a continuous footwell.
    rows = []
    for x in (-718, -648, -459, -222, -171, 0, 158, 483, 638, 718):
        b = abs(x) * 0.038
        rows.append(
            [
                (x, y, z + b)
                for z, y in (
                    (393, 603),
                    (371, 644),
                    (371, 698),
                    (388, 726),
                    (397, 735),
                    (413, 740),
                    (545, 747),
                    (666, 744),
                    (760, 720),
                    (819, 708),
                    (834, 690),
                    (790, 611),
                )
            ]
        )
    grid("Suede fascia", T, 2, rows, True, cap=True)
    rounded("Carbon waist", T, 5, (0, 661, 419), 1395, 150, 76, 39, 12)
    rounded("Passenger knee bolster", T, 4, (-414, 548, 554), 494, 110, 183, 32, 12)
    for k in (0, 5):
        thread(
            "Dash double seam",
            T,
            12,
            [(x, 735 + k * 0.4, 396 + abs(x) * 0.038 + k) for x in range(-623, 636, 32)],
            0.8,
            5.3,
        )
        thread("Carbon brow", T, 12, [(x, 627 + k, 379) for x in (-665, -437, -176)], 0.8)
    for s in SIDES:
        for i in range(6):
            rounded("Demister slot", T, 19, (s * 556, 740, 484 + i * 16), 99, 7, 9, 3, 1, X, Z, 2)
    # The two original active display surfaces seat against these lips.
    hood = [(-195, -76), (-209, 12), (-156, 79), (-140, 83), (140, 83), (156, 79), (209, 12), (195, -76)]
    centre = V((344, 822, 412))
    plate("Instrument cowl", T, 14, centre, hood, 103, X, Y, 9)
    plate("Hood lining", T, 4, centre - Z * 53, [(x * 0.94, y * 0.91) for x, y in hood], 16, X, Y, 4)
    rounded("Gauge pocket", T, 19, (344, 822, 354), 313, 124, 23, 21, 5)
    ring("Cluster reveal", T, 10, (344, 822, 344), 299, 114, 12, 8, 7, -X, Y)
    rounded("Engine monitor", T, 4, (0, 798, 461), 222, 96, 79, 11, 5)
    rounded("Monitor foot", T, 9, (0, 746, 460), 165, 32, 74, 9, 4)
    ring("Monitor surround", T, 10, (0, 798, 423), 205, 77, 8, 6, 6, -X, Y)
    for x, w in [(-601, 132), (-106, 202), (106, 202), (601, 132)]:
        c = V((x, 671, 363 + abs(x) * 0.024))

        def vent(width, height, d):
            a = width * 0.5
            return [(-a + d, -height), (-a, 0), (-a + d, height), (a - d, height), (a, 0), (a - d, -height)]

        plate("Vent cup", T, 4, c, vent(w, 48, 30), 63, X, Y, 4)
        plate("Duct lining", T, 19, c - Z * 31, vent(w - 12, 39, 25), 12, X, Y, 2)
        plate("Nickel bezel", T, 8, c - Z * 38, vent(w - 6, 43, 29), 13, X, Y, 1.8, [vent(w - 20, 36, 23)])
        for y in [-22, 0, 22]:
            rounded("Register vane", T, 10, c + Y * y - Z * 38, w - 32 - abs(y) * 1.5, 6, 12, 2, 1.5)
        rounded("Vent slider", T, 7, c - Z * 45, 42, 6, 6, 2, 1)
        rounded("Vent gold pinstripe", T, 12, c - Y * 32 - Z * 45, w - 70, 3, 3, 1, 0)
    # A shallow switch bridge lives just above the tunnel, not inside it.
    rounded("Switch bridge", T, 5, (0, 540, 417), 302, 159, 90, 18, 8)
    rounded("Recessed switch panel", T, 4, (0, 542, 370), 282, 146, 12, 15, 4)
    for i, role in enumerate(("lights", "wipers", "hazard", "dim", "lamp")):
        x = (2 - i) * 52
        p = V((x, 580, 358))
        g = role + "_cap"
        rounded("Key well", T, 19, p, 48, 39, 18, 5, 2)
        rounded("Rocker", g, 11 if i == 2 else 10, p + F * 10, 41, 30, 17, 5, 2)

        # Moulded, backlit international symbols. The ink travels with each key.
        def glyph(points, loop=False):
            pipe("Switch pictogram", g, 20, [(x + dx, 580 + dy, 338.6) for dx, dy in points], 1.05, 7, loop)

        def arc_mark(cx, cy, r, a, b):
            return [
                (cx + r * cos(a + (b - a) * j / 14), cy + r * sin(a + (b - a) * j / 14)) for j in range(15)
            ]

        if role == "lights":
            glyph(arc_mark(-2, 0, 8, pi / 2, 1.5 * pi), True)
            for y in (-5, 0, 5):
                glyph([(2, y), (10, y - 2)])
        elif role == "wipers":
            glyph(
                [(-6, -5), (-12, 5)] + arc_mark(0, -17, 25, 2.0, 1.14) + [(12, 5), (6, -5), (0, -4)], True
            )
            glyph([(0, -7), (-5, 4)])
        elif role == "hazard":
            glyph([(0, 9), (-10, -8), (10, -8)], True)
            glyph([(0, 2), (-3, -4), (3, -4)], True)
        elif role == "dim":
            glyph(arc_mark(0, 0, 4.7, 0, tau)[:-1], True)
            for k in range(8):
                a = k * pi / 4
                glyph([(r * cos(a), r * sin(a)) for r in (7.5, 10.2)])
        else:
            glyph([(-10, 1), (-7, 7), (7, 7), (10, 1)], True)
            for k in (-1, 0, 1):
                glyph([(k * 5, -2), (k * 8, -8)])
    for i, role in enumerate(("fan", "temperature", "distribution")):
        p = V(((1 - i) * 87, 510, 349))
        g = role + "_spindle"
        lathe("Rotary base", T, 19, p, F, [(-25, 36), (-1, 35), (3, 34)], 56)
        # A fixed display inside the annular encoder, with a rotating brass index.
        lathe(
            "Rotary ferrule",
            g,
            7,
            p,
            F,
            [(0, 29), (6, 30), (19, 29), (22, 27), (22, 22), (19, 21), (0, 21)],
            64,
            True,
        )
        lathe("Rotary face", T, 19, p, F, [(6, 20.8), (21, 20.8), (22, 20)], 56)
        for k in range(36):
            pt = p + 29.7 * (cos(k * tau / 36) * X + sin(k * tau / 36) * Y)
            rod("Knurl", g, 10, pt + F * 5, pt + F * 16, 1.2, 6)
        for k in range(-6, 7):
            a = k * pi / 16
            tip = Y * cos(a) + X * sin(a)
            rod(
                "Scale",
                T,
                7 if k % 3 else 6,
                p + tip * 31 + F * 3.5,
                p + tip * 34 + F * 3.5,
                0.7 if k % 3 else 1.1,
                6,
            )
        rounded("Dial indicator", g, 3, p + Y * 25 + F * 22, 4, 7, 2.8, 1)
    for s in SIDES:
        for y in [477, 604]:
            screw((s * 134, y, 363), F, T, 3.8)


def wheel():
    p = V((344, 661, 168))
    u = V((0, cos(0.30), sin(0.30)))
    n = X.cross(u)
    g = "Rim"

    def shape(t):
        return X * 148 * sin(t) + u * 130 * cos(t) * (1 + 0.44 * sin(t) ** 2)

    def skin(t, f, m=1):
        a = (shape(t + 0.001) - shape(t - 0.001)).normalized()
        out = n.cross(a).normalized()
        swell = 4 * max(0, (abs(sin(t)) - 0.7) / 0.3) * sin(3 * t) ** 2
        return (
            p
            + shape(t)
            + out * ((18 + swell) * cos(f) * m - swell)
            + n * (20 + 1.4 * abs(sin(t))) * sin(f) * m
        )

    grid(
        "Flat bottom steering rim",
        g,
        14,
        [[skin(i * tau / 144, k * tau / 24) for k in range(24)] for i in range(144)],
        True,
        True,
    )
    grid(
        "Yellow centre mark",
        g,
        3,
        [[skin(0.038 * i, k * tau / 24, 1.029) for k in range(24)] for i in (-1, 0, 1)],
        True,
    )
    for f in (pi * 1.14, pi * 1.22):
        thread("Hand cross stitch", g, 12, [skin(i * tau / 124, f, 1.006) for i in range(125)], 0.66, 4.7)
    plate(
        "Steering spider",
        g,
        7,
        p,
        [
            (-151, -18),
            (-144, 26),
            (-76, 24),
            (-52, 31),
            (52, 31),
            (76, 24),
            (148, 21),
            (149, -18),
            (78, -21),
            (31, -43),
            (19, -135),
            (-19, -135),
            (-31, -43),
            (-78, -21),
        ],
        14,
        X,
        u,
        3,
    )
    contour = [(-59, -24), (-39, -45), (39, -45), (59, -24), (59, 24), (39, 45), (-39, 45), (-59, 24)]
    plate("Horn bevel", g, 10, p - n * 14, contour, 27, X, u, 5)
    plate("Horn", g, 1, p - n * 27, [(x * 0.9, y * 0.89) for x, y in contour], 8, X, u, 3)
    badge(g, 7, p - u * 4 - n * 31.7, -X, u, 10, 1)
    lathe("Column", T, 4, p, n, [(21, 46), (82, 41), (145, 58), (265, 55)], 32)
    for s in SIDES:
        for a, b in [(39, 25), (39, -25), (130, -12), (130, 12), (10, -112)]:
            screw(p + X * s * a + u * b - n * (31 if a == 39 else 7), -n, g, 3.1)
        rounded("Button carrier", g, 4, p + X * s * 93 - n * 9, 67, 40, 13, 7, 2, X, u)
        for a in (74, 112):
            rod(
                "Spoke screw",
                g,
                10,
                p + X * s * a + u * 15 - n * 13,
                p + X * s * a + u * 15 - n * 18,
                3.3,
                9,
            )
        role = "paddle_up" if s < 0 else "paddle_down"
        b = p + X * s * 100 + n * 40
        plate(
            "Shift paddle",
            role,
            7,
            b,
            [
                (s * x, y)
                for x, y in [(-16, -42), (13, -39), (22, 32), (13, 72), (4, 84), (-9, 84), (-14, 62)]
            ],
            9,
            X,
            u,
            2,
        )
        rounded("Paddle symbol", role, 19, b + u * 62 - n * 5, 17, 3, 2, 1, 0, X, u)
        if s < 0:
            rounded("Paddle plus", role, 19, b + u * 62 - n * 5, 3, 17, 2, 1, 0, X, u)
        rod("Paddle bearing", T, 10, p + n * 50, p + X * s * 100 + n * 40, 11, 14, 1.2)
    for x, g, w, h in [(344, "pedal_brake", 87, 111), (240, "pedal_throttle", 62, 145)]:
        axis = V((0, 0.959, 0.284)).normalized()
        q = V((x, 341, 756))
        rod("Pedal arm", g, 10, (x, 441, 813), q, 10, 12, 1)
        rounded("Pedal back", g, 9, q + Z * 5, w + 5, h + 5, 9, 9, 2, X, axis)
        holes = [
            circle((j - (cols - 1) / 2) * 17, (k - (rows - 1) / 2) * 18, 5.6, 10)
            for cols, rows in [(4, 5) if w == 87 else (3, 7)]
            for j in range(cols)
            for k in range(rows)
        ]
        plate("Drilled pedal", g, 7, q, arc(w, h, 9), 6, X, axis, 1, holes)
    rod("Pedal pivot", T, 10, (192, 437, 812), (431, 437, 812), 11)
    for x in (210, 382):
        rounded("Pivot mount", T, 10, (x, 438, 838), 20, 51, 70, 6, 2)


def selector():
    # Selector cassette. The guide slot admits neutral, reverse and forward travel.
    rows = []
    for z, h, w in [
        (-924, 506, 157),
        (-580, 458, 139),
        (-312, 443, 127),
        (0, 438, 124),
        (176, 447, 126),
        (373, 470, 140),
        (590, 595, 152),
    ]:
        rows.append(
            [
                (x, h - 12 + y, z)
                for x, y in [
                    (-w, -258),
                    (-w, 0),
                    (-w + 4, 8),
                    (-w + 14, 12),
                    (-w + 22, 12),
                    (-w * 0.45, 12),
                    (0, 12),
                    (w * 0.45, 12),
                    (w - 22, 12),
                    (w - 14, 12),
                    (w - 4, 8),
                    (w, 0),
                    (w, -258),
                ]
            ]
        )
    grid("Carbon spine", T, 5, rows, True, cap=True)
    for s in SIDES:
        curve = [V(row[-4 if s > 0 else 3]) for row in rows]
        for dx in [4, 10]:
            thread("Tunnel seams", T, 12, [p + Y * 0.65 - X * dx * s for p in curve], 0.93, 6)
    # Rubber-lined storage recess follows the rake of the tunnel.
    rake = V((0, 0.116, 1)).normalized()
    slot = V((0, 458, 263))
    rounded("Tray", T, 4, slot, 195, 137, 19, 19, 5, X, rake)
    rounded("Tray shadow", T, 19, slot + Y * 9, 177, 116, 3, 14, 1, X, rake)
    for i in range(-5, 6):
        rounded("Rubber rib", T, 14, slot + Y * 11 + rake * i * 9, 149, 4, 3, 2, 1, X, rake)
    p = V((0, 452, 54))
    rounded("Selector pad", T, 4, p, 197, 269, 42, 19, 6, X, Z)
    plate(
        "Brushed transmission gate", T, 10, p + Y * 25, arc(175, 250, 15), 11, X, Z, 1.7, [arc(56, 158, 13)]
    )
    rounded("Gate shadow", T, 19, p + Y * 21, 74, 164, 5, 12, 2, X, Z)
    for x in [-71, 71]:
        for z in [99, -99]:
            screw(p + X * x + Z * z + Y * 30, Y, T, 6)
    for s in SIDES:
        rounded("Slide rail", T, 8, p + X * s * 32 + Y * 33, 6, 145, 7, 2, 1, X, Z)
        for z in [-39, 36]:
            screw(p + X * s * 54 + Y * 30 + Z * z, Y, T, 4)
    q = V((0, 470, 54))
    # The low DCT selector clears all three dials in the driver's sightline.
    lathe("Shift stem", "shifter", 8, q, Y, [(-22, 12), (8, 12), (17, 11), (46, 11), (51, 15)], 24)
    for k in (-1, 1):
        rounded("Selector side", "shifter", 7, q + X * (18 * k) + Y * 67, 6, 67, 35, 3, 1.6)
    rounded("Selector grip", "shifter", 4, q + Y * 69, 37, 69, 42, 9, 6)
    rounded("Gold index", "shifter", 3, q + Y * 71 + F * 21, 5, 40, 2, 2, 0.8)
    rounded("Black slide", "shifter", 4, q + Y * 15, 47, 5, 102, 9, 2, X, Z)
    rounded("Rear tunnel pad", T, 14, (0, 442, -421), 218, 409, 52, 36, 14, X, Z)
    for s in SIDES:
        thread("Rear pad seam", T, 12, [(s * 90, 468, -560), (s * 90, 468, -236)], 0.8, 5)


def interior():
    cell()
    buckets()
    fascia()
    wheel()
    selector()
