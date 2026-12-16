"""02/B: saddle-stitched cockpit. Coordinates relative to the Veloce master.
Never mix the hot instruments with the three adjustable racing encoders.
"""

from math import cos, sin, pi, tau
from mathutils import Vector as V
from veloce_form import X, Y, Z, SIDES, grid, plate, lathe, pipe, rod, rounded, ring, screw, thread, arc

T = "Tub"
D = -Z


def circle(x, y, r, n=16):
    return [(x + cos(i * tau / n) * r, y + sin(i * tau / n) * r) for i in range(n)]


def leather():
    # Keep one closed shell through the firewall, sills and rear parcel shelf.
    rounded("Continuous cabin floor", T, 17, (0, 282, -395), 1490, 2670, 55, 84, 8, X, Z)
    rounded("Front footwell bulkhead", T, 17, (0, 533, 942), 1520, 590, 78, 43, 11)
    rounded("Centre tunnel gearbox return", T, 17, (0, 405, 684), 277, 286, 505, 62, 20)
    rounded("Centre tunnel tail", T, 17, (0, 365, -875), 190, 181, 703, 48, 13)
    rounded("Rear compartment shield", T, 17, (0, 369, -1378), 1475, 186, 606, 46, 16)
    rounded("Rear compartment lining", T, 1, (0, 620, -1121), 1450, 491, 177, 49, 11)
    for k in range(-3, 4):
        rounded("Luggage rib", T, 2, (k * 137, 644, -1032), 122, 370, 42, 18, 6)
    rounded("Rear compartment", T, 17, (0, 551, -1648), 1532, 577, 113, 51, 10)
    rounded("Rear parcel", T, 2, (0, 824, -1339), 1503, 681, 63, 40, 13, X, Z)
    rounded("Roof headliner", T, 17, (0, 1254, -367), 1204, 1189, 55, 57, 14, X, Z)
    rounded("Roof front header", T, 1, (0, 1244, 187), 1171, 60, 61, 24, 12)
    rounded("Roof back header", T, 1, (0, 1225, -934), 1222, 57, 81, 27, 10)
    rounded("Mirror yoke", T, 4, (15, 1216, 216), 100, 29, 79, 14, 6)
    # The glass stays on the live optical rig. Keep its entire driver's face clear.
    a = V((0.97319, 0.00942, 0.2298))
    u = V((0.00942, 0.996688, -0.080775))
    n = a.cross(u)
    p = V((18, 1157, 280))
    rounded("Centre mirror housing", T, 4, p + n * 16, 229, 71, 29, 10, 5, a, u)
    ring("Centre mirror lip", T, 10, p - n * 2, 220, 66, 9, 10, 6, a, u)
    rod("Mirror stay", T, 10, (15, 1221, 237), (15, 1185, 303), 9, 16)
    rod("Ball joint", T, 4, (15, 1183, 296), (15, 1182, 316), 15, 16, 4)
    rod("Main roll cross tube", T, 5, (-565, 1203, 177), (565, 1203, 177), 19, 20)
    rod("Harness brace", T, 5, (-665, 863, -901), (665, 863, -901), 22, 20)
    for s in SIDES:
        # Contiguous return underneath the bright belt strips.
        rounded("Door pressed shell", T, 17, (730 * s, 565, -416), 2486, 560, 72, 37, 8, Z, Y)
        rounded("Sill inner bolster", T, 1, (695 * s, 337, -176), 1838, 122, 110, 34, 11, Z, Y)
        rounded("Leather door pad", T, 1, (700 * s, 613, -67), 1450, 401, 61, 55, 10, Z, Y)
        rounded("Leather window rail", T, 1, (710 * s, 804, -25), 1600, 79, 103, 30, 16, Z, Y)
        rounded("Inner door insert", T, 2, (669 * s, 634, -54), 1302, 239, 14, 55, 5, Z, Y)
        for k in (0, 1):
            path = [
                V((s * 660, 663 - 5 * k, -670)),
                V((s * 660, 739 - 5 * k, -335)),
                V((s * 660, 742 - 5 * k, 256)),
                V((s * 660, 735 - 5 * k, 297)),
                V((s * 660, 719 - 5 * k, 318)),
                V((s * 660, 522, 362 + 6 * k)),
            ]
            thread("Door top double seam", T, 12, path, 0.71, 6)
        center = V((s * 658, 665, 222))
        rounded("Release pocket", T, 9, center, 177, 73, 28, 12, 4, Z, Y)
        ring("Inner nickel frame", T, 8, center + X * (s * 12), 176, 74, 14, 31, 8, Z * s, Y)
        rounded("Release bar", T, 8, center - X * s * 21, 105, 14, 19, 6, 3, Z, Y)
        for j in SIDES:
            rod("Handle socket", T, 7, center + Z * j * 56, center + Z * j * 56 - X * s * 22, 8)
        rounded("Door pull", T, 14, (639 * s, 563, -167), 638, 98, 143, 45, 22, Z, Y)
        thread("Door armrest seam", T, 12, [(575 * s, 600, -438), (575 * s, 600, 96)], 0.75)
        if s > 0:
            rounded("Window switch bezel", T, 10, (618, 614, 23), 144, 9, 65, 4, 2, Z, Y)
            rounded("Window switch recess", T, 4, (618, 618, 23), 137, 6, 56, 3, 1, Z, Y)
        # Recessed tweeter bezel and a radial array of grille slats.
        q = V((s * 654, 484, 370))
        lathe("Door tweeter", T, 4, q, -X * s, [(0, 64), (9, 64), (11, 61), (11, 54), (7, 51)], 36)
        for j in range(-8, 9):
            h = (49**2 - (5.7 * j) ** 2) ** 0.5
            rod("Acoustic grille", T, 9, q + V((-s * 9, j * 5.7, -h)), q + V((-s * 9, j * 5.7, h)), 1.6, 5)
        rounded("Foot mat", T, 17, (399 * s, 311, 264), 471, 984, 10, 57, 2, X, Z)
        pipe(
            "Floor overlock",
            T,
            5,
            [(399 * s + x, 316.5, 264 + z) for x, z in arc(459, 974, 55, 7)],
            2.8,
            6,
            True,
        )
        path = [
            (711 * s, 315, 788),
            (705 * s, 809, 777),
            (687 * s, 897, 712),
            (550 * s, 1185, 207),
            (538 * s, 1204, 143),
            (547 * s, 1201, -681),
            (564 * s, 1183, -771),
            (688 * s, 777, -1418),
        ]
        pipe("Cage roof rail", T, 5, path, 23, 20)
        rod("Main roll upright", T, 5, (645 * s, 324, -796), (539 * s, 1205, -712), 23, 18)
        rod("Rear cross brace", T, 5, (559 * s, 1170, -755), (-538 * s, 815, -1281 - 78 * s), 21, 16)
        rod("A pillar Alcantara", T, 2, (728 * s, 825, 885), (580 * s, 1254, 210), 29, 18)
        rod("C pillar liner", T, 2, (742 * s, 836, -1665), (598 * s, 1238, -961), 28, 16)
        for z, y in ((-790, 323), (785, 320)):
            rounded("Cage foot", T, 10, (667 * s, y, z), 116, 122, 23, 12, 5, X, Z)
            for k in SIDES:
                screw((636 * s, y + 12, z + 38 * k), Y)
        for i in range(2):
            rod("Cage tie", T, 10, (554 * s, 1195, 115 - i * 761), (554 * s, 1195, 145 - i * 761), 26)


def seats():
    for s in SIDES:
        x = 365 * s
        for j in SIDES:
            rounded("Seat slider", T, 10, (x + 140 * j, 359, -455), 38, 511, 79, 14, 5, X, Z)
        rounded("Seat shell", T, 4, (x, 406, -421), 475, 550, 89, 61, 14, X, Z)
        rounded("Seat pan", T, 2, (x, 457, -413), 343, 501, 92, 42, 19, X, Z, 7)
        for j in range(4):
            rounded("Quilted backrest flute", T, 2, (x, 484, -570 + j * 109), 317, 115, 53, 24, 9, X, Z, 5)
        rounded("Woven shoulder pan stripe", T, 3, (x, 505, -399), 58, 463, 14, 6, 3, X, Z, 3)
        for k in SIDES:
            thread("Squab overlock", T, 12, [(x + 25 * k, 512, -612), (x + 25 * k, 512, -181)], 0.72)
        # Slots in the composite back connect both restraint belts to the bar.
        base = V((x, 767, -673))
        u = V((0, 0.982, -0.189)).normalized()
        a = X
        n = X.cross(u)
        holes = [[(j * 61 + i, b + 149) for i, b in arc(80, 57, 15)] for j in SIDES]
        contour = [
            (-165, -285),
            (-159, 71),
            (-130, 142),
            (-103, 294),
            (-91, 321),
            (-68, 332),
            (68, 332),
            (91, 321),
            (103, 294),
            (130, 142),
            (159, 71),
            (165, -285),
        ]
        plate("Seat back with pass-throughs", T, 1, base, contour, 77, X, u, 7, holes)
        rounded("Alcantara insert", T, 2, base - u * 66 + n * 45, 271, 351, 55, 25, 11, X, u)
        rounded("Head restraint cushion", T, 2, base + u * 254 + n * 42, 193, 142, 71, 42, 16, X, u)
        for j in SIDES:
            ring("Shoulder eyelet", T, 4, base + u * 149 + a * j * 61 + n * 35, 87, 64, 19, 12, 9, X, u)
            pts = []
            for h, z, c, w, d in [
                (411, -627, 181, 54, 52),
                (485, -560, 184, 64, 154),
                (556, -540, 187, 59, 158),
                (637, -561, 194, 61, 125),
                (771, -590, 201, 57, 123),
                (835, -618, 205, 59, 110),
                (874, -640, 202, 56, 94),
                (929, -670, 164, 50, 73),
                (987, -690, 128, 40, 67),
                (1044, -696, 112, 23, 58),
                (1082, -691, 95, 11, 40),
            ]:
                pts.append([V((x + j * c + i * w, h, z + b * d)) for i, b in circle(0, 0, 1, 18)])
            grid("Bucket shoulder", T, 14, pts, True, cap=True, flip=True)
            pipe("Shoulder piping", T, 5, [row[4] for row in pts], 1.6, 6)
            thread("Shoulder stitching", T, 12, [row[5] for row in pts], 0.82)
            path = [
                (x + j * 197, 505, -614),
                (x + j * 201, 548, -472),
                (x + j * 210, 555, -310),
                (x + j * 196, 533, -216),
                (x + j * 178, 468, -156),
            ]
            pipe("Outer hip bolster", T, 1, path, 55, 17)
            thread("Hip seam", T, 12, [V(p) + Y * 54 for p in path[1:-1]], 0.83)
            # Fold the belt over the backrest and tension it into the lap buckle.
            belt = [
                (x + j * 61, 869, -904),
                (x + j * 61, 913, -727),
                (x + j * 61, 913, -668),
                (x + j * 68, 889, -613),
                (x + j * 84, 812, -561),
                (x + j * 90, 730, -521),
                (x + j * 79, 629, -472),
                (x + j * 57, 533, -359),
                (x + j * 33, 520, -335),
            ]
            rows = []
            for i, b in enumerate(belt):
                t = (V(belt[min(len(belt) - 1, i + 1)]) - V(belt[max(0, i - 1)])).normalized()
                face = t.cross(X).normalized()
                rows.append([V(b) + X * xx + face * yy for xx, yy in arc(48, 4, 1.9, 2)])
            grid("Woven shoulder straps", T, 3, rows, True, cap=True)
            for k in SIDES:
                thread("Selvedge", T, 12, [V(b) + V((k * 21, 1, 2.1)) for b in belt[1:]], 0.44, 6)
            pos = V(belt[5]) + Z * 4
            vertical = V((0, 0.93, -0.365)).normalized()
            ring("Harness adjuster", T, 7, pos, 61, 39, 7, 7, 5, X, vertical)
            rod("Belt tongue", T, 8, pos - X * 28 + Z * 6, pos + X * 28 + Z * 6, 4)
        lathe("Cam lock", T, 8, (x, 511, -314), Y, [(0, 39), (10, 39), (16, 33), (17, 26)])
        rod("Rotary latch", T, 4, (x, 528, -314), (x, 532, -314), 25, 28)


def wheel():
    p = V((345, 777, 186))
    u = V((0, cos(0.28), sin(0.28)))
    n = X.cross(u)
    g = "Rim"

    def at(t):
        return X * sin(t) + u * cos(t)

    def rim(t, r=0, d=0):
        return p + at(t) * (163 + r) + n * d

    def grip(start, end, count, width, grade):
        rows = []
        for i in range(count + 1):
            t = start + (end - start) * i / count
            bulge = 5.0 * max(0, cos(t * 4 + 0.27)) ** 2 * max(0, 1 - abs(abs(t) - 1.38) * 1.32)
            rows.append(
                [
                    rim(t, (width + bulge) * cos(q * tau / 20) - bulge, width * 1.11 * sin(q * tau / 20))
                    for q in range(20)
                ]
            )
        grid("Wheel hide", g, grade, rows, True)

    grip(-pi, pi, 128, 18.3, 14)
    grip(-0.124, -0.006, 5, 18.94, 5)
    grip(-0.006, 0.124, 5, 18.94, 6)
    for t in (-2.45, -0.91, -0.129, 0.129, 0.91, 2.45):
        pipe(
            "Bound rim joint",
            g,
            9,
            [rim(t, 18.5 * cos(q * tau / 20), 20.6 * sin(q * tau / 20)) for q in range(20)],
            0.65,
            5,
            True,
        )
    for start, end in ((-2.94, -1.81), (-1.26, -0.195), (0.195, 1.26), (1.81, 2.94)):
        path = [rim(start + (end - start) * i / 116, -16.3, -9.6 + 1.6 * (-1) ** i) for i in range(117)]
        pipe("Baseball lace", g, 12, path, 0.67, 5)
    # Two low-profile thumb bridges keep all four native race functions
    # without obscuring the nine through holes in the three spokes.
    for direction in (X, -X, -u):
        b = direction.cross(n)
        origin = p - n * 9
        holes = [circle(71 + i * 30, 0, 10.5 - i * 1.36) for i in range(3)]
        plate(
            "Wheel spoke",
            g,
            7,
            origin,
            [(26, -29), (151, -16), (161, -10), (161, 10), (151, 16), (26, 29)],
            8,
            direction,
            b,
            1.5,
            holes,
        )
        if abs(direction.x) > 0.5:
            pivot = origin + direction * 103 + u * 30
            rounded("Thumb bridge", g, 4, pivot, 64, 28, 21, 10, 4, X, u)
            rounded("Spoke saddle", g, 10, pivot - u * 12 + n * 6, 49, 26, 10, 5, 2, X, u)
    lathe(
        "Horn mount",
        g,
        8,
        p,
        -n,
        [(-32, 46), (-16, 47), (-12, 52), (12, 52), (15, 49), (15, 37), (12, 34)],
        48,
    )
    lathe("Horn push", g, 14, p, -n, [(13, 36), (19, 35), (22, 32), (24, 27), (25, 20)], 48)
    lathe("Clip ring", g, 10, p, -n, [(15, 37), (21, 36), (21, 35), (16, 35)], 40, True)
    for k in range(6):
        screw(p + at(tau * k / 6) * 43 - n * 15, -n, g, 3.8)
    for i in (-1, 0, 1):
        v = u * 0.879 + X * 0.477
        rod(
            "Horn insignia",
            g,
            7,
            p + X * i * 7 - n * 25.55 - v * 5,
            p + X * i * 7 - n * 25.55 + v * 5,
            1.96,
            6,
        )
    rod("Column", T, 4, p + n * 19, (345, 696, 492), 32, 24)
    lathe("Steering boss", g, 10, p, n, [(18, 40), (29, 45), (34, 46), (54, 45), (72, 32)], 30)
    for s in SIDES:
        side = "paddle_down" if s == 1 else "paddle_up"
        q = p + X * (118 * s) + u * 14 + n * 41
        rounded("Magnetic paddle", side, 10, q, 24, 124, 11, 10, 4, X, u)
        rod("Paddle stalk", g, 4, p + n * 53, q, 8, 10)
        rounded("Paddle mark", side, 6, q + u * 43 - n * 6, 10, 1.9, 1, 1, 0, X, u)
        if s < 0:
            rounded("Paddle mark", side, 6, q + u * 43 - n * 6, 2, 10, 1, 1, 0, X, u)


def pedals():
    for key, x in (("clutch", 466), ("brake", 349), ("throttle", 232)):
        g = "pedal_" + key
        p = V((x, 536, 834))
        q = V((x, 392, 765))
        gas = key == "throttle"
        w, h = (47, 107) if gas else (69, 83)
        u = V((0, 0.975, 0.22)).normalized()
        rounded("Pedal pivot bracket", T, 4, p + Z * 45, 38, 51, 121, 15, 4)
        rod("Hinge axle", T, 7, p - X * 25, p + X * 25, 10, 14)
        rod("Pedal pushrod", g, 10, p, q + Z * 22, 10, 9)
        rounded("Backer", g, 9, q + Z * 13, w - 3, h - 2, 21, 9, 3, X, u)
        holes = [
            circle(i * 18, j * 17, 5.25, 10)
            for i in ([-0.5, 0.5] if gas else [-1, 0, 1])
            for j in (range(-2, 3) if gas else [-1.5, -0.5, 0.5, 1.5])
        ]
        plate("Drilled pedal", g, 7, q, arc(w, h, 9), 6, X, u, 1.15, holes)


def dashboard():
    # The upper instrument lip wraps the factory 306 x 103 mm display.
    rounded("Dash crossmember", T, 1, (0, 773, 608), 1411, 219, 284, 56, 26)
    rounded("Dashboard suede", T, 2, (0, 879, 576), 1394, 87, 298, 41, 23, N=8)
    rounded("Instrument nacelle", T, 2, (345, 966, 441), 376, 166, 140, 44, 21, N=8)
    rounded("Instrument binnacle", T, 4, (345, 967, 419), 345, 137, 104, 30, 11, N=7)
    ring("Instrument rolled reveal", T, 10, (345, 969, 357), 322, 118, 16, 15, 6, N=6)
    rounded("Instrument brow", T, 14, (345, 1037, 421), 361, 29, 181, 13, 9)
    for i in range(2):
        thread("Brow french seam", T, 12, [(176, 1034 + 4 * i, 330), (512, 1034 + 4 * i, 330)], 0.57)
        thread(
            "Passenger stitch",
            T,
            12,
            [(-681, 899 + 5 * i, 426), (-220, 899 + 5 * i, 426), (135, 899 + 5 * i, 426)],
            0.65,
        )
    for s in SIDES:
        m = V((s * 355, 918, 666))
        rounded("Demist grille", T, 9, m, 392, 57, 14, 16, 4, X, Z)
        for k in range(4):
            rounded("Demist slat", T, 10, m + V((0, 7, (k - 1.5) * 11)), 366, 4, 3, 1, 0, X, Z, 2)
    rounded("Windshield base", T, 4, (0, 816, 792), 1441, 74, 164, 34, 14)
    rounded("Lower padded fascia", T, 1, (-440, 727, 530), 566, 204, 150, 46, 13)
    rounded("Glove box surround", T, 9, (-395, 736, 466), 435, 158, 56, 22, 10)
    rounded("Bound glovebox", T, 2, (-395, 736, 455), 422, 147, 44, 16, 7)
    rounded("Glovebox latch", T, 10, (-395, 783, 431), 76, 12, 12, 5, 2)
    for x, y, z, key in (
        (76, 842, 414, "center_left"),
        (-76, 842, 414, "center_right"),
        (636, 832, 421, "left"),
        (-636, 832, 421, "right"),
    ):
        w = 148 if abs(x) < 100 else 131
        p = V((x, y, z))
        rounded("Vent barrel", T, 4, p + Z * 43, w, 69, 101, 34, 11)
        rounded("Vent throat", T, 19, p + Z * 4, w - 7, 54, 10, 26, 4)
        ring("Turned vent reveal", T, 8, p - Z * 9, w - 1, 59, 28, 16, 5.5, N=8)
        for j in (-1, 0, 1):
            rounded(
                "Louvre",
                "vent_" + key,
                15,
                p + V((0, j * 13, -6.8)),
                w - (25 if j else 14),
                4,
                8,
                1,
                0,
                N=2,
            )
        rounded("Vent tab", "vent_" + key, 7, p - Z * 12, 34, 6, 9, 2, 1.3, N=2)
    rounded("Instrument centre return", T, 15, (0, 701, 480), 288, 272, 91, 27, 14)
    rounded("Instrument auxiliary face", T, 1, (0, 758, 437), 272, 92, 42, 19, 6)
    rounded("Auxiliary switch panel", T, 2, (0, 685, 439), 267, 61, 44, 11, 6)
    for i, label in enumerate(("oil", "water", "brake")):
        p = V(((1 - i) * 83, 757, 413))
        lathe(
            "Instrument chrome bezel",
            T,
            8,
            p,
            D,
            [(-7, 37), (0, 37), (3, 35.6), (4, 33.2), (3, 32), (0, 32)],
            48,
            True,
        )
        rod("Dial disc", T, 19, p + Z * 3, p, 32.4, 48)
        for j in range(25):
            phi = (0.75 - j / 16) * pi
            v = Y * cos(phi) + X * sin(phi)
            a = V((v.y, -v.x, 0))
            rounded(
                "Scale",
                T,
                20 if j < 21 else 11,
                p + v * (27 if j % 4 else 26) - Z * 0.38,
                1 if j % 4 else 1.65,
                3 if j % 4 else 6,
                0.5,
                0.36,
                0,
                a,
                v,
                1,
            )
        lathe("Spindle", T, 8, p, D, [(1.5, 4.6), (3.8, 4.6), (4.1, 3.7)], 20)
        rounded("Pointer", label + "_needle", 11, p + Y * 10 - Z * 2, 2.35, 35, 1.4, 0.92, 0.3)
    for i, key in enumerate(("lamp", "lights", "wipers", "dim")):
        p = V((90 - i * 45, 686, 414))
        lathe("Toggle mounting nut", T, 7, p, D, [(-4, 14), (1, 14), (3, 12)], 8, smooth=False)
        lathe("Toggle cup", T, 4, p, D, [(3, 10.4), (6, 10.5), (7, 8)], 20)
        lathe(
            "Toggle shaft",
            key + "_lever",
            8,
            p,
            D,
            [(4, 6), (8, 5.2), (18, 3.9), (29, 6), (33, 5.5), (35, 3.7)],
            16,
        )
    p = V((-94, 686, 414))
    lathe("Emergency bezel", T, 8, p, D, [(-6, 18), (3, 18), (5, 16), (5, 12)], 32)
    lathe("Emergency switch", "hazard_cap", 11, p, D, [(1, 13), (10, 13), (14, 11), (16, 7)], 26)
    rounded("Lower panel", T, 2, (0, 601, 439), 264, 113, 68, 16, 6)
    for i, key in enumerate(("fan", "temperature", "distribution")):
        p = V(((1 - i) * 81, 612, 404))
        g = key + "_spindle"
        lathe("Knurled encoder", g, 4, p, D, [(-3, 24), (5, 24), (7, 23), (18, 22.9), (20, 21)], 32)
        lathe("Chrome ring", g, 7, p, D, [(13, 23), (14, 23.5), (16, 23.5), (17, 22)], 32, True)
        rounded("Index", g, 20, p + Y * 14 - Z * 20, 3.2, 12, 1, 1, 0)
        for j in range(28):
            v = X * sin(tau * j / 28) + Y * cos(tau * j / 28)
            rod("Knurl", g, 10, p + v * 23 - Z * 6, p + v * 23 - Z * 13, 0.97, 5)
        for j in range(-4, 5):
            phi = j * 0.1875 * pi
            v = X * sin(phi) + Y * cos(phi)
            rod("Index marks", T, 6, p + v * 28, p + v * 31, 1, 5)


def gate():
    rounded("Centre tunnel", T, 1, (0, 405, -81), 269, 292, 1097, 46, 16)
    rounded("Hand sewn tunnel top", T, 2, (0, 537, 12), 235, 48, 778, 23, 9)
    rounded("Sliding armrest", T, 1, (0, 559, -336), 247, 91, 399, 39, 19)
    for s in SIDES:
        for i in range(2):
            thread(
                "Armrest hem", T, 12, [(s * (82 + i * 5), 605, -501), (s * (82 + i * 5), 605, -166)], 0.72
            )
            thread(
                "Tunnel stitch", T, 12, [(s * (92 + i * 5), 561, -120), (s * (92 + i * 5), 561, 359)], 0.71
            )
    p = V((0, 568, 123))
    rounded("Shifter shadow", T, 4, p - Y * 7, 180, 220, 10, 19, 3, X, Z, 6)
    rounded("Shifter alloy plate", T, 7, p, 172, 211, 17, 18, 4, X, Z, 6)
    for s in SIDES:
        for j in SIDES:
            screw(p + V((70 * s, 9, 90 * j)), Y, T, 5.5)
    rounded("Shifter recessed well", T, 19, p + Y * 10, 129, 160, 6, 16, 2, X, Z)
    # A single milled opening on a rigid top plate. Three longitudinal
    # channels plus the inboard return with a dedicated central D/N/R path.
    slot = [
        (-53, -12),
        (-53, -60),
        (-50, -65),
        (-40, -65),
        (-37, -60),
        (-37, -12),
        (-23, -12),
        (-23, -60),
        (-20, -65),
        (-10, -65),
        (-7, -60),
        (-7, -12),
        (7, -12),
        (7, -60),
        (10, -65),
        (20, -65),
        (23, -60),
        (23, -12),
        (37, -12),
        (37, -60),
        (40, -65),
        (50, -65),
        (53, -60),
        (53, 60),
        (50, 65),
        (40, 65),
        (37, 60),
        (37, 12),
        (23, 12),
        (23, 60),
        (20, 65),
        (10, 65),
        (7, 60),
        (7, 12),
        (-7, 12),
        (-7, 60),
        (-10, 65),
        (-20, 65),
        (-23, 60),
        (-23, 12),
        (-37, 12),
        (-37, 60),
        (-40, 65),
        (-50, 65),
        (-53, 60),
    ]
    plate("Shifter open gate", T, 8, p + Y * 19, arc(134, 167, 13), 11, X, Z, 1.3, [slot])
    for s in SIDES:
        for j in SIDES:
            screw(p + V((54 * s, 25, 72 * j)), Y, T, 3.2)
    # The dual clutch selector moves in one rail. The paddles do the shifting.
    lathe(
        "Shifter shaft",
        "shifter",
        8,
        p + X * 15,
        Y,
        [(10, 6), (62, 6), (65, 8), (110, 8), (114, 11), (126, 11)],
        28,
    )
    lathe(
        "Shifter crown",
        "shifter",
        8,
        p + X * 15,
        Y,
        [(153 + 33 * sin(t), 33 * cos(t)) for t in [-1.40 + i * 2.94 / 22 for i in range(23)]],
        44,
    )


def interior():
    leather()
    seats()
    pedals()
    dashboard()
    wheel()
    gate()
