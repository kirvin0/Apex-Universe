"""Nord RS / 03B. Cabin datum and optical hard points from the production rig.
Positions in millimetres. Each moving control owns a separate draw group.
"""

from math import sin, cos, tau, pi
from veloce_form import (
    V,
    X,
    Y,
    Z,
    SIDES,
    arc,
    grid,
    rounded,
    rod,
    pipe,
    thread,
    screw,
    plate,
    lathe,
    ring,
)
from veloce_interior import seats, circle
from nord_coachwork import badge

T = "Tub"
D = -Z


def monocoque():
    rounded("Continuous cabin floor", T, 17, (0, 218, -298), 1594, 2242, 92, 44, 9, X, Z)
    rounded("Lined cabin firewall", T, 17, (0, 523, 718), 1570, 644, 89, 26, 8)
    rounded("Rear compartment", T, 17, (0, 534, -1340), 1450, 638, 232, 41, 12)
    rounded("Finished rear shelf", T, 14, (0, 832, -1376), 1572, 401, 67, 25, 8, X, Z)
    rounded("Roof headliner", T, 17, (0, 1275, -519), 1304, 957, 43, 21, 5, X, Z)
    rounded("Roof headliner rail", T, 14, (0, 1264, -105), 1276, 114, 49, 21, 7, X, Z)
    rod("Cage harness bar", T, 10, (-682, 868, -917), (682, 868, -917), 23, 18)
    rounded("Cross brace gusset", T, 4, (0, 990, -1048), 142, 82, 56, 17, 5)
    for s in SIDES:
        for i in SIDES:
            screw(V((s * 51, 990 + i * 23, -1019)), Z, T, 5)
        rod("Cage upright", T, 4, (s * 662, 265, -928), (s * 607, 1257, -906), 26, 14)
        rod("Cage diagonal", T, 10, (s * 617, 1244, -914), (-s * 655, 737, -1182), 24, 16)
        rod("Cage rear stay", T, 4, (s * 612, 1240, -910), (s * 684, 809, -1352), 22, 14)
        rod("Cage anchor", T, 10, (s * 612, 1240, -910), (s * 616, 1219, -913), 33, 16)
        rod("Inward formed pillar", T, 1, (758 * s, 806, 648), (618 * s, 1266, -67), 36, 12)
        rod("Interior pillar seal", T, 4, (733 * s, 830, 661), (588 * s, 1259, -57), 10, 10)
        rod("Inner roof", T, 14, (626 * s, 1269, -998), (637 * s, 1263, -69), 26, 12)
        rod("Inner B", T, 1, (s * 755, 832, -490), (s * 630, 1269, -490), 34, 11)
        rod("Inner C", T, 1, (s * 772, 820, -1536), (s * 621, 1260, -968), 45, 11)
        rounded("Cabin carpet", T, 17, (389 * s, 268, 267), 460, 800, 11, 45, 4, X, Z)
        pipe(
            "Heel mat binding",
            T,
            14,
            [(389 * s + x, 273, 267 + z) for x, z in arc(459, 797, 44)],
            3,
            6,
            True,
        )
        rounded("Footwell kick", T, 17, (713 * s, 445, 321), 793, 361, 144, 42, 12, Z, Y)
        rounded("Inward formed sill", T, 4, (s * 745, 289, -271), 2032, 163, 168, 34, 8, Z, Y)
        rounded("Sill guard", T, 10, (s * 774, 373, -25), 810, 99, 9, 13, 3, Z, X)
        # Separate front and rear inner frames meet on the B-post.
        rounded("Inner door carrier", T, 4, (s * 788, 552, -291), 2168, 599, 89, 32, 8, Z, Y)
        for z, w in ((77, 1131), (-954, 919)):
            rounded("Door card", T, 1, (s * 752, 573, z), w, 532, 83, 27, 11, Z, Y)
            rounded("Accent rebate", T, 4, (s * 712, 727, z), w - 74, 76, 15, 12, 4, Z, Y)
            rounded("Brushed reveal", T, 10, (s * 705, 732, z), w - 94, 50, 12, 10, 4, Z, Y)
            rounded("Acid yellow piping", T, 6, (s * 698, 715, z), w - 107, 11, 6, 4, 2, Z, Y)
            rounded("Door belt", T, 1, (s * 765, 819, z), w, 84, 108, 24, 12, Z, Y)
            thread(
                "Belt blind seam",
                T,
                13,
                [(s * 710, 813, z - w * 0.46), (s * 710, 813, z + w * 0.46)],
                0.59,
                6,
            )
            rounded("Felt window scraper", T, 9, (s * 761, 862, z), w, 23, 33, 8, 2, Z, Y)
            rounded("Release pocket", T, 9, (s * 706, 664, z - 6), 201, 63, 18, 14, 5, Z, Y)
            rounded("Anodised door handle", T, 7, (s * 685, 676, z - 6), 165, 33, 48, 7, 5, Z, Y)
            rounded("Handle flute", T, 8, (s * 661, 686, z - 9), 144, 6, 3, 2, 1, Z, Y)
            rounded("Inner padded grab", T, 14, (s * 666, 509, z - 144), 496, 80, 138, 22, 10, Z, Y)
            rounded("Grab foot", T, 4, (s * 672, 449, z - 144), 466, 74, 114, 14, 6, Z, Y)
            thread("Handle seam", T, 13, [(s * 599, 537, z - 367), (s * 599, 537, z + 93)], 0.66)
        rounded("Map light shell", T, 4, (s * 398, 1251, -106), 190, 78, 25, 12, 4, X, Z)
        for j in (-1, 0, 1):
            rounded("Diffuser bezel", T, 10, (s * 398 + j * 39, 1238, -108), 36, 55, 8, 7, 2, X, Z)
            rounded("Map light", "Domes", 20, (s * 398 + j * 39, 1233, -108), 29, 46, 6, 6, 2, X, Z)
    rounded("Roof console", T, 4, (0, 1241, -111), 207, 105, 42, 11, 5, X, Z)
    # Mirror substrate and optical normal are retained. The shoe and stalk
    # terminate inside the roof console, independent of the reflected image.
    rod("Reflector ball joint", T, 4, (0, 1232, -113), (0, 1196, -72), 9, 16)
    a = V((0.937578, 0.027188, 0.34671))
    u = V((0.027188, 0.988158, -0.151009))
    n = a.cross(u)
    p = V((0, 1177, -89.5))
    rounded("Mirror back", T, 4, p + n * 13, 227, 71, 22, 14, 6, a, u)
    ring("Mirror surround", T, 10, p + n * 6, 227, 71, 13, 9, 8, -a, u)


def dashboard():
    # 260x85 screen. Hide no edge of the view surface at the nominal eye.
    rounded("Undertray", T, 4, (0, 715, 558), 1465, 222, 266, 45, 18)
    rounded("Cross beam", T, 1, (0, 791, 487), 1450, 165, 286, 32, 15)
    rounded("Suede fascia", T, 2, (0, 855, 413), 1421, 98, 220, 25, 12)
    rounded("Demist rail", T, 1, (0, 839, 565), 1459, 67, 135, 18, 8)
    for s in SIDES:
        rounded("Demist", T, 9, (s * 331, 904, 471), 470, 56, 5, 14, 2, X, Z)
        for i in range(-1, 2):
            rounded("Demist louvre", T, 4, (s * 331, 907, 471 + i * 14), 433, 6, 6, 2, 1, X, Z)
        rounded("A pillar foot", T, 1, (s * 698, 791, 434), 103, 142, 353, 20, 7)
    for i in (-1, 1):
        thread("Brow seam", T, 12, [(-681, 898 + i * 2, 304), (677, 898 + i * 2, 304)], 0.63)
    rounded("Instrument cowl", T, 14, (350, 880, 329), 329, 150, 129, 20, 8, N=7)
    rounded("Black lens ledge", T, 9, (350, 882, 274), 297, 115, 30, 16, 6, N=6)
    ring("TFT flange", T, 10, (350, 882, 262), 276, 101, 12, 9, 6, -X, Y)
    rounded("Binnacle", T, 14, (350, 948, 316), 330, 26, 151, 12, 5)
    thread("Cowl overlock", T, 12, [(200, 949, 240), (500, 949, 240)], 0.57)
    rounded("Passenger knee bolster", T, 1, (-448, 704, 459), 537, 216, 237, 33, 14)
    rounded("Glove box", T, 4, (-430, 681, 357), 472, 154, 44, 19, 6)
    rounded("Suede glove lid", T, 14, (-430, 683, 347), 463, 144, 31, 16, 5)
    rounded("Key", T, 10, (-431, 724, 329), 71, 12, 9, 4, 2)
    rounded("Hockey stick", T, 5, (-446, 805, 324), 536, 88, 69, 11, 6)
    rounded("Pinstripe", T, 6, (-441, 769, 289), 436, 9, 5, 4, 1)
    badge(T, 7, V((-477, 793, 286)), -X, Y, 27, 3)
    for x, w in ((-621, 126), (621, 126), (-84, 158), (84, 158)):
        p = V((x, 826, 306))
        rounded("Air well", T, 9, p, w + 14, 68, 48, 9, 4)
        ring("Anodised grille", T, 7, p - Z * 21, w + 13, 68, 9, 14, 4, -X, Y)
        for y in (-15, 0, 15):
            rounded("Vent blade", T, 10, p + Y * y - Z * 28, w - 3, 4, 7, 1.8, 0.7)
        rounded("Vent adjuster", T, 8, p - Z * 34, 45, 9, 8, 3, 1)
    rounded("Vent separator", T, 4, (0, 826, 277), 12, 57, 20, 4, 1)
    # Rubber isolated race controls. Captions are stationary; the red
    # pointers and turned aluminium drums are the only rotating parts.
    rounded("Centre plinth", T, 1, (0, 613, 408), 315, 337, 223, 21, 10)
    rounded("Switch cassette", T, 4, (0, 646, 314), 289, 210, 61, 17, 7)
    ring("Cassette surround", T, 10, (0, 646, 290), 290, 211, 12, 11, 4, -X, Y)
    rounded("Division rule", T, 10, (0, 665, 282), 267, 4, 4, 1.9, 0.7)
    for x in (-133, 133):
        for y in (553, 740):
            screw(V((x, y, 282)), D, T, 3.8)
    for i, id in enumerate(("lights", "wipers", "hazard", "dim", "lamp")):
        p = V(((2 - i) * 52, 697, 275))
        g = id + "_cap"
        rounded("Switch well", T, 9, p + Z * 8, 50, 50, 12, 6, 3)
        if i in (0, 4):
            lathe("Snap button", g, 11, p, D, [(-9, 16), (2, 16), (7, 15), (9, 12)], 28)
            lathe("Collar", T, 10, p, D, [(-4, 19), (1, 19), (2, 17), (-4, 16.5)], 26, True)
        else:
            rounded("Rocker", g, 4, p, 46, 44, 19, 6, 3)

            def icon(a, b, h=20):
                rod(
                    "Tampograph",
                    g,
                    h,
                    p + X * a[0] + Y * a[1] + D * 9.7,
                    p + X * b[0] + Y * b[1] + D * 9.7,
                    1,
                    6,
                )

            if i == 2:
                for r in (9, 12):
                    icon((-r, -7), (r, -7), 11)
                    for j in SIDES:
                        icon((r * j, -7), (0, r), 11)
            elif i == 1:
                for a, b in [
                    ((-8, -7), (-12, 7)),
                    ((8, -7), (12, 7)),
                    ((-12, 7), (0, 10)),
                    ((12, 7), (0, 10)),
                    ((-8, -7), (8, -7)),
                    ((0, -7), (6, 5)),
                ]:
                    icon(a, b)
            else:
                pipe(
                    "Brightness",
                    g,
                    20,
                    [p + X * x + Y * y + D * 9.7 for x, y in circle(0, 0, 6, 16)],
                    1,
                    6,
                    True,
                )
                for k in range(8):
                    a = tau * k / 8
                    icon((9 * sin(a), 9 * cos(a)), (12 * sin(a), 12 * cos(a)))
    for i, id in enumerate(("fan", "temperature", "distribution")):
        p = V(((1 - i) * 83, 616, 278))
        g = id + "_spindle"
        lathe("Pot recess", T, 9, p, D, [(-6, 37), (1, 37), (3, 35)], 40)
        lathe(
            "Diamond knurl",
            g,
            8,
            p,
            D,
            [(0, 31), (4, 33), (21, 33), (24, 30), (25, 28), (22, 26), (0, 27)],
            48,
            True,
        )
        lathe("Thumb grip", g, 14, p, D, [(0, 28), (21, 28), (25, 26), (26, 23)], 48)
        for k in range(48):
            v = X * sin(k * tau / 48) + Y * cos(k * tau / 48)
            head = p + v * 33
            rod("Knurl", g, 10, head + D * 5, head + D * 20, 0.89, 5)
        for j in range(-5, 6):
            v = X * sin(j * 2.35 / 5) + Y * cos(j * 2.35 / 5)
            rod("Detent", T, 6 if j == 0 else 13, p + v * 34 + D * 3, p + v * 36 + D * 3, 1.1, 6)
        rounded("Index", g, 11, p + D * 26 + Y * 21, 3.5, 12, 2.4, 1.5, 0.51)


def wheel():
    p = V((350, 831, 114))
    u = V((0, cos(0.30), sin(0.30)))
    n = X.cross(u)
    g = "Rim"

    def shape(t):
        # Flattened top and bottom, with a radiused shoulder at each join.
        x, y = sin(t), cos(t)
        return X * (x * 169) + u * (y * (1 + 0.442 * x * x) * 152)

    def skin(t, f, r=1):
        a = (shape(t + 0.001) - shape(t - 0.001)).normalized()
        out = n.cross(a).normalized()
        grip = max(0, (abs(sin(t)) - 0.80) * 5)
        swell = 6 * grip * max(0, sin(t * 4 + 0.1)) ** 2
        return (
            p
            + shape(t)
            + out * ((18.3 + swell) * cos(f) * r - swell)
            + n * (20.7 + grip * 1.25) * sin(f) * r
        )

    grid(
        "Bound suede",
        g,
        14,
        [[skin(i * tau / 148, k * tau / 24) for k in range(24)] for i in range(148)],
        True,
        True,
    )
    grid(
        "Straight ahead",
        g,
        6,
        [[skin((i - 3) * 0.022, k * tau / 24, 1.043) for k in range(24)] for i in range(7)],
        True,
    )
    for t in (-2.44, -0.78, -0.068, 0.068, 0.78, 2.44):
        pipe("Side seam", g, 9, [skin(t, k * tau / 24, 1.014) for k in range(24)], 0.68, 6, True)
    for f in (pi + 0.33, pi + 0.54):
        thread("Wheel hand stitch", g, 12, [skin(t * tau / 192, f, 1.019) for t in range(193)], 0.52, 5.8)
    for s in SIDES:
        plate(
            "Aluminium spoke",
            g,
            7,
            p - n * 2,
            [(s * 45, -25), (s * 167, -17), (s * 167, 16), (s * 46, 30)],
            20,
            X,
            u,
            3,
        )
        lathe("Thumb stop", g, 4, p + X * s * 134 - n * 14, -n, [(0, 8), (5, 8), (8, 6)], 16)
        stalk = p + n * 135
        rod("Column stalk", T, 4, stalk, stalk + X * s * 142 + u * 18, 9, 12)
        rod("Dip lever", T, 14, stalk + X * s * 119 + u * 15, stalk + X * s * 163 + u * 19, 15, 14, 4)
        for k in (127, 135, 143):
            rod("Stalk rib", T, 10, stalk + X * s * k + u * 16, stalk + X * s * (k + 3) + u * 16, 15.8, 12)
    plate("Bottom spoke", g, 7, p, [(-31, -41), (31, -41), (18, -152), (-18, -152)], 19, X, u, 2)
    rounded("Boss frame", g, 4, p, 135, 96, 59, 23, 11, X, u, 8)
    rounded("Padded switch", g, 1, p - n * 29, 123, 89, 16, 19, 7, X, u, 8)
    rounded("Boss stamp", g, 4, p - n * 37, 35, 3, 2, 1.4, 0.74, X, u)
    for s in SIDES:
        for j in SIDES:
            screw(p + X * s * 44 + u * j * 30 - n * 37.2, -n, g, 4.4)
    lathe("Quick release", g, 10, p, n, [(20, 46), (42, 46), (45, 38), (77, 38)], 28)
    lathe("Steering column", T, 4, p, n, [(68, 39), (86, 40), (181, 41), (229, 51)], 32)


def footwell():
    for role, x in (("clutch", 486), ("brake", 371), ("throttle", 256)):
        p = V((x, 581, 540))
        gas = role == "throttle"
        q = V((x, 405 if gas else 424, 471))
        g = "pedal_" + role
        rounded("Pedal support", T, 4, p + Z * 69, 54, 112, 162, 9, 4)
        rod("Hinge", T, 10, p - X * 36, p + X * 36, 12, 16, 2)
        rounded("Stop buffer", T, 4, q + Z * 148, 52, 61, 128, 15, 5)
        rod("Pedal linkage", g, 10, p, q + Z * 29, 9)
        u = V((0, 0.975, 0.22)).normalized()
        w, h = (47, 135) if gas else (69, 94)
        rounded("Pad back", g, 4, q + Z * 14, w - 1, h - 2, 24, 7, 3, X, u)
        holes = [circle((i - 1) * 15, (j - 2) * 18, 5, 10) for i in range(3) for j in range(5)]
        if gas:
            holes = [circle(i * 9, j * 18, 5.5, 10) for i in SIDES for j in range(-3, 4)]
        plate("Drilled pedal", g, 7, q, arc(w, h, 9), 6, X, u, 1.1, holes)
        for j in SIDES:
            rod("Grip stud", g, 8, q + X * 12 * j - Y * 2 + Z * 26, q + X * 12 * j - Y * 2 + Z * 29, 4, 8)


def tunnel():
    rounded("Transmission tunnel", T, 4, (0, 355, -160), 269, 1312, 244, 32, 12, X, Z)
    rounded("Leather console", T, 1, (0, 452, -170), 254, 1184, 75, 31, 9, X, Z)
    rounded("Recess liner", T, 4, (0, 491, 213), 206, 116, 13, 14, 4, X, Z)
    ring("Storage lip", T, 10, (0, 497, 213), 202, 112, 13, 4, 4, X, -Z)
    for i in range(-4, 5):
        rounded("Rubber ribs", T, 9, (0, 498, 213 + i * 10), 174, 6, 2, 2, 0.61, X, Z)
    for s in SIDES:
        thread("Saddle seam", T, 13, [(s * 113, 490, -241), (s * 113, 490, 283)], 0.67, 6)
    rounded("Centre bolster", T, 14, (0, 481, -447), 227, 383, 83, 27, 17, X, Z)
    for s in SIDES:
        for j in (0, 1):
            thread(
                "Armrest seam",
                T,
                13,
                [(s * (93 - 4 * j), 523, -597), (s * (93 - 4 * j), 523, -291)],
                0.71,
                5,
            )
    p = V((0, 489, -60))
    ring("Gaiter frame", T, 7, p, 195, 245, 18, 8, 19, X, -Z)
    for j in SIDES:
        for s in SIDES:
            screw(p + X * s * 86 + Z * j * 111 + Y * 8, Y, T, 6)
    ring("Gaiter piping", T, 4, p, 159, 208, 14, 10, 5, X, -Z)

    def crease(a, j):
        # Tensioned folds taper to the 34 mm neck. Both twin stitch
        # lines are skinned with the leather, the metal clamp stays fixed.
        y, w, d, fold, shift = [
            (4, 77, 102, 2, 0),
            (11, 75, 97, 5, 0),
            (18, 66, 79, 8, 2),
            (25, 55, 67, 13, 3),
            (37, 37, 47, 10, 2),
            (47, 26, 32, 7, -1),
            (57, 21, 21, 4, 0),
            (67, 18, 18, 0, 0),
        ][j]
        ca, sa = cos(a), sin(a)
        power = 0.52 + j**2 * 0.0098
        v = (abs(ca) ** power) * (1 if ca > 0 else -1)
        u = (abs(sa) ** power) * (1 if sa > 0 else -1)
        wrinkle = (sin(8 * a + 0.26 * j) + 0.35 * cos(12 * a - 0.4 * j)) * fold
        return p + X * ((w + wrinkle) * u + shift) + Y * y + Z * (d + wrinkle) * v

    grid(
        "Leather gaiter",
        "boot",
        1,
        [[crease(i * tau / 100, j) for i in range(100)] for j in range(8)],
        True,
    )
    for s in SIDES:
        thread(
            "White double stitch",
            "boot",
            13,
            [crease(pi, j) + X * s * 3 - Z * 2.7 for j in range(8)],
            0.89,
            4,
        )
    g = "shifter"
    lathe("Stem", g, 8, p, Y, [(0, 12), (57, 13), (61, 20), (68, 20), (72, 16), (109, 16), (112, 20)], 32)
    lathe("Stitch retainer", g, 4, p, Y, [(63, 21), (69, 21), (71, 19)], 32)
    lathe(
        "Six speed knob",
        g,
        1,
        p,
        Y,
        [(100, 15), (104, 24), (114, 32), (126, 36), (136, 36), (146, 32), (156, 24), (159, 20)],
        52,
    )
    lathe("Knob ring", g, 8, p, Y, [(156, 24), (158, 23), (160, 21), (160, 19)], 48)
    lathe("Enamel diagram", g, 4, p, Y, [(159, 21), (160.4, 20)], 44)

    def line(x, y, b, c, r=0.49):
        rod("Inlaid legend", g, 20, p + Y * 160.67 - X * x + Z * y, p + Y * 160.67 - X * b + Z * c, r, 7)

    line(-11, 0, 10, 0)
    segments = [
        (-2, 3, 2, 3),
        (2, 3, 2, 0),
        (2, 0, 2, -3),
        (-2, -3, 2, -3),
        (-2, 0, -2, -3),
        (-2, 0, -2, 3),
        (-2, 0, 2, 0),
    ]
    for k, indices in enumerate(("12", "01643", "01236", "5612", "05623", "054326")):
        x = (k // 2 - 1) * 10
        y = -10 if k % 2 else 10
        if not k % 2:
            line(x, -5, x, 5)
        for index in indices:
            a, b, c, d = segments[int(index)]
            line(a + x, b + y, c + x, d + y, 0.46)


def interior():
    monocoque()
    seats()
    dashboard()
    wheel()
    footwell()
    tunnel()
