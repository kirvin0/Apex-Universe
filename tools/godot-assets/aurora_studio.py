"""Machine the S1 rotating assembly and finish the Touring 01 instrument-refit source.

Distances are in game metres. The crank angle at the #1 firing stroke is zero.
All moving groups have unit local axes, including the oblique connecting rods.
"""

import argparse
import sys
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import itertools

from aurora_materials import project_material_uvs
from aurora_touring import (
    MATERIALS,
    SIDES,
    G,
    X,
    Y,
    Z,
    band,
    basis,
    block,
    bolt,
    game,
    loft,
    pin,
    skin,
    turn,
)

THROW = 0.042
ROD = 0.164
FIRING = (0, 3 * pi, pi, 2 * pi)
BORES = [0.920 + 0.155 * i for i in range(4)]
VALVE_LIFT = 0.009
CAM_Y = 0.797


def pivot(name, parent, pos, **extras):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_world = Matrix.Translation(game(pos))
    obj["source_visible"] = not extras.get("revealAt")
    for k, v in extras.items():
        obj[k] = v
    return obj


def internal(name, parent, pos, motion, **extras):
    return pivot(
        name, parent, pos, motion=motion, revealAt="working", componentCategory="internals", **extras
    )


def remove_parts(parent, *prefixes):
    old = set()
    for obj in parent.children_recursive:
        if obj.name.startswith(prefixes):
            old.update((obj, *obj.children_recursive))
    bpy.data.batch_remove(ids=list(old))


def radius(a):
    return cos(a) * X + sin(a) * Y


def pipe(name, parent, mat, points, r, sides=8, rounding=0):
    """Transport a round section along the centreline without twisting rings."""
    path = list(map(Vector, points))
    for _ in range(rounding):
        path = (
            [path[0]] + [a.lerp(b, u) for a, b in itertools.pairwise(path) for u in (0.25, 0.75)] + [path[-1]]
        )
    last, u, v = basis(path[1] - path[0])
    rings = []
    for i, p in enumerate(path):
        d = (path[min(len(path) - 1, i + 1)] - path[max(0, i - 1)]).normalized()
        u = last.rotation_difference(d) @ u
        v, last = d.cross(u), d
        rings.append([p + r * (cos(tau * k / sides) * u + sin(tau * k / sides) * v) for k in range(sides)])
    return loft(name, parent, mat, rings, sharp=(0, len(path) - 1), smooth=True)


def crank_train(engine):
    crank = internal("Crankshaft", engine, (0, 0.44, 1.15), "shaft", axis="z")
    for i, z in enumerate([0.763, *[z + 0.037 for z in BORES]]):
        end = BORES[i] - 0.037 if i < 4 else 1.539
        turn("Main bearing journal", crank, "alloy", (0, 0.44, z), Z, [(0, 0.022), (end - z, 0.022)], 18)
        if i < 4:
            band("Main bearing shoulder", crank, "cast", (0, 0.44, end - 0.007), Z, 0.026, 0.009, 16, 0.006)
    for i, z in enumerate(BORES):
        c = Vector((0, 0.44, z))
        direction = 1 if i in (0, 3) else -1
        big = c + Y * (THROW * direction)
        turn("Offset crankpin", crank, "alloy", big, Z, [(-0.019, 0.016), (0.019, 0.016)], 16)
        for side in SIDES:
            profile = [
                (-0.035, -0.054),
                (-0.019, -0.064),
                (0, -0.067),
                (0.019, -0.064),
                (0.035, -0.054),
                (0.037, -0.040),
                (0.021, 0.043),
                (0.016, 0.056),
                (0, 0.063),
                (-0.016, 0.056),
                (-0.021, 0.043),
                (-0.037, -0.040),
            ]
            loft(
                "Forged counterweight",
                crank,
                "cast",
                [
                    [c + X * x + Y * (y * direction) + Z * (side * d) for x, y in profile]
                    for d in (0.018, 0.038)
                ],
            )
            bolt(
                "Crank balance plug",
                crank,
                "gold",
                c - Y * (0.044 * direction) + side * 0.038 * Z,
                side * Z,
                0.007,
                0.001,
                10,
            )
        # The rod and piston neutral centres sit at half and full rod length.
        # The game resolves their positions from this same crankpin.
        dims = {"phase": FIRING[i], "crank_radius": THROW, "rod_length": ROD, "cylinder": i + 1}
        rod = internal(f"Connecting rod {i + 1}", engine, c + Y * ROD * 0.5, "connectingRod", **dims)
        small = c + ROD * Y
        for p, r, w in [(c, 0.026, 0.031), (small, 0.016, 0.025)]:
            band("Conrod eye", rod, "metal", p, Z, r, w, 18, 0.007)
            band("Bronze bearing shell", rod, "gold", p, Z, r - 0.007, w + 0.001, 16, 0.003)
        loft(
            "Tapered I beam",
            rod,
            "metal",
            [
                [
                    c + Y * h + X * (x * w) + Z * (d * 0.010)
                    for x, d in [
                        (-1, -1),
                        (-0.61, -1),
                        (-0.61, -0.32),
                        (0.61, -0.32),
                        (0.61, -1),
                        (1, -1),
                        (1, 1),
                        (0.61, 1),
                        (0.61, 0.32),
                        (-0.61, 0.32),
                        (-0.61, 1),
                        (-1, 1),
                    ]
                ]
                for h, w in [(0.016, 0.019), (0.046, 0.012), (0.136, 0.009), (0.157, 0.013)]
            ],
        )
        for s in SIDES:
            block("Split bearing cap", rod, "cast", c + 0.024 * s * X, (0.011, 0.023, 0.023))
            bolt("Rod cap screw", rod, "gold", c + 0.024 * s * X - 0.011 * Y, -Y, 0.006, 0.006)
        piston = internal(f"Piston {i + 1}", engine, small, "piston", **dims)
        # Hollow skirt, machined crown and three separated lands.
        turn(
            "Slipper piston skirt",
            piston,
            "metal",
            small,
            Y,
            [
                (-0.021, 0.036),
                (-0.018, 0.0385),
                (0.019, 0.0385),
                (0.026, 0.0378),
                (0.028, 0.035),
                (0.028, 0.028),
                (0.025, 0.025),
                (0.025, 0.001),
                (0.012, 0.001),
                (0.012, 0.032),
                (-0.021, 0.032),
            ],
            24,
            True,
            (0, 2, 4, 5, 7, 8, 9, 10),
        )
        bolt("Piston crown centre", piston, "metal", small + 0.024 * Y, Y, 0.002, 0.001, 8)
        turn("Wrist pin", piston, "alloy", small, Z, [(-0.039, 0.007), (0.039, 0.007)], 12)
        for offset in (0.006, 0.014, 0.021):
            band("Piston ring", piston, "cast", small + offset * Y, Y, 0.039, 0.0025, 24, 0.002)
        for s in SIDES:
            bolt("Pin retaining circlip", piston, "cast", small + s * 0.039 * Z, s * Z, 0.005, 0.001, 10)


def cylinder_head(engine):
    # A cosine-squared cam nose follows the same lift law as the tappet.
    # Each cam turns once per 720 crank degrees. The exhaust peaks at 270°,
    # intake at 450° after ignition in the corresponding cylinder.
    for side in SIDES:
        x = 0.023 * side
        event = pi * (2.5 if side > 0 else 1.5)
        cam = internal("Overhead camshaft", engine, (x, CAM_Y, 1.15), "shaft", axis="z", ratio=0.5)
        turn("Cam core", cam, "alloy", (x, CAM_Y, 0.82), Z, [(0, 0.010), (0.710, 0.010)], 14)
        for i, z in enumerate(BORES):
            a = (FIRING[i] + event) * 0.5
            band("Cam bearing land", cam, "gold", (x, CAM_Y, z - 0.056), Z, 0.014, 0.016, 12, 0.006)
            for dz in (-0.019, 0.019):
                p = Vector((x, CAM_Y, z + dz))
                path = [
                    p + radius(b - pi / 2 - a) * (0.015 + VALVE_LIFT * max(0, cos(1.5 * b)) ** 2)
                    for b in (tau * k / 24 for k in range(-12, 12))
                ]
                loft(
                    "Ground cam lobe",
                    cam,
                    "metal",
                    [[q + d * Z for q in path] for d in (-0.007, 0.007)],
                    smooth=True,
                    sharp=(0, 1),
                )
                foot = p - 0.069 * Y
                timing = {
                    "cam_event": a,
                    "max_lift": VALVE_LIFT,
                    "cylinder": i + 1,
                    "port": "inlet" if side > 0 else "exhaust",
                }
                valve = internal("Intake exhaust valve", engine, foot, "valve", **timing)
                turn(
                    "Valve head",
                    valve,
                    "metal",
                    foot,
                    Y,
                    [
                        (-0.032, 0.014),
                        (-0.030, 0.015),
                        (-0.028, 0.014),
                        (-0.024, 0.006),
                        (-0.016, 0.003),
                        (0.044, 0.003),
                    ],
                    10,
                )
                turn("Bucket tappet", valve, "alloy", foot, Y, [(0.041, 0.010), (0.054, 0.010)], 10)
                bolt("Spring retainer", valve, "gold", foot + 0.039 * Y, Y, 0.012, 0.003, 10)
                spring = internal(
                    "Valve return spring", engine, foot, "returnSpring", free_height=0.040, **timing
                )
                pipe(
                    "Tempered valve spring",
                    spring,
                    "cast",
                    [
                        foot + 0.009 * (X * cos(tau * j / 8) + Z * sin(tau * j / 8)) + 0.040 * (j / 32) * Y
                        for j in range(33)
                    ],
                    0.00135,
                    5,
                )
                bolt("Valve guide", spring, "gold", foot - 0.005 * Y, Y, 0.008, 0.005, 10)


def belt(engine, name, z, wheels):
    # Convex hull of the pitch circles gives the two common tangents at each
    # wheel. Radial return faces keep both edges visible from a grazing angle.
    points = []
    for x, y, r in wheels:
        for i in range(32):
            a = tau * i / 32
            points.append((x + r * cos(a), y + r * sin(a), cos(a), sin(a)))

    def half(items):
        edge = []
        for p in items:
            while len(edge) >= 2:
                a, b = edge[-2:]
                if (b[0] - a[0]) * (p[1] - a[1]) > (b[1] - a[1]) * (p[0] - a[0]):
                    break
                edge.pop()
            edge.append(p)
        return edge[:-1]

    points.sort()
    path = half(points) + half(reversed(points))
    loft(
        name,
        engine,
        "rubber",
        [
            [(x + d * u, y + d * v, z + h) for x, y, u, v in path]
            for d, h in [(-0.001, -0.008), (0.004, -0.008), (0.004, 0.008), (-0.001, 0.008)]
        ],
        closed=True,
        sharp=range(4),
        smooth=True,
    )


def pulleys(engine):
    timing = [(0, 0.44, 0.011), (-0.023, CAM_Y, 0.022), (0.023, CAM_Y, 0.022)]
    auxiliary = [(0, 0.44, 0.065), (0.25, 0.49, 0.045)]
    for name, wheels, z in [("Timing", timing, 1.533), ("Accessory", auxiliary, 1.590)]:
        belt(engine, name + " serpentine belt", z, wheels)
        for i, (x, y, r) in enumerate(wheels):
            p = Vector((x, y, z))
            rotor = pivot(name + " pulley", engine, p, motion="shaft", axis="z", ratio=wheels[0][2] / r)
            turn(
                "Annular pulley",
                rotor,
                "cast",
                p,
                Z,
                [
                    (-0.015, r * 1.03),
                    (-0.010, r * 1.03),
                    (-0.009, r),
                    (0.009, r),
                    (0.010, r * 1.03),
                    (0.013, r * 1.03),
                    (0.013, r * 0.86),
                    (0.009, r * 0.86),
                ],
                24,
                sharp=(0, 1, 4, 5, 6, 7),
            )
            if i == 0:
                turn("Crank hub", rotor, "metal", p, Z, [(-0.06, 0.010), (0.016, 0.010)], 12)
            for k in range(6):
                bolt(
                    "Pulley cutout",
                    rotor,
                    "dark",
                    p + r * 0.64 * radius(k * tau / 6) + 0.009 * Z,
                    Z,
                    r * 0.145,
                    0.0015,
                    8,
                )
            bolt("Drive hub bolt", rotor, "gold", p + 0.011 * Z, Z, min(0.012, r * 0.37), 0.009)
            bolt("Timing witness", rotor, "white", p + 0.013 * Z + r * 0.92 * Y, Z, r * 0.066, 0.0015, 6)
    for i in range(14):
        d = radius(tau * i / 14)
        p = Vector((0.25, 0.49, 1.47)) + 0.0645 * d
        turn("Alternator ventilation slot", engine, "dark", p, Z, [(0, 0.0045), (0.082, 0.0045)], 6)
    block("Alternator hanger", engine, "cast", (0.21, 0.502, 1.427), (0.155, 0.049, 0.044), 0.006)
    pin("Alternator bracket", engine, (0.251, 0.502, 1.404), -Z, 0.011)


def cooling_pack(engine):
    for name, z, y, w, h in [
        ("Intercooler", 1.91, 0.36, 0.85, 0.19),
        ("Water radiator", 1.78, 0.59, 0.76, 0.36),
    ]:
        for k in range(46):
            block(
                name + " aluminium cooling fin",
                engine,
                "metal",
                (-w / 2 + k * w / 45, y, z + 0.027),
                (0.004, h, 0.013),
            )
        for s in SIDES:
            block(
                "Heat exchanger header", engine, "cast", (0, y + s * h * 0.49, z + 0.030), (w, 0.009, 0.014)
            )
            block(
                "Side mounting rail",
                engine,
                "black",
                (s * (w * 0.5 + 0.032), y, z - 0.039),
                (0.028, h, 0.023),
            )
        for j in range(1, 7):
            block("Radiator tube", engine, "cast", (0, y + h * (j / 7 - 0.5), z + 0.033), (w, 0.003, 0.004))
    for side in SIDES:
        pipe(
            "Intercooler bracket",
            engine,
            "alloy",
            [(side * 0.445, 0.40, 1.906), (side * 0.40, 0.40, 1.77), (side * 0.40, 0.625, 1.77)],
            0.012,
            6,
        )
        for h in (0.48, 0.70):
            turn(
                "Fan support",
                engine,
                "black",
                (0, 0.59, 1.721),
                (side * 0.40, h - 0.59, 0.02),
                [(0.15, 0.011), (0.414, 0.011)],
                6,
            )
            pin("Cooling fan stay", engine, (side * 0.40, h, 1.729), -Z)
    fan = bpy.data.objects["Radiator electric fan"]
    turn("Fan motor", fan, "black", (0, 0.59, 1.7), Z, [(-0.031, 0.040), (-0.024, 0.058), (0.017, 0.058)], 18)
    pin("Fan arbor", fan, (0, 0.59, 1.669), -Z, 0.014)
    for k in range(6):
        bolt(
            "Fan motor vent",
            fan,
            "cast",
            Vector((0, 0.59, 1.669)) + 0.031 * radius(tau * k / 6),
            -Z,
            0.005,
            0.002,
            8,
        )
    block("Battery tray", engine, "cast", (0.478, 0.451, 0.88), (0.242, 0.018, 0.32), 0.004)
    block("Battery top strap", engine, "metal", (0.48, 0.695, 0.88), (0.246, 0.009, 0.036), 0.002)
    for x in (0.365, 0.595):
        turn("Battery tie rod", engine, "cast", (x, 0.45, 0.88), Y, [(0, 0.005), (0.26, 0.005)], 8)
        bolt("Battery locknut", engine, "gold", (x, 0.699, 0.88), Y, 0.009, 0.007)
    for side in SIDES:
        pipe(
            "Side cradle",
            engine,
            "cast",
            [(side * 0.15, 0.446, 0.88), (side * 0.50, 0.446, 0.88), (side * 0.505, 0.385, 1.13)],
            0.016,
            6,
        )
        pipe(
            "Motor mount flange",
            engine,
            "cast",
            [(side * 0.17, 0.49, 1.13), (side * 0.32, 0.423, 1.13)],
            0.031,
            8,
        )
    block("Expansion bottle saddle", engine, "cast", (-0.5, 0.58, 0.82), (0.146, 0.020, 0.18), 0.004)
    block("Expansion bottle brace", engine, "cast", (-0.50, 0.508, 0.88), (0.042, 0.142, 0.022))
    block("Reservoir support", engine, "cast", (0.52, 0.675, 0.66), (0.102, 0.025, 0.18), 0.004)
    block("Reservoir stay", engine, "cast", (0.52, 0.559, 0.722), (0.035, 0.244, 0.017))
    for x in (-0.556, -0.444):
        bolt("Saddle mount", engine, "gold", (x, 0.586, 0.892), Y, 0.005, 0.009)
    pipe(
        "Coolant return",
        engine,
        "rubber",
        [(-0.53, 0.69, 0.89), (-0.553, 0.68, 1.01), (-0.561, 0.74, 1.55), (-0.404, 0.745, 1.763)],
        0.011,
        10,
        2,
    )
    pipe(
        "Radiator feed",
        engine,
        "rubber",
        [(-0.399, 0.465, 1.761), (-0.351, 0.418, 1.658), (-0.183, 0.415, 1.587), (-0.12, 0.487, 1.458)],
        0.022,
        10,
        2,
    )
    for s in SIDES:
        band("Radiator crimp", engine, "alloy", (0.3, 0.76, 1.744 + s * 0.010), Z, 0.021, 0.006, 12)


def induction(engine):
    # Separate curved primary tubes meet the turbine through a common collector.
    for i, z in enumerate(BORES):
        end = 1.22 + (i - 1.5) * 0.032
        pipe(
            "Exhaust primary runner",
            engine,
            "metal",
            [
                (-0.17, 0.73, z),
                (-0.242, 0.73, z),
                (-0.32 - 0.015 * abs(i - 1.5), 0.785, z),
                (-0.407, 0.736, z),
                (-0.416, 0.696, end),
                (-0.385, 0.634, end),
            ],
            0.021,
            10,
            2,
        )
        band("Primary runner union", engine, "gold", (-0.209, 0.730, z), X, 0.024, 0.009, 14, 0.004)
        pipe(
            "Intake runner",
            engine,
            "metal",
            [
                (0.17, 0.73, z),
                (0.236, 0.73, z),
                (0.255, 0.66, z),
                (0.31, 0.606, z),
                (0.36, 0.661, z + 0.054),
                (0.316, 0.726, z + 0.054),
            ],
            0.021,
            10,
            2,
        )
    turn("Exhaust collector", engine, "cast", (-0.389, 0.642, 1.22), Z, [(-0.081, 0.036), (0.081, 0.036)], 14)
    impeller = bpy.data.objects["Turbo compressor wheel"]
    p = Vector((-0.36, 0.57, 1.005))
    turn(
        "Compressor nose",
        impeller,
        "alloy",
        p,
        Z,
        [(-0.026, 0.007), (0.004, 0.012), (0.018, 0.034), (0.021, 0.042), (0.025, 0.042)],
        20,
    )
    turn("Turbo centre shaft", impeller, "gold", p, Z, [(0.022, 0.011), (0.22, 0.011)], 12)
    bolt("Impeller nut", impeller, "gold", p - 0.026 * Z, -Z, 0.006, 0.005)
    for k in range(11):
        a = tau * k / 11
        loft(
            "Swept compressor vane",
            impeller,
            "metal",
            [
                [
                    p + Z * (h + d) + radius(a + b + t) * r
                    for d, t in [(-0.005, -0.032), (0.005, -0.032), (0.005, 0.032), (-0.005, 0.032)]
                ]
                for r, h, b in [
                    (0.009, -0.014, 0),
                    (0.016, -0.009, 0.25),
                    (0.026, 0.002, 0.37),
                    (0.036, 0.009, 0.39),
                    (0.041, 0.015, 0.32),
                ]
            ],
            smooth=True,
        )
    band("Compressor inlet bell", engine, "metal", p + 0.05 * Z, Z, 0.060, 0.060, 24, 0.017)
    turn(
        "Wastegate actuator",
        engine,
        "gold",
        (-0.464, 0.633, 1.122),
        Z,
        [(-0.068, 0.022), (-0.054, 0.031), (-0.016, 0.031), (0, 0.018)],
        16,
    )
    turn("Wastegate linkage", engine, "alloy", (-0.464, 0.633, 1.122), Z, [(0, 0.005), (0.105, 0.005)], 10)
    pipe(
        "Turbo oil supply",
        engine,
        "gold",
        [
            (-0.12, 0.77, 1.41),
            (-0.185, 0.79, 1.447),
            (-0.363, 0.793, 1.47),
            (-0.46, 0.75, 1.26),
            (-0.395, 0.614, 1.162),
        ],
        0.005,
        8,
        2,
    )
    plenum = Vector((0.29, 0.733, 1.2))
    for j in range(8):
        block(
            "Intake casting rib",
            engine,
            "metal",
            plenum + 0.069 * Y + 0.058 * (j - 3.5) * Z,
            (0.105, 0.007, 0.006),
        )
    body = Vector((0.29, 0.728, 1.481))
    band("Throttle housing", engine, "cast", body, Z, 0.055, 0.043, 24, 0.009)
    flap = internal("Electronic butterfly", engine, body, "throttle")
    turn("Butterfly plate", flap, "gold", body, Z, [(-0.0015, 0.045), (0.0015, 0.045)], 22)
    turn("Throttle spindle", flap, "alloy", body, Y, [(-0.057, 0.004), (0.058, 0.004)], 8)
    for s in SIDES:
        bolt("Throttle pivot", flap, "metal", body + s * 0.053 * Y, s * Y, 0.010, 0.009)
    pipe(
        "Intercooler cold pipe",
        engine,
        "metal",
        [
            (0.43, 0.36, 1.88),
            (0.494, 0.45, 1.603),
            (0.467, 0.679, 1.551),
            (0.342, 0.749, 1.589),
            (0.29, 0.728, 1.55),
            (0.29, 0.728, 1.50),
        ],
        0.033,
        12,
        2,
    )["cutawayOpacity"] = 0.2
    for z in (1.51, 1.543):
        band("Intake pipe jubilee clip", engine, "gold", (0.29, 0.728, z), Z, 0.036, 0.007, 18, 0.005)[
            "cutawayOpacity"
        ] = 0.2


def short_block(engine):
    """A section of the casting with the +X side open toward the inspection camera."""
    frame = pivot(
        "Sectioned block",
        engine,
        (0, 0.57, 1.15),
        componentCategory="internals",
        revealAt="working",
        s1_section=True,
    )
    # Cylinder liners and a cut on the far side of the water jacket. The
    # radial faces expose the liner thickness independently of the bore.
    for z in BORES:
        for name, mat, start, end, r, r2 in [
            ("Sectioned cylinder sleeve", "metal", 0.539, 0.687, 0.040, 0.045),
            ("Coolant gallery", "cast", 0.537, 0.691, 0.046, 0.054),
            ("Liner shoulder", "gold", 0.681, 0.686, 0.0398, 0.049),
        ]:
            loft(
                name,
                frame,
                mat,
                [
                    [
                        (-cos(a) * d, y, z + sin(a) * d)
                        for d, y in [(r, start), (r2, start), (r2, end), (r, end)]
                    ]
                    for a in [pi * (i / 18 - 0.5) for i in range(19)]
                ],
                smooth=False,
            )
        for side in SIDES:
            p = Vector((0.023 * side, 0.729, z))
            for dz in SIDES:
                turn(
                    "Valve stem seat",
                    frame,
                    "cast",
                    p + 0.019 * dz * Z,
                    Y,
                    [(-0.009, 0.010), (-0.003, 0.014), (-0.001, 0.014)],
                    12,
                )
        block("Valve seat bridge", frame, "metal", (0, 0.719, z), (0.078, 0.006, 0.071), 0.002)
        turn(
            "Central plug ceramic",
            frame,
            "white",
            (0, 0.704, z),
            Y,
            [(0.002, 0.006), (0.012, 0.008), (0.023, 0.011), (0.032, 0.009), (0.045, 0.007)],
            12,
        )
        bolt("Spark plug electrode", frame, "gold", (0, 0.707, z), -Y, 0.003, 0.006, 8)
    block("Cutaway web", frame, "cast", (-0.067, 0.591, 1.1525), (0.018, 0.304, 0.681), 0.006)
    block("Oil gallery", frame, "metal", (-0.061, 0.751, 1.1525), (0.021, 0.022, 0.68), 0.003)
    for i in range(5):
        z = 0.8425 + i * 0.155
        block("Deck bridge", frame, "cast", (-0.028, 0.621, z), (0.076, 0.179, 0.037), 0.005)
        block("Head support", frame, "cast", (-0.008, 0.737, z), (0.123, 0.025, 0.048), 0.004)
        for s in SIDES:
            block("Cam tower", frame, "cast", (0.023 * s, 0.766, z), (0.028, 0.039, 0.024), 0.002)
            band("Cam journal bush", frame, "metal", (0.023 * s, 0.797, z), Z, 0.020, 0.023, 16, 0.009)
            bolt("Cam cap fastener", frame, "gold", (0.023 * s, 0.813, z), Y, 0.006, 0.007)
        p = Vector((0, 0.44, z))
        band("Main bearing saddle", frame, "cast", p, Z, 0.042, 0.032, 20, 0.017)
        band("Main thrust washer", frame, "gold", p, Z, 0.026, 0.034, 20, 0.003)
        for s in SIDES:
            block("Bearing cap flange", frame, "cast", p + s * 0.041 * X, (0.018, 0.04, 0.034), 0.003)
            bolt("Saddle stud", frame, "alloy", p + s * 0.042 * X - 0.018 * Y, -Y, 0.009, 0.009)
        # Projecting ribs end short of the swept crank webs.
        block("Crankcase rib", frame, "metal", (-0.047, 0.489, z), (0.026, 0.111, 0.022), 0.003)
        bolt("Head stud", frame, "gold", (0.042, 0.748, z), Y, 0.006, 0.006)
    for s in SIDES:
        turn(
            "Cam oil spray bar", frame, "gold", (0.047 * s, 0.757, 0.829), Z, [(0, 0.003), (0.650, 0.003)], 8
        )
    crank = bpy.data.objects["Crankshaft"]
    turn(
        "Crank output flange",
        crank,
        "metal",
        (0, 0.44, 0.763),
        -Z,
        [(-0.002, 0.022), (0.028, 0.029), (0.037, 0.049), (0.052, 0.049), (0.056, 0.035)],
        18,
    )
    for i in range(6):
        bolt(
            "Flywheel dowel",
            crank,
            "gold",
            Vector((0, 0.44, 0.711)) + 0.041 * radius(tau * i / 6),
            -Z,
            0.005,
            0.006,
        )
    # Stable filtering for the close-up camera, including tier swaps. Only
    # these roots should remain in front of the block in inspection mode.
    for obj in engine.children:
        if obj.name == "Electronic butterfly":
            obj["componentCategory"] = "induction"
        if obj.get("componentCategory") == "internals" or obj.name.startswith("Timing "):
            obj["s1_core"] = True


def machine_engine(engine):
    remove_parts(
        engine,
        "Piston ",
        "Connecting rod ",
        "Intake exhaust valve",
        "Crankshaft",
        "Overhead camshaft",
        "Turbo blade",
        "Alternator ventilation slot",
        "Accessory pulley",
        "Alternator drive pulley",
        "Accessory serpentine belt",
        "Intercooler aluminium cooling fin",
        "Water radiator aluminium cooling fin",
        "Exhaust primary runner",
        "Intake runner",
        "Intercooler cold pipe",
        "Turbo inlet",
        "Cylinder block side bolt",
    )
    # Keep the whole ignition cassette on the removable cover. The inspection
    # cut also clears the inlet casting and cooler that would block the view.
    cover = bpy.data.objects["Aurora S1 cam cover"]
    cover["cutawayOpacity"] = 0.1
    for obj in list(engine.children):
        if obj.name.startswith(
            (
                "Cam cover lettering",
                "Coil on plug",
                "Coil wiring",
                "Ignition connector",
                "Oil filler",
                "Valve cover captive bolt",
            )
        ):
            matrix = obj.matrix_world.copy()
            obj.parent = cover
            obj.matrix_world = matrix
        if obj.name.startswith(
            (
                "Intake plenum",
                "Cylinder block cast reinforcing rib",
                "Cast oil sump",
                "Sump cooling fin",
                "Starter motor",
                "Starter solenoid",
            )
        ):
            obj["cutawayOpacity"] = 0.1
    for s in SIDES:
        for i in range(6):
            bolt(
                "Cylinder block side bolt",
                engine,
                "gold",
                (s * 0.191, 0.65, 0.90 + i * 0.10),
                X * s,
                0.008,
                0.006,
            )["cutawayOpacity"] = 0.2
    crank_train(engine)
    cylinder_head(engine)
    pulleys(engine)
    induction(engine)
    cooling_pack(engine)
    short_block(engine)


def clutch():
    pressure = bpy.data.objects["Clutch pressure plate"]
    remove_parts(pressure, "Clutch diaphragm finger")
    p = Vector((0, 0.44, 0.662))
    for k in range(18):
        a = tau * k / 18
        loft(
            "Clutch diaphragm finger",
            pressure,
            "metal",
            [
                [
                    p + radius(a + s * w) * r + Z * (h + d)
                    for s, d in [(-1, -0.002), (1, -0.002), (1, 0.002), (-1, 0.002)]
                ]
                for r, w, h in [(0.048, 0.116, 0.015), (0.094, 0.14, 0.006), (0.126, 0.15, 0)]
            ],
        )
    band("Release bearing race", pressure, "cast", p + 0.018 * Z, Z, 0.055, 0.013, 24, 0.013)
    band("Pressure retaining ring", pressure, "gold", p, Z, 0.131, 0.006, 32, 0.012)


def dress_corners():
    for tag in ("fl", "fr", "rl", "rr"):
        spin = bpy.data.objects["wheel_spin_" + tag]
        out = X if tag.endswith("l") else -X
        hub = Vector(G.wheel_center(tag))
        # Moulded bead and valve stem share the tyre's spin axis.
        turn(
            "Sidewall bead " + tag,
            spin,
            "dark",
            hub,
            out,
            [(0.122, 0.26), (0.125, 0.26), (0.126, 0.265), (0.124, 0.265)],
            48,
            True,
        )
        rim = hub + 0.115 * out + 0.221 * Z
        turn(
            "Inflation valve " + tag,
            spin,
            "rubber",
            rim,
            out,
            [(-0.012, 0.006), (0.003, 0.005), (0.012, 0.004)],
            8,
        )
        bolt("Valve dust cap " + tag, spin, "metal", rim + 0.010 * out, out, 0.005, 0.006, 8)
        spring = bpy.data.objects[("Front" if tag[0] == "f" else "Rear") + " coil spring " + tag + " motion"]
        low, high = map(Vector, (spring["rest_start"], spring["rest_end"]))
        if tag[0] == "r":
            # The rear damper is outboard of the support spring, so it
            # needs its own compressible cover along the actual damper.
            low = Vector(bpy.data.objects["Rear damper body " + tag + " motion"]["rest_end"])
            high = low.lerp(Vector(G.corner(tag)["strut_top"]), 0.715)
            spring = pivot(
                "Rear damper boot " + tag + " motion",
                spring.parent,
                (low + high) * 0.5,
                wheel_tag=tag,
                native_motion="spring",
                strut_gaiter=True,
                rigid=False,
                chassis_mount=list(high),
                wheel_mount=list(low),
                rest_start=list(low),
                rest_end=list(high),
            )
        d = high - low
        # Only the gaiter compresses. The plated rod keeps its diameter.
        pleats = [(d.length * (0.04 + j * 0.060), 0.025 if j % 2 else 0.019) for j in range(16)]
        turn("Accordion dust gaiter " + tag, spring, "rubber", low, d, pleats, 12, sharp=range(16))
        if tag[0] == "r":
            outer = bpy.data.objects["Rear halfshaft outer plunge " + tag + " motion"]
            p = Vector(outer["wheel_mount"])
            turn(
                "Outboard hub spindle " + tag,
                outer,
                "metal",
                p,
                out,
                [(-0.006, 0.032), (0.018, 0.035), (0.021, 0.028), (0.079, 0.025)],
                16,
            )
            band("Drive flange " + tag, outer, "cast", p + 0.023 * out, out, 0.047, 0.015, 18, 0.021)
            for i in range(6):
                a = tau * i / 6
                bolt(
                    "CV flange stud " + tag,
                    outer,
                    "gold",
                    p + 0.016 * out + 0.039 * (sin(a) * Y + cos(a) * Z),
                    -out,
                    0.005,
                    0.005,
                )
            inner = bpy.data.objects["Rear halfshaft inner plunge " + tag + " motion"]
            for j in range(6):
                a = tau * j / 6
                bolt(
                    "Tripod locknut " + tag,
                    inner,
                    "gold",
                    Vector(inner["chassis_mount"]) + 0.045 * out + 0.035 * (Y * sin(a) + Z * cos(a)),
                    out,
                    0.006,
                    0.007,
                )
            block(
                "Paint index on shaft " + tag,
                outer,
                "white",
                p - 0.192 * out + 0.012 * Y,
                (0.084, 0.005, 0.005),
            )
    drive = bpy.data.objects["Driveline"]
    shaft = bpy.data.objects["Propeller shaft"]
    for obj in list(drive.children):
        if obj.name.startswith(
            ("Universal coupling flange", "Coaxial driveline flange bolt", "Universal joint cross")
        ):
            transform = obj.matrix_world.copy()
            obj.parent = shaft
            obj.matrix_world = transform
    for m in (-0.35, 0.35):
        d = Vector(shaft["axis_vector"])
        c = Vector((0, 0.39, -0.59)) + d * m
        band("Shaft balancing band", shaft, "cast", c, d, 0.034, 0.013, 16)
        block("Shaft balance weight", shaft, "gold", c + 0.034 * X, (0.005, 0.014, 0.024))


def upholstery():
    MATERIALS["textile"] = "Aurora cabin textile"
    for s in SIDES:
        seat = bpy.data.objects["Aurora bucket seat " + ("driver" if s == 1 else "passenger") + "_seat"]
        px = s * 0.36
        # Individual foam ribs with a sunken seam and a wider shoulder pad.
        for j in range(6):

            def cushion(u, v, j=j, px=px):
                y = 0.51 + 0.085 * j + 0.081 * v
                width = 0.125 + 0.022 * (y - 0.51) / 0.51
                x = u * 2 - 1
                z = (
                    -0.642
                    - (y - 0.51) * 0.181
                    - 0.044 * max(0, y - 0.8)
                    + 0.014 * (1 - x * x) * sin(pi * v) ** 0.5
                )
                return px + x * width, y, z + 0.004 * x * x

            skin("Quilted backrest flute", seat, "textile", cushion, 12, 6, Z)
        for j in range(4):

            def base(u, v, j=j, px=px):
                x = u * 2 - 1
                return (
                    px + 0.142 * x,
                    0.481 + 0.010 * (1 - x * x) * sin(pi * v),
                    -0.653 + 0.095 * j + 0.09 * v,
                )

            skin("Seat pan foam rib", seat, "textile", base, 10, 5, Y)
        for t in SIDES:
            pipe(
                "French seam cord",
                seat,
                "stitch",
                [
                    (px + t * x, y, z)
                    for x, y, z in [
                        (0.149, 0.512, -0.575),
                        (0.147, 0.625, -0.595),
                        (0.166, 0.81, -0.633),
                        (0.175, 0.959, -0.655),
                        (0.186, 1.043, -0.698),
                        (0.181, 1.084, -0.735),
                        (0.16, 1.104, -0.78),
                    ]
                ],
                0.0018,
                6,
                1,
            )
            pipe(
                "Thigh bolster piping",
                seat,
                "stitch",
                [
                    (px + 0.181 * t, y, z)
                    for y, z in [
                        (0.491, -0.68),
                        (0.526, -0.588),
                        (0.527, -0.345),
                        (0.519, -0.256),
                        (0.478, -0.218),
                    ]
                ],
                0.0015,
                6,
                1,
            )
            for y in (0.764, 0.817):
                turn(
                    "Webbing roller",
                    seat,
                    "alloy",
                    (px + 0.08 * t, y, -0.643),
                    X,
                    [(-0.024, 0.003), (0.024, 0.003)],
                    8,
                )
            bolt("Harness anchor", seat, "gold", (px + 0.223 * t, 0.417, -0.448), t * X, 0.012, 0.006)
        # Recessed head cushion with a three-bar embroidered Touring motif.
        block("Head restraint cushion", seat, "textile", (px, 1.148, -0.799), (0.237, 0.106, 0.039), 0.017)
        for j in range(3):
            strip = block(
                "Seat embroidery",
                seat,
                "white" if j < 2 else "stitch",
                (px + 0.018 * (j - 1), 1.152, -0.779),
                (0.011, 0.026, 0.002),
            )
            strip.rotation_euler.y = 0.39
        p = Vector((px, 0.519, -0.335))
        block("Harness release paddle", seat, "red", p, (0.040, 0.005, 0.011), 0.001)
        for j in range(4):
            a = tau * (j + 0.5) / 4
            bolt(
                "Harness socket screw",
                seat,
                "cast",
                p + 0.023 * (cos(a) * X + sin(a) * Z) - 0.005 * Y,
                Y,
                0.002,
                0.0015,
            )
        door = bpy.data.objects["Door interior trim " + str(s)]
        pipe(
            "Pull handle",
            door,
            "metal",
            [
                (0.783 * s, 0.70, 0.094),
                (0.753 * s, 0.7, 0.109),
                (0.753 * s, 0.7, 0.185),
                (0.783 * s, 0.7, 0.205),
            ],
            0.007,
            8,
            1,
        )
        for j in range(4):
            bolt(
                "Card recessed screw",
                door,
                "metal",
                (0.807 * s, 0.505, 0.343 - 0.275 * j),
                -s * X,
                0.005,
                0.005,
            )
    cabin = bpy.data.objects["Cockpit"]
    # Set into the co-driver padding below the blue metal fascia.
    block("Glove box latch well", cabin, "rubber", (-0.488, 0.708, 0.480), (0.102, 0.039, 0.028), 0.005)
    block("Glove box catch", cabin, "metal", (-0.488, 0.713, 0.465), (0.073, 0.012, 0.011), 0.002)
    for t in SIDES:
        p = Vector((0.36, 0.76, 0.22))
        for k in range(5):
            a = t * 0.052 * (k + 1)
            bolt(
                "Steering grip stitch",
                bpy.data.objects["cockpit_steering"],
                "stitch",
                p + 0.174 * radius(pi / 2 + a) - 0.016 * Z,
                -Z,
                0.0018,
                0.001,
                5,
            )


def coachwork():
    shell = bpy.data.objects["Shell"]
    # Return lips and an inset surround on both grilles, following the radii
    # of the front and rear cut-outs. Keep the two separate rows of mesh.
    from aurora_body import rounded_bumper_loop

    for s in SIDES:
        loft(
            "Intake rolled surround",
            shell,
            "black",
            [
                [
                    (x, 0.379 + y, s * (z - 0.064 * (abs(x) / 0.867) ** 6))
                    for x, y in rounded_bumper_loop(w, h, r, 6, 4)
                ]
                for w, h, r, z in [
                    (1.246, 0.292, 0.026, 2.088),
                    (1.24, 0.288, 0.025, 2.094),
                    (1.221, 0.269, 0.018, 2.087),
                    (1.217, 0.265, 0.017, 2.066),
                ]
            ],
            closed=True,
            sharp=(0, 1, 2, 3),
        )
        for dx in SIDES:
            for y in (0.205, 0.331, 0.503):
                p = Vector((0.657 * dx, y, 2.086 * s))
                bolt("Flush fastener socket", shell, "metal", p, s * Z, 0.008, 0.003, 10)
                block("Quarter turn recess", shell, "dark", p + 0.003 * s * Z, (0.009, 0.002, 0.001))
        # Safety latches at the panel split and double-wall tailpipe return.
        p = Vector((s * 0.301, 0.596, -2.096))
        block("Hatch latch base", shell, "cast", p, (0.025, 0.060, 0.005), 0.002)
        block("Quarter turn clasp", shell, "alloy", p - 0.005 * Z, (0.013, 0.032, 0.006), 0.001)
        for k in SIDES:
            bolt("Catch pivot", shell, "gold", p + 0.022 * k * Y - 0.004 * Z, -Z, 0.005, 0.004, 8)
        p = Vector((-0.514 + 0.056 * s, 0.266, -2.134))
        band("Rolled inner tailpipe", shell, "cast", p, -Z, 0.04, 0.021, 24, 0.003)
        for y in (-0.027, 0.027):
            for j in range(1, 18):
                block(
                    "Light bar prism",
                    shell,
                    "red",
                    (0.558 * s + (j - 9) * 0.019, 0.729 + y, -2.1035),
                    (0.0015, 0.014, 0.001),
                )

        # The braided keepers run from each bonnet pin to the front closure.
        def bonnet(x, z):
            a = (z - G.hood_point(0, 0)[2]) / (G.hood_point(0, 1)[2] - G.hood_point(0, 0)[2])
            return Vector(G.hood_point(x / G.hood_point(1, a)[0], a))

        pipe(
            "Bonnet safety cable",
            shell,
            "metal",
            [
                bonnet(0.671 * s, 1.884) + 0.021 * Y,
                bonnet(0.721 * s, 1.882) + 0.012 * Y,
                bonnet(0.749 * s, 1.912) + 0.005 * Y,
                bonnet(0.741 * s, 1.96) + 0.006 * Y,
                bonnet(0.719 * s, 1.979) + 0.001 * Y,
            ],
            0.0017,
            6,
            1,
        )
        for edge in SIDES:
            points = []
            for j in range(5):
                t = j / 4
                points.append(
                    bonnet(s * (0.48 + 0.18 * (edge + 1) / 2 + 0.036 * t), 0.868 + 0.163 * t) + 0.006 * Y
                )
            pipe("Extractor rolled edge", shell, "black", points, 0.004, 6)
        for j in range(6):
            t = (j + 0.73) / 6
            pipe(
                "Louvre turned lip",
                shell,
                "cast",
                [
                    bonnet(s * (0.484 + 0.17 * u + 0.036 * t), 0.868 + 0.163 * t) + 0.009 * Y
                    for u in (0, 0.5, 1)
                ],
                0.0026,
                5,
            )
        for z in (-1.88, -1.69):
            block("Wing bracket", shell, "cast", (0.64 * s, 1.410, z), (0.054, 0.031, 0.064), 0.004)
            bolt("Wing hinge", shell, "alloy", (0.667 * s, 1.41, z), X * s, 0.008, 0.009)
        for side in SIDES:
            for t in (-1, 1):
                p = Vector((0.558 * s + 0.196 * side, 0.724 + 0.046 * t, 2.098))
                bolt("Lamp carrier screw", shell, "metal", p, Z, 0.004, 0.005, 8)
    block("Gurney flap", shell, "black", (0, 1.486, -1.957), (1.804, 0.019, 0.005))
    for obj in shell.children:
        if obj.name.startswith("Recessed grille transverse web"):
            obj.data.materials[0] = bpy.data.materials[MATERIALS["cast"]]
        elif obj.name.startswith("Grille louvre"):
            obj.data.materials[0] = bpy.data.materials[MATERIALS["black"]]


def reduce_invisible_bevels():
    # Keep the second edge loop on large castings and upholstered surfaces.
    # A single chamfer is sufficient on the fasteners and sub-mm folds.
    for obj in bpy.context.scene.objects:
        for m in obj.modifiers:
            if (
                m.type == "BEVEL"
                and m.segments >= 2
                and (
                    m.width <= 0.0015
                    or obj.name.startswith(
                        (
                            "Gearbox casing bolt",
                            "Remote damper reservoir",
                            "Valve cover captive bolt",
                            "Strut tower stud",
                            "Sump cooling fin",
                            "Longitudinal chassis rail",
                            "Seat slider rail",
                            "Vent horizontal brushed frame",
                            "Vent vertical brushed frame",
                            "Clutch bellhousing",
                            "Caliper bridge",
                        )
                    )
                )
            ):
                m.segments = 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--master", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    if args.output.exists() or args.output.suffix != ".blend":
        parser.error("Use a new .blend candidate path")
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    if not bpy.data.objects.get("Cabin toggle DIM") or bpy.data.objects.get("Offset crankpin"):
        parser.error("Start from the Touring 01 instrument refit")
    bpy.context.view_layer.update()
    before = set(bpy.context.scene.objects)
    machine_engine(bpy.data.objects["Engine"])
    clutch()
    dress_corners()
    upholstery()
    coachwork()
    reduce_invisible_bevels()
    bpy.context.view_layer.update()
    project_material_uvs(
        set(bpy.context.scene.objects) - before,
        {MATERIALS["textile"]: 9, MATERIALS["leather"]: 18, MATERIALS["cast"]: 10},
    )
    args.output.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=False)


if __name__ == "__main__":
    main()
