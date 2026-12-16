"""Aurora S1 close interior. Build against the current editable master without
changing the low cost exterior car, the driver's bones or any pickup volumes.
Run with Blender 5.3 in background, then bake with aurora_trim_bake.py.
"""

import argparse
import sys
from math import cos, sin, tau, pi
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from aurora_touring import X, Y, Z, SIDES, block, discard, loft, turn  # noqa: E402

# Material number in the near mesh. Keep in step with aurora_trim.gdshader.
LEATHER, SUEDE, STRAP, SATIN, PAINT, IVORY, ANODIZED, CHROME, RUBBER, GUNMETAL = range(1, 11)
RED, THREAD, GREY, WHEEL, WRAP, BUCKLE, CARPET, WEFT, CERAMIC, STAMP = range(11, 21)
PALETTE = {
    "Aurora cabin leather": LEATHER,
    "Aurora cabin satin black": SATIN,
    "Aurora cabin textile": SUEDE,
    "Aurora cabin blue fascia": PAINT,
    "Aurora blue stitching": THREAD,
    "Aurora cabin ivory stripe": IVORY,
    "Harness orange": STRAP,
    "Machined metal": CHROME,
    "Brushed aluminium": ANODIZED,
    "EPDM window seals": RUBBER,
    "Warm white livery": IVORY,
    "Cast iron": GUNMETAL,
    "Satin graphite trim": SATIN,
    "Caliper ceramic red": RED,
    "Zinc plated fasteners": ANODIZED,
    "Aurora woven seat textile": CARPET,
    "Soft dashboard polymer": SUEDE,
    "Tyre grooves": RUBBER,
}
GROUPS = {
    "Cockpit": "Tub",
    "cockpit_steering": "Rim",
    "Six speed H-pattern lever": "Lever",
    "S1 shift boot": "Gaiter",
}


def trim(obj, grade):
    obj["trim_finish"] = grade
    return obj


def piping(name, anchor, path, r, finish, sides=6, closed=False):
    """Transport a small round section along the stitch or folded edge."""
    path = list(map(Vector, path))
    loops, across = [], None
    for i, p in enumerate(path):
        a = path[i - 1] if i or closed else p
        b = path[(i + 1) % len(path)] if closed or i < len(path) - 1 else p
        d = (b - a).normalized()
        if across is None:
            across = d.orthogonal().normalized()
        across = (across - across.dot(d) * d).normalized()
        up = d.cross(across)
        loops.append(
            [p + r * (cos(tau * k / sides) * across + sin(tau * k / sides) * up) for k in range(sides)]
        )
    return trim(loft(name, anchor, "stitch", loops, closed=closed, smooth=True), finish)


def stitch(name, parent, points, r, finish, pitch=0.006):
    """Broken saddle stitch with the ends turned into the upholstery."""
    points = list(map(Vector, points))
    rows = []
    for a, b in zip(points, points[1:]):
        n = max(1, round((a - b).length / pitch))
        for k in range(n):
            rows.append((a.lerp(b, (k + 0.08) / n), a.lerp(b, (k + 0.84) / n)))
    threads(name, parent, rows, r, finish)


def threads(name, parent, rows, r, finish):
    from aurora_touring import part

    pos, faces = [], []
    for a, b in rows:
        d = (b - a).normalized()
        u = d.orthogonal().normalized() * r
        v = d.cross(u)
        j = len(pos)
        pos.extend([p + w for p in (a, b) for w in (u, v, -u, -v)])
        faces.extend([(j + 3, j + 2, j + 1, j), (j + 4, j + 5, j + 6, j + 7)])
        for k in range(4):
            q = (k + 1) % 4
            faces.append((j + k, j + q, j + 4 + q, j + 4 + k))
    trim(part(name, parent, "stitch", pos, faces, smooth=True), finish)


def frame(parent, p, right, up, width, height, radius, depth, thickness, grade, name):
    """Stamped surround, rolled outer edge, reveal and recessed return."""
    axis = right.cross(up)
    loops = []
    for h, off in [
        (0, 0),
        (0.72 * depth, 0),
        (depth, 0.0012),
        (depth, thickness - 0.0008),
        (0.82 * depth, thickness),
        (0, thickness),
    ]:
        row = []
        for j in range(4):
            x = (1 if j in (0, 3) else -1) * (width * 0.5 - radius)
            y = (1 if j in (0, 1) else -1) * (height * 0.5 - radius)
            for k in range(5):
                a = (j + k / 4) * pi / 2
                row.append(
                    p
                    + right * (x + cos(a) * (radius - off))
                    + up * (y + sin(a) * (radius - off))
                    + h * axis
                )
        loops.append(row)
    trim(loft(name, parent, "metal", loops, closed=True, sharp=(0, 5), smooth=True), grade)


def fastener(parent, p, axis, radius):
    turn(
        "Countersunk annulus",
        parent,
        "alloy",
        p,
        axis,
        [
            (0, radius),
            (0.0008, radius),
            (0.0015, radius * 0.86),
            (0.0015, radius * 0.48),
            (0.0002, radius * 0.42),
        ],
        12,
        True,
    )
    turn("Torx socket", parent, "dark", p, axis, [(0, radius * 0.57), (0.0007, radius * 0.57)], 6)


def steering():
    hub = Vector((0.36, 0.76, 0.22))
    wheel = bpy.data.objects["cockpit_steering"]
    discard(
        "Leather steering rim",
        "Wheel centre stripe",
        "Steering grip stitch",
        "Hand stitched rim",
        "Padded horn button",
        "Wheel hub socket screw",
        "Steering hub countersunk",
        "Wheel centre bezel",
    )

    # Real rest shape at the thumb webs. Finger scallops are only on the far side.
    def rim(a, b, delta=0.0):
        web = max(0.0, 1.0 - ((sin(a) - 0.31) / 0.22) ** 2) ** 2
        grip = 0.0176 + web * 0.003 + (0.0014 * cos(32 * a) - 0.0007) * max(0, sin(b)) ** 3
        rad = 0.175 - web * 0.002 + (grip + delta) * cos(b)
        return hub + rad * (X * cos(a) + Y * sin(a)) + Z * (grip + delta) * sin(b)

    rows = [[rim(tau * i / 192, tau * j / 24) for j in range(24)] for i in range(192)]
    trim(loft("Nappa thumb grips", wheel, "leather", rows, closed=True, smooth=True), WHEEL)
    for a in [0.725, 2.417, 3.825, 5.60, pi / 2]:
        if a == pi / 2:
            sleeve = [
                [rim(a + d, tau * j / 32, h) for j in range(32)]
                for d, h in [(-0.033, -0.0012), (-0.029, 0.00065), (0.029, 0.00065), (0.033, -0.0012)]
            ]
            loft("Leather centre index", wheel, "white", sleeve, smooth=True)
        for t in SIDES if a == pi / 2 else (1,):
            k = a + t * (0.034 if a == pi / 2 else 0)
            piping(
                "Leather panel joint",
                wheel,
                [rim(k, tau * j / 24, -0.00015) for j in range(24)],
                0.00058,
                RUBBER,
                6,
                True,
            )
    for t in SIDES:
        path = [rim(tau * i / 144, 4.0 + 0.134 * t, 0.0001) for i in range(144)]
        piping("Turned inner seam", wheel, path, 0.0007, RUBBER, 5, True)
        rows = []
        for i in range(146):
            a = tau * i / 146
            if abs(a - pi / 2) < 0.041:
                continue
            rows.append((rim(a, 4.0 + 0.13 * t, 0.00075), rim(a + 0.021, 4.0 - 0.12 * t, 0.00075)))
        threads("Cross lacing", wheel, rows, 0.00054, THREAD if t == 1 else GREY)
    turn(
        "Anodized six bolt hub",
        wheel,
        "metal",
        hub,
        -Z,
        [
            (0.011, 0.044),
            (0.014, 0.047),
            (0.017, 0.046),
            (0.019, 0.044),
            (0.019, 0.029),
            (0.017, 0.028),
            (0.009, 0.028),
        ],
        56,
        True,
    )
    turn(
        "Hub rolled bead",
        wheel,
        "alloy",
        hub,
        -Z,
        [(0.018, 0.030), (0.020, 0.030), (0.021, 0.028), (0.018, 0.027)],
        48,
        True,
    )
    trim(
        turn(
            "Padded horn",
            wheel,
            "leather",
            hub,
            -Z,
            [(0.015, 0.028), (0.021, 0.028), (0.023, 0.026), (0.0245, 0.021), (0.025, 0.01)],
            48,
        ),
        LEATHER,
    )
    for i in range(6):
        a = tau * (i + 0.5) / 6
        fastener(wheel, hub - 0.019 * Z + 0.037 * (X * cos(a) + Y * sin(a)), -Z, 0.0046)
    for j in range(3):
        part = trim(
            block(
                "Horn emboss",
                wheel,
                "black",
                hub + 0.0054 * X * (j - 1) - 0.025 * Z,
                (0.0039, 0.012, 0.0006),
                0.00023,
            ),
            GUNMETAL,
        )
        part.rotation_euler.y = 0.38
    # Carry the four working key caps on the moving, bevelled spoke shoulders.
    for side in SIDES:
        trim(
            block(
                "Pod shoulder",
                wheel,
                "rubber",
                hub + 0.112 * side * X + 0.031 * Y - 0.003 * Z,
                (0.063, 0.034, 0.016),
                0.005,
            ),
            WRAP,
        )
        frame(
            wheel,
            hub + 0.112 * side * X + 0.034 * Y - 0.009 * Z,
            -X,
            Y,
            0.058,
            0.027,
            0.006,
            0.003,
            0.003,
            ANODIZED,
            "Pod inset",
        )


def shifter(root):
    discard(
        "Leather shifter gaiter",
        "Shifter gaiter seam",
        "Shift pattern",
        "Shift cap",
        "Shifter brushed trim ring",
        "Shift bezel screw",
        "Manual gear knob",
    )
    zero = Vector((0, 0.584, 0.01))
    boot = bpy.data.objects["S1 shift boot"]
    shaft = bpy.data.objects["Six speed H-pattern lever"]
    frame(root, zero - 0.010 * Y, X, -Z, 0.185, 0.184, 0.023, 0.011, 0.014, ANODIZED, "Gear ring")
    frame(root, zero - 0.007 * Y, X, -Z, 0.161, 0.160, 0.012, 0.009, 0.005, RUBBER, "Gear ring lip")
    for s in SIDES:
        for t in SIDES:
            fastener(root, zero + 0.079 * s * X + 0.078 * t * Z + 0.0012 * Y, Y, 0.005)

    def drape(t, a):
        x, z = cos(a), sin(a)
        r = (0.077 * (1 - t) ** 1.16 + 0.013 * t) / (abs(x) ** (8 - 6 * t) + abs(z) ** (8 - 6 * t)) ** (
            1 / (8 - 6 * t)
        )
        h = sin(pi * t) ** 0.68
        r += h * (
            0.0047 * sin(8 * a + 3 * t)
            + 0.0023 * cos(13 * a - 2 * t)
            + 0.004 * sin(5 * t * pi + 0.8 * sin(5 * a))
        )
        return zero + Vector((x * r, 0.0004 + 0.067 * t + h * 0.0047 * cos(4 * a + 5 * t), z * r))

    rows = [[drape(i / 22, tau * j / 72) for j in range(72)] for i in range(23)]
    loft("Bias cut boot", boot, "leather", rows, smooth=True, sharp=(0, 22))
    for side in SIDES:
        a = -pi / 2 + side * pi / 4
        piping("Fold", boot, [drape(i / 22, a) for i in range(23)], 0.00125, SATIN, 6)
        for d in SIDES:
            points = []
            for j in range(23):
                h = j / 22
                angle = a + d * 0.0028 / (0.08 - 0.067 * h)
                points.append(
                    drape(h, angle) + Vector((0.00048 * cos(angle), 0.00047, 0.00048 * sin(angle)))
                )
            stitch("Double saddle return", boot, points, 0.00049, GREY)
    trim(
        turn(
            "Spun aluminium gear knob",
            shaft,
            "alloy",
            zero,
            Y,
            [(0.132 + 0.031 * cos(i * pi / 24), 0.031 * sin(i * pi / 24)) for i in range(21, 3, -1)],
            48,
        ),
        CHROME,
    )
    turn("Inset top", shaft, "metal", zero, Y, [(0.157, 0.0155), (0.159, 0.0155), (0.160, 0.0148)], 40)
    turn(
        "Bright shift collar",
        shaft,
        "alloy",
        zero,
        Y,
        [(0.096, 0.011), (0.098, 0.014), (0.106, 0.014), (0.109, 0.015)],
        32,
    )
    turn(
        "Shift button engraving",
        shaft,
        "dark",
        zero,
        Y,
        [(0.1594, 0.0136), (0.1602, 0.0136), (0.1602, 0.0132), (0.1594, 0.0132)],
        36,
        True,
    )
    for x in (-0.006, 0, 0.006):
        block("Selector gate", shaft, "black", zero + x * X + 0.1602 * Y, (0.001, 0.0004, 0.014))
    block("Neutral", shaft, "black", zero + 0.1602 * Y, (0.012, 0.0004, 0.001))


def upholstery(root):
    discard(
        "Deep seat shoulder bolster",
        "French seam cord",
        "Harness adjuster",
        "Belt adjuster keeper",
        "Webbing roller",
        "Harness woven selvedge",
        "Thigh bolster piping",
        "Steering grip stitch",
    )
    for xsign in SIDES:
        px = 0.36 * xsign
        seat = bpy.data.objects["Aurora bucket seat " + ("driver" if xsign == 1 else "passenger") + "_seat"]
        for s in SIDES:
            # Raised bolsters with continuous radius, welting and contrasting topstitch.
            levels = [
                (0.48, 0.022, 0.069, 0.158, -0.633),
                (0.50, 0.034, 0.093, 0.162, -0.636),
                (0.62, 0.048, 0.095, 0.175, -0.668),
                (0.81, 0.054, 0.096, 0.2, -0.714),
                (0.944, 0.061, 0.11, 0.216, -0.747),
                (0.995, 0.059, 0.103, 0.218, -0.756),
                (1.05, 0.047, 0.085, 0.209, -0.777),
                (1.094, 0.039, 0.068, 0.186, -0.800),
                (1.117, 0.027, 0.049, 0.172, -0.820),
                (1.128, 0.014, 0.028, 0.164, -0.834),
            ]

            def point(level, a, r=0):
                y, w, d, x, z = level
                return Vector((px + s * (x + (w + r) * cos(a)), y, z + (d + r) * sin(a)))

            rows = [[point(level, tau * k / 32) for k in range(32)] for level in levels]
            loft("Leather shoulder wing", seat, "leather", rows, sharp=(0, len(rows) - 1), smooth=True)
            piping("Shoulder welt", seat, [point(level, 1.767) for level in levels], 0.0018, SATIN)
            stitch(
                "Seat top stitch",
                seat,
                [point(level, 1.844, 0.0005) for level in levels],
                0.00082,
                THREAD,
                0.0075,
            )
            stitch(
                "Seat seam return",
                seat,
                [point(level, 1.68, 0.0005) for level in levels],
                0.00056,
                GREY,
                0.0075,
            )
            cx = px + 0.080 * s
            frame(
                seat,
                Vector((px + s * 0.068, 1.064, -0.744)),
                X,
                Y,
                0.080,
                0.046,
                0.010,
                0.006,
                0.005,
                GUNMETAL,
                "Harness grommet",
            )
            frame(
                seat,
                Vector((cx, 0.789, -0.646)),
                X,
                Y,
                0.061,
                0.061,
                0.009,
                0.013,
                0.005,
                ANODIZED,
                "Harness slider",
            )
            for h in (-0.023, 0.023):
                turn(
                    "Latch pin",
                    seat,
                    "alloy",
                    (cx, 0.789 + h, -0.632),
                    X,
                    [(-0.03, 0.004), (-0.029, 0.005), (0.029, 0.005), (0.03, 0.004)],
                    14,
                )
            # Stiffened ends fold back over the roller, leaving the active web underneath.
            p = Vector((cx, 0.784, -0.627))
            trim(block("Retaining fold", seat, "orange", p, (0.047, 0.044, 0.003), 0.001), WEFT)
            for i in (-1, 1):
                stitch(
                    "Bartack",
                    seat,
                    [
                        p + 0.020 * i * X - 0.018 * Y + 0.0016 * Z,
                        p - 0.020 * i * X + 0.018 * Y + 0.0016 * Z,
                    ],
                    0.00052,
                    BUCKLE,
                    0.004,
                )
            turn(
                "Tongue socket",
                seat,
                "metal",
                (px + 0.032 * s, 0.502, -0.358),
                X,
                [(-0.013, 0.0035), (0.013, 0.0035)],
                12,
            )
        turn(
            "Buckle rim",
            seat,
            "alloy",
            (px, 0.513, -0.335),
            Y,
            [(-0.002, 0.03), (0.001, 0.03), (0.002, 0.028), (0.002, 0.025), (-0.001, 0.025)],
            32,
            True,
        )
        for i in range(6):
            a = tau * i / 6
            fastener(seat, Vector((px, 0.514, -0.335)) + 0.022 * (X * cos(a) + Z * sin(a)), Y, 0.0024)
        # Recessed door pulls and the brushed surround are different from
        # the functional glass controls below the armrest.
        door = bpy.data.objects["Door interior trim " + str(xsign)]
        frame(
            door,
            Vector((xsign * 0.789, 0.702, 0.150)),
            xsign * Z,
            Y,
            0.145,
            0.082,
            0.012,
            0.009,
            0.008,
            ANODIZED,
            "Release bezel",
        )
        frame(
            door,
            Vector((xsign * 0.806, 0.697, -0.120)),
            xsign * Z,
            Y,
            1.146,
            0.271,
            0.013,
            0.003,
            0.004,
            SATIN,
            "Door card return",
        )
        for y in (0.844, 0.851):
            stitch(
                "Upper door seam",
                door,
                [(xsign * 0.812, y, -0.68), (xsign * 0.812, y, 0.43)],
                0.00069,
                THREAD if y < 0.85 else GREY,
                0.008,
            )
        for y in (0.589, 0.595):
            stitch(
                "Armrest seam",
                door,
                [(xsign * 0.7336, y, -0.363), (xsign * 0.7336, y, 0.08)],
                0.00067,
                GREY,
            )
        for z in (-0.655, 0.415):
            for y in (0.60, 0.80):
                fastener(door, Vector((xsign * 0.7996, y, z)), -xsign * X, 0.0043)


def fascia(root):
    discard(
        "Vent horizontal brushed frame",
        "Vent vertical brushed frame",
        "Door handle brushed",
        "Glove box catch",
        "Glove box latch well",
        "Passenger fascia welt",
    )
    for x in (-0.654, -0.086, 0.086, 0.654):
        p = Vector((x, 0.863, 0.467))
        w = 0.113 if abs(x) > 0.4 else 0.146
        frame(root, p, -X, Y, w + 0.006, 0.081, 0.009, 0.015, 0.006, ANODIZED, "Air outlet brightwork")
        frame(root, p - 0.005 * Z, -X, Y, w - 0.004, 0.071, 0.006, 0.009, 0.003, SATIN, "Vent return")
        for j in range(-2, 3):
            block("Duct vanes", root, "rubber", p - 0.006 * Z + 0.16 * j * w * X, (0.0015, 0.065, 0.005))
    p = Vector((0.360, 0.94, 0.472))
    frame(root, p, -X, Y, 0.382, 0.161, 0.013, 0.008, 0.009, GUNMETAL, "Recessed display seal")
    frame(root, p - 0.003 * Z, -X, Y, 0.364, 0.150, 0.008, 0.006, 0.004, SATIN, "Instrument mask")
    for s in SIDES:
        for t in SIDES:
            fastener(root, p + 0.183 * s * X + 0.069 * t * Y - 0.008 * Z, -Z, 0.0046)
    for y in (0.922, 0.929):
        start = -0.69 if y < 0.926 else -0.68
        stitch(
            "Dash crown seam",
            root,
            [(start, y, 0.4953), (0.143, y, 0.4953)],
            0.00068,
            THREAD if y < 0.926 else GREY,
            0.006,
        )
    p = Vector((-0.5, 0.707, 0.492))
    frame(root, p, -X, Y, 0.126, 0.041, 0.009, 0.007, 0.004, SATIN, "Glovebox inset")
    block("Catch well", root, "rubber", p - 0.004 * Z, (0.122, 0.036, 0.006), 0.0025)
    block("Glovebox catch", root, "black", p - 0.009 * Z + 0.007 * Y, (0.106, 0.013, 0.011), 0.003)
    block("Catch reveal", root, "metal", p - 0.015 * Z + 0.003 * Y, (0.094, 0.002, 0.001), 0.0004)
    for x in (0.104, 0, -0.104):
        turn(
            "Gauge gasket",
            root,
            "dark",
            (x, 0.754, 0.416),
            -Z,
            [(-0.001, 0.041), (0.002, 0.041), (0.003, 0.0395), (0.003, 0.037), (-0.001, 0.037)],
            40,
            True,
        )
    # Backing of the switch panels, not the animated stems or their hit regions.
    for y, z in ((0.805, 0.416), (0.715, 0.416), (0.688, 0.425), (0.632, 0.425)):
        for t in SIDES:
            fastener(root, Vector((t * 0.149, y, z - 0.0028)), -Z, 0.0038)
    for x in (-0.1, 0, 0.1):
        turn(
            "Selector gasket",
            root,
            "dark",
            (x, 0.60484, 0.34434),
            Vector((0, 0.951, -0.309)),
            [(-0.002, 0.036), (0.0025, 0.036), (0.003, 0.035), (0.0025, 0.03), (-0.002, 0.03)],
            32,
            True,
        )


def drilled(name, anchor, origin, across, up, size, nx, ny, radii, n=16):
    """Continuous drilled alloy sheet. Matched radial cells share boundary vertices."""
    from aurora_touring import part

    points, faces, lookup = [], [], {}

    def vert(v):
        key = tuple(round(float(c) * 1.0e6) for c in v)
        if key not in lookup:
            lookup[key] = len(points)
            points.append(v)
        return lookup[key]

    w, h = size[0] / (nx * 2), size[1] / (ny * 2)
    for i in range(nx):
        for j in range(ny):
            p = origin + (2 * i + 1 - nx) * w * across + (2 * j + 1 - ny) * h * up
            rings = []
            for r, z in [
                (None, -0.0025),
                (radii[j] + 0.0012, -0.0025),
                (radii[j], -0.0014),
                (radii[j], 0.0025),
                (None, 0.0025),
            ]:
                ring = []
                for k in range(n):
                    a = tau * k / n
                    x, y = cos(a), sin(a)
                    if r is None:
                        d = max(abs(x), abs(y))
                        v = (x * w / d) * across + (y * h / d) * up
                    else:
                        v = r * (x * across + y * up)
                    ring.append(vert(p + v + z * Z))
                rings.append(ring)
            for k in range(n):
                b = (k + 1) % n
                for a, c in zip(rings, rings[1:]):
                    faces.append((a[k], a[b], c[b], c[k]))
                x, y = cos(tau * (k + 0.5) / n), sin(tau * (k + 0.5) / n)
                if (abs(x) > abs(y) and i == (nx - 1 if x > 0 else 0)) or (
                    abs(y) > abs(x) and j == (ny - 1 if y > 0 else 0)
                ):
                    faces.append((rings[0][k], rings[0][b], rings[-1][b], rings[-1][k]))
    plate = part(name, anchor, "metal", points, faces)
    # A split at each countersink keeps the reflection continuous along the edge.
    for face in plate.data.polygons:
        face.use_smooth = True
    for edge in plate.data.edges:
        a, b = [plate.data.vertices[k].co for k in edge.vertices]
        if abs(a.y - b.y) < 0.00001:
            edge.use_edge_sharp = True


def hardware(root):
    discard(
        "Drilled pedal pad",
        "Steering brushed spoke",
        "Glovebox recessed latch",
        "Knurled selector grip",
        "Selector white pointer",
        "Selector steel collar",
        "Console toggle stem",
    )
    for x, tag in [(0.505, "clutch"), (0.385, "brake"), (0.28, "throttle")]:
        parent = bpy.data.objects["Pivot pedal_" + tag]
        gas = tag == "throttle"
        holes = 6 if gas else 4
        drilled(
            "Pedal face",
            parent,
            Vector((x + (0.014 if gas else 0.0), 0.368, 0.448)),
            X,
            Y,
            (0.057, 0.145) if gas else (0.077, 0.113),
            2 if gas else 3,
            holes,
            [0.0065] * holes,
        )
        for t in SIDES:
            turn(
                "Hinge cap",
                root,
                "alloy",
                (x + 0.035 * t, 0.49, 0.48),
                X,
                [(-0.002, 0.010), (0.002, 0.010)],
                16,
            )
    wheel = bpy.data.objects["cockpit_steering"]
    hub = Vector((0.36, 0.76, 0.22))
    for angle in (0.021 * pi, 0.979 * pi, 1.5 * pi):
        axis = X * cos(angle) + Y * sin(angle)
        normal = X * sin(angle) - Y * cos(angle)
        drilled(
            "Chamfered perforated spoke",
            wheel,
            hub + 0.101 * axis,
            normal,
            axis,
            (0.04, 0.134),
            1,
            3,
            [0.010, 0.009, 0.007],
            24,
        )
    # Match the carrier's 72 degree rake, with each shaft rotating about
    # its original centre. The ridge, engraved dot and pointer share the pivot.
    y = Y * cos(pi * 0.4) + Z * sin(pi * 0.4)
    d = Y * sin(pi * 0.4) - Z * cos(pi * 0.4)
    for x, tag in [(0.1, "fan"), (0, "distribution"), (-0.1, "temperature")]:
        fix = bpy.data.objects["S1 selector " + tag]
        rotor = bpy.data.objects["S1 selector rotor " + tag]
        p = Vector((x, 0.607, 0.351)) - 0.007 * y
        turn(
            "Selector steel lip",
            fix,
            "metal",
            p,
            d,
            [
                (0.001, 0.033),
                (0.004, 0.035),
                (0.005, 0.035),
                (0.0065, 0.033),
                (0.0065, 0.027),
                (0.002, 0.027),
            ],
            48,
            True,
        )
        turn("Recess", fix, "dark", p, d, [(0.004, 0.029), (0.007, 0.03), (0.009, 0.028)], 36)
        rows = []
        for h, r, k in [
            (0.007, 0.026, 0.0003),
            (0.009, 0.027, 0.0013),
            (0.024, 0.027, 0.0013),
            (0.026, 0.026, 0.0006),
            (0.028, 0.024, 0),
        ]:
            rows.append(
                [
                    p + h * d + (r + k * cos(tau * j / 3)) * (X * cos(tau * j / 96) + y * sin(tau * j / 96))
                    for j in range(96)
                ]
            )
        trim(loft("Milled delrin grip", rotor, "black", rows, smooth=True, sharp=(0, 4)), WRAP)
        turn(
            "Dial rolled edge",
            rotor,
            "metal",
            p,
            d,
            [(0.027, 0.024), (0.0284, 0.0238), (0.0288, 0.0228), (0.028, 0.022), (0.027, 0.022)],
            48,
            True,
        )
        turn("Recessed dial top", rotor, "black", p, d, [(0.027, 0.0228), (0.0284, 0.022)], 44)
        tip = block(
            "Inlaid selector line",
            rotor,
            "white",
            p + 0.017 * y + 0.0289 * d,
            (0.0032, 0.010, 0.001),
            0.00027,
        )
        tip.rotation_euler.x = pi * 0.4
        turn("Centre detent", rotor, "metal", p, d, [(0.028, 0.002), (0.0288, 0.0016)], 12)
    for i, label in enumerate(["LIGHT", "WIPER", "CABIN", "DIM"]):
        pivot = bpy.data.objects["Lever " + label]
        p = Vector((0.084 - 0.050 * i, 0.66, 0.412))
        turn(
            "Chrome lever",
            pivot,
            "alloy",
            p,
            -Z,
            [
                (-0.003, 0.004),
                (0.002, 0.005),
                (0.006, 0.003),
                (0.013, 0.0034),
                (0.021, 0.0053),
                (0.026, 0.0055),
                (0.028, 0.0037),
            ],
            24,
        )
        turn("Lever cap", pivot, "metal", p, -Z, [(0.027, 0.0036), (0.0284, 0.0032)], 18)
    # Rear cap and a stepped polished housing on the steering column.
    turn(
        "Steering boss",
        root,
        "black",
        hub,
        Z,
        [(0.007, 0.036), (0.031, 0.035), (0.036, 0.030), (0.063, 0.028), (0.071, 0.031), (0.082, 0.030)],
        36,
    )
    for h in (0.034, 0.065):
        turn(
            "Column ferrule",
            root,
            "metal",
            hub,
            Z,
            [(h, 0.030), (h + 0.002, 0.031), (h + 0.004, 0.030)],
            32,
        )
    for t in SIDES:
        turn(
            "Control stalk",
            root,
            "black",
            hub + 0.065 * Z + 0.01 * Y,
            t * X,
            [(0.012, 0.011), (0.032, 0.016), (0.050, 0.013), (0.069, 0.010), (0.160, 0.008)],
            18,
        )
        for j in range(6):
            a = 0.168 + 0.004 * j
            turn(
                "Ribbed collar",
                root,
                "rubber",
                hub + 0.07 * Z + 0.01 * Y,
                t * X,
                [(a, 0.012), (a + 0.001, 0.0131), (a + 0.002, 0.0128)],
                18,
            )


def cowl(root):
    # Work in the same inclined plane as the original sweep. Each blade and
    # pair of articulated spring bridges moves on its own wiper spindle.
    discard("Wiper arm", "Wiper blade")
    for side in ("left", "right"):
        role = "wiper_" + side
        name = "Windscreen " + role
        GROUPS[name] = role
        parent = bpy.data.objects[name]
        r = parent.matrix_world.translation
        pivot = Vector((r.x, r.z, -r.y))
        normal = Vector(parent["cockpit_axis"]).normalized()
        up = normal.cross(X)

        def glass(x, h, depth):
            return pivot + X * x + up * h + normal * depth

        turn(
            "Wiper spindle",
            parent,
            "metal",
            pivot,
            normal,
            [(-0.007, 0.014), (0.009, 0.014), (0.014, 0.011), (0.016, 0.01)],
            16,
        )
        turn("Hex cap", parent, "black", pivot, normal, [(0.014, 0.009), (0.019, 0.009)], 6)

        def bridge(name, path, width, thickness, mat):
            rings = [
                [
                    glass(x, h + w * width, d + t * thickness)
                    for w, t in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                ]
                for x, h, d in path
            ]
            loft(name, parent, mat, rings, bevel=0.00065)

        bridge(
            "Pressed arm",
            [(0, 0, 0.009), (0.041, 0.016, 0.009), (0.098, 0.039, 0.023), (0.146, 0.047, 0.027)],
            0.006,
            0.004,
            "black",
        )
        bridge(
            "Wiper adapter",
            [(0.133, 0.047, 0.023), (0.151, 0.047, 0.027), (0.169, 0.047, 0.023)],
            0.007,
            0.006,
            "dark",
        )

        def blade(x):
            return 0.048 - 0.004 * ((x - 0.151) / 0.186) ** 2

        blade_x = [-0.035 + 0.372 * i / 12 for i in range(13)]
        bridge("Rubber insert", [(x, blade(x), 0.001) for x in blade_x], 0.0023, 0.0036, "rubber")
        bridge("Stainless leaf", [(x, blade(x), 0.006) for x in blade_x], 0.0038, 0.0018, "metal")
        bridge(
            "Spring yoke",
            [(0.048, 0.047, 0.011), (0.126, 0.048, 0.021), (0.176, 0.048, 0.021), (0.254, 0.047, 0.011)],
            0.004,
            0.0022,
            "black",
        )
        for mid in (0.048, 0.254):
            bridge(
                "Blade rocker",
                [(mid - 0.052, 0.047, 0.008), (mid, 0.047, 0.012), (mid + 0.052, 0.047, 0.008)],
                0.0035,
                0.002,
                "black",
            )
            turn(
                "Hinge rivet",
                parent,
                "alloy",
                glass(mid, 0.047, 0.012),
                up,
                [(-0.005, 0.0024), (0.005, 0.0024)],
                10,
            )
    # Padded A-pillar sleeves and their spring clips leave side glass free.
    for sign in SIDES:
        bottom = Vector((sign * 0.72, 0.85, 0.66))
        joint = Vector((sign * 0.598, 1.34, 0.26))
        axis = joint - bottom
        direction = axis.normalized()
        turn(
            "Pillar energy absorber",
            root,
            "leather",
            bottom,
            direction,
            [
                (0.095, 0.024),
                (0.106, 0.030),
                (0.11, 0.031),
                (axis.length - 0.029, 0.031),
                (axis.length - 0.021, 0.026),
            ],
            20,
        )
        for t in (0.205, 0.905):
            turn(
                "Sleeve tie",
                root,
                "dark",
                bottom + t * axis,
                direction,
                [(-0.007, 0.0314), (-0.005, 0.032), (0.005, 0.032), (0.007, 0.0314)],
                20,
            )
        start = bottom + 0.20 * axis - sign * 0.029 * X
        stitch("Pillar seam", root, [start, start + 0.70 * axis], 0.00065, GREY)
        # Continuous padded ledge at the base of the drop glass.
        block("Door cap rail", root, "leather", (sign * 0.816, 0.904, -0.12), (0.047, 0.036, 1.15), 0.009)
        piping(
            "Flocked window seal",
            root,
            [(sign * 0.822, 0.923, -0.69), (sign * 0.822, 0.923, 0.449)],
            0.005,
            RUBBER,
            10,
        )
        stitch(
            "Rail topstitch",
            root,
            [(sign * 0.792, 0.907, -0.68), (sign * 0.792, 0.907, 0.437)],
            0.00074,
            GREY,
            0.006,
        )
    # Keep the sheet outside the metal tunnel while relieving the driver's
    # footwell. The structural tunnel is 14 mm smaller than this trim.
    sidewall = bpy.data.objects["Centre tunnel trim"]
    for v in sidewall.data.vertices:
        world = sidewall.matrix_world @ v.co
        if world.x > 0.222 and -0.1 < -world.y < 0.44:
            world.x -= 0.009
            v.co = sidewall.matrix_world.inverted() @ world
    sidewall.data.update()


def webbing(root):
    discard("Orange shoulder harness", "Lap belt")
    for s in SIDES:
        px = 0.36 * s
        seat = bpy.data.objects["Aurora bucket seat " + ("driver" if s == 1 else "passenger") + "_seat"]
        for t in SIDES:
            # Cubic Hermite bend through the metal guide; separate front,
            # rolled selvedge and underside give the strap a true thickness.
            stations = [
                (0.072, 1.063, -0.742, 0.020),
                (0.073, 1.050, -0.720, 0.024),
                (0.082, 0.934, -0.682, 0.025),
                (0.080, 0.818, -0.643, 0.025),
                (0.080, 0.809, -0.638, 0.024),
                (0.080, 0.775, -0.635, 0.024),
                (0.080, 0.761, -0.639, 0.025),
                (0.074, 0.678, -0.619, 0.025),
                (0.062, 0.587, -0.591, 0.024),
                (0.049, 0.536, -0.545, 0.024),
                (0.040, 0.504, -0.431, 0.023),
                (0.033, 0.501, -0.368, 0.020),
                (0.031, 0.501, -0.342, 0.010),
            ]
            p = [Vector((px + t * x, y, z)) for x, y, z, _ in stations]
            rows = []
            for i, (a, b) in enumerate(zip(p, p[1:])):
                e = (b - p[max(i - 1, 0)]).normalized() * (b - a).length
                f = (p[min(i + 2, len(p) - 1)] - a).normalized() * (b - a).length
                for j in range(5 if i == len(p) - 2 else 4):
                    u = j / 4
                    h = u * u * (3 - 2 * u)
                    center = a.lerp(b, h) + e * u * (1 - u) ** 2 - f * u * u * (1 - u)
                    width = stations[i][3] * (1 - h) + stations[i + 1][3] * h
                    normal = X.cross(e.lerp(f, h)).normalized() * -1
                    span = e.lerp(f, h).normalized().cross(normal).normalized() * -1
                    row = []
                    for side in (1, -1):
                        for k in range(9):
                            dx = (k / 4 - 1) * side
                            lift = 0.0014 * side + 0.0016 * (1 - dx * dx) + 0.00085 * sin(i + u + dx * 4)
                            row.append(center + width * dx * span + normal * lift)
                    rows.append(row)
            loft("Woven shoulder web", seat, "orange", rows, smooth=True, sharp=(0, len(rows) - 1))
            for k in [0, 8]:
                piping("Rolled web edge", seat, [row[k] for row in rows], 0.00091, BUCKLE, 4)
            # Buckle to sill. The part conforms to the seat instead of ending in midair.
            path = [
                (0.020, 0.498, -0.335),
                (0.052, 0.496, -0.336),
                (0.108, 0.498, -0.346),
                (0.139, 0.504, -0.371),
                (0.167, 0.528, -0.396),
                (0.189, 0.534, -0.413),
                (0.212, 0.522, -0.43),
                (0.225, 0.490, -0.445),
                (0.223, 0.417, -0.448),
            ]
            rows = []
            for i, (x, y, z) in enumerate(path):
                a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
                n = Vector((-(b[1] - a[1]) * t, b[0] - a[0], 0)).normalized()
                center = Vector((px + t * x, y, z))
                rows.append(
                    [
                        center + Z * (u * 0.022) + n * (v * 0.0013 + 0.0018 * (1 - u * u))
                        for u, v in [(-1, 1), (0, 1), (1, 1), (1, -1), (0, -1), (-1, -1)]
                    ]
                )
            loft("Lap web", seat, "orange", rows, smooth=True)


for name in ("clutch", "brake", "throttle"):
    GROUPS["Pivot pedal_" + name] = name
for name in ("LIGHT", "WIPER", "CABIN", "DIM"):
    GROUPS["Lever " + name] = name.lower() + "_lever"
for name in ("temperature", "distribution", "fan"):
    GROUPS["S1 selector rotor " + name] = name + "_spindle"
    GROUPS["S1 selector " + name] = name + "_dial"


def anchor(obj):
    while obj:
        if not obj.get("source_visible", True) or obj.get("revealAt"):
            return None
        if obj.name in GROUPS:
            return GROUPS[obj.name]
        if obj.get("native_cockpit_role") or obj.get("native_motion"):
            return "Blocker"
        obj = obj.parent
    return None


def write_geometry(path):
    # World space positions and split normals in game axes. Keep authored
    # normals across smooth curves, even at a discontinuity in the bake UVs.
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    parts = []
    names = []
    roots = [bpy.data.objects[n] for n in ("Cockpit", "Windscreen wiper_left", "Windscreen wiper_right")]
    for o in sorted({obj for root in roots for obj in root.children_recursive}, key=lambda a: a.name):
        group = anchor(o)
        if o.type not in ("MESH", "CURVE", "FONT", "SURFACE") or not group:
            continue
        ev = o.evaluated_get(deps)
        mesh = ev.to_mesh()
        if not mesh.polygons:
            ev.to_mesh_clear()
            continue
        material = o.active_material.name if o.active_material else ""
        if group == "Blocker" and ("glass" in material.lower() or "mirror" in material.lower()):
            ev.to_mesh_clear()
            continue
        if group == "Gaiter" and not o.name.startswith("Bias cut"):
            group = "Sewing"
        code = int(o.get("trim_finish", PALETTE.get(material, 0)))
        if not code and group != "Blocker":
            raise ValueError((o.name, group, material))
        if o.name.startswith(
            ("Roof headliner", "Continuous cabin floor", "Carpet", "Inward formed complete")
        ):
            code = CARPET
        elif o.name.startswith(
            ("Main roll", "Harness crossbar", "Cage roof", "Rear cross", "Seat slider", "Pedal hinge axle")
        ):
            code = GUNMETAL
        elif o.name.startswith(("Climate panel black", "Auxiliary switch face", "Instrument binnacle")):
            code = WRAP
        elif o.name.startswith(("Harness adjuster", "Head restraint cushion", "Quilted backrest flute")):
            code = SUEDE
        elif o.name.startswith(("Cabin switch label", "Wheel centre stripe")):
            code = STAMP
        # The interior mouth of each air duct is unlit. Its blades remain on the working pivot.
        elif o.name.startswith("Vent recessed"):
            code = RUBBER
        mesh.calc_loop_triangles()
        ids = np.empty(len(mesh.loop_triangles) * 3, np.int32)
        mesh.loop_triangles.foreach_get("loops", ids)
        points = np.empty(len(mesh.vertices) * 3, np.float32)
        mesh.vertices.foreach_get("co", points)
        v = np.empty(len(mesh.loops), np.int32)
        mesh.loops.foreach_get("vertex_index", v)
        normals = np.empty(len(mesh.loops) * 3, np.float32)
        mesh.corner_normals.foreach_get("vector", normals)
        m = np.asarray(o.matrix_world)
        rot = np.array(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
        xyz = (points.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]) @ rot.T
        n = normals.reshape(-1, 3) @ np.linalg.inv(m[:3, :3]) @ rot.T
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-8)
        if np.linalg.det(m[:3, :3]) < 0:
            ids = ids.reshape(-1, 3)[:, ::-1].ravel()
        parts.append(np.column_stack([xyz[v[ids]], n[ids], np.full(len(ids), code)]).astype("f"))
        names.append((group, o.name, len(ids)))
        ev.to_mesh_clear()
    np.savez(path, vertices=np.concatenate(parts), parts=names)
    print(
        "S1 close trim",
        len(parts),
        sum(r[2] for r in names) // 3,
        "triangles including occluders",
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--master", type=Path, default=HERE.parents[1] / "art/vehicles/aurora/Aurora-S1.blend"
    )
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    bpy.context.view_layer.update()
    root = bpy.data.objects["Cockpit"]
    if not bpy.data.objects.get("S1 race console") or bpy.data.objects.get("Nappa thumb grips"):
        raise ValueError("Requires the separate instrument and selector master")
    steering()
    shifter(root)
    upholstery(root)
    fascia(root)
    hardware(root)
    webbing(root)
    cowl(root)
    args.output.mkdir(exist_ok=True, parents=True)
    write_geometry(args.output.resolve() / "trim.npz")
    if args.editable:
        target = args.output.resolve() / "Aurora-S1-interior.blend"
        if target.exists() or target == args.master.resolve():
            raise ValueError("Choose a fresh output directory")
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=False)


if __name__ == "__main__":
    main()
