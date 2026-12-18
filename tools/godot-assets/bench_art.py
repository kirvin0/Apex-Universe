"""Blender workshop for cars 01 to 03. All dimensions in mm, +Y up, +Z nose.
Run inside Blender with --background --factory-startup --python-exit-code 1.
The GLB contains reusable subassemblies. The game places them on the live pivots.
"""

from pathlib import Path
import sys
import json
import argparse
from math import sin, cos, pi, tau

import bpy
import numpy as np
from mathutils import Vector as V

sys.path.insert(0, str(Path(__file__).parent))
from veloce_form import X, Y, Z, rounded, rod, pipe, lathe, grid
from aurora_materials import bind_baked_materials, project_material_uvs
from aurora_mechanics import perforated_rotor, involute_gear, mating_helix, gear_pairs

GRAPH, ALLOY, BRIGHT, DARK, RUBBER, PAINT, GOLD, BRONZE, STEEL, WHITE, RED, HOSE, BLUED, CAST, DISC, BRAKE = (
    range(16)
)
PALETTE = [
    ("Phosphate", "39434d", 0.59, 0.37),
    ("Aluminium", "a7b3bd", 0.65, 0.32),
    ("Satin stainless", "e2e8ee", 0.78, 0.24),
    ("Black oxide", "20242b", 0.48, 0.39),
    ("EPDM", "17191e", 0.05, 0.60),
    ("Enamel", "abff44", 0.25, 0.25),
    ("Zinc", "e2b974", 0.74, 0.26),
    ("Hot copper", "b36e49", 0.76, 0.39),
    ("Billet", "697887", 0.67, 0.33),
    ("Ceramic", "e8e8e9", 0.08, 0.40),
    ("Anodised red", "de4330", 0.38, 0.25),
    ("Braided line", "485461", 0.44, 0.43),
    ("Blueing", "245493", 0.46, 0.27),
    ("Cast aluminium", "828990", 0.43, 0.48),
    ("High carbon", "c2c7ca", 0.74, 0.37),
    ("Caliper", "ffe926", 0.18, 0.24),
]
ORIGIN = V((0, 0, 0))
ROOT = Path(__file__).resolve().parents[2]
CARS = {
    "aurora": ("499ad0", "d5301d", 1250, 772.5, 772.5, 330, 182, 159),
    "veloce": ("318ada", "f64325", 1350, 790, 780, 350, 196, 177),
    "pinnacle": ("0bc4bd", "b3b0a7", 1310, 840, 835, 370, 211, 195),
    "tempest": ("ffb814", "e5b748", 1275, 880, 890, 360, 209, 195),
    "volt": ("46cebd", "0eb4b6", 1390, 820, 820, 350, 187, 176),
    "cinder": ("e9551b", "ff6b15", 1420, 790, 780, 370, 187, 176),
    "apex-gt": ("d2dc32", "e9160a", 1340, 880, 880, 360, 194, 182),
    "stratos": ("7958c8", "a6a4af", 1240, 710, 715, 340, 176, 160),
    "kerbside": ("8235c9", "83e427", 1230, 760, 770, 380, 165, 151),
    "nord": ("bdd513", "bbd709", 1360, 790, 790, 340, 185, 159),
}


def meters(p):
    return [float(x) * 0.001 for x in p]


def blend(p):
    return (p[0] * 0.001, -p[2] * 0.001, p[1] * 0.001)


class Part:
    """One local mesh per moving point. Each finish is one surface."""

    def __init__(self, name, slot, p=(0, 0, 0), **data):
        self.name = name
        self.slot = slot
        self.center = V(p)
        self.data = data
        self.vertices = []
        self.faces = []
        self.indices = []
        self.smooth = []
        self.mats = []
        self.pieces = 0
        parts.append(self)

    def add_surface(self, verts, faces, finish, smooth=True, flat=0):
        self.pieces += 1
        if finish not in self.mats:
            self.mats.append(finish)
        base = len(self.vertices)
        self.vertices.extend(blend(V(p) - self.center) for p in verts)
        self.faces.extend(tuple(j + base for j in f) for f in faces)
        self.indices.extend([self.mats.index(finish)] * len(faces))
        self.smooth.extend([smooth] * (len(faces) - flat) + [False] * flat)

    def finish(self):
        if not self.faces:
            raise ValueError(self.name)
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        for k in self.mats:
            mesh.materials.append(materials[k])
        mesh.polygons.foreach_set("material_index", np.asarray(self.indices, dtype="i"))
        mesh.polygons.foreach_set("use_smooth", np.asarray(self.smooth, dtype="?"))
        mesh.update()
        node = bpy.data.objects.new(self.name, mesh)
        node.location = blend(self.center)
        collection = bpy.data.collections.get(self.slot)
        if not collection:
            collection = bpy.data.collections.new(self.slot)
            bpy.context.scene.collection.children.link(collection)
        collection.objects.link(node)
        node["bench_slot"] = self.slot
        node["machined_parts"] = self.pieces
        for key, v in self.data.items():
            node[key] = v


def box(p, mat, center, w, h, d, r=5, b=1, a=X, u=Y):
    rounded("Panel", p, mat, center, w, h, d, min(r, w * 0.49, h * 0.49), b, a, u, 3)


def bar(p, mat, start, end, r, sides=16, b=0):
    rod("Pin", p, mat, start, end, r, sides, b)


def turn(p, mat, center, axis, profile, n=32, loop=False):
    lathe("Turning", p, mat, center, axis, profile, n, loop)


def loop(p, mat, c, n, r, inner, h, k=36):
    b = min(0.6, h * 0.32, (r - inner) * 0.32)
    turn(
        p,
        mat,
        c,
        n,
        [
            (-h * 0.5, r - b),
            (-h * 0.5 + b, r),
            (h * 0.5 - b, r),
            (h * 0.5, r - b),
            (h * 0.5, inner),
            (-h * 0.5, inner),
        ],
        k,
        True,
    )


def wire(p, mat, pts, r, n=10):
    pipe("Hose", p, mat, pts, r, n)


def screw(p, c, n=Y, size=4, mat=BRIGHT):
    c = V(c)
    bar(p, DARK, c - n * 0.8, c + n * 1.1, size * 1.36, 12)
    bar(p, mat, c + n, c + n * (size * 0.75 + 1), size, 6, 0.45)
    bar(p, GRAPH, c + n * (size * 0.75 + 1), c + n * (size * 0.75 + 1.24), size * 0.46, 6)


def flange(p, c, n, r, count=8, mat=BRIGHT):
    a = n.orthogonal().normalized()
    u = n.cross(a)
    for i in range(count):
        v = tau * i / count
        screw(p, V(c) + r * (cos(v) * a + sin(v) * u), n, min(5, r * 0.113), mat)


def bead(p, c, n, r, h=5, mat=BRIGHT):
    bar(p, mat, V(c) - n * h * 0.5, V(c) + n * h * 0.5, r, 28, 1)


def flex(p, start, end, r, folds=12, mat=RUBBER):
    start = V(start)
    d = V(end) - start
    profile = []
    for i in range(folds):
        profile.extend([(d.length * (i + t) / folds, r * k) for t, k in [(0, 0.9), (0.22, 1), (0.62, 1)]])
    profile.append((d.length, r * 0.9))
    turn(p, mat, start, d, profile, 16)


def mark(p, label, c, right, up, h, mat=WHITE):
    # Real metal nameplates in all views, including the exploded view.
    font = bpy.data.curves.new("Raised lettering", "FONT")
    font.body = label
    font.align_x = "CENTER"
    font.align_y = "CENTER"
    font.size = h
    font.extrude = 0.36
    font.resolution_u = 3
    obj = bpy.data.objects.new("Legend", font)
    bpy.context.scene.collection.objects.link(obj)
    ev = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = ev.to_mesh()
    verts = [V(c) + right * v.co.x + up * v.co.y + right.cross(up) * v.co.z for v in mesh.vertices]
    p.add_surface(verts, [tuple(f.vertices) for f in mesh.polygons], mat, False)
    ev.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(font)


def brakes(car):
    # Same pitch circle as the matching hub. The two swept faces are separate,
    # with a curved ventilating passage and two rows of bores in each one.
    for axle, r in zip("FR", CARS[car][-2:]):
        front = axle == "F"
        k = r - 29
        bell = r * 0.545
        slot = "Rotor" + axle
        disc = Part(
            "SweptTrack" + axle, slot, sensor="brakes", componentCategory="brakes", explosion=[0.132, 0, 0]
        )
        for x in [-12, 12]:
            verts, faces = perforated_rotor(bell, r, 7, 30 if front else 24, 3.55)
            disc.add_surface([(a + x, b, c) for a, b, c in verts], faces, DISC, False)
            for radius in (bell + 5, r - 5):
                loop(disc, STEEL, (x + (3.65 if x > 0 else -3.65), 0, 0), X, radius, radius - 1.6, 0.38, 96)
        for i in range(34):
            a = tau * i / 34
            rows = []
            for j in range(5):
                t = a + j * 0.031
                u = Y * cos(t) + Z * sin(t)
                v = X.cross(u)
                q = u * (bell + 2 + (r - bell - 5) * j / 4)
                rows.append(
                    [q + X * x + v * y for x, y in [(8.6, 2.4), (8.6, -2.4), (-8.6, -2.4), (-8.6, 2.4)]]
                )
            grid("Vane", disc, GRAPH, rows, True, cap=True, smooth=False)
        hub = Part(
            "FloatingBell" + axle, slot, sensor="brakes", componentCategory="brakes", explosion=[0.245, 0, 0]
        )
        turn(
            hub,
            GRAPH,
            ORIGIN,
            X,
            [
                (-14, bell - 17),
                (-13, bell),
                (12, bell),
                (16, bell + 2),
                (17, bell + 4),
                (19, bell + 4),
                (19, bell - 14),
                (14, bell - 18),
                (14, 74),
                (30, 70),
                (33, 68),
                (33, 30),
                (-14, 30),
            ],
            72,
            True,
        )
        flange(hub, (19, 0, 0), X, bell - 5, 10, GOLD)
        turn(
            hub,
            BRIGHT,
            ORIGIN,
            X,
            [(-37, 31), (28, 31), (34, 35), (38, 35), (39, 33), (40, 30), (48, 30), (50, 27)],
            48,
        )
        bead(hub, (51, 0, 0), X, 26, 4, DARK)
        bar(hub, STEEL, (53, 0, 0), (62, 0, 0), 18, 12, 1.4)
        for i in range(5):
            a = tau * i / 5
            m = Y * cos(a) + Z * sin(a)
            bead(hub, m * 54 + X * 34, X, 10, 5, CAST)
            bar(hub, BRIGHT, m * 54 + X * 34, m * 54 + X * 65, 6, 12, 0.8)
            for j in range(5):
                bead(hub, m * 54 + X * (51 + j * 2.7), X, 6.45, 1.4, STEEL)
            t = a + pi / 5
            bead(hub, (33.4, 54 * cos(t), 54 * sin(t)), X, 8.5, 1.6, DARK)
        seat = Part("Knuckle" + axle, "Clamp" + axle, componentCategory="brakes")
        turn(
            seat,
            CAST,
            ORIGIN,
            X,
            [(-104, 38), (-95, 47), (-54, 50), (-52, 64), (-40, 64), (-33, 47), (-19, 46)],
            36,
        )
        for side in (-1, 1):
            bar(seat, STEEL, (-62, 0, 0), (-57, side * 52, -k), 13, 10)
            bar(seat, CAST, (-56, side * 48, -k), (-32, side * 48, -k), 15, 12)
        jaws = Part(
            "Monobloc" + axle,
            "Clamp" + axle,
            componentCategory="brakes",
            sensor="brakes",
            cutawayOpacity=0.18,
            explosion=[0, 0.03, -0.138],
        )
        height = 150 if front else 121
        for s in (-1, 1):
            box(jaws, BRAKE, (s * 42, 0, -k), 59, height, 28, 13, 5, Z, Y)
            for j in [-45, 0, 45] if front else [-30, 30]:
                turn(jaws, BRAKE, (s * 49, j, -k), X * s, [(0, 20), (11, 20), (14, 18), (14.6, 15)], 24)
            for j in [-1, 1]:
                screw(jaws, (s * 54, j * (height / 2 - 13), -k + 18), s * X, 4)
        for s in (-1, 1):
            box(jaws, BRAKE, (0, s * height * 0.306, -r - 12), 92, 22, 17, 5, 2)
            bar(jaws, BRAKE, (42, s * height * 0.306, -k), (39, s * height * 0.306, -r - 11), 13)
            bar(jaws, BRAKE, (-42, s * height * 0.306, -k), (-39, s * height * 0.306, -r - 11), 13)
            bar(jaws, STEEL, (-49, s * 14, -r - 5), (49, s * 14, -r - 5), 3.7)
        box(jaws, BRAKE, (62, 0, -k), 38, height - 22, 6, 4, 1, -Z, Y)
        mark(
            jaws,
            {"aurora": "APEX", "veloce": "VELOCE", "nord": "NORD  RS", "apex-gt":"GT-R","stratos":"SR  /  09", "volt":"VOLT","cinder":"CINDER", "kerbside":"KT  /  06", "tempest": "TEMPEST", "pinnacle": "V12"}[car],
            (65.3, 0, -k),
            Y,
            Z,
            22,
            DARK if car in ("tempest","nord","pinnacle","kerbside","stratos") else WHITE,
        )
        screw(jaws, (41, height * 0.5, -k), Y, 7, GOLD)
        wire(
            jaws,
            BRIGHT,
            [
                (57, -height * 0.4, -k - 8),
                (56, -height * 0.43, -r - 22),
                (36, -height * 0.44, -r - 27),
                (-39, -height * 0.44, -r - 27),
                (-53, -height * 0.4, -k - 8),
            ],
            3,
        )
        for s in (-1, 1):
            pad = Part(
                "Friction" + axle + ("Out" if s == 1 else "In"),
                "Clamp" + axle,
                componentCategory="brakes",
                sensor="brakes",
                native_motion="brake_pad",
                stroke=0.00125,
                side=-s,
                explosion=[0.059 * s, 0, -0.074],
            )
            box(pad, GRAPH, (s * 20, 0, -k + 5), height * 0.74, 43, 6.5, 7, 1, Y, Z)
            box(pad, BRONZE, (s * 25, 0, -k + 5), height * 0.78, 52, 4, 8, 1, Y, Z)
            for j in [-43, 0, 43] if front else [-28, 28]:
                turn(
                    pad,
                    BRIGHT,
                    (s * 26, j, -k + 4),
                    s * X,
                    [(0, 15), (3, 17), (5, 17), (6, 15), (13, 15)],
                    20,
                )
        # Each kit is complete at the hose flange; no unused hoses floating
        # at another tier. Feed air towards the inner edge of the vanes.
        for tier in range(3):
            duct = Part(
                "CoolingScoop" + axle + str(tier),
                "Clamp" + axle,
                componentCategory="brakeCooling",
                shop_tier=tier,
                sensor="brakes",
                explosion=[-0.134, 0, 0],
            )
            r0 = 21 + 5 * tier
            path = [V((-35, 0, 100)), V((-69, 0, 110)), V((-100, 0, 148)), V((-112, 0, 177))]
            wire(duct, GRAPH, path, r0, 18)
            for j in range(3):
                d = (path[j + 1] - path[j]).normalized()
                for m in range(4):
                    bead(duct, path[j].lerp(path[j + 1], m * 0.25), d, r0 + 2.5, 4, RUBBER)
            n = (path[-1] - path[-2]).normalized()
            turn(
                duct,
                DARK,
                path[-1],
                n,
                [(0, r0), (30, r0 + 7 * tier), (32, r0 + 8 * tier), (32, r0 + 8 * tier - 3), (0, r0 - 3)],
                28,
                True,
            )
            loop(
                duct,
                [STEEL, BLUED, GOLD][tier],
                path[-1] + n * 29,
                n,
                r0 + 8 * tier + 2,
                r0 + 8 * tier - 2,
                6,
            )


def motor(name, category="internals", sensor="oil", **props):
    return Part(name, "Motor", componentCategory=category, sensor=sensor, **props)


def ignition(pack, point, n, w, mat):
    q = V(point)
    box(pack, DARK, q + n * 9, 43, 51, 19, 7, 3, Z, w)
    box(pack, mat, q + n * 20, 34, 40, 9, 5, 2, Z, w)
    box(pack, RUBBER, q + w * 36 + n * 11, 26, 23, 15, 4, 2, Z, w)
    box(pack, RED, q + w * 36 + n * 18, 13, 9, 4, 2, 1, Z, w)
    wire(pack, HOSE, [q + w * 44 + n * 9, q + w * 55 + n * 9, q + w * 62 + n * 5], 4)
    for d in (-1, 1):
        screw(pack, q + n * 18 + w * 17 + Z * d * 15, n, 3)


def axial(vec, angle):
    return V((vec.x * cos(angle) - vec.y * sin(angle), vec.y * cos(angle) + vec.x * sin(angle), vec.z))


def poppets(cam, label, n, origin, phase, side, spacing):
    # A matched pair on one follower. Maximum lift is timed to the nose of
    # the eccentric, in camshaft radians (crankshaft speed divided by two).
    event = phase * 0.5 + pi + side * 1.04
    for z in [-spacing, spacing]:
        bead(cam, V(origin) + Z * z + axial(-n, -event) * 5.5, Z, 17.5, 12, STEEL)
    valve = motor(
        "Follower" + label,
        p=origin,
        motion="valve",
        cam_event=event,
        max_lift=0.011,
        lift_axis=tuple(n),
        revealAt="working",
        explosion=[0.11 * side, 0.123, 0],
    )
    for z in [-spacing, spacing]:
        c = origin + Z * z
        bar(valve, ALLOY, c - n * 16, c - n * 53, 3.8, 12)
        bead(valve, c - n * 52, n, 12, 4, BRIGHT)
        bead(valve, c - n * 14, n, 10, 5, STEEL)
        flex(valve, c - n * 18, c - n * 38, 8, 7, BRONZE)


def vee_core(ten=False, twelve=False, boxer=False, eight=False, flat_six=False, gt_r=False):
    journals = [-240,-120,0,120,240] if ten else [-335,-170,-5]
    prefix = "TX" if ten else "GT"
    if twelve:
        journals = list(range(-300,301,120))
        prefix = "PV"
    bearings = range(-360,361,120) if twelve else range(-300,301,120)

    if boxer:
        prefix = "KT"
        journals = [-68,68]
        bearings = [-129,0,129]

    if flat_six:
        prefix = "SR"
        journals = [-136,0,136]
        bearings = [-204,-68,68,204]
    if eight:
        prefix = "GR" if gt_r else "CN"
        journals = [-180, -60, 60, 180]
        bearings = [-240, -120, 0, 120, 240]
    throw = 46 if eight and not gt_r else 43
    piston_radius = 43 if gt_r else 51.75 if eight else 49.67 if flat_six else 42.5

    def timing(i, side):
        if gt_r:
            # Flat plane, alternating banks. Opposing rods share a crankpin.
            return ((0,6,2,4) if side > 0 else (1,7,3,5))[i] * pi / 2
        if eight:
            # 90° cross-plane: throw angles 0, 90, 270 and 180 degrees.
            # Each adjacent pair shares a crankpin. Eight events in two turns.
            return ((0,5,3,6) if side > 0 else (1,2,4,7))[i] * pi / 2
        if boxer:
            # Opposing pistons reach TDC together, but fire 360° apart.
            if flat_six:
                return (0,4,2)[i]*tau/3 + int(side<0)*tau
            return i*pi + int(side<0)*tau
        if twelve:
            # 60 degree V, six common pins. Opposite rods share the same
            # radial vector; the extra 360 degrees chooses the cam stroke.
            return ((0,8,4,10,2,6)[i] + int(side < 0)) * tau / 6
        if ten:
            return ((0,6,2,8,4)[i] + int(side > 0)) * tau / 5
        return (2*i+int(side > 0))*tau / 3

    bank_angle = pi/4 if eight else pi/2 if boxer else pi/5 if ten else pi/6
    origin = V((0, 415, 0))
    crank = motor(
        prefix + "Throws", p=origin, motion="shaft", axis="z", revealAt="working", explosion=[0, 0, -0.224]
    )
    for i, z0 in enumerate(journals):
        for s in (-1, 1):
            z = z0 + s * 26
            key = str(i) + ("L" if s > 0 else "R")
            bank = -s * bank_angle
            n = axial(Y, bank)
            # Use the very same phase for rod and cam events.
            phase = timing(i, s)
            c = origin + Z * z
            radial = axial(n, -phase)
            a = c + radial * throw
            if eight and s < 0:
                bar(crank,BRIGHT,a+Z*12,a+Z*40,16,24)
            bar(crank, BRIGHT, a - Z * 14, a + Z * 14, 16, 24)
            for d in (-1, 1):
                box(crank, STEEL, c + Z * d * 19 + radial * 6, 56, 123, 12, 24, 2, radial.cross(Z), radial)
                bead(crank, c + Z * d * 19 - radial * 37, Z, 26, 13, STEEL)
            center = c + n * 153
            wrist = motor(
                prefix + "Wrist" + key,
                p=center,
                motion="piston",
                crank_radius=throw*.001,
                rod_length=0.153,
                phase=phase,
                bank=bank,
                revealAt="working",
                explosion=meters(n * 276),
            )
            turn(
                wrist,
                ALLOY,
                center,
                n,
                [(h,r*piston_radius/42.5) for h,r in [(-25,38),(-19,42),(8,40),(12,42),(27,42),(30,40),(30,28),(27,26)]],
                36,
            )
            bead(wrist, center, Z, 10, 2*piston_radius-1)
            for h in [12, 18, 24]:
                bead(wrist, center + n * h, n, piston_radius, 2.4, GRAPH)
            rodpart = motor(
                prefix + "Rod" + key,
                p=c + n * 76.5,
                motion="connectingRod",
                crank_radius=throw*.001,
                rod_length=0.153,
                phase=phase,
                bank=bank,
                revealAt="working",
                explosion=meters(n * 126),
            )
            for q, r, b in [(c, 24, 16), (center, 15, 10)]:
                loop(rodpart, STEEL, q, Z, r, b, 23)
            box(rodpart, ALLOY, c + n * 78, 21, 130, 12, 4, 2, n.cross(Z), n)
            for d in (-1, 1):
                bar(rodpart, BRIGHT, c + n * 16 + n.cross(Z) * d * 10, c + n * 144 + n.cross(Z) * d * 8, 5)
    if boxer:
        runs = [(-173,-118),(-74,-66),(66,74),(118,189)]
        if flat_six:
            runs = [(-240,-187),(-87,-49),(49,87),(187,255)] + [(z-4,z+4) for z in journals]
        for lo,hi in runs:
            bar(crank, ALLOY, origin+Z*lo, origin+Z*hi, 19, 20)
    for z1, z2 in ([(z-16,z+16) for z in bearings] if ten or twelve or boxer or eight else [(-447, -375), (-296, -208), (-131, -44), (34, 126)]):
        bar(crank, ALLOY, origin + Z * z1, origin + Z * z2, 21, 24, 1)
    for s in [-1, 1]:
        n = axial(Y, -s * bank_angle)
        for side in (-1, 1):
            c = origin + n * 279 + n.cross(Z) * side * 37
            key = str(s) + "x" + str(side)
            cam = motor(
                prefix + "Cam" + key, p=c, motion="shaft", ratio=0.5, revealAt="working", explosion=meters(n * 315)
            )
            bar(cam, ALLOY, c - Z * (246 if eight else 222 if flat_six else 151 if boxer else 365 if twelve else 305 if ten else 410), c + Z * (256 if eight else 241 if flat_six else 166 if boxer else 375 if twelve else 315 if ten else 103), 12, 18)
            for i, z0 in enumerate(journals):
                poppets(
                    cam,
                    key + "x" + str(i),
                    n,
                    c + Z * (z0 + s * 26),
                    timing(i, s),
                    side,
                    17,
                )
            bead(cam, c + Z * (256 if eight else 239 if flat_six else 164 if boxer else 376 if twelve else 316 if ten else 100), Z, 32, 14, STEEL)
            flange(cam, c + Z * (263 if eight else 246 if flat_six else 171 if boxer else 383 if twelve else 323 if ten else 107), Z, 21, 6)
    for tier in range(3):
        q = motor(prefix + "MainCaps" + str(tier), shop_tier=tier, revealAt="working", explosion=[0, -0.115, 0])
        for z in (bearings if ten or twelve or boxer or eight else [-413, -252, -88, 68]):
            loop(q, [CAST, BRIGHT, GOLD][tier], origin + Z * z, Z, 36 + tier * 2, 21, 19 + 3 * tier)
            box(q, GRAPH, origin + Z * z - Y * 36, 116, 18, 21, 4, 1)
            for s in [-1, 1]:
                screw(q, origin + Z * z - Y * 45 + X * 46 * s, -Y, 6 + tier)
    if twelve or ten or boxer or eight:
        return
    p = motor("GTCastings", cutawayOpacity=0.11, explosion=[0, 0.03, -0.163])
    for s in (-1, 1):
        for z in range(-403, 89, 61):
            bar(p, CAST, (s * 165, 348, z), (s * 167, 531, z), 10)
            screw(p, (s * 175, 359, z), X * s, 5)
        for z in [-335, -170, -5]:
            bead(p, (s * 245, 567, z), s * X, 29, 30, STEEL)
        n = axial(Y, -s * pi / 6)
        center = V((s * 134, 562, -428))
        box(p, STEEL, center, 145, 167, 17, 17, 3, n.cross(Z), n)
        for h in (-62, 0, 62):
            for d in [-1, 1]:
                screw(p, center + n * h + n.cross(Z) * d * 57 - Z * 9, -Z, 5)
        for dx in [-31, 31]:
            bead(p, center + n * 43 + n.cross(Z) * dx - Z * 9, Z, 27, 19, GRAPH)
            screw(p, center + n * 43 + n.cross(Z) * dx - Z * 19, -Z, 9)
    box(p, GRAPH, (0, 307, -170), 315, 75, 457, 22, 6)
    for z in range(-377, 48, 29):
        box(p, STEEL, (0, 292, z), 319, 51, 9, 6, 2)


def rear_plate(car):
    # The starter flange and register are fixed. The flywheel turns with the crank.
    x, y, z = {"aurora": (-31, 440, -437), "veloce": (0, 415, -431), "nord": (0, 384, -277), "apex-gt":(0,415,-265), "stratos":(0,415,-232), "kerbside":(0,415,-165), "cinder":(0,415,-265), "tempest": (0,415,-320), "pinnacle": (0,415,-374)}[car]
    c = V((x, y, z))
    p = motor("RearRegister", cutawayOpacity=0.15, explosion=[0, 0, -0.176])
    turn(
        p,
        CAST,
        c,
        -Z,
        [(-28, 105), (3, 135), (23, 159), (31, 159), (36, 155), (36, 124), (32, 118), (28, 61), (-27, 61)],
        56,
        True,
    )
    flange(p, c - Z * 36, -Z, 139, 14)
    for i in range(12):
        n = X * cos(i * pi / 6) + Y * sin(i * pi / 6)
        bar(p, STEEL, c + n * 88 + Z * 23, c + n * 146 - Z * 22, 7)
    if car == "aurora":
        a = V((-251, 410, -503))
        bead(p, a, Z, 56, 23, CAST)
        bar(p, GRAPH, a, (-171, 429, -473), 39)
        bar(p, STEEL, a, (-168, 363, -435), 18)
        for s in [-1, 1]:
            bead(p, a - Z * (88 + 62 * s), Z, 47, 10, STEEL)
            screw(p, a - Z * 13 + X * 45 * s, -Z, 6)
        wire(p, RED, [(-253, 470, -531), (-224, 490, -518), (-175, 526, -471), (-84, 529, -438)], 5)
        return
    spin = motor("Flywheel", p=c, motion="shaft", ratio=1, explosion=[0, 0, -0.387])
    turn(
        spin,
        GRAPH,
        c,
        -Z,
        [
            (-8, 37),
            (41, 47),
            (43, 117),
            (49, 121),
            (61, 121),
            (65, 114),
            (65, 103),
            (60, 101),
            (60, 47),
            (69, 43),
            (69, 26),
            (74, 24),
        ],
        72,
    )
    loop(spin, ALLOY, c - Z * 64, Z, 108, 97, 5, 72)
    loop(spin, BRIGHT, c - Z * 55, Z, 125, 116, 13, 72)
    for i in range(84):
        a = tau * i / 84
        n = Y * cos(a) + X * sin(a)
        box(spin, STEEL, c + n * 126 - Z * 55, 5, 8, 11, 1, 0.6, n.cross(Z), n)
    for i in range(12):
        a = tau * i / 12
        bead(spin, c + (Y * cos(a) + X * sin(a)) * 76 - Z * 60, Z, 13, 3, STEEL)
    flange(spin, c - Z * 69, -Z, 35, 8)
    screw(spin, c - Z * 74, -Z, 16)


def v6():
    vee_core()
    # Mounts on the 30-degree banks in the existing V6-30TT source.
    for s in (-1, 1):
        n = Y * 0.8660254 + X * (s * 0.5)
        w = X * (s * 0.8660254) - Y * 0.5
        c = V((188 * s, 656, -170))
        p = motor("GTCoils" + str(s), cutawayOpacity=0.18, explosion=meters(n * 190))
        box(p, GRAPH, c + n * 33, 490, 131, 12, 16, 3, Z, w)
        box(p, PAINT, c + n * 39 - w * 42, 471, 37, 8, 7, 2, Z, w)
        mark(p, "V E L O C E    /    V 6", c + n * 44 - w * 42, Z * s, w * s, 22)
        for z in [-165, 0, 165]:
            ignition(p, c + Z * z + w * 8 + n * 39, n, w, ALLOY)
        wire(
            p,
            RUBBER,
            [c + n * 44 + w * 68 + Z * z for z in (-215, 207)]
            + [c + n * 22 + w * 75 + Z * 253, c - n * 22 + w * 79 + Z * 263],
            6,
        )
        for z in (-230, -105, 105, 230):
            for d in (-58, 55):
                screw(p, c + n * 39 + Z * z + w * d, n)
        p = motor("GTTurboFeed" + str(s), "induction", explosion=[0.112 * s, 0, 0])
        inlet = V((407 * s, 470, -95))
        loop(p, ALLOY, inlet, X * s, 44, 32, 14)
        flange(p, inlet + X * s * 7, X * s, 38, 7)
        turn(
            p,
            CAST,
            inlet,
            X * s,
            [(1, 35), (19, 36), (29, 41), (32, 41), (32, 38), (19, 32), (0, 32)],
            48,
            True,
        )
        wire(
            p,
            BRIGHT,
            [
                (290 * s, 499, -88),
                (295 * s, 575, -94),
                (303 * s, 593, -101),
                (359 * s, 594, -132),
                (379 * s, 584, -156),
                (379 * s, 561, -185),
                (323 * s, 482, -207),
            ],
            6,
        )
        for z in (-15, 145):
            bead(p, (397 * s, 545, z), Z, 32, 11, STEEL)
    p = motor("GTInletRunners", "induction", cutawayOpacity=0.16, explosion=[0, 0.26, 0.02])
    box(p, PAINT, (0, 685, -160), 123, 16, 365, 13, 4)
    box(p, GRAPH, (0, 695, -160), 105, 8, 331, 11, 3)
    mark(p, "3.0   BI TURBO", (0, 700, -160), Z, X, 29)
    for s in [-1, 1]:
        bar(p, BRIGHT, (s * 42, 699, -309), (s * 42, 699, -10), 2)
        for z in (-330, -160, 10):
            screw(p, (s * 54, 692, z), Y, 4)
            wire(p, CAST, [(45 * s, 634, z), (76 * s, 622, z), (90 * s, 581, z)], 30, 18)
    p = motor("GTFrontDrive", cutawayOpacity=0.15, explosion=[0, 0, 0.15])
    for s in (-1, 1):
        wire(p, STEEL, [(0, 432, 96), (92 * s, 513, 96), (163 * s, 618, 96)], 44)
    for i, (x, y, r, k) in enumerate([(0, 415, 58, 1), (-180, 641, 58, 0.5), (180, 641, 58, 0.5)]):
        pulley("GTPulley" + str(i), x, y, 137, r, k)
    pipe(
        "Drive",
        p,
        RUBBER,
        [
            (-237, 641, 150),
            (-224, 677, 150),
            (-195, 695, 150),
            (195, 695, 150),
            (224, 677, 150),
            (237, 641, 150),
            (44, 376, 150),
            (0, 357, 150),
            (-44, 376, 150),
        ],
        7,
        10,
        True,
    )


def s1():
    top = motor("S1IgnitionRail", cutawayOpacity=0.16, explosion=[0, 0.185, 0])
    for i in range(4):
        ignition(top, (42, 867, -281 + i * 122), Y, X, STEEL)
    wire(top, RUBBER, [(104, 871, -395), (104, 874, 152), (100, 862, 195), (97, 809, 228)], 6)
    box(top, GRAPH, (-94, 869, -106), 68, 11, 516, 8, 3)
    mark(top, "A U R O R A     /     1.6 T", (-94, 875, -106), Z, X, 34)
    for x in [-122, -66]:
        bar(top, ALLOY, (x, 875, -341), (x, 875, 118), 1.6)
    manifold = motor("S1Injection", "induction", cutawayOpacity=0.14, explosion=[0.123, 0, 0])
    bar(manifold, BLUED, (196, 814, -342), (196, 814, 193), 11, 16, 2)
    for z in (-252, -143, -34, 75):
        bead(manifold, (196, 814, z), Y, 14, 24, ALLOY)
        wire(manifold, BRIGHT, [(196, 814, z), (177, 822, z), (162, 817, z), (149, 775, z), (115, 770, z)], 4)
        screw(manifold, (196, 826, z), Y, 5, GOLD)
    for z in (-349, 201):
        bead(manifold, (196, 814, z), Z, 12, 16, RED)
    box(manifold, GRAPH, (346, 730, -53), 329, 54, 10, 6, 2, -Z, Y)
    mark(manifold, "A P E X    SPORT", (352, 730, -53), -Z, Y, 29)
    for z in (-205, 99):
        screw(manifold, (351, 730, z), X)
    p = motor("S1Thermostat", "cooling", "coolant", explosion=[0.082, 0.031, 0.023])
    wire(
        p,
        RUBBER,
        [
            (109, 719, 133),
            (225, 688, 232),
            (263, 684, 281),
            (291, 691, 324),
            (294, 721, 405),
            (294, 728, 505),
        ],
        21,
        18,
    )
    for z in [433, 455, 474, 496]:
        bead(p, (294, 727, z), Z, 23, 7)
    bead(p, (294, 765, 528), Y, 29, 16, ALLOY)
    bead(p, (294, 774, 528), Y, 22, 4, GRAPH)
    mark(p, "1.1", (294, 776.5, 528), X, -Z, 14)


def pulley(label, x, y, z, r, ratio):
    p = motor(label, p=(x, y, z), motion="shaft", axis="z", ratio=ratio, explosion=[0, 0, 0.20])
    turn(
        p,
        GRAPH,
        (x, y, z),
        Z,
        [
            (-42, r * 0.51),
            (-4, r * 0.51),
            (-2, r),
            (2, r),
            (3, r - 4),
            (22, r - 4),
            (23, r),
            (26, r),
            (27, r - 2),
            (28, r * 0.52),
            (34, r * 0.48),
        ],
        40,
    )
    loop(p, ALLOY, (x, y, z + 28), Z, r * 0.9, r * 0.77, 4)
    flange(p, (x, y, z + 28), Z, r * 0.65, 6)
    bar(p, BRIGHT, (x, y, z + 34), (x, y, z + 43), 10, 6, 1)


def five_cylinder():
    case = motor("R5WaterJacket", sensor="coolant", cutawayOpacity=0.14, explosion=[-0.31, 0.01, 0])
    box(case, CAST, (0, 464, 0), 229, 285, 536, 29, 8)
    for y in (330, 383, 581, 613):
        box(case, STEEL, (0, y, 0), 244, 13, 551, 22, 3)
    for s in [-1, 1]:
        for z in range(-250, 251, 100):
            box(case, CAST, (s * 116, 468, z), 16, 242, 14, 6, 2)
            for y in (355, 556):
                screw(case, (s * 124, y, z), s * X, 7)
    pan = motor("R5DrySump", explosion=[0, -0.183, 0])
    box(pan, GRAPH, (0, 276, 0), 218, 98, 496, 23, 9)
    box(pan, STEEL, (0, 322, 0), 243, 18, 550, 22, 4)
    for z in range(-220, 221, 40):
        box(pan, GRAPH, (0, 243, z), 225, 41, 7, 5, 1)
    for j in [-1, 1]:
        for z in range(-240, 241, 60):
            screw(pan, (111 * j, 313, z), -Y, 5)
    head = motor("R5TwinCam", cutawayOpacity=0.13, explosion=[0.04, 0.265, 0])
    box(head, ALLOY, (0, 659, 0), 267, 89, 554, 9, 5)
    box(head, GRAPH, (0, 705, 0), 282, 25, 568, 13, 4)
    box(head, PAINT, (0, 734, 0), 263, 49, 559, 15, 8)
    box(head, GRAPH, (30, 757, 0), 91, 12, 546, 8, 3)
    mark(head, "N O R D    R S   /   2.5 T", (-68, 760, 0), Z, X, 32, DARK)
    for i in range(5):
        ignition(head, (25, 762, -200 + 100 * i), Y, X, STEEL)
    wire(head, RUBBER, [(88, 768, -243), (88, 768, 235), (86, 755, 276), (86, 705, 293)], 6)
    for s in (-1, 1):
        for z in range(-240, 241, 80):
            screw(head, (s * 116, 758, z), Y, 5)
    bead(head, (-60, 764, 211), Y, 32, 18, GRAPH)
    bar(head, GOLD, (-60, 774, 211), (-60, 781, 211), 20, 8, 1)
    # 1-2-4-5-3. Every 144 crank degrees one cylinder reaches firing TDC.
    crank = motor(
        "R5Crank", p=(0, 384, 0), motion="shaft", axis="z", revealAt="working", explosion=[0, 0, -0.22]
    )
    for z in range(-250, 251, 100):
        bar(crank, BRIGHT, (0, 384, z - 22), (0, 384, z + 22), 24, 24, 1)
    for i, phase_index in enumerate((0, 1, 4, 2, 3)):
        z = -200 + i * 100
        phase = phase_index * tau * 0.4
        pin = V((0, 384, z))
        radial = Y * cos(phase) + X * sin(phase)
        journal = pin + radial * 44
        bar(crank, BRIGHT, journal - Z * 16, journal + Z * 16, 17, 28)
        for s in (-1, 1):
            box(crank, STEEL, pin + Z * (21 * s) + radial * 7, 60, 134, 15, 26, 3, radial.cross(Z), radial)
            bead(crank, pin + Z * (21 * s) - radial * 43, Z, 29, 19, STEEL)
        kin = dict(phase=phase, crank_radius=0.044, rod_length=0.15, revealAt="working")
        crown = pin + Y * 150
        piston = motor("R5Piston" + str(i + 1), p=crown, motion="piston", explosion=[0, 0.31, 0], **kin)
        turn(
            piston,
            ALLOY,
            crown,
            Y,
            [(-29, 39), (-27, 42), (-7, 42), (7, 40), (10, 42), (29, 42), (30, 40), (30, 29), (25, 26)],
            40,
        )
        bead(piston, crown, Z, 11, 85, STEEL)
        for h in (12, 18, 24):
            bead(piston, crown + Y * h, Y, 42.6, 2.4, GRAPH)
        link = motor(
            "R5Conrod" + str(i + 1), p=pin + Y * 75, motion="connectingRod", explosion=[0, 0.12, 0], **kin
        )
        for point, r, b in [(pin, 25, 17), (crown, 16, 11)]:
            loop(link, ALLOY, point, Z, r, b, 23)
        box(link, ALLOY, pin + Y * 78, 24, 124, 11, 5, 2)
        for s in [-1, 1]:
            bar(link, BRIGHT, pin + Y * 16 + X * s * 11, crown - Y * 8 + X * s * 9, 5, 12)
            screw(link, pin + X * s * 19 - Y * 16, -Y, 5)
    for s in [-1, 1]:
        cam = motor(
            "R5Cam" + str(s),
            p=(s * 63, 673, 0),
            motion="shaft",
            ratio=0.5,
            revealAt="working",
            explosion=[0.123 * s, 0.266, 0],
        )
        bar(cam, ALLOY, (s * 63, 673, -270), (s * 63, 673, 295), 14, 20)
        for i, k in enumerate((0, 1, 4, 2, 3)):
            poppets(
                cam, "RS" + str(i) + "x" + str(s), Y, V((s * 63, 673, -200 + i * 100)), k * tau * 0.4, s, 16
            )
        pulley("R5Timing" + str(s), s * 63, 673, 305, 54, 0.5)
    pulley("R5Drive", 0, 384, 305, 44, 1)
    belt = motor("R5TimingBelt", cutawayOpacity=0.11, explosion=[0, 0, 0.193])
    for dz in [313, 321]:
        pipe(
            "Toothed belt",
            belt,
            RUBBER,
            [
                (-41, 374, dz),
                (-115, 661, dz),
                (-112, 696, dz),
                (-86, 720, dz),
                (86, 720, dz),
                (112, 696, dz),
                (115, 661, dz),
                (41, 374, dz),
                (24, 351, dz),
                (-24, 351, dz),
            ],
            6,
            10,
            True,
        )
    box(belt, GRAPH, (0, 520, 277), 162, 400, 27, 19, 5)
    rear = motor("R5RearGallery", cutawayOpacity=0.11, explosion=[0, 0, -0.116])
    box(rear, GRAPH, (0, 661, -284), 250, 118, 22, 18, 4)
    for s in (-1, 1):
        turn(
            rear,
            STEEL,
            (s * 63, 673, -292),
            -Z,
            [(0, 42), (6, 45), (14, 45), (17, 39), (19, 24), (22, 18)],
            36,
        )
        flange(rear, (s * 63, 673, -306), -Z, 33, 6)
        screw(rear, (s * 63, 673, -314), -Z, 10)
        wire(
            rear,
            RUBBER,
            [
                (s * 96, 699, -286),
                (s * 134, 686, -310),
                (s * 162, 642, -289),
                (s * 146, 583, -243),
                (s * 102, 553, -219),
            ],
            11,
        )
    for tier in range(3):
        plate = motor("R5Ladder" + str(tier), shop_tier=tier, explosion=[0, -0.108, 0])
        for z in range(-250, 251, 100):
            for s in (-1, 1):
                bar(
                    plate,
                    [CAST, BRIGHT, GOLD][tier],
                    (s * 98, 321, z),
                    (s * 98, 401 + 26 * tier, z),
                    6 + tier * 2,
                    12,
                )
                screw(plate, (s * 98, 321, z), -Y, 6 + tier)
            box(plate, [CAST, STEEL, BRONZE][tier], (0, 320, z), 204, 18, 17 + 5 * tier, 5, 2)


def breathing():
    p = motor("R5Header", "induction", cutawayOpacity=0.14, explosion=[0.222, 0.03, -0.12])
    for i in range(5):
        z = i * 100 - 200
        wire(
            p,
            BRONZE,
            [
                (113, 651, z),
                (158, 651, z),
                (198, 644, z),
                (228, 617, z * 0.87),
                (247, 591, z * 0.56),
                (261, 559, z * 0.37),
            ],
            20,
            18,
        )
        bead(p, (145, 651, z), X, 31, 16, STEEL)
        for d in (-26, 26):
            screw(p, (153, 651 + d, z), X, 4)
        wire(
            p, ALLOY, [(-104, 665, z), (-167, 665, z), (-200, 654, z), (-225, 627, z), (-231, 567, z)], 25, 18
        )
    box(p, BRONZE, (261, 552, 0), 57, 55, 192, 24, 8)
    box(p, GRAPH, (-232, 535, 0), 106, 109, 490, 25, 11)
    for z in range(-212, 213, 50):
        bead(p, (-232, 534, z), Z, 56, 6, STEEL)
    wire(p, GRAPH, [(-230, 542, 195), (-232, 540, 313), (-252, 523, 380), (-274, 488, 438)], 33, 20)
    for t in (264, 278, 293):
        bead(p, (-232, 540, t), Z, 36, 7, BRIGHT)
    for tier in range(3):
        q = turbine(tier,"R5",V((267,462,92)))
        wire(
            q,
            ALLOY,
            [
                (319, 462, 92),
                (336, 518, 93),
                (335, 554, 102),
                (323, 581, 134),
                (297, 589, 184),
                (269, 580, 285),
                (269, 496, 417),
            ],
            25 + tier * 2,
            20,
        )
        bead(q, (297, 589, 184), Z, 32, 14, [STEEL, BLUED, RED][tier])
        radiator(tier,"R5","N O R D    R S")


def turbine(tier,code,c):
    q = motor(code+"Scroll" + str(tier), "induction", shop_tier=tier, explosion=[0.325, 0, 0.03])
    r = 62 + 4 * tier
    for t, mat in [(0, ALLOY), (-97, BRONZE)]:
        center = c + Z * t
        turn(
            q,
            mat,
            center,
            Z,
            [
                (-42, 29),
                (-34, r * 0.95),
                (-15, r + 9),
                (9, r + 10),
                (21, r + 4),
                (30, r - 4),
                (34, r - 25),
                (42, 39),
                (62, 39),
                (65, 36),
                (65, 31),
                (6, 31),
                (4, 21),
                (-42, 21),
            ],
            48,
            True,
        )
        loop(q, GRAPH, center - Z * 24, Z, r + 8, r - 6, 9)
        flange(q, center + Z * 28, Z, r - 10, 9, STEEL)
    turn(
        q,
        [GRAPH, BLUED, GOLD][tier],
        c,
        Z,
        [(63, 35), (86, 40), (106, 56), (111, 57), (111, 52), (106, 51), (86, 34), (63, 31)],
        40,
        True,
    )
    fan = motor(
        code+"Impeller" + str(tier),
        "induction",
        p=c,
        motion="turbo",
        shop_tier=tier,
        explosion=[0.325, 0, 0.205],
    )
    bar(fan, BRIGHT, c - Z * 131, c + Z * 73, 10, 20, 2)
    for i in range(8 + 2 * tier):
        a = tau * i / (8 + 2 * tier)
        n = Y * cos(a) + X * sin(a)
        box(fan, STEEL, c + n * 18 + Z * 47, 23, 3, 36, 1, 0.6, n, n.cross(Z) * 0.936 + Z * 0.352)
    screw(fan, c + Z * 72, Z, 6)
    return q


def radiator(tier, code, name):
    cooler = motor(code + "Cooler" + str(tier), "cooling", "coolant", shop_tier=tier, explosion=[0, 0, 0.36])
    ht = 192 + tier * 36
    box(cooler, DARK, (0, 437, 471), 609, ht, 49, 10, 4)
    for j in range(16 + 3 * tier):
        box(cooler, STEEL, (0, 443 - ht / 2 + j * 12, 470), 605, 4, 62, 2, 1)
    for s in (-1, 1):
        box(cooler, ALLOY, (308 * s, 438, 467), 67, ht + 9, 88, 18, 6)
        bead(cooler, (308 * s, 445 + ht / 2, 467), Y, 22, 10, GRAPH)
        for d in [-1, 1]:
            screw(cooler, (s * 308, 438 + d * (ht / 2 - 13), 511), Z, 6)
        wire(
            cooler,
            RUBBER,
            [
                (s * 295, 473, 450),
                (s * 268, 485, 415),
                (s * 192, 438, 373),
                (s * 135, 409, 230),
                (s * 107, 423, 164),
            ],
            22,
        )
    box(cooler, GRAPH, (0, 437, 506), 269, 57, 9, 5, 1)
    mark(cooler, name, (0, 437, 511), X, Y, 32, PAINT)
    for x in range(-245, 250, 49):
        bar(cooler, CAST, (x, 443 - ht / 2, 502), (x, ht / 2 + 432, 502), 2, 8)
    for s in [-1, 1]:
        c = V((153 * s, 439, 412))
        r = 86 + tier * 14
        fan = motor(
            code + "Fan" + str(tier) + "x" + str(s),
            "cooling",
            "coolant",
            p=c,
            motion="fan",
            shop_tier=tier,
            explosion=[0, 0, 0.245],
        )
        loop(cooler, GRAPH, c, Z, r + 7, r + 1, 36)
        bar(fan, GRAPH, c - Z * 21, c + Z * 35, 21, 24, 2)
        for j in range(8):
            a = tau * j / 8
            n = Y * cos(a) + X * sin(a)
            box(
                fan,
                RUBBER,
                c + n * (r / 2 + 5),
                r - 15,
                26,
                4,
                10,
                1,
                n,
                n.cross(Z) * 0.8660254 + Z * 0.5,
            )



def tempest_v10():
    # 72 degree V10, 5 throws. Each bank gets its own pair of overhead cams.
    # Cam and crank use the same zero at the centre of the output journal.
    vee_core(True)
    block = motor("TX10Crankcase", cutawayOpacity=.09, explosion=[0, -.18, 0])
    box(block, CAST, (0, 407, 0), 245, 117, 590, 21, 5)
    box(block, GRAPH, (0, 332, 0), 234, 50, 564, 22, 6)
    for z in range(-255, 272, 32):
        box(block, STEEL, (0, 310, z), 233, 18, 6, 3, 1)
    crank = V((0, 415, 0))
    for s in (-1, 1):
        axis = axial(Y, -s*pi/5)
        lateral = axis.cross(Z)*s
        head = crank+axis*265+Z*s*26
        bank = motor("TX10Deck"+str(s), cutawayOpacity=.13, explosion=meters(axis*207))
        box(bank, CAST, head-axis*101, 573, 143, 202, 15, 3, Z, lateral)
        box(bank, STEEL, head-axis*28, 578, 157, 8, 8, 2, Z, lateral)
        box(bank, ALLOY, head+axis*2, 583, 154, 57, 14, 4, Z, lateral)
        box(bank, GRAPH, head+axis*44, 584, 151, 34, 15, 5, Z, lateral)
        box(bank, PAINT, head+axis*61-lateral*44, 555, 49, 8, 9, 2, Z, lateral)
        mark(bank, "TEMPEST    /    V10", head+axis*65-lateral*44, Z*s, lateral*s, 25, DARK)
        exhaust = motor("TXHeader"+str(s), "engine", "oil", explosion=[.21*s,0,0])
        bus = head+axis*72+lateral*65
        bar(bank, RUBBER, bus-Z*250, bus+Z*250, 7)
        for i in range(5):
            z = (i-2)*120
            base = head+Z*z
            ignition(bank, base+axis*61+lateral*13, axis, lateral, ALLOY)
            for d in (-1,1):
                screw(bank, base+axis*62+lateral*d*68, axis)
            port = base+lateral*76
            bead(exhaust, port, lateral, 31, 14, STEEL)
            end = V((s*(357+23*cos(i*tau/5)),419+23*sin(i*tau/5),-331))
            wire(exhaust, BRONZE, [port, port+lateral*34, port+lateral*81-Z*18,
                                  (s*(316+21*i),454+11*i,z-42), end+Z*(47+14*i),end],18,12)
        bead(exhaust, (357*s,419,-350),Z,51,59,STEEL)
        loop(exhaust, BRIGHT,(357*s,419,-388),Z,51,41,30)
        flange(exhaust, (357*s,419,-391),-Z,46)
        for tier in range(3):
            runner=motor("TXInlet"+str(s)+"T"+str(tier),"induction",shop_tier=tier,cutawayOpacity=.13,
                         explosion=[s*.062,.224,0])
            r=32+3*tier
            for i in range(5):
                base=head+Z*((i-2)*120)-lateral*71
                bell=V((s*65,714,base.z))
                wire(runner, ALLOY, [base,base-lateral*26,bell-Y*42,bell],r,16)
                turn(runner,[STEEL,PAINT,GOLD][tier],bell,Y,
                     [(0,r+2),(17,r),(26,r+1),(42,r+8),(47,r+12),(52,r+10),
                      (52,r+7),(41,r+3),(25,r-5),(0,r-6)],32,True)
                bead(runner,bell+Y*6,Y,r-4,2,DARK)
                bead(runner,bell+Y*8,Y,r+4,3,BRIGHT)
            bar(runner, PAINT,(s*107,727,s*26-262),(s*107,727,s*26+262),9)
    for name,x,y,r,ratio in [("Main",0,415,36,1),("Pump",-127,488,39,1.3),("Oil",127,488,39,1.3)]:
        c=V((x,y,329))
        q=motor("TXDrive"+name,p=c,motion="shaft",ratio=ratio)
        bead(q,c-Z*18,Z,r*.55,59,STEEL)
        for z in (-6,0,6):
            bead(q,c+Z*z,Z,r,5,ALLOY)
        flange(q,c+Z*9,Z,r*.7,6)
    belt=motor("TXBelt",cutawayOpacity=.13,explosion=[0,0,.131])
    wire(belt,RUBBER,[(x,y,330) for x,y in [(-127,527),(127,527),(159,509),(165,474),(143,453),
                (15,380),(-15,380),(-143,453),(-165,474),(-159,509),(-127,527)]],6)
    for tier in range(3):
        radiator(tier,"TX","T E M P E S T")


def pinnacle_v12():
    vee_core(twelve=True)
    crank = V((0,415,0))
    block = motor("PV12DrySump", cutawayOpacity=.11, explosion=[0,-.183,0])
    box(block,CAST,crank,248,122,723,28,5)
    box(block,GRAPH,(0,333,0),214,64,701,19,4)
    for z in range(-324,325,54):
        box(block,ALLOY,(0,303,z),211,14,9,4,1)
    for s in (-1,1):
        n = axial(Y,-s*pi/6)
        outward = n.cross(Z)*s
        head = crank+n*265+Z*s*26
        bank = motor("PV12Bank"+str(s),cutawayOpacity=.12,explosion=meters(n*219))
        for mat,off,w,h,length in [(CAST,-101,137,198,704),(STEEL,-25,163,10,702),
                                    (ALLOY,6,154,54,705),(GRAPH,45,156,33,710)]:
            box(bank,mat,head+n*off,length,w,h,13,3,Z,outward)
        box(bank,PAINT,head+n*63+outward*46,677,51,9,11,2,Z,outward)
        mark(bank,"P I N N A C L E      /      V 1 2",head+n*68+outward*46,Z*s,outward*s,24,DARK)
        for t in [-1,1]:
            bar(bank,STEEL,head+outward*t*75+n*48-Z*341,head+outward*t*75+n*48+Z*341,5)
        fuel = head+n*78+outward*6
        bar(bank,BRONZE,fuel-Z*315,fuel+Z*315,8)
        header = motor("PV12Header"+str(s),"engine","oil",explosion=[.28*s,0,0])
        for i,z in enumerate(range(-300,301,120)):
            base = head+Z*z
            # The ignition harness runs down the outboard edge, beside the cam cover.
            ignition(bank,base+n*61-outward*18,n,-outward,ALLOY)
            for t in (-1,1):
                screw(bank,base+n*62+outward*t*68,n)
            port = base+outward*77
            bead(header,port,outward,26,12,STEEL)
            # Two three-into-one collectors on each bank.
            group = i//3
            j = i%3
            end = V((s*(345+91*group+19*cos(j*tau/3)),408+19*sin(j*tau/3),-392))
            wire(header,BRONZE,[port,port+outward*51,port+outward*83-Z*16,
                                 (s*(304+group*87+j*21),460+j*28,port.z-43),
                                 end+Z*54,end],16,12)
        for x in [345,436]:
            v = V((x*s,408,-423))
            loop(header,STEEL,v,Z,40,33,65)
            wire(header,ALLOY,[v-Z*21,v-Z*42,(s*391,408,-555)],29)
        loop(header,BRIGHT,(s*391,408,-568),Z,47,37,42)
        flange(header,(s*391,408,-592),-Z,42)
        for tier in range(3):
            runner=motor("PVIntake"+str(s)+"T"+str(tier),"induction",shop_tier=tier,
                         cutawayOpacity=.14,explosion=[s*.1,.23,0])
            r=32+3*tier
            for i,z in enumerate(range(-300,301,120)):
                base=head+Z*z-outward*75
                bell=V((s*57,744+9*tier,base.z))
                wire(runner,ALLOY,[base,base-outward*22,bell-Y*38,bell],r,14)
                turn(runner,[STEEL,PAINT,GOLD][tier],bell,Y,
                     [(0,r+2),(20,r),(33,r+3),(43,r+10),(46,r+8),(44,r+5),
                      (35,r-2),(20,r-5),(0,r-6)],24,True)
                bead(runner,bell+Y*8,Y,r-4,2,DARK)
                loop(runner,BRIGHT,bell+Y*4,Y,r+5,r,4)
                throttle=motor("PVThrottle"+str(s)+"x"+str(i)+"T"+str(tier),"induction",
                               shop_tier=tier,p=bell+Y*16,motion="butterfly",revealAt="working",
                               explosion=[s*.1,.23,0])
                bead(throttle,bell+Y*16,Y,r-6,2,BRONZE)
                bar(throttle,STEEL,bell+Y*16-Z*r,bell+Y*16+Z*r,3)
    for x,y,r,ratio in [(0,415,35,1),(-107,495,31,1.12),(107,495,31,1.12)]:
        c=V((x,y,383))
        q=motor("PVDrive"+str(x),p=c,motion="shaft",ratio=ratio)
        bead(q,c-Z*24,Z,r*.54,57,STEEL)
        for z in (-6,0,6):bead(q,c+Z*z,Z,r,5,ALLOY)
        flange(q,c+Z*9,Z,r*.66,6)
    drive=motor("PVDriveBelt",cutawayOpacity=.14,explosion=[0,0,.125])
    wire(drive,RUBBER,[(x,y,383) for x,y in [(-107,528),(107,528),(134,514),(140,492),
         (126,469),(17,383),(-17,383),(-126,469),(-140,492),(-134,514),(-107,528)]],6)
    for tier in range(3):
        radiator(tier,"PV","P I N N A C L E")


def kerbside_b4():
    """Longitudinal opposed four. Two short heads feed the top-mount cooler."""
    vee_core(boxer=True)
    case = motor("KTCase", cutawayOpacity=.11, explosion=[0,-.17,0])
    box(case, CAST, (0,415,0), 248,193,307,39,9)
    box(case, GRAPH, (0,289,0), 287,74,302,24,7)
    for z in range(-130,131,26):
        box(case, STEEL, (0,278,z), 289,46,8,3,1)
    pulley("KTDamper",0,415,182,57,1)
    bar(case,STEEL,(0,415,148),(0,415,192),18)
    ports = motor("KTManifold", "induction",cutawayOpacity=.11,explosion=[0,.194,0])
    for s in (-1,1):
        n = s*X
        head = motor("KTHead"+str(s),cutawayOpacity=.15,explosion=[s*.223,0,0])
        box(head,CAST,(s*176,415,s*26),147,169,262,24,6)
        box(head,STEEL,(s*255,415,s*26),85,192,271,15,4)
        box(head,GRAPH,(s*302,415,s*26),17,190,275,16,5)
        box(head,PAINT,(s*316,415,s*26),27,174,268,16,6)
        for h in (-70,70):
            for dz in (-118,0,118):
                screw(head,(s*330,415+h,s*26+dz),n,5)
        for i in (-1,1):
            z=s*26+68*i
            ignition(head,(s*330,415,z),n,Y,GRAPH)
            bead(head,(s*209,496,z),Y,30,17,ALLOY)
            wire(ports,ALLOY,[(s*209,493,z),(s*191,553,z),(s*158,582,z),
                 (s*106,588,z),(s*76,588,z)],22,16)
            bead(ports,(s*107,588,z),X,26,13,PAINT)
            wire(ports,BRONZE,[(s*232,336,z),(s*232,280,z),(s*211,228,z),
                 (s*182,208,z),(s*170,208,169),(193,208,237)],19,14)
            bead(ports,(s*232,319,z),Y,28,12,STEEL)
            pulley("KTDrive"+str(s)+"x"+str(i),s*279,415+i*37,182,36,.5)
        # One toothed run per head, behind the crank damper.
        wire(head,RUBBER,[(0,470,202),(s*124,505,202),(s*277,490,202),
             (s*313,463,202),(s*315,374,202),(s*291,343,202),(s*205,355,202),
             (0,360,202)],6,10)
        for z in (-103,-58,0,59,103):
            bar(case,ALLOY,(s*99,334,z),(s*99,527,z),6)
            screw(case,(s*99,526,z),Y,6)
    box(ports,GRAPH,(0,588,0),174,99,235,19,6)
    wire(ports,BRONZE,[(185,208,236),(280,212,239),(368,287,223),
         (372,503,165),(341,578,91),(300,604,70)],26,20)
    bead(ports,(373,431,182),Y,34,11,STEEL)
    wire(ports,STEEL,[(278,613,28),(276,625,-134),(249,613,-258),(211,560,-327)],34)
    for tier in range(3):
        q = motor("KTIntercooler"+str(tier),"induction", shop_tier=tier, cutawayOpacity=.12,explosion=[0,.32,0])
        box(q,GRAPH,(0,691,-26),338,76,275,16,6)
        for j in range(26):
            box(q,ALLOY,(-144+j*11.5,730,-26),5,12,259,1,.4)
        for s in (-1,1):
            box(q,CAST,(s*171,691,-26),56,92,279,14,4)
            box(q,PAINT,(0,734,-26+s*125),335,24,11,4,1,X,Z)
            for x in (-172,172):screw(q,(x,739,-26+s*124),Y,6)
        box(q,GRAPH,(0,738,-26),226,59,8,6,2,X,Z)
        mark(q,"K T   /   B 4",(0,743,-26),X,-Z,28,WHITE)
        wire(q,ALLOY,[(-184,685,-46),(-192,653,-46),(-148,624,-46),(-47,615,-46)],28)
        turbine(tier,"KT",V((278,621,166)))
        wire(q,ALLOY,[(333,621,166),(350,696,162),(320,723,141),(228,710,79),(187,696,40)],25+tier*2,16)
        bead(q,(320,722,141),X,33,16,[GRAPH,BLUED,RED][tier])
        radiator(tier,"KT","K E R B S I D E")


def stratos_b6():
    """Naturally aspirated flat-six. The two sets of three trumpets clear the
    fuel rail and the cast cam towers. No compressor or charge cooler."""
    vee_core(boxer=True, flat_six=True)
    case = motor("SRCase",cutawayOpacity=.11,explosion=[0,-.17,0])
    box(case,CAST,(0,415,0),238,198,437,28,8)
    box(case,GRAPH,(0,296,0),246,63,408,21,6)
    for z in range(-185,186,25):
        box(case,STEEL,(0,281,z),251,40,9,3,1)
    pulley("SRDamper",0,415,252,58,1)
    bar(case,STEEL,(0,415,210),(0,415,262),19)
    box(case,GRAPH,(0,524,0),166,32,368,8,2)
    box(case,PAINT,(0,543,0),137,15,347,5,2)
    mark(case,"S R   /   4 . 0",(0,551,0),Z,X,38)
    pipes=motor("SRHeaders","induction",cutawayOpacity=.12,explosion=[0,-.295,0])
    for s in (-1,1):
        n=X*s
        head=motor("SRHead"+str(s),cutawayOpacity=.12,explosion=[s*.223,0,0])
        box(head,CAST,(s*176,415,s*26),151,183,416,21,6)
        box(head,STEEL,(s*256,415,s*26),90,190,405,16,5)
        box(head,GRAPH,(s*303,415,s*26),16,192,405,16,4)
        box(head,PAINT,(s*316,415,s*26),25,181,400,16,6)
        for h in (-73,73):
            for dz in (-173,-68,68,173):
                screw(head,(s*330,415+h,s*26+dz),n,5)
        for i in (-1,1):
            pulley("SRCamDrive"+str(s)+"x"+str(i),s*279,415+i*37,252,36,.5)
        wire(head,RUBBER,[(0,470,272),(s*124,505,272),(s*277,490,272),
             (s*313,463,272),(s*315,374,272),(s*291,343,272),(s*205,355,272),(0,360,272)],6)
        bar(head,ALLOY,(s*122,567,s*26-183),(s*122,567,s*26+183),11)
        bar(head,BRONZE,(s*232,582,s*26-185),(s*232,582,s*26+185),6)
        for i in (-1,0,1):
            z=s*26+136*i
            ignition(head,(s*330,415,z),n,Y,GRAPH)
            bead(head,(s*205,498,z),Y,37,18,STEEL)
            wire(head,CAST,[(s*205,493,z),(s*202,524,z),(s*178,551,z),(s*178,582,z)],30,18)
            bar(head,BRIGHT,(s*121,567,z),(s*165,551,z),8)
            bar(head,STEEL,(s*201,561,z),(s*235,581,z),5)
            bead(head,(s*178,574,z),Y,34,13,PAINT)
            bead(pipes,(s*238,329,z),Y,28,16,STEEL)
            # Dedicated primary for each cylinder, collector at the rear.
            x=175+46*(i+1)
            wire(pipes,BRONZE,[(s*238,333,z),(s*238,283,z),(s*x,221,z-31),
                 (s*x,211,-231),(s*219,205,-302)],19,16)
        bead(pipes,(s*219,205,-309),Z,47,38,STEEL)
        wire(pipes,ALLOY,[(s*219,205,-293),(s*219,205,-344),(s*193,206,-372),
             (s*164,206,-386),(s*106,206,-386)],34,16)
        for tier in range(3):
            part=motor("SRTrumpets"+str(s)+"x"+str(tier),"induction",shop_tier=tier,
                       cutawayOpacity=.15,explosion=[s*.075,.216,0])
            for i in (-1,0,1):
                center=V((s*178,574,s*26+136*i))
                h=114-tier*12
                turn(part,[ALLOY,BRIGHT,GOLD][tier],center,Y,[(0,32),(h-37,34),(h-13,41),
                     (h-6,49),(h-3,52),(h,51),(h,46),(h-11,39),(h-38,30),(0,29)],32,True)
                bead(part,center+Y*22,Y,36,13,GRAPH)
                bead(part,center+Y*35,Y,34,5,PAINT)
                bar(part,DARK,center+Y*8,center+Y*11,30,28)
                valve=motor("SRButterfly"+str(s)+"x"+str(i)+"T"+str(tier),"induction",
                            shop_tier=tier,p=center+Y*44,motion="butterfly",revealAt="working",
                            explosion=[s*.075,.216,0])
                bead(valve,center+Y*44,Y,29,2,BRONZE)
                bar(valve,STEEL,center+Y*44-Z*36,center+Y*44+Z*36,3)
    bar(pipes,CAST,(-115,206,-386),(115,206,-386),47)
    for tier in range(3):
        radiator(tier,"SR","S T R A T O S")


def gtr_intake(tier):
    """Separate turbine, compressor, charge cooler and plenum per bank."""
    for side,code in [(1,"GRL"),(-1,"GRR")]:
        turbo = V((side*488,365,-505))
        case = turbine(tier,code,turbo)
        # 4-into-1 collector feeds the hot scroll tangentially. The axial
        # compressor inlet (facing +Z) sits clear of this elbow.
        wire(case,BRONZE,[(372*side,365,-422),(372*side,365,-544),
             (384*side,365,-602),(side*435,365,-602)],34,16)
        loop(case,STEEL,turbo-Z*166,Z,44,37,93)
        loop(case,BRIGHT,turbo-Z*207,Z,48,36,11)
        # Side intake behind the bellmouth.
        pipe=motor(code+"Charge"+str(tier),"induction",shop_tier=tier,explosion=[.23*side,.143,0])
        box(pipe,GRAPH,(side*368,629,-229),134,128,356,24,7)
        for i in range(14):
            box(pipe,ALLOY,(side*368,629,-363+i*21),148,132,9,6,2)
        wire(pipe,ALLOY,[turbo+Y*43,turbo+Y*171,(side*456,629,-472),(side*368,629,-395)],31+tier,16)
        for y in (459,518):
            bead(pipe,(side*488,y,-505),Y,37,17,RED)
            bead(pipe,(side*488,y+6,-505),Y,38,4,BRIGHT)
        wire(pipe,ALLOY,[(side*368,629,-74),(side*368,629,84),
            (side*320,718,188),(side*235,785,190),(side*84,785,190),(side*84,759,190)],33+tier,20)
        bead(pipe,(side*277,751,189),V((side*.79,-.62,0)),37,36,RED)
        plenum=motor(code+"Plenum"+str(tier),"induction",shop_tier=tier,cutawayOpacity=.13,explosion=[0,.18,0])
        box(plenum,(GRAPH,STEEL,GOLD)[tier],(side*83,707,0),142,82,480,34,11)
        for z in (-180,-60,60,180):
            wire(plenum,ALLOY,[(side*129,647,z+26*side),(side*109,681,z),
                                (side*74,697,z)],26+tier,16)
            screw(plenum,(side*127,743,z),Y,4)
        box(plenum,PAINT,(side*84,749,-42),59,5,320,2,2)
        mark(plenum,"GT-R   /   V8",(side*84,752,-42),Z*side,X*side,24,DARK)
        c=V((side*84,754,190))
        loop(plenum,ALLOY,c,Y,42,36,23)
        shutter=motor(code+"Throttle"+str(tier),"induction",p=c,motion="butterfly",
                      shop_tier=tier,explosion=[0,.18,0])
        bead(shutter,c,Y,35,3,BRONZE)
        bar(shutter,BRIGHT,c-Z*44,c+Z*44,4)
    radiator(tier,"GR","GT-R  /  10")


def race_v8(gt_r=False):
    """Common 90° short block. Bore, stroke, firing order and induction differ."""
    code = "GR" if gt_r else "CN"
    vee_core(eight=True, gt_r=gt_r)
    crank = V((0,415,0))
    casting = motor(code+"8Crankcase",cutawayOpacity=.11,explosion=[0,-.164,0])
    box(casting,CAST,crank,305,155,536,31,8)
    box(casting,GRAPH,crank-Y*101,265,87,498,20,7)
    for z in range(-216,225,36):
        box(casting,STEEL,(0,270,z),248,12,10,5,2)
    for s in (-1,1):
        n = axial(Y,-s*pi/4)
        outward = n.cross(Z)*s
        head = crank+n*265+Z*s*26
        bank = motor(code+"8Head"+str(s),cutawayOpacity=.13,explosion=meters(n*231))
        for mat,off,w,h,length in [(CAST,-111,149,208,484),(STEEL,-14,171,11,490),
                                    (ALLOY,17,173,54,488),(PAINT,55,167,41,494)]:
            box(bank,mat,head+n*off,length,w,h,16,5,Z,outward)
        for t in (58,65,-68):
            bar(bank,ALLOY,head+n*75+outward*t-Z*224,head+n*75+outward*t+Z*224,3,9)
        box(bank,GRAPH,head+n*75+outward*34,419,36,7,6,2,Z,outward)
        mark(bank,"GT-R    /    4 . 0    BITURBO" if gt_r else "C I N D E R    /    6 . 2    V 8",head+n*79+outward*34,Z*s,outward*s,24,BRIGHT)
        rail=head+n*73-outward*59
        bar(bank,BRONZE,rail-Z*219,rail+Z*219,8,12)
        header=motor(code+"Header"+str(s),"engine","oil",explosion=[.28*s,0,0])
        for i,z in enumerate((-180,-60,60,180)):
            base=head+Z*z
            ignition(bank,base+n*75-outward*15,n,-outward,ALLOY)
            for t in (-1,1):
                screw(bank,base+n*76+outward*t*72,n,5)
            port=base+outward*85
            bead(header,port,outward,27,18,STEEL)
            end=V((s*(360+23*(i%2)),344+42*(i//2),-354))
            wire(header,BRONZE,[port,port+outward*44,(s*(334+i*29),452,port.z-19),
                                (s*(334+i*29),383+i*11,port.z-56),end+Z*89,end],18,14)
            loop(header,BRIGHT,port+outward*26,outward,21,18,7)
        loop(header,STEEL,(s*372,365,-375),Z,54,47,83)
        loop(header,BRIGHT,(s*372,365,-416),Z,61,44,13)
        flange(header,(s*372,365,-423),-Z,54,8)
    for tier in range(3):
        if gt_r:
            gtr_intake(tier)
            continue
        intake=motor(code+"Plenum"+str(tier),"induction",shop_tier=tier,cutawayOpacity=.13,explosion=[0,.188,0])
        tint=(GRAPH,STEEL,GOLD)[tier]
        box(intake,tint,(0,710,0),217,93,461,39,13)
        for s in (-1,1):
            box(intake,PAINT,(s*97,716,0),21,55,429,8,3)
            for z in (-180,-60,60,180):
                wire(intake,ALLOY,[(s*147,646,z+26*s),(s*135,683,z+26*s),
                     (s*106,712,z),(s*70,716,z)],32+3*tier,14)
                screw(intake,(s*88,755,z),Y,5)
            for d in (-1,1):
                c=V((s*48,758,d*54))
                r=36+2*tier
                loop(intake,ALLOY,c+Y*22,Y,r+6,r,56)
                loop(intake,BRIGHT,c+Y*52,Y,r+8,r,9)
                bead(intake,c,Y,r,4,DARK)
                butterfly=motor(code+"Blade"+str(s)+"x"+str(d)+"T"+str(tier),"induction",
                               shop_tier=tier,p=c+Y*30,motion="butterfly",explosion=[0,.188,0])
                bead(butterfly,c+Y*30,Y,r-1,2,BRONZE)
                bar(butterfly,STEEL,c+Y*30-Z*(r+7),c+Y*30+Z*(r+7),3)
        radiator(tier,code,"C I N D E R")
    for x,y,r,ratio in [(0,415,53,1),(-126,493,38,53/38),(126,493,38,53/38)]:
        c=V((x,y,295))
        q=motor(code+"Drive"+str(x),p=c,motion="shaft",ratio=ratio)
        bead(q,c-Z*23,Z,r*.45,66,STEEL)
        for j in (-7,0,7):
            bead(q,c+Z*j,Z,r,6,ALLOY)
        flange(q,c+Z*11,Z,r*.64,6)
    belt=motor(code+"DriveBelt",cutawayOpacity=.14,explosion=[0,0,.128])
    wire(belt,RUBBER,[(x,y,295) for x,y in [(-126,531),(126,531),(151,522),(164,493),
         (148,462),(33,373),(0,362),(-33,373),(-148,462),(-164,493),(-151,522),(-126,531)]],6)


def volt_drive():
    """Two complete motor/inverter modules in exploded-stand spacing.
    The orange phase conductors enter the fixed bus, never the rotating shaft.
    """
    base = motor("VECarrier", sensor="motor", explosion=[0,-.11,0])
    for s in (-1,1):
        box(base, GRAPH, (s*144,150,0), 54,48,828,13,5)
        for z in (-345,345):
            box(base, CAST, (0,167,z), 392,43,61,9,3)
            screw(base, (s*144,191,z), Y, 7)
    for i, z in enumerate([209,-209]):
        key = "VEFront" if not i else "VERear"
        org = V((0,351,z))
        out = -1 if i else 1
        rot = motor(key+"Rotor", p=org, motion="shaft", axis="x", sensor="motor", explosion=[.34,.04,0])
        turn(rot, STEEL, org, X, [(-241,20),(-213,22),(-209,29),(-143,30),
             (-109,35),(-98,52),(95,52),(115,32),(202,32),(222,24),(266,24)],40)
        for j in range(10):
            loop(rot, ALLOY, org+X*(j-4.5)*18, X, 86,50,17,32)
        for j in range(12):
            a=2*pi*j/12
            r=Y*cos(a)+Z*sin(a)
            box(rot, GOLD if j%2 else STEEL, org+r*86,177,34,6,2,1,X,X.cross(r))
            bar(rot, DARK, org+r*68+X*89,org+r*68+X*93,7,10)
        for j in range(16):
            r=Y*cos(j*pi/8)+Z*sin(j*pi/8)
            bar(rot, BRIGHT, org+r*24+X*223,org+r*24+X*260,2,6)
        # Split stator with two removable quadrants in working view.
        for k in range(2):
            part = motor(key+"Windings"+str(k),sensor="motor",explosion=[0,(-.10 if k==0 else .19),.125*out],
                         **({"cutawayOpacity":.1} if k else {}))
            for j in range(12):
                a=(j+.5)*pi/12+pi*k
                n=Z*cos(a)-Y*sin(a)
                t=X.cross(n)
                box(part,STEEL,org+n*104,192,21,23,4,2,X,t)
                box(part,GRAPH,org+n*137,204,36,14,3,1,X,t)
                for lane in (-1,0,1):
                    q=org+n*(115+lane*7)
                    wire(part, BRONZE,[q+t*h+X*w for w,h in
                         [(-105,-12),(100,-12),(113,-10),(118,0),(113,10),(102,12),
                          (-102,12),(-113,10),(-118,0),(-113,-10),(-103,-12)]],3.4,6)
        shell=motor(key+"Jacket", sensor="motor",cutawayOpacity=.13,explosion=[-.32,0,-.065*out])
        loop(shell, CAST, org,X,159,146,265,48)
        for j in range(18):
            r=Y*cos(tau*j/18)+Z*sin(tau*j/18)
            box(shell,ALLOY,org+r*159,249,7,11,3,1,X,X.cross(r))
        for s in (-1,1):
            lid=motor(key+"Endbell"+str(s),sensor="motor",cutawayOpacity=.1,
                      explosion=[s*.225,0,-.164*out])
            tip=org+s*X*130
            turn(lid,CAST,tip,X*s,[(0,162),(15,162),(18,154),(26,137),(37,71),(46,63),
                (49,45),(34,33),(0,33)],40,True)
            loop(lid,PAINT,tip+X*s*16,X,161,153,6)
            flange(lid,tip+s*X*21,s*X,149,12)
            b=motor(key+"Bearing"+str(s),sensor="motor",explosion=[.145*s,-.07,0])
            loop(b,BRIGHT,tip+s*X*48,X,53,44,21)
            for k in range(12):
                at=tip+s*X*49+(Y*cos(pi*k/6)+Z*sin(pi*k/6))*38
                bar(b,ALLOY,at-X*9,at+X*9,6,10)
            box(base,CAST,(144*s,205,z),47,73,125,14,4)
        inv=motor(key+"Inverter",sensor="inverter",explosion=[0,.18,.10*out])
        box(inv,GRAPH,(0,548,z),358,70,234,16,6)
        box(inv,ALLOY,(0,576,z),369,12,242,5,2)
        lid=motor(key+"PowerCover",sensor="inverter",cutawayOpacity=.12,explosion=[.13,.32,.12*out])
        box(lid,PAINT,(0,611,z),365,54,241,16,6)
        box(lid,DARK,(0,639,z),326,7,212,3,1)
        for j in range(-9,10):
            box(lid,STEEL,(16*j,646,z),7,12,194,3,1)
        box(lid,GRAPH,(0,654,z),161,12,71,4,1)
        mark(lid, "F  /  08" if not i else "R  /  08",(0,661,z),-X,Z,24,WHITE)
        for j in range(-2,3):
            x=61*j
            box(inv,BLUED,(x,588,z),40,13,129,4,1)
            for d in (-1,1):
                bar(inv,BRONZE,(x,595,z+d*21),(x,595,z+d*87),7,8)
                screw(inv,(x,601,z+d*79),Y,4,GOLD)
        for j in (-1,0,1):
            t=z+49*j
            bar(inv,DARK,(-163,550,t),(-203,550,t),19,16,3)
            wire(inv,RED,[(-199,550,t),(-228,550,t),(-247,535,t),(-247,460,t),
                          (-227,446,t),(-163,446,t)],10)
            bar(inv,GRAPH,(-179,446,t),(-138,446,t),15,14)
    for tier in range(3):
        inv=motor("VEBridge"+str(tier),sensor="inverter",shop_tier=tier,explosion=[.218,.06,.03])
        for z in (209,-209):
            box(inv,ALLOY,(195,555,z),32,74,196,10,3)
            for j in range(3+tier*2):
                at=(211,554,z-72+144*j/(2+2*tier))
                bead(inv,at,X,12,24,(STEEL,BRONZE,GOLD)[tier])
        cooler=motor("VEChiller"+str(tier),"cooling","motor",shop_tier=tier,explosion=[0,-.03,-.20])
        box(cooler,DARK,(0,340,-458),425,263+tier*30,42,19,6)
        for j in range(25+tier*3):
            box(cooler,ALLOY,(0,219+10*j,-481),392,4,15+4*tier,2,1)
        fan=motor("VEFan"+str(tier),"cooling","motor",p=(0,340,-521),shop_tier=tier,
                  motion="fan",explosion=[0,0,-.275])
        bar(fan,GRAPH,(0,340,-485),(0,340,-539),31,24)
        loop(cooler,GRAPH,(0,340,-521),Z,122,114,42)
        for i in range(7+tier):
            n=X*cos(i*tau/(7+tier))+Y*sin(i*tau/(7+tier))
            box(fan,PAINT,V((0,340,-521))+n*67,83,32,8,7,2,n,(Z.cross(n)+Z*.38).normalized())
        for s in (-1,1):
            wire(cooler,HOSE,[(s*199,355,-459),(s*272,359,-416),(s*290,373,-364),
                (s*290,379,190),(s*269,390,215),(s*166,390,215)],13+tier*2)
            bar(cooler,BRIGHT,(s*288,386,-209),(s*155,386,-209),12)


def volt_reduction():
    """Two helical meshes, one fixed road ratio. There is no clutch or selector fork."""
    axis_y=376
    c=[V((x,axis_y,0)) for x in (-142,2,150)]
    ratios=(1.,-21/51,21*22/(51*52))
    for k, center in enumerate(c):
        hub=transmission("VEShaft"+str(k),p=center,motion="shaft",ratio=ratios[k],axis="z",
                         explosion=[(k-1)*.056,0,.068*k])
        bar(hub,STEEL,center-Z*204,center+Z*201,19,24)
        for s in (-1,1):
            end=center+s*Z*134
            loop(hub,BRIGHT,end,Z,43,31,16)
            for i in range(12):
                pt=end+(X*cos(pi*i/6)+Y*sin(pi*i/6))*25
                bar(hub,ALLOY,pt-Z*9,pt+Z*9,6,10)
            for j in range(12):
                pt=center+(X*cos(pi*j/6)+Y*sin(pi*j/6))*19
                bar(hub,BRIGHT,pt+Z*164*s,pt+Z*198*s,2.1,6)
    for stage,(small,big) in enumerate(((21,51),(22,52))):
        for d,(teeth,twist) in enumerate(zip((small,big),mating_helix(small,big,.072))):
            a=pi-pi/big if d else 0
            k=stage+d
            center=c[k]+Z*(-59+118*stage)
            wheel=transmission("VEReduction%d%d"%(stage,d),p=center,motion="shaft",ratio=ratios[k],
                               tooth_count=teeth,axis="z",explosion=[(k-1)*.056,.08,(-.13 if not stage else .13)])
            v,f=involute_gear(teeth,4.,48.,19.1,helix=twist)
            wheel.add_surface([center+V((x*cos(a)-y*sin(a),x*sin(a)+y*cos(a),z)) for x,y,z in v],
                              f,ALLOY if d else BRIGHT,False)
            for s in (-1,1):
                loop(wheel,BRONZE,center+Z*s*25,Z,33,19,6)
                if d:flange(wheel,center+Z*s*25,Z*s,74,8)
    for s in (-1,1):
        cover=transmission("VESideplate"+str(s),cutawayOpacity=.1,explosion=[0,-.065,.219*s])
        box(cover,CAST,(40,axis_y,107*s),505,261,40,78,11)
        box(cover,PAINT,(40,axis_y,89*s),490,251,8,75,3)
        for at in c:
            loop(cover,GRAPH,at+Z*126*s,Z,57,38,12)
            flange(cover,at+Z*132*s,Z*s,49,9)
        for y in (269,481):
            for x in range(-135,231,45):screw(cover,(x,y,128*s),Z*s,6)
    cradle=transmission("VESump",explosion=[0,-.144,0])
    box(cradle,GRAPH,(40,224,0),502,54,270,18,4)
    for tier in range(3):
        rail=transmission("VEOilRail"+str(tier),shop_tier=tier,explosion=[0,.132,0],cutawayOpacity=.17)
        box(rail,CAST,(40,511,0),462,25,209,10,3)
        for j in range(7+3*tier):
            box(rail,(STEEL,BRIGHT,GOLD)[tier],(-155+391*j/(6+3*tier),533,0),11,21,195,5,2)
        for x in (-190,276):
            bar(rail,ALLOY,(x,464,0),(x,263,0),13)


def engine(car):
    if car=="volt":
        volt_drive()
        return
    rear_plate(car)
    if car == "aurora":
        s1()
    elif car == "veloce":
        v6()
    elif car == "tempest":
        tempest_v10()
    elif car in ("cinder","apex-gt"):
        race_v8(gt_r=car=="apex-gt")
    elif car == "stratos":
        stratos_b6()
    elif car == "kerbside":
        kerbside_b4()
    elif car == "pinnacle":
        pinnacle_v12()
    else:
        five_cylinder()
        breathing()


def transmission(name, **props):
    return Part(name, "Box", componentCategory="transmission", sensor="gearbox", **props)


def ribs(x, y, z, w, h, len_z, livery, title):
    p = transmission("ServiceWebs", cutawayOpacity=0.11, explosion=[0.17, 0.23, 0])
    o = V((x, y, z))
    for j in range(7):
        a = o + Z * ((j - 3) * (len_z - 19) / 6)
        for s in (-1, 1):
            box(p, CAST, a + X * s * (w / 2), 17, h - 49, 11, 6, 2)
            for d in (-1, 1):
                bar(
                    p,
                    CAST,
                    a + X * s * (w / 2 - 36) + Y * d * (h * 0.5 - 6),
                    a + X * s * (w / 2) + Y * d * (h * 0.5 - 33),
                    8,
                )
                screw(p, a + X * s * (w / 2 + 8) + Y * d * (h / 2 - 34), X * s, 6)
            box(p, CAST, a + Y * s * h / 2, w - 70, 19, 10, 8, 2)
    for s in [-1, 1]:
        box(p, STEEL, o + X * s * (w / 2), 21, 13, len_z, 5, 1)
        for d in [-1, 1]:
            box(p, CAST, o + Y * d * (h / 2) + X * s * w * 0.32, 15, 16, len_z, 6, 1)
    box(p, GRAPH, o + Y * (h * 0.5 + 7), w * 0.58, 23, len_z * 0.64, 7, 3)
    box(p, livery, o + Y * (h * 0.5 + 19), w * 0.53, 7, len_z * 0.61, 3, 1)
    mark(p, title, o + Y * (h * 0.5 + 23.5), Z, X, 29, DARK if livery == PAINT else WHITE)
    for s in [-1, 1]:
        for d in [-1, 1]:
            screw(p, o + Y * (h * 0.5 + 22) + X * (s * w * 0.235) + Z * d * len_z * 0.27, Y, 4)
        line = o + X * s * (w / 2 + 26)
        for j in [-1, 1]:
            c = line + Z * j * len_z * 0.34
            bar(p, BLUED, c - X * s * 28, c + X * s * 4, 11, 8)
            bead(p, c, Z, 11, 14, RED)
        bar(p, BRIGHT, line - Z * len_z * 0.34, line + Z * len_z * 0.34, 6)
        for k in (-0.175, 0.175):
            bead(p, line + Z * len_z * k, Z, 9, 13, GRAPH)


def gearbox(car):
    if car=="volt":
        volt_reduction()
        return
    if car == "aurora":
        ribs(53, 420, -90, 290, 220, 560, GRAPH, "S1   /   6 MT")
        tail = transmission("S1Tail", cutawayOpacity=0.08, explosion=[0, 0, -0.153])
        turn(
            tail,
            CAST,
            (105, 440, -377),
            -Z,
            [(0, 61), (19, 58), (43, 38), (53, 38), (56, 36), (56, 22), (0, 22)],
            36,
            True,
        )
        flange(tail, (105, 440, -396), -Z, 45, 7)
        loop(tail, BRIGHT, (105, 440, -435), Z, 32, 21, 5)
        return
    awd = car in ("kerbside","nord")
    gated = car in ("kerbside","pinnacle","cinder","stratos","apex-gt")
    prefix="GR" if car=="apex-gt" else "SR" if car=="stratos" else "CN" if car=="cinder" else "KT" if car=="kerbside" else "PV"
    seven = car in ("tempest","pinnacle","apex-gt")
    c = V((-52, 370, 0))
    y = c.y
    shell = transmission((prefix+"Casing" if gated else "DCTCasing"), cutawayOpacity=0.15, explosion=[-0.32, 0, -0.04])
    box(shell, CAST, (0, y, -71), 301, 219, 479, 54, 10)
    ribs(0, y, -71, 301, 219, 464, PAINT if awd or seven or car=="stratos" else GRAPH, "GT-R   /   7 SEQ" if car=="apex-gt" else "SR   /   6 SEQ" if car=="stratos" else "V8   /   6 MT" if car=="cinder" else "KT   /   6 SEQ" if car=="kerbside" else "V12   /   7 MT" if gated else "TX   /   7 DCT" if seven else "RS   /   DCT" if awd else "GT   /   DCT")
    for z in [-305, 153]:
        box(shell, ALLOY, (0, y, z), 312, 235, 17, 48, 3)
        for s in (-1, 1):
            for x in range(-120, 121, 40):
                screw(shell, (x, y + s * 97, z - 8), -Z, 6)
    for x in [c.x, c.x + 105]:
        turn(shell, STEEL, (x, y, -312), -Z, [(0, 50), (5, 47), (12, 44), (23, 33), (28, 31)], 32)
        flange(shell, (x, y, -324), -Z, 36, 6)
    clutch = Part(
        (prefix+"Bell" if gated else "DCTBell"),
        "Box",
        componentCategory="clutch",
        sensor="clutch",
        cutawayOpacity=0.16,
        explosion=[-0.296, 0, 0.26],
    )
    turn(
        clutch,
        CAST,
        c,
        Z,
        [
            (136, 108),
            (175, 125),
            (216, 158),
            (294, 164),
            (305, 183),
            (323, 183),
            (323, 152),
            (226, 146),
            (169, 94),
            (136, 88),
        ],
        64,
        True,
    )
    flange(clutch, c + Z * 324, Z, 169, 16)
    for j in range(16):
        d = Y * cos(j * tau / 16) + X * sin(j * tau / 16)
        bar(clutch, ALLOY, c + Z * 176 + d * 123, c + Z * 302 + d * 165, 6)
    for tier in range(3):
        case = transmission(
            (prefix+"OilCircuit" if gated else "DCTOilCircuit") + str(tier), shop_tier=tier, cutawayOpacity=0.14, explosion=[0, -0.135, 0]
        )
        box(case, GRAPH, (0, y - 125, -71), 174, 45, 326, 13, 5)
        for j in range(8 + 4 * tier):
            box(
                case,
                [STEEL, ALLOY, BRONZE][tier],
                (0, y - 149, 68 - 278 * j / (7 + 4 * tier)),
                167,
                11 + tier * 4,
                7,
                5,
                2,
            )
        if gated:
            # One input shaft. Driven plate, pressure plate, diaphragm and flywheel.
            disc=Part(prefix+"Disc"+str(tier),"Box",c,componentCategory="clutch",sensor="clutch",
                      shop_tier=tier,motion="manual_disc",explosion=[0,0,.176])
            loop(disc,[BRONZE,GOLD,GRAPH][tier],c+Z*257,Z,121,68,11+tier*2,48)
            loop(disc,STEEL,c+Z*257,Z,73,18,8,36)
            bead(disc,c+Z*257,Z,28,34,ALLOY)
            flange(disc,c+Z*262,Z,47,8,STEEL)
            plate=Part(prefix+"Pressure"+str(tier),"Box",c,componentCategory="clutch",sensor="clutch",
                       shop_tier=tier,motion="manual_pressure",explosion=[0,0,.104])
            loop(plate,CAST,c+Z*238,Z,126,56,22,44)
            for j in range(16):
                radial=Y*cos(j*tau/16)+X*sin(j*tau/16)
                bar(plate,BRIGHT,c+radial*37+Z*208,c+radial*91+Z*232,6)
            fly=Part(prefix+"Flywheel"+str(tier),"Box",c,componentCategory="clutch",sensor="clutch",
                     shop_tier=tier,motion="manual_flywheel",explosion=[0,0,.29])
            loop(fly,ALLOY,c+Z*(281-tier),Z,141,25,32-tier*2,56)
            flange(fly,c+Z*(297-2*tier),Z,65,10)
            continue
        for lane in range(2):
            cpack = Part(
                "WetPack" + str(lane) + "T" + str(tier),
                "Box",
                c,
                componentCategory="clutch",
                sensor="clutch",
                shop_tier=tier,
                motion="dct",
                dct_lane=lane,
                compress=True,
                explosion=[0, 0, 0.17 + 0.18 * lane],
            )
            z = 199 + lane * 70
            for j in range(4 + tier):
                zz = z + j * 49 / (4 + tier)
                loop(cpack, [BRONZE, GOLD, GRAPH][tier], c + Z * zz, Z, 102 + lane * 20, 49, 6, 48)
                loop(cpack, BRIGHT, c + Z * (zz + 4.4), Z, 97 + lane * 20, 49, 3, 48)
            loop(cpack, ALLOY, c + Z * (z + 51), Z, 102 + lane * 20, 23, 11, 48)
            flange(cpack, c + Z * (z + 57), Z, 79 + lane * 19, 12, STEEL)
            bead(cpack, c + Z * (z + 54), Z, 37, 18, STEEL)
            for i in range(16):
                a = tau * i / 16
                d = Y * cos(a) + X * sin(a)
                bar(
                    cpack,
                    STEEL,
                    c + d * (101 + lane * 20) + Z * z,
                    c + d * (101 + lane * 20) + Z * (z + 55),
                    5,
                    8,
                )
    for i, start in enumerate((-320,) if gated else (-320, -59 if seven else -74)):
        q = transmission(
            "Primary" + str(i), p=c, motion="manual_pair" if gated else "dct", dct_lane=i, revealAt="working", explosion=[-0.075, 0, 0]
        )
        turn(q, [BRIGHT, STEEL][i], c, Z, [(start, 9 + 3 * i), (255 + 70 * i, 9 + 3 * i)], 28)
    output = transmission(
        "Layshaft", p=c + X * 105, motion="dct_output", revealAt="working", explosion=[0.075, 0, 0]
    )
    bar(output, BRIGHT, c + X * 105 - Z * 322, c + X * 105 + Z * 171, 12, 24)
    if car in ("kerbside","stratos","apex-gt"):
        steps = 7 if seven else 6
        first,last = (-269,155) if seven else (-269,59)
        base = V((-39,459,(first+last)/2))
        drum = transmission(prefix+"SelectorDrum",p=base,motion="ratchet",selector_steps=steps,
                            revealAt="working",explosion=[-.025,.153,0])
        bar(drum,STEEL,(-39,459,first),(-39,459,last),19,24)
        for k in range(4 if seven else 3):
            offset = -235+k*120 if seven else -226+k*156
            points = []
            for j in range(steps*8+1):
                angle = tau*j/(steps*8)
                lift = max(0,cos(angle-2*k*tau/steps))**8
                if 2*k+1 < steps:
                    lift -= max(0,cos(angle-(2*k+1)*tau/steps))**8
                points.append((-39+19*cos(angle),459+19*sin(angle),offset+lift*9))
            wire(drum,GRAPH,points,2,6)
        for z in (first,last):
            bead(drum,(base.x,base.y,z),Z,23,10,GOLD)
            flange(drum,(base.x,base.y,z),Z,15,6)
    rails = transmission("SelectorRail", revealAt="working", explosion=[0, 0.18, 0])
    bar(rails, BRIGHT, (53, 463, -282), (53, 463, 131), 8)
    for x in (-52, 53):
        for z in (-291, 145):
            center = V((x, y, z))
            loop(rails, STEEL, center, Z, 31, 12, 19)
            loop(rails, BRIGHT, center - Z * 10, Z, 24, 17, 2)
    # Odd gears on the solid shaft, even gears on the hollow outer shaft.
    order = tuple(range(1,8 if seven else 7)) if gated else (1, 3, 5, 7, 2, 4, 6) if seven else (1, 3, 5, 2, 4, 6)
    catalog = json.loads((ROOT / "games/apex-grand-prix-godot/data/catalog.json").read_text(encoding="utf-8"))
    ratios = next(m["hardware"]["ratios"] for m in catalog["cars"] if m["id"] == car)
    pairs = gear_pairs(ratios)
    for j, number in enumerate(order):
        out, inp, module = pairs[number - 1]
        z = -265 + j * (60 if seven else 78)
        for drive, (teeth, twist) in enumerate(zip((inp, out), mating_helix(inp, out, 0.021))):
            a = pi - pi / out if drive else 0
            center = c + X * drive * 105 + Z * z
            wheel = transmission(
                "MeshG" + str(number) + ("Driven" if drive else "Input"),
                p=center,
                motion="manual_pair" if gated else "dct",
                dct_lane=(number - 1) % 2,
                driven=bool(drive),
                gear=number,
                tooth_count=teeth,
                revealAt="working",
                explosion=[0.075 if drive else -0.075, 0, (j - 2.5) * 0.032],
            )
            vertices, faces = involute_gear(teeth, module * 1000, 20, 12.25, helix=twist)
            wheel.add_surface(
                [
                    (center.x + x * cos(a) - y0 * sin(a), center.y + y0 * cos(a) + x * sin(a), z + z0)
                    for x, y0, z0 in vertices
                ],
                faces,
                ALLOY if drive else STEEL,
                False,
            )
            hub = transmission(
                "DogRing" + str(number) + str(drive),
                p=center,
                motion="manual_pair" if gated else "dct",
                dct_lane=(number - 1) % 2,
                driven=bool(drive),
                gear_number=number,
                revealAt="working",
                explosion=wheel.data["explosion"],
            )
            bead(hub, center, Z, 16, 24, GRAPH)
            if drive:
                loop(hub, GOLD, center + Z * (12 if j % 2 == 0 else -12), Z, 22, 13, 5)
        if j % 2 == 0:
            pos = V((53, y, z + (30 if seven else 39)))
            for role in ["fork", "sleeve"]:
                pick = transmission(
                    "Synchro" + role + str(j),
                    p=pos,
                    motion=role,
                    pair=[number, order[j + 1] if j+1 < len(order) else -1],
                    revealAt="working",
                    explosion=[0.075, 0.13 if role == "fork" else 0, (j - 2) * 0.032],
                )
                if role == "fork":
                    bar(pick, BRONZE, pos + Y * 27, pos + Y * 93, 7)
                    loop(pick, BRONZE, pos + Y * 93, Z, 14, 8, 26)
                    loop(pick, BRONZE, pos, Z, 34, 27, 6)
                else:
                    loop(pick, STEEL, pos, Z, 27, 12, 22)
                    for d in (-1, 1):
                        loop(pick, BRIGHT, pos + Z * d * 8, Z, 32, 17, 5)
    axle = transmission(
        "FinalOutput",
        p=(53, y, -350),
        motion="differential" if awd else "dct_output",
        explosion=[0, 0, -0.2],
    )
    if awd:
        turn(
            axle,
            STEEL,
            (53, y, -364),
            X,
            [
                (-251, 29),
                (-225, 29),
                (-211, 21),
                (-80, 21),
                (-65, 58),
                (-21, 68),
                (26, 68),
                (65, 58),
                (80, 21),
                (145, 21),
                (151, 29),
                (176, 29),
            ],
            32,
        )
        loop(axle, ALLOY, (53, y, -364), X, 73, 54, 24)
        for s in [-1, 1]:
            flange(axle, (53 + s * 70, y, -364), X * s, 43, 9)
    else:
        turn(
            axle,
            STEEL,
            (53, y, -325),
            -Z,
            [(0, 21), (39, 25), (47, 51), (63, 51), (63, 17), (0, 17)],
            40,
            True,
        )
        flange(axle, (53, y, -388), -Z, 41, 6)


def mount(car, f, s):
    if car=="apex-gt":
        return V((514*s,534 if f>0 else 248,1340*f+(0 if f>0 else 82)))
    if car=="stratos":
        return V((526*s,694,1240*f))
    if car=="volt":
        return V((654*s,727,1390*f))
    if car == "aurora":
        return V((590 * s, 892, 1250 * f - 15))
    if car == "veloce":
        return V((484 * s, 651, 1350 * f))
    if car=="pinnacle":
        return V((437*s,659,1310*f))
    if car=="tempest":
        return V((472*s,711,1275*f))
    if car=="cinder":
        return V(((624 if f>0 else 614)*s,744,1420*f))
    if car=="kerbside":
        return V((594*s,910,1230*f))
    return V((590 * s, 780, 1360 * f))


def connector(name, tag, fixed, hub, role="suspension_link", **extra):
    a, b = (fixed, hub) if role == "suspension_link" else (hub, fixed)
    return Part(
        name + tag,
        "Ride",
        (a + b) * 0.5,
        native_motion=role,
        wheel_tag=tag,
        rest_start=meters(a),
        rest_end=meters(b),
        chassis_mount=meters(fixed),
        wheel_mount=meters(hub),
        **extra,
    )


def pickup(p, c, n, r):
    bead(p, c, n, r, 39, GRAPH)
    bead(p, c, n, r * 0.72, 45, RUBBER)
    bead(p, c, n, r * 0.46, 49, BRIGHT)
    for s in (-1, 1):
        screw(p, c + n * 24 * s, n * s, 6, GOLD)


def strut(tag, a, b, **linkage):
    # The body rides the unsprung end. The chrome rod remains at the tower.
    # Only the helix changes pitch. Separate moving seats follow each end.
    sense = "damperF" if tag[0] == "f" else "damperR"
    axis = (a - b).normalized()
    u = Z
    v = axis.cross(u)
    for tier in range(3):
        data = dict(sensor=sense, componentCategory="dampers", shop_tier=tier, wheel_motion_ratio=1.0, **linkage)
        sleeve = connector("Housing" + str(tier), tag, a, b, "damper_body", **data)
        turn(
            sleeve,
            [GRAPH, BLUED, GOLD][tier],
            b,
            axis,
            [(0, 21), (15, 26), (75, 26), (75, 24), (208, 24), (210, 22), (219, 22)],
            24,
        )
        for i in range(15):
            bead(sleeve, b + axis * (78 + i * 6), axis, 25, 2, STEEL)
        for h in (112, 123):
            bead(sleeve, b + axis * h, axis, 40, 9, PAINT)
        bead(sleeve, b + axis * 131, axis, 61, 9, STEEL)
        pickup(sleeve, b, Z, 23)
        post = connector("Stem" + str(tier), tag, a, b, "damper_rod", **data)
        bar(post, BRIGHT, a, a - axis * 277, 12 + tier, 20)
        bead(post, a - axis * 44, axis, 59, 12, GRAPH)
        flex(post, a - axis * 52, a - axis * 127, 26, 8)
        elastic = connector("Helix" + str(tier), tag, a - axis * 57, b + axis * 140, "spring", **data)
        path = []
        for i in range(161):
            t = i / 160
            angle = tau * (6 + 0.5 * tier) * t
            path.append((b + axis * 140).lerp(a - axis * 57, t) + 48 * (u * cos(angle) + v * sin(angle)))
        wire(elastic, [PAINT, RED, BLUED][tier], path, 6.6 + tier, 10)


def strut_axle(p, f, car):
    front = f > 0
    rally = car == "kerbside"
    driven = not front if car=="stratos" else front or rally
    wheelbase, left, rear, h = CARS[car][2:6]
    z = f * wheelbase
    joint_x = (left if front else rear) - 94
    low = h-80
    for d in (-1, 1):
        box(p, GRAPH, (0, low, z + 160 * d), 759, 55, 61, 18, 6)
        for s in (-1, 1):
            box(p, STEEL, (s * 336, low, z + 160 * d), 66, 69, 69, 9, 2)
            screw(p, (s * 336, low+34, z + 160 * d), Y, 8)
    if driven:
        name = "KTFinal"+("Front" if front else "Rear") if rally else "SRFinalDrive" if car=="stratos" else "RSFinalDrive"
        differential = Part(name, "Ride", (0, h, z), motion="differential", sensor="gearbox")
        turn(
            differential,
            CAST,
            (0, h, z),
            X,
            [
                (-148, 37),
                (-112, 43),
                (-97, 84),
                (-73, 94),
                (-57, 94),
                (-49, 82),
                (75, 82),
                (88, 72),
                (123, 33),
                (148, 33),
            ],
            36,
        )
        flange(differential, (-97, h, z), -X, 66, 12)
        for d in [-1, 1]:
            bar(p, STEEL, (0, h+2, z), (0, low, z + d * 160), 31)
    if front:
        rack = Part("SteeringRack", "Ride", wheel_tag="fl", native_motion="steering_rack")
        bar(rack, ALLOY, (-332, h+4, z - 116), (332, h+4, z - 116), 18, 20)
        for s in (-1, 1):
            flex(rack, (s * 239, h+4, z - 116), (s * 332, h+4, z - 116), 25, 9)
            bar(p, GRAPH, (s * 205, h+4, z - 116), (s * 205, low, z - 160), 23)
    for s in [-1, 1]:
        tag = ("f" if front else "r") + ("l" if s > 0 else "r")
        top = mount(car, f, s)
        side = X * s
        box(p, GRAPH, (s * 336, low, z), 49, 53, 327, 8, 2)
        for d in (-1, 1):
            origin = V((s * 360, low, z + d * 160))
            joint = V((s * joint_x, low, z))
            link = connector("Wishbone" + str(d), tag, origin, joint)
            bar(link, ALLOY, origin, joint, 19, 12, 3)
            bar(link, STEEL, origin.lerp(joint, 0.1), origin.lerp(joint, 0.72), 21, 12, 3)
            pickup(link, origin, Z, 26)
            if d == 1:
                pickup(link, joint, Y, 26)
            post = V((s * 430, 465, z + d * 145))
            bar(p, GRAPH, origin, post, 24, 12)
            bar(p, GRAPH, post, top, 27, 12)
            if not front and not rally:
                arm = connector("Camber" + str(d), tag, post, V((s * joint_x, 465, z)))
                bar(arm, STEEL, post, (s * joint_x, 465, z), 12)
                pickup(arm, post, Z, 20)
        if rally:
            bar(p, STEEL, (s*336,low,z),top,19)
            bead(p,top-Y*22,Y,49,22,GOLD)
        # Uprights are local to the unsprung hub including mirrored corners.
        knuckle = Part("RSBearing" + tag, "Hub" + tag)
        bar(knuckle, CAST, (-94 * s, -80, 0), (-94 * s, 105, 0), 21)
        bar(knuckle, STEEL, (-94 * s, 20, 0), (-109 * s, 29, 0), 24)
        strut(tag, top, V((s * (joint_x-15), h+29, z)))
        if front:
            bar(knuckle, CAST, (-94 * s, 0, 0), (-94 * s, 4, -116), 15)
            inner = V((s * 332, h+4, z - 116))
            outer = V((s * joint_x, h+4, z - 116))
            tie = connector("TieRod", tag, inner, outer, steer_follows=True)
            bar(tie, BRIGHT, inner, outer, 9)
            bead(tie, inner.lerp(outer, 0.68), side, 13, 38, GOLD)
            pickup(tie, outer, Y, 17)
        if driven:
            inner = V((s * 131, h, z))
            outer = V((s * (joint_x+14), h, z))
            for a in [-1, 1]:
                role = "plunge_shaft_inner" if a < 0 else "plunge_shaft_outer"
                q = connector("CV" + str(a), tag, inner, outer, role)
                begin = inner if a < 0 else outer
                n = -side * a
                bar(q, ALLOY, begin, begin + n * 343, 16 if a < 0 else 13)
                bead(q, begin + n * 33, n, 36, 65, GRAPH)
                flex(q, begin + n * 45, begin + n * 119, 37, 8)
                for band in (51, 113):
                    bead(q, begin + n * band, n, 37, 5)
        if not front:
            anchor = V((s * 360, low, z + 160))
            hub = V((s * joint_x, low, z + 68))
            bar(knuckle, STEEL, (-94 * s, -80, 0), (-94 * s, -80, 68), 14, 12)
            toe = connector("ToeLink", tag, anchor, hub)
            bar(toe, GRAPH, anchor, hub, 10)
            pickup(toe, hub, Y, 16)


def inboard_damper(frame,tag,s,pivot,hub,front):
    # A front pushrod and a rear pullrod couple upright travel to the
    # horizontal dampers. Duplicate hardpoints on the moving pieces so the
    # same geometry is available in both the editor and the exported kit.
    tip = pivot+X*(112*s if front else -108*s)+Y*(0 if front else 51)
    eye = pivot+Y*(99 if front else -99)
    anchor = V((105*s,eye.y,eye.z))
    for d in (-1,1):
        bar(frame,STEEL,anchor,(s*219,270,eye.z+d*160),13)
    pickup(frame,anchor,Z,20)
    bar(frame,GRAPH,pivot-Z*93,pivot+Z*38,23,20)
    linkage = dict(lever_axis=meters(pivot),lever_joint=meters(tip),lever_hub=meters(hub))
    crank = connector("GRRocker",tag,pivot,tip,lever_part="arm",**linkage)
    for a,b in [(pivot,tip),(pivot,eye),(eye,tip)]: bar(crank,ALLOY,a,b,13)
    for pt in (pivot,tip,eye): pickup(crank,pt,Z,19)
    rod = connector("GRPush" if front else "GRPull",tag,tip,hub,lever_part="rod",**linkage)
    bar(rod,BRIGHT,tip,hub,9)
    bar(rod,GRAPH,tip.lerp(hub,.13),tip.lerp(hub,.88),12)
    bead(rod,tip.lerp(hub,.25),(tip-hub).normalized(),13,39,PAINT)
    strut(tag,anchor,eye,lever_part="damper",lever_eye=meters(eye),**linkage)


def wishbone_axle(p,f,car):
    # Only the dual motor chassis has a second set of front plunge shafts.
    front=f>0
    _,_,base,fw,rw,center,_,_=CARS[car]
    z=f*base
    width=fw if front else rw
    code="GR" if car=="apex-gt" else "VE" if car=="volt" else "CN" if car=="cinder" else "PV" if car=="pinnacle" else "TX"
    rack_y=center+4
    for d in (-1,1):
        box(p,GRAPH,(0,270,z+d*160),791,54,61,17,5)
    if front:
        rack=Part("SteeringRack","Ride",wheel_tag="fl",native_motion="steering_rack")
        bar(rack,ALLOY,(-353,rack_y,z-119),(353,rack_y,z-119),19)
        for s in (-1,1):
            flex(rack,(s*261,rack_y,z-119),(s*353,rack_y,z-119),26,8)
            bar(p,GRAPH,(s*211,rack_y,z-119),(s*211,270,z-160),20)
    if not front or car=="volt":
        diff=Part(code+("FrontDrive" if front else "FinalDrive"),"Ride",(0,center,z),motion="differential",sensor="gearbox")
        turn(diff,CAST,(0,center,z),X,[(-156,35),(-116,46),(-71,85),(58,86),(96,66),(156,38)],40)
        flange(diff,(62,center,z),X,79,12)
        for d in (-1,1):
            bar(p,STEEL,(0,center,z),(0,270,z+d*160),22)
    for s in (-1,1):
        tag=("f" if front else "r")+("l" if s>0 else "r")
        top=mount(car,f,s)
        side=X*s
        knuckle=Part(code+"Bearing"+tag,"Hub"+tag)
        bar(knuckle,CAST,(-94*s,270-center,0),(-94*s,471-center,0),19)
        bar(knuckle,STEEL,(-94*s,0,0),(-48*s,0,0),27)
        for d in (-1,1):
            a=V((s*380,270,z+d*160))
            b=V((s*442,470,z+d*121))
            bar(p,GRAPH,a,b,22)
            bar(p,GRAPH,b,top,19)
            for name,start,y,r in [("Lower",a,270,17),("Upper",b,470,14)]:
                end=V((s*(width-94),y,z))
                if car=="cinder" and not front:
                    # Independent rear links have separate upright pickups.
                    end+=Z*d*(54 if name=="Lower" else 45)
                    bar(knuckle,CAST,(-94*s,y-center,0),(-94*s,y-center,end.z-z),13)
                arm=connector(name+str(d),tag,start,end)
                bar(arm,ALLOY,start,end,r)
                bar(arm,GRAPH,start.lerp(end,.13),start.lerp(end,.73),r+2)
                pickup(arm,start,Z,22)
                if d==1:pickup(arm,end,Y,19)
        if car=="apex-gt":
            if not front:
                bar(knuckle,CAST,(-94*s,470-center,0),(-94*s,470-center,82),15)
            inboard_damper(p,tag,s,top,V((s*(width-94),270 if front else 470,top.z)),front)
        else:
            strut(tag,top,V((s*(width-94),center-8,z)))
        if front:
            bar(knuckle,CAST,(-94*s,0,0),(-94*s,4,-119),15)
            a,b=V((s*353,rack_y,z-119)),V((s*(width-94),rack_y,z-119))
            link=connector("TieRod",tag,a,b,steer_follows=True)
            bar(link,BRIGHT,a,b,10)
            bead(link,a.lerp(b,.68),side,14,39,GOLD)
            pickup(link,b,Y,16)
        if not front or car=="volt":
            if car=="cinder":
                # Fifth link controls rear toe, alongside the two upper and two lower links.
                a=V((s*380,270,z-160))
                b=V((s*(width-94),center,z-118))
                bar(knuckle,CAST,(-94*s,0,0),(-94*s,0,-118),14)
                toe=connector("ToeLink",tag,a,b)
                bar(toe,ALLOY,a,b,12)
                for at in (a,b):pickup(toe,at,Y,16)
            a,b=V((s*144,center,z)),V((s*(width-67),center,z))
            for d in (-1,1):
                role="plunge_shaft_inner" if d<0 else "plunge_shaft_outer"
                q=connector("CV"+str(d),tag,a,b,role)
                at=a if d<0 else b
                n=-side*d
                bar(q,ALLOY,at,at+n*407,16 if d<0 else 13)
                bead(q,at+n*30,n,36,68,GRAPH)
                flex(q,at+n*42,at+n*116,37,8)
                for h in (47,112):
                    bead(q,at+n*h,n,37,5)


def volt_skateboard(p, platform):
    # Recessed liquid plate between the rails. Busbars rise over each end crossmember.
    tray=Part("VEColdPlate","Frame",sensor="motor",explosion=[0,-.139,0])
    box(tray,CAST,(0,196,0),1138,54,1844,23,6)
    for k in range(13):
        box(tray,ALLOY,(80*(k-6),221,0),52,7,1667,3,1)
    cover=Part("VEUnderlid","Frame",cutawayOpacity=.11,explosion=[0,.265,0])
    box(cover,GRAPH,(0,334,0),1106,19,1807,9,3)
    for k in range(-4,5):
        box(cover,STEEL,(0,346,k*186),1041,9,17,4,1)
    for i in range(6):
        z=284*(i-2.5)
        for side in (-1,1):
            cells=Part("VEModule"+str(i)+str(side),"Frame",explosion=[.153*side,.093,.055*(i-2.5)])
            box(cells,DARK,(side*278,271,z),492,92,269,20,5)
            for k in range(12):
                x=(57+40*k)*side
                box(cells,STEEL,(x,305,z),37,35,244,10,3)
                for d in (-1,1):bead(cells,(x,323,z+d*88),Y,7,4,GOLD)
            for d in (-1,1):
                box(cells,BRONZE,(side*278,326,z+d*88),468,4,21,2,1)
    for side in (-1,1):
        box(platform,STEEL,(side*586,256,0),74,169,1914,21,4)
        wire(platform,BLUED,[(side*540,225,-875),(side*530,309,-874),(side*530,317,873),(side*539,224,878)],9)
        for z in range(-900,901,150):
            screw(platform,(side*585,340,z),Y,6)
        for sign in (-1,1):
            bar(p,STEEL,(side*584,247,846*sign),(side*380,270,1230*sign),33)
            bar(p,GRAPH,(side*586,245,896*sign),(side*654,727,1390*sign),21)
    for sign in (-1,1):
        c=V((0,470,sign*1460))
        motor=Part("VEDriveUnit"+str(sign),"Ride",sensor="motor",explosion=[0,.134,.09*sign])
        turn(motor,CAST,c,X,[(-192,61),(-174,91),(-150,105),(150,105),(174,91),(192,61)])
        for k in range(-6,7):loop(motor,ALLOY,c+X*(k*23),X,111,103,7,22)
        box(motor,GRAPH,c+Y*124,323,57,195,14,4)
        box(motor,PAINT,c+Y*151,320,19,187,8,2)
        for side in (-1,1):
            box(motor,CAST,(side*99,408,sign*1424),57,94,105,14,4)
            wire(platform,RED,[(side*11,293,sign*825),(side*11,317,sign*1045),
                 (side*22,545,sign*1215),(side*42,591,sign*1380)],11)
            bar(p,GRAPH,(side*380,270,sign*1230),c+X*side*146,20)


def running_gear(car):
    p = Part("Towers", "Ride")
    platform = Part("Spaceframe", "Frame", explosion=[0, -0.076, 0])
    if car=="apex-gt":
        for z,h in ((136,1102),(-603,1093)):
            bar(platform,STEEL,(-458,h,z),(458,h,z),21)
        box(p,CAST,(0,340,-1492),326,192,321,42,8)
        box(p,GRAPH,(0,340,-1328),180,115,157,24,5)
    if car=="stratos":
        for z in (136,-667):
            bar(platform,STEEL,(-455,1104,z),(455,1104,z),22)
        box(p,CAST,(0,340,-1492),326,192,321,42,8)
        box(p,GRAPH,(0,340,-1328),180,115,157,24,5)
    if car=="volt":
        volt_skateboard(p,platform)
    if car=="cinder":
        shaft=Part("CNProp","Ride",(0,370,0),motion="gearshaft",gear_shaft_index=1,sensor="gearbox")
        bar(shaft,STEEL,(0,370,-1345),(0,370,814),39,24)
        for z in (-1333,798):
            loop(shaft,CAST,(0,370,z),Z,64,35,32)
            flange(shaft,(0,370,z),Z,52,8)
            bar(shaft,BRIGHT,(-44,370,z),(44,370,z),18)
        bar(p,GRAPH,(0,370,799),(0,370,1420),77,24)
        for z in (12,-737):
            bar(platform,STEEL,(-562,1264,z),(562,1264,z),20)
    if car=="kerbside":
        shaft = Part("KTProp", "Ride", (0,380,0),motion="gearshaft",gear_shaft_index=1,sensor="gearbox")
        bar(shaft,GRAPH,(0,380,-1156),(0,380,1156),31,24)
        for side in (-1,1):
            bead(shaft,(0,380,side*1148),Z,51,60,STEEL)
            flange(shaft,(0,380,side*1123),Z,42,8)
            flex(shaft,(0,380,side*1010),(0,380,side*1109),42,7)
        turn(shaft,CAST,(0,380,0),Z,[(-138,44),(-110,81),(105,81),(138,44)])
        flange(shaft,(0,380,97),Z,69,12)
        for z in [240,-779]:
            bar(platform,BRAKE,(-534,1475,z),(534,1475,z),23)
    for f in (-1, 1):
        bracket = -Z*90 if car=="apex-gt" else V((0,0,0))
        center = mount(car, f, 1) + bracket
        if car in ("nord","kerbside","stratos"):
            strut_axle(p,f,car)
        elif car in ("pinnacle","tempest","cinder","volt","apex-gt"):
            wishbone_axle(p,f,car)
        for s in (-1, 1):
            top = mount(car, f, s) + bracket
            bead(p, top, Y, 68, 31, GRAPH)
            bead(p, top + Y * 18, Y, 59, 9, ALLOY)
            bead(p, top + Y * 25, Y, 29, 13, PAINT)
            bead(p, top + Y * 35, Y, 14, 10, STEEL)
            flange(p, top + Y * 23, Y, 46, 6)
            stub = top - X * s * 74
            for d in (-1, 1):
                bar(p, STEEL, top + Z * d * 37, stub, 9)
                if car not in ("nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"):
                    foot = V((s * (360 if car == "veloce" else 347), 265, top.z + d * 145))
                    bar(p, GRAPH, top - X * s * 22, foot, 19, 12)
                    pickup(p, foot, Z, 19)
                    if car == "veloce":
                        bar(p, GRAPH, foot, (s * 355, 455, top.z + d * 120), 16, 12)
            for tier in range(3):
                bottle = Part(
                    "Reservoir" + str(f) + str(s) + "T" + str(tier),
                    "Ride",
                    componentCategory="dampers",
                    shop_tier=tier,
                    sensor="damperF" if f > 0 else "damperR",
                    explosion=[-0.11 * s, 0.07, 0],
                )
                if tier < 2:
                    bead(bottle, top + Y * 43, Y, 12 + 5 * tier, 8, STEEL if not tier else GOLD)
                    if tier:
                        flange(bottle, top + Y * 47, Y, 13, 6)
                    continue
                t = top - X * s * 99 - Z * 49
                wire(bottle, HOSE, [top + Y * 29, top + Y * 55 - Z * 20, t + Y * 56, t + Y * 27], 5)
                turn(
                    bottle,
                    [STEEL, BLUED, GOLD][tier],
                    t,
                    Y,
                    [
                        (-85 - 22 * tier, 17),
                        (-76 - 22 * tier, 22 + 3 * tier),
                        (16, 22 + 3 * tier),
                        (22, 18),
                        (22, 9),
                        (31, 9),
                    ],
                    24,
                )
                bead(bottle, t + Y * 17, Y, 24 + 3 * tier, 7, GRAPH)
                bead(bottle, t - Y * 17, Y, 24 + 3 * tier, 13, RUBBER)
                bar(bottle, ALLOY, t - Y * 17, top - Y * 10, 8)
                if tier > 0:
                    bead(bottle, t - Y * 54, Y, 24 + 3 * tier, 6, PAINT)
        bar(p, GRAPH, (-center.x + 54, center.y, center.z), (center.x - 54, center.y, center.z), 17, 20)
        for s in (-1, 1):
            bead(p, (s * (center.x - 85), center.y, center.z), X, 21, 42, PAINT)
        if car in ("nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"):
            wire(
                platform,
                STEEL,
                [
                    (-560, 209, f * 996),
                    (-380, 229, f * 1200),
                    (-335, 256, f * 1520),
                    (335, 256, f * 1520),
                    (380, 229, f * 1200),
                    (560, 209, f * 996),
                ],
                29,
            )
            box(platform, GRAPH, (0, 176, f * 838), 1154, 57, 79, 18, 5)
    if car=="volt":return
    for s in (-1, 1):
        wire(
            platform,
            PAINT,
            [(s * 370, 279, -1149), (s * 568, 227, -856), (s * 568, 227, 855), (s * 370, 279, 1149)],
            23,
            14,
        )
        bar(platform, STEEL, (s * 562, 233, -826), (-s * 562, 233, 826), 22)
        for z in range(-801, 802, 200):
            plate = V((s * 568, 235, z))
            box(platform, GRAPH, plate, 82, 36, 52, 10, 3)
            for d in (-1, 1):
                screw(platform, plate + Y * 19 + X * d * 29, Y, 5)
        if car in ("nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"):
            box(platform, GRAPH, (s * 326, 168, 0), 612, 47, 1813, 21, 6)
            box(platform, STEEL, (s * 589, 206, 0), 77, 103, 1816, 22, 5)
            for x in range(80, 490, 82):
                box(platform, STEEL, (x * s, 192, 0), 27, 18, 1547, 7, 3)
            if car=="cinder":
                wire(platform,STEEL,[(s*652,214,686),(s*680,847,749),(s*554,1264,19),
                     (s*564,1264,-732),(s*657,807,-737),(s*657,214,-737)],23,14)
                bar(platform,STEEL,(s*564,1264,-732),(-s*626,834,-1567),18)
                bar(platform,STEEL,(s*564,1264,-732),(s*614,841,-1711),19)
                for f in (-1,1):
                    box(platform,STEEL,(s*620,246,712*f),162,55,168,12,4)
                    bar(platform,GRAPH,(s*598,218,824*f),(s*374,273,1260*f),31)
                bar(platform,STEEL,(s*615,816,-1624),mount(car,-1,s),22)
                continue
            if car=="apex-gt":
                wire(platform,STEEL,[(s*594,194,548),(s*586,663,548),(s*458,1102,136),
                     (s*458,1093,-603),(s*584,206,-715)],23,16)
                bar(platform,STEEL,(s*458,1093,-603),(-s*566,245,-705),19)
                bar(platform,STEEL,(s*584,202,-718),(s*586,651,542),20)
                for f in (-1,1):
                    bar(platform,PAINT,(s*588,403,589*f),mount(car,f,s),19)
                    bar(platform,GRAPH,(s*565,206,670*f),(s*336,260,1080*f),31)
                continue
            if car=="stratos":
                wire(platform,STEEL,[(s*523,184,534),(s*534,623,534),(s*513,806,470),
                     (s*455,1104,136),(s*449,1104,-667),(s*545,183,-682)],23,16)
                bar(platform,STEEL,(s*451,1018,-667),(-s*490,481,-682),20)
                bar(platform,STEEL,(s*526,206,-649),(s*529,586,534),21)
                for f in (-1,1):
                    bar(platform,PAINT,(s*535,382,595*f),mount(car,f,s),19)
                    bar(platform,GRAPH,(s*511,210,670*f),(s*336,260,1080*f),31)
                continue
            if car=="kerbside":
                wire(platform,BRAKE,[(s*645,273,796),(s*659,1001,850),(s*534,1475,240),
                     (s*534,1475,-779),(s*653,972,-781),(s*653,271,-781)],23,14)
                bar(platform,BRAKE,(s*577,1324,-781),(-s*644,522,-781),21)
                bar(platform,BRAKE,(s*534,1475,-779),mount(car,-1,s),20)
                for f in (-1,1):
                    box(platform,STEEL,(s*620,262,793*f),137,49,153,13,5)
                    bar(platform,STEEL,(s*610,233,798*f),(s*336,300,1070*f),31)
                continue
            if car=="pinnacle":
                # Low carbon cell with braced subframes; no tall sedan roll hoop.
                wire(platform,GRAPH,[(s*551,228,820),(s*534,568,606),(s*401,956,0),
                     (s*385,977,-489),(s*407,892,-661),(s*554,256,-927)],24,12)
                bar(platform,STEEL,(s*407,892,-661),(-s*533,240,-886),17)
                box(platform,GRAPH,(s*533,324,-108),107,189,1551,34,7)
                for f in (-1,1):
                    bar(platform,PAINT,(s*527,377,846*f),mount(car,f,s),19)
                    bar(platform,GRAPH,(s*531,252,798*f),(s*374,273,1150*f),32)
                continue
            wire(
                platform,
                GRAPH,
                [
                    (s * 549, 227, 825),
                    (s * 549, 875, 564),
                    (s * 549, 1140, 99),
                    (s * 549, 1140, -599),
                    (s * 549, 681, -964),
                    (s * 549, 244, -1100),
                ],
                29,
                14,
            )
            bar(platform, STEEL, (s * 549, 1140, -599), (-s * 549, 248, -774), 22)
            bar(platform, STEEL, (s * 549, 1140, -599), (s * 549, 216, -636), 24)
    if car=="pinnacle":
        for z,h,w in [(0,956,401),(-489,977,385)]:
            bar(platform,GRAPH,(-w,h,z),(w,h,z),21)
        box(platform,GRAPH,(0,315,-108),194,158,1560,33,6)
    elif car in ("nord","tempest"):
        for z in [99, -599]:
            bar(platform, GRAPH, (-549, 1140, z), (549, 1140, z), 29)


def wing_sample(car, tier, track):
    aero = Part("Wing" + str(tier), "Wing", componentCategory="aero", package_tier=tier)
    if car == "volt":
        box(aero,GRAPH,(0,145,0),1420,62,317+tier*23,31,22)
        box(aero,RED,(0,132,-159-tier*11.5),592,13,9,6,2)
        for x in (-565,565):
            box(aero,STEEL,(x,108,58),87,26,129,9,4)
            if tier:box(aero,PAINT,(x,179,-47),49,18*tier,183,6,3)
        return
    if car == "cinder":
        from cinder_coachwork import ducktail

        lip = [[(x, y + 145, z + 108) for x,y,z in row] for row in ducktail(tier, 10)]
        grid("Adjustable ducktail", aero, GRAPH, lip, True, cap=True)
        bar(aero, STEEL, (-668,145,108), (668,145,108), 16, 16)
        box(aero, GRAPH, (0,113,47), 1444,41,147,14,6)
        for x in (-620,-275,275,620):
            box(aero, ALLOY, (x,130,108), 40,51,46,6,2)
            screw(aero, (x,132,132), Z, 7)
        return
    h = {"aurora": 381, "veloce": 274, "nord": 336, "kerbside":303,"apex-gt":392,"stratos":403, "tempest": 399, "pinnacle": 373}[car]
    length = 983 if car=="apex-gt" else 787 if car=="stratos" else 942 if car=="pinnacle" else 1021 if car == "tempest" else track * 0.96
    for line in range(2 if tier >= 2 else 1):
        rows = []
        for j in range(25):
            k = -1 + j / 12
            section = []
            for point in range(32):
                t = 0.5 + 0.5 * cos(point * pi / 16)
                # Rounded leading edge and low-pressure face underneath.
                thick = (12 if not line else 7) * sin(point * pi / 16) * (0.59 + t * 0.53)
                chord = 234 + 12 * tier if not line else 107
                section.append(
                    (
                        length * k,
                        h
                        + thick
                        - 24 * sin(t * pi)
                        + 16 * k * k
                        + (1 - t) * (20 + tier * 11)
                        + line * 64,
                        chord * (t - 0.5) - line * 173,
                    )
                )
            rows.append(section)
        grid("Foil", aero, GRAPH, rows, True, cap=True)
    for s in (-1, 1):
        box(aero, PAINT, (length * s, h + 38, -32), 311 + 38 * tier, 117 + 25 * tier, 14, 29, 4, Z, Y)
        mark(
            aero,
            "GT-R" if car=="apex-gt" else "S R" if car=="stratos" else "A P E X",
            (length * s + s * 7.5, h + 58, -25),
            -Z * s,
            Y,
            41,
            DARK if car == "nord" else WHITE,
        )
        a = (538 if car=="apex-gt" else 525 if car=="stratos" else length * 0.52) * s
        for z0 in [-56, 56]:
            bar(aero, STEEL, (a, 94, z0 + 58), (a, h - 23, z0), 14, 10)
            box(aero, GRAPH, (a, h - 32, z0), 42, 24, 49, 5, 2)
            screw(aero, (a + s * 21, h - 32, z0), X * s, 6)
        box(aero, ALLOY, (a, 90, 58), 63, 12, 174, 6, 2)
        for z0 in (-11, 126):
            screw(aero, (a, 96, z0), Y, 7)
        for z0 in (-75, 80):
            screw(aero, (length * s + 7 * s, h + 5, z0), X * s, 6)
def samples(car):
    # Package showroom samples. The fitted car keeps its homologated exterior.
    r = CARS[car][5]
    track = CARS[car][3]
    for tier in range(4):
        tint = (STEEL, PAINT, BRIGHT, GOLD)[tier]
        tire = Part("Compound" + str(tier), "Tyre", componentCategory="tyres", package_tier=tier)
        c = V((0, r, 0))
        w = {"aurora": 114, "nord": 122,"kerbside":118,"apex-gt":119,"stratos":103,"volt":129,"cinder":129, "veloce": 132, "tempest": 138, "pinnacle": 123}[car] + tier * 3
        profile = [
            (-w + 26, r - 99),
            (-w + 6, r - 91),
            (-w, r - 67),
            (-w, r - 39),
            (-w + 6, r - 19),
            (-w + 14, r - 5),
            (-w + 24, r - 1),
        ]
        for k in range(4 - tier):
            center = (k - (3 - tier) * 0.5) * 39
            profile.extend(
                [
                    (center - 6, r),
                    (center - 4, r - 2),
                    (center - 3, r - 8),
                    (center + 3, r - 8),
                    (center + 4, r - 2),
                    (center + 6, r),
                ]
            )
        profile.extend([(-x, y) for x, y in reversed(profile[:7])])
        profile.extend([(w - 26, r - 33), (-w + 26, r - 33)])
        turn(tire, RUBBER, c, X, profile, 88, True)
        for s in (-1, 1):
            loop(tire, GRAPH, c + X * s * (w - 0.2), X, r - 40, r - 48, 2, 88)
            loop(tire, tint, c + X * s * (w + 0.7), X, r - 61, r - 64, 1, 88)
            loop(tire, STEEL, c + X * s * (w - 15), X, r - 79, r - 96, 14, 88)
            for letter, label in enumerate(["GT-R" if car=="apex-gt" else "V8" if car=="cinder" else "EV" if car=="volt" else "SR" if car=="stratos" else "APEX", "RS", "GT", "PRO"]):
                a = tau * letter / 4
                n = Y * cos(a) + Z * sin(a)
                mark(
                    tire,
                    label,
                    c + X * s * (w + 0.4) + n * (r - 53),
                    n.cross(X * s),
                    n,
                    22,
                    WHITE if not letter % 2 else tint,
                )
            for i in range(68):
                a = tau * i / 68
                n = Y * cos(a) + Z * sin(a)
                box(
                    tire,
                    GRAPH,
                    c + n * (r - 24) + X * s * (w - 6),
                    6,
                    17,
                    3,
                    1,
                    0.6,
                    n.cross(X),
                    n * 0.89 + X * s * 0.456,
                )
        for i in range(42 if tier < 3 else 0):
            a = tau * i / 42
            n = Y * cos(a) + Z * sin(a)
            for s in (-1, 1):
                u = n.cross(X)
                point = c + n * (r - 0.2) + X * s * (w - 52)
                box(
                    tire,
                    DARK,
                    point,
                    49,
                    5,
                    1.3,
                    1,
                    0.4,
                    X * 0.936 + u * s * 0.352,
                    u * 0.936 - X * s * 0.352,
                )
        wing_sample(car, tier, track)

        # Engine upgrade electronics, mounted on the existing valve cover.
        if tier:
            p = motor(
                "PowerUnit" + str(tier),
                "engine",
                sensor="inverter" if car=="volt" else "oil",
                package_tier=tier,
                cutawayOpacity=0.15,
                explosion=[0.112, 0.16, -0.035],
            )
            c = V({"nord": (0, 727, -285), "apex-gt":(0,710,-246),"stratos":(0,574,-232),"kerbside":(0,566,-165),"volt":(0,560,-338),"cinder":(0,708,-246), "aurora": (-30, 802, -413), "veloce": (0, 641, -345), "tempest": (0,615,-311), "pinnacle": (0,626,-370)}[car])
            box(p, GRAPH, c, 128, 65, 41, 9, 3)
            for s in (-1, 1):
                screw(p, c + X * s * 53 - Z * 21, -Z, 5)
                for i in range(tier):
                    bar(
                        p,
                        tint,
                        c + X * s * 25 + Y * (i - 1) * 11 - Z * 23,
                        c + X * s * 40 + Y * (i - 1) * 11 - Z * 23,
                        2,
                    )
                wire(
                    p,
                    HOSE,
                    [
                        c + X * s * 40,
                        c + X * s * 74,
                        c + X * s * 87 - Y * 22,
                        c + X * s * 86 - Y * 57 + Z * 34,
                    ],
                    6,
                )
            mark(p, str(tier), c - Z * 21, -X, Y, 39, PAINT)
        for axle, radius in zip("FR", CARS[car][-2:]):
            p = Part(
                "Retainer" + axle + str(tier),
                "Clamp" + axle,
                componentCategory="brakes",
                package_tier=tier,
                cutawayOpacity=0.18,
                explosion=[0, 0.03, -0.138],
            )
            for s in [-1, 1]:
                screw(p, (s * 42, 0, -radius - 24), -Z, 5, tint)
                box(p, tint, (s * 42, 0, -radius - 20), 11, 82 if axle == "F" else 71, 8, 3, 1)
            for h0 in range(tier + 1):
                box(p, tint, (0, (h0 - tier / 2) * 14, -radius - 25), 85, 7, 5, 3, 1)


def upgrade_parts(car):
    # Swappable skirts follow each wrist pin. Their pivots stay in local
    # piston coordinates, including the angled banks.
    if car in ("aurora","volt"):
        return
    radius = 43 if car=="apex-gt" else 51.75 if car=="cinder" else 49.67 if car=="stratos" else 42.5
    for tier in (1, 2):
        band = Part("OilControl" + str(tier), "Piston", componentCategory="internals", shop_tier=tier)
        for s in (-1, 1):
            bead(band, (0, 0, s * (radius-.5)), Z, 9 if tier == 1 else 11, 3, BRIGHT if tier == 1 else GOLD)
            screw(band, (0, 0, s * (radius+.5)), Z * s, 5, GRAPH)
        loop(band, STEEL if tier == 1 else GOLD, (0, -15, 0), Y, radius-.1, radius-3.5, 4 if tier == 1 else 11)
        ring = Part("SyncCone" + str(tier), "DriveCone", componentCategory="transmission", shop_tier=tier)
        for side in (-1, 1):
            loop(ring, BRIGHT if tier == 1 else GOLD, (0, 0, side * 11), Z, 20, 16, 2)
            if tier == 2:
                flange(ring, (0, 0, side * 11), Z * side, 18, 8, BRONZE)


def save_source(car, out):
    """Open on a complete corner. Other fixtures use the same local datum."""
    view_layer = bpy.context.view_layer
    for obj in bpy.context.scene.objects:
        spare = obj.get("shop_tier", 0) > 0 or obj.get("package_tier", 0) > 0
        hidden = spare or obj.get("revealAt") == "working"
        obj.hide_set(hidden)
        obj.hide_render = hidden or obj.get("bench_slot") not in {"ClampF", "RotorF"}
    for group in view_layer.layer_collection.children:
        group.hide_viewport = group.name not in {"ClampF", "RotorF"}
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.overlay.show_overlays = False
            space.shading.color_type = "MATERIAL"
            space.shading.show_cavity = True
            space.shading.cavity_type = "WORLD"
            region = space.region_3d
            region.view_distance = 0.84
            region.view_location = V((0, 0, 0))
            region.view_rotation = V((-1, -0.5, -0.28)).to_track_quat("-Z", "Y")
    out.mkdir(exist_ok=True, parents=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(out / (car + "-workshop.blend")), compress=True)


def export(car, out):
    global parts, materials
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    materials = []
    for i, (name, colour, metal, rough) in enumerate(PALETTE):
        if i == RED and car=="volt":colour="ff7721"
        if i == PAINT:
            colour = CARS[car][0]
        if i == BRAKE:
            colour = CARS[car][1]
        m = bpy.data.materials.new("Bench " + name)
        m.diffuse_color = [(n / 255) ** 2.2 for n in bytes.fromhex(colour)] + [1.0]
        m.metallic = metal
        m.roughness = rough
        shader = m.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = m.diffuse_color
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = rough
        m.use_backface_culling = True
        materials.append(m)
    brakes(car)
    engine(car)
    gearbox(car)
    running_gear(car)
    upgrade_parts(car)
    samples(car)
    assert len({p.name for p in parts}) == len(parts)
    for p in parts:
        p.finish()
    bpy.context.view_layer.update()
    scales = bind_baked_materials(
        bpy.data.materials,
        ROOT / "art/vehicles/aurora/textures",
        {"Bench Cast aluminium": ("cast_metal", 7, 0.27), "Bench EPDM": ("dashboard_polymer", 11, 0.22)},
    )
    project_material_uvs(list(bpy.context.scene.objects), scales)
    target = ROOT / "games/apex-grand-prix-godot/assets/assemblies" / car / "bench-detail.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(target),
        export_format="GLB",
        export_extras=True,
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
        export_apply=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    if out:
        save_source(car, out)
    print("KIT", car, len(parts), sum(p.pieces for p in parts), target.stat().st_size, flush=True)


if __name__ == "__main__":
    opts = argparse.ArgumentParser()
    opts.add_argument("--out", type=Path)
    opts.add_argument("--car", choices=CARS)
    args = opts.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])
    for car_id in [args.car] if args.car else CARS:
        export(car_id, args.out)
