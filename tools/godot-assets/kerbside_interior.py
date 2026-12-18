"""KT06 | Rally cockpit. Dimensions in millimetres in the chassis frame."""

from math import cos, sin, pi, tau
from veloce_form import V, X, Y, Z, SIDES, arc, rounded, rod, pipe, ring, plate, lathe, screw, tuples

T = "Tub"
AXES = {
    "Rim": (344, 979, 207),
    "shifter": (0, 626, 174),
    "handbrake": (-113, 584, 58),
    "pedal_clutch": (429, 651, 807),
    "pedal_brake": (325, 651, 807),
    "pedal_throttle": (218, 651, 807),
}


def pad(name, p, w, h, d, f=1, r=5, b=1.5, a=X, u=Y, g=T):
    rounded(name, g, f, p, w, h, d, r, b, a, u, 2)


def dish(name, p, n, r, h, f=8, g=T):
    lathe(name, g, f, p, n, [(0, r * 0.87), (h * 0.15, r), (h * 0.83, r), (h, r * 0.9)], 18)


def tub():
    pad("Damped floor", (0, 383, -342), 1430, 37, 2400, 4)
    pad("Rear bulkhead", (0, 668, -937), 1386, 568, 73, 4, 9, 3)
    pad("Parcel shelf", (0, 951, -1436), 1414, 44, 1067, 2, 9, 2)
    for x in (-522, -227, 227, 522):
        pad("Rear rib", (x, 633, -896), 27, 433, 16, 10)
    pad("Firewall carpet", (0, 697, 853), 1420, 612, 55, 2)
    pad("Overhead", (0, 1509, -485), 1120, 25, 1492, 2)
    pad("Mirror foot", (17, 1488, 315), 46, 47, 37, 4)
    pad("Anti-glare cowl", (17, 1444, 327), 227, 65, 17, 1, 11, 4)
    for s in SIDES:
        f = V((s * 659, 1001, 850))
        t = V((s * 530, 1475, 240))
        b = V((s * 534, 1475, -779))
        pipe(
            "Side intrusion hoop",
            T,
            3,
            [(s * 645, 407, 796), f, t, b, (s * 653, 972, -781), (s * 653, 400, -781)],
            23,
            12,
        )
        rod("Backstay", T, 3, b, (s * 605, 830, -1863), 20)
        rod("Cross brace", T, 3, (s * 577, 1324, -781), (-s * 641, 522, -781), 21)
        rod("Harness support", T, 3, (s * 584, 1160, -780), (0, 1160, -780), 18)
        for z in (-781, 796):
            pad("Cage foot", (s * 645, 410, z), 97, 18, 119, 10)
            for x in (610, 680):
                screw((s * x, 419, z + 19), Y, r=4)
        pad("Padded knee bar", (s * 675, 675, -149), 81, 615, 1840, 1)
        pad("Door top", (s * 700, 962, -202), 118, 73, 2038, 4, 13, 5)
        for z in (-1220, -410):
            pad("Door liner", (s * 648, 715, z), 893, 446, 42, 2, 12, 4, Z, Y)
            pad("Acid piping", (s * 625, 880, z), 885, 13, 6, 3, 4, 1, Z, Y)
        pad("Front insert", (s * 652, 720, 425), 816, 444, 49, 2, 10, 3, Z, Y)
        pad("Acid piping", (s * 624, 880, 426), 842, 13, 6, 3, 4, 1, Z, Y)
        pad("Pull pocket", (s * 624, 783, 301), 221, 91, 16, 19, 13, 4, Z, Y)
        ring("Aluminium pull", T, 7, (s * 612, 783, 301), 205, 83, 12, 21, 10, Z, Y, 3)
        pad("Hand rest", (s * 605, 657, 42), 626, 71, 95, 1, 20, 7, Z, Y)
        for z in (208, 394):
            screw((s * 601, 783, z), -s * X, r=4)
        pad("Mat", (s * 363, 403, 471), 483, 686, 9, 2, 18, 3, X, Z)
        for a in SIDES:
            pad("Nonslip edge", (s * 363 + a * 223, 409, 471), 6, 624, 4, 4, 2, 0.8, X, Z)
    for z in (238, -780):
        rod("Cage span", T, 3, (-535, 1475, z), (535, 1475, z), 21)
    # Share the perforated competition bucket tooling. The mounting rails,
    # squab height and harness anchor plane differ on this high roof shell.
    from pinnacle_interior import seats

    before = set(tuples(T))
    seats()
    for part in tuples(T):
        if part in before:
            continue
        for vertex in part.data.vertices:
            v = vertex.co
            v.x = v.x * 1.03 + (0.0535 if v.x > 0 else -0.0535)
            v.y = v.y * 0.96 - 0.045
            v.z = 0.397 + (v.z - 0.175) * 1.39
    for s in SIDES:
        for i in SIDES:
            x = s * 344 + i * 58
            pad("Rear strap", (x, 1170, -707), 44, 3, 155, 3, 1, 0.4)
        pad("Latch escutcheon", (s * 508, 487, -14), 44, 54, 24, 4)
        pad("Belt release", (s * 508, 515, -14), 32, 6, 16, 11)


def dashboard():
    pad("Parcel tray", (0, 978, 682), 1388, 192, 387, 1, 17, 8)
    pad("Crush pad", (0, 1063, 685), 1397, 47, 407, 2, 15, 7)
    pad("Anodized fascia", (0, 991, 488), 1383, 93, 15, 5, 4)
    pad("Rail", (0, 916, 604), 1385, 65, 214, 1, 8)
    for s in SIDES:
        pad("End bracket", (s * 634, 982, 480), 96, 96, 11, 10)
        for i in SIDES:
            screw((s * 665, 985 + 29 * i, 473), -Z, r=4)
        pad("Heater recess", (s * 586, 1088, 601), 99, 139, 7, 19, 7, 2, X, Z)
        for k in range(6):
            pad("Defroster", (s * 586, 1093, 551 + k * 20), 91, 7, 9, 4, 1, 0.3)
    pad("Binnacle stem", (344, 1092, 518), 313, 124, 138, 4, 16, 5)
    for x, y, z, w, h in [(344, 1180, 389, 292, 106), (-91, 1112, 468, 257, 105)]:
        pad("Instrument hood", (x, y, z + 62), w + 71, h + 45, 117, 1, 11, 5)
        ring("Rubber seal", T, 4, (x, y, z + 4), w + 15, h + 14, 6, 12, 6)
        for s in SIDES:
            for a in SIDES:
                screw((x + (w * 0.5 + 22) * s, y + (h * 0.5 + 7) * a, z + 3.5), -Z, r=3.1)
            for i in (-1, 0, 1):
                pad("Soft key", (x + s * (w * 0.5 + 20), y + i * 24, z + 1), 17, 14, 9, 4, 3, 1)
    pad("Cutout plate", (-91, 991, 464), 311, 109, 42, 5, 6)
    for x in (-233, 52):
        for y in (948, 1033):
            screw((x, y, 443), -Z)
    for i, name in enumerate(("lights", "wipers", "dim", "lamp", "hazard")):
        g = name + "_lever"
        x = 24 - i * 57
        p = V((x, 1006, 430))
        AXES[g] = tuple(p)
        dish("Washer", p + Z * 15, -Z, 14, 8, 7)
        if i == 4:
            dish("Hazard", p + Z * 9, -Z, 14, 22, 11, g)
            pipe("Warning", g, 6, [p + V((dx, dy, -14)) for dx, dy in [(-7, -5), (7, -5), (0, 7)]], 0.95, 6, True)
        else:
            rod("Toggle", g, 7, p + Z * 10, p - Z * 24, 4.7, 12)
            dish("Cap", p - Z * 18, -Z, 6, 9, 8, g)
            dish("LED bezel", (x, 962, 445), -Z, 10, 5, 4)
    # The encoders sit on their own angled strip, clear of the long lever.
    pad("Setup pod", (-304, 906, 490), 215, 76, 57, 4, 9, 3)
    for i, name in enumerate(("fan", "temperature", "distribution")):
        p = V((-237 - i * 67, 906, 459))
        g = name + "_spindle"
        AXES[g] = tuple(p)
        dish("Knob spine", p + Z * 3, -Z, 28, 5, 7)
        lathe("Encoder", g, 4, p, -Z, [(1, 25), (5, 26), (16, 26), (19, 23)], 32)
        dish("Center", p - Z * 17, -Z, 21, 4, 19)
        pad("Detent", (p + Y * 23 - Z * 15), 3, 5, 11, 3, 1, 0.3, g=g)
        for k in range(12):
            n = X * cos(k * pi / 6) + Y * sin(k * pi / 6)
            rod("Knurl", g, 10, p + n * 26 - Z * 6, p + n * 26 - Z * 16, 1.3, 5)


def controls():
    g = "Rim"
    p = V(AXES[g])
    u = Y * cos(0.29) + Z * sin(0.29)
    n = X.cross(u)
    pad("Steering column", (344, 1015, 416), 138, 133, 253, 1, 25, 5)
    rod("Spline", T, 4, p + n * 32, p + n * 204, 39, 20)
    for i in range(3):
        t = [0, pi, -pi / 2][i]
        a = X * cos(t) + u * sin(t)
        b = u * cos(t) - X * sin(t)
        holes = [
            [(pos + cos(k * tau / 14) * r, sin(k * tau / 14) * r) for k in range(14)]
            for pos, r in [(62, 11), (90, 9)]
        ]
        plate(
            "Drilled spoke",
            g,
            7,
            p,
            [(19, -26), (115, -16), (157, -19), (157, 19), (115, 16), (19, 26)],
            9,
            a,
            b,
            1.3,
            holes,
        )
        pad("Thumb grip", p + a * 139, 52, 48, 35, 2, 14, 7, a, b, g)
    # Downward spoke lies in the lower half of the rim.
    lathe("Horn mount", g, 7, p, -n, [(-68, 31), (-21, 32), (-8, 45), (12, 45), (16, 42)], 32)
    lathe("Horn", g, 4, p, -n, [(15, 34), (21, 33), (28, 29), (30, 17)], 32)
    for i in range(6):
        screw(p + 38 * (X * cos(i * pi / 3) + u * sin(i * pi / 3)) - n * 16, -n, g, 2.4)
    for span, f in [((0.05, tau - 0.05), 2), ((-0.05, 0.05), 3)]:
        k = 88 if f == 2 else 4
        pipe(
            "Alcantara" if f == 2 else "Centre band",
            g,
            f,
            [
                p + 158 * (X * sin(t) + u * cos(t))
                for t in (span[0] + (span[1] - span[0]) * i / k for i in range(k + 1))
            ],
            18.5 if f == 2 else 19,
            12,
        )
    for key in ["clutch", "brake", "throttle"]:
        g = "pedal_" + key
        o = V(AXES[g])
        a = key == "throttle"
        q = o - Y * 132 - Z * 89
        pad("Pedal hanger", o + Y * 43 + Z * 11, 47, 146, 42, 10)
        rod("Pedal arm", g, 10, o, q + Z * 15, 9, 10)
        up = (Y + Z * 0.26).normalized()
        holes = [
            [(x + 6 * cos(i * tau / 9), y + 6 * sin(i * tau / 9)) for i in range(9)]
            for x in ([-10, 10] if a else [-20, 0, 20])
            for y in ([-56, -35, -14, 7, 28, 49] if a else [-28, -6, 16, 38])
        ]
        plate("Pedal face", g, 8, q, arc(46 if a else 70, 156 if a else 106, 9, 3), 7, X, up, 1.3, holes)
        pad("Pedal rubber", q + Z * 8, 43 if a else 67, 154 if a else 104, 12, 4, 8, 2, X, up, g)
    pad("Transmission tunnel", (0, 506, 71), 184, 243, 810, 1, 14, 6)
    pad("Tunnel cap", (0, 627, 71), 190, 778, 9, 5, 14, 2, X, Z)
    pad("Shifter box", (0, 646, 174), 127, 234, 32, 4, 13, 4, X, Z)
    plate("Sequential gate", T, 8, (0, 662, 174), arc(110, 220, 10, 3), 6, X, Z, 1.1, [arc(32, 144, 5, 3)])
    for s in SIDES:
        for i in SIDES:
            screw((43 * s, 665, 174 + 94 * i), Y, r=4)
            screw((80 * s, 632, 70 + 363 * i), Y, r=4)
    o = V(AXES["shifter"])
    lathe(
        "Sequential shaft",
        "shifter",
        8,
        o,
        Y,
        [(0, 10), (108, 10), (109, 13), (119, 13), (120, 11), (264, 11), (265, 14), (278, 14)],
        24,
    )
    lathe(
        "Polished knob",
        "shifter",
        8,
        o + Y * 296,
        Y,
        [(sin(t * pi / 16) * 30, cos(t * pi / 16) * 29) for t in range(-7, 8)],
        28,
    )
    p = V(AXES["handbrake"])
    pad("Hydraulic housing", p - Y * 63, 56, 175, 129, 10, 9, 3)
    pad("Master cylinder", p + Z * 124, 45, 38, 132, 7)
    for i in SIDES:
        pad("Clevis", p + X * 22 * i, 9, 70, 54, 7)
        dish("Pivot", p + X * 26 * i, X * i, 12, 5, 8)
    d = (Y - Z * 0.145).normalized()
    lathe("Brake handle", "handbrake", 7, p, d, [(0, 10), (150, 10), (158, 13), (307, 13), (312, 11)], 16)
    lathe(
        "Knurled grip",
        "handbrake",
        4,
        p,
        d,
        [(161, 14)]
        + [(165 + i * 7 + h, r) for i in range(19) for h, r in [(0, 15), (1, 17), (5, 17)]]
        + [(301, 14)],
        18,
    )


def interior():
    tub()
    dashboard()
    controls()
