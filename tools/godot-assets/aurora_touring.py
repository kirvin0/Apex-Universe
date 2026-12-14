"""Touring S1 design 01. Work on the editable Aurora source, in game metres.

The four corners stay in the authored suspension rig. Geometry is built once
in Blender, not in the frame loop. The staged GLB exporter handles LODs.
"""

import argparse
import sys
from math import cos, pi, sin, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from aurora_body import rounded_bumper_loop
from vehicle_geometry import VehicleGeometry

G = VehicleGeometry()
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
SIDES = (-1, 1)
MATERIALS = {
    "base": "exterior_paint",
    "white": "Warm white livery",
    "black": "Satin graphite trim",
    "rubber": "EPDM window seals",
    "metal": "Brushed aluminium",
    "alloy": "Machined metal",
    "cast": "Cast iron",
    "gold": "Zinc plated fasteners",
    "red": "Caliper ceramic red",
    "light": "Warm white LED",
    "stop": "Ruby LED guide",
    "amber": "Amber indicator",
    "leather": "Aurora cabin leather",
    "orange": "Harness orange",
    "stitch": "Aurora blue stitching",
    "blue": "Aurora cabin blue fascia",
    "dark": "Tyre grooves",
    "tyre": "Tyre rubber",
}


def game(p):
    return Vector((p[0], -p[2], p[1]))


def part(name, parent, material, positions, faces, *, smooth=False, bevel=0, sheet=False):
    """One indexed cage per physical part. Keep the parent pivot in place."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([game(p) for p in positions], [], faces)
    mesh.update()
    if not sheet:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bm.calc_volume(signed=True) < 0:
            bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
    if smooth:
        for polygon in mesh.polygons:
            polygon.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    origin = sum((v.co for v in mesh.vertices), Vector()) / len(mesh.vertices)
    for vertex in mesh.vertices:
        vertex.co -= origin
    mesh.update()
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_parent_inverse = parent.matrix_world.inverted()
    obj.location = origin
    mesh.materials.append(bpy.data.materials[MATERIALS[material]])
    obj["source_name"] = name
    obj["qa_role"] = "surface" if sheet else "solid"
    obj["qa_open_surface"] = sheet
    obj["source_visible"] = True
    obj["source_cast_shadow"] = True
    if bevel:
        radius = obj.modifiers.new("Pressed edge", "BEVEL")
        radius.width = bevel
        radius.segments = 2
        radius.limit_method = "ANGLE"
        radius.angle_limit = 0.60
        radius.harden_normals = True
        weight = obj.modifiers.new("Weighted faces", "WEIGHTED_NORMAL")
        weight.keep_sharp = True
    return obj


def loft(name, parent, material, loops, *, closed=False, sharp=(), **kw):
    """Sweep rings. Closed sections have an actual opening (no hidden caps)."""
    n, m = len(loops[0]), len(loops)
    faces = []
    for j in range(m if closed else m - 1):
        a, b = j * n, ((j + 1) % m) * n
        for i in range(n):
            k = (i + 1) % n
            faces.append((a + i, a + k, b + k, b + i))
    if not closed:
        faces += [tuple(reversed(range(n))), tuple(range((m - 1) * n, m * n))]
    obj = part(name, parent, material, [p for row in loops for p in row], faces, **kw)
    if sharp:
        for edge in obj.data.edges:
            i, j = edge.vertices
            if i // n == j // n and i // n in sharp:
                edge.use_edge_sharp = True
        obj.data.update()
    return obj


def basis(axis):
    d = Vector(axis).normalized()
    u = d.cross(Y if abs(d.y) < 0.9 else Z).normalized()
    return d, u, d.cross(u)


def turn(name, parent, mat, origin, axis, rings, sides=16, hollow=False, sharp=None):
    """Turned profiles specified by axial distance and radius."""
    d, u, v = basis(axis)
    radial = [cos(i * tau / sides) * u + sin(i * tau / sides) * v for i in range(sides)]
    loops = [[Vector(origin) + d * h + r * q for q in radial] for h, r in rings]
    if sharp is None:
        sharp = (0, len(rings) - 1) if not hollow else range(len(rings))
    return loft(name, parent, mat, loops, closed=hollow, smooth=sides > 8, sharp=sharp)


def bolt(name, parent, mat, p, axis, radius=0.006, height=0.004, sides=6):
    return turn(name, parent, mat, p, axis, [(-0.001, radius), (height, radius)], sides)


def pin(name, parent, p, axis, r=0.007):
    bolt(name + " washer", parent, "alloy", p, axis, r * 1.35, r * 0.28, 12)
    bolt(name + " head", parent, "cast", Vector(p) + Vector(axis) * r * 0.23, axis, r * 0.78, r * 0.52)


def block(name, parent, mat, p, dims, bevel=0):
    x, y, z = (s * 0.5 for s in dims)
    return loft(
        name,
        parent,
        mat,
        [
            [Vector(p) + Vector((u * x, v * y, w * z)) for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
            for w in SIDES
        ],
        bevel=bevel,
        smooth=bool(bevel),
    )


def skin(name, parent, mat, surface, nu, nv, outside):
    points = [Vector(surface(i / nu, j / nv)) for j in range(nv + 1) for i in range(nu + 1)]
    faces = []
    for j in range(nv):
        for i in range(nu):
            k = i + j * (nu + 1)
            face = (k, k + 1, k + nu + 2, k + nu + 1)
            faces.append(face)
    if (points[1] - points[0]).cross(points[nu + 1] - points[0]).dot(outside) < 0:
        faces = [f[::-1] for f in faces]
    return part(name, parent, mat, points, faces, smooth=True, sheet=True)


def discard(*prefixes):
    for obj in list(bpy.data.objects["Aurora_S1"].children_recursive):
        if obj.name.startswith(prefixes):
            if obj.children:
                raise ValueError("Refusing to remove anchor " + obj.name)
            bpy.data.objects.remove(obj, do_unlink=True)


def band(name, parent, mat, p, axis, radius, width, n=16, wall=0.003):
    return turn(
        name,
        parent,
        mat,
        p,
        axis,
        [(-width / 2, radius), (width / 2, radius), (width / 2, radius - wall), (-width / 2, radius - wall)],
        n,
        True,
    )


def wheel_set():
    # The original tread was hundreds of separate capped spline tubes. Use
    # a continuous mould with real groove floors and light shoulder siping.
    discard(
        "Directional tread sipe",
        "Circumferential tread channel",
        "S1 radial tyre",
        "Forged split spoke",
        "Machined wheel rim lip",
        "Inner wheel barrel",
        "Center cap",
        "Wheel lug",
        "Tyre sidewall",
        "Forged wheel hub",
        "Ventilated brake rotor edge",
    )
    for tag in ("fl", "fr", "rl", "rr"):
        spin = bpy.data.objects["wheel_spin_" + tag]
        hub = Vector(G.wheel_center(tag))
        side = 1 if tag.endswith("l") else -1
        axis = side * X
        profile = [(-0.116, 0.245), (-0.129, 0.279), (-0.126, 0.305), (-0.109, 0.325), (-0.085, 0.33)]
        for pos in (-0.059, 0, 0.059):
            profile.extend(
                [(pos - 0.004, 0.33), (pos - 0.003, 0.324), (pos + 0.003, 0.324), (pos + 0.004, 0.33)]
            )
        profile.extend(
            [
                (0.085, 0.33),
                (0.109, 0.325),
                (0.126, 0.305),
                (0.129, 0.279),
                (0.116, 0.245),
                (0.113, 0.241),
                (-0.113, 0.241),
            ]
        )
        tyre = turn("S1 radial tyre " + tag, spin, "tyre", hub, axis, profile, 80, True, sharp=range(5, 17))
        tyre["qa_role"] = "tyre_shell"
        for sign in SIDES:
            vertices, faces = [], []
            for j in range(52):
                a = tau * j / 52
                start = len(vertices)
                for dx, r, drift in [
                    (0.066, 0.3304, 0),
                    (0.085, 0.3304, 0.016),
                    (0.109, 0.3254, 0.039),
                    (0.12, 0.3125, 0.044),
                ]:
                    for offset in (-0.005, 0.005):
                        q = a + sign * (drift + offset)
                        vertices.append(hub + sign * dx * axis + r * (cos(q) * Y + sin(q) * Z))
                for i in range(start, start + 6, 2):
                    face = (i, i + 1, i + 3, i + 2)
                    faces.append(face if side > 0 else face[::-1])
            part("Shoulder sipes " + tag, spin, "dark", vertices, faces, sheet=True)
        turn(
            "Flow formed rim " + tag,
            spin,
            "metal",
            hub,
            axis,
            [
                (-0.117, 0.25),
                (0.117, 0.25),
                (0.122, 0.246),
                (0.122, 0.236),
                (0.111, 0.232),
                (0.101, 0.231),
                (0.095, 0.226),
                (0.09, 0.226),
                (0.09, 0.234),
                (-0.115, 0.234),
            ],
            48,
            True,
            sharp=(0, 1, 3, 7, 8, 9),
        )
        # Seven Y branches. A bevelled octagonal profile holds a bright edge
        # along each tapered, dished spoke without a subdivision modifier.
        for j in range(7):
            a = tau * j / 7
            for sign in SIDES:
                loops = []
                for radius, depth, width, bend in [
                    (0.059, 0.098, 0.014, 0.014),
                    (0.112, 0.111, 0.011, 0.029),
                    (0.168, 0.118, 0.0085, 0.11),
                    (0.236, 0.114, 0.007, 0.176),
                ]:
                    q = a + sign * bend
                    u, v = cos(q) * Y + sin(q) * Z, cos(q) * Z - sin(q) * Y
                    c = hub + radius * u + depth * axis
                    loops.append(
                        [
                            c + vx * width * v + dy * axis
                            for vx, dy in [
                                (-1, -0.013),
                                (-1, 0.001),
                                (-0.68, 0.004),
                                (0.68, 0.004),
                                (1, 0.001),
                                (1, -0.013),
                            ]
                        ]
                    )
                loft("Forged split spoke " + tag, spin, "metal", loops)
        turn(
            "Forged wheel hub " + tag,
            spin,
            "metal",
            hub,
            axis,
            [(-0.024, 0.063), (0.071, 0.064), (0.085, 0.084), (0.094, 0.084), (0.108, 0.070), (0.111, 0.057)],
            32,
        )
        bolt("Center cap " + tag, spin, "black", hub + 0.110 * axis, axis, 0.033, 0.007, 24)
        for j in range(5):
            a = tau * j / 5
            pos = hub + 0.110 * axis + 0.049 * (cos(a) * Y + sin(a) * Z)
            bolt("Wheel lug recess " + tag, spin, "rubber", pos, axis, 0.011, 0.002, 12)
            bolt("Wheel lug " + tag, spin, "alloy", pos + 0.002 * axis, axis, 0.008, 0.008)
        for radius in (0.104, 0.181):
            ring = band(
                "Ventilated brake rotor edge " + tag, spin, "cast", hub + 0.033 * axis, axis, radius, 0.021, 36
            )
            ring["assembly"] = "brakes"
        # The floating friction track has a 104 mm bore. A stepped
        # aluminium bell spans the gap to the 64 mm wheel hub and must
        # stay with the track in the workshop's exploded view.
        bell = turn(
            "Rotor mounting bell " + tag,
            spin,
            "cast",
            hub,
            axis,
            [
                (0.022, 0.102),
                (0.026, 0.105),
                (0.041, 0.105),
                (0.046, 0.099),
                (0.046, 0.081),
                (0.059, 0.068),
                (0.059, 0.063),
                (0.022, 0.063),
            ],
            32,
            True,
            sharp=(0, 2, 3, 4, 5, 6, 7),
        )
        bell["assembly"] = "brakes"
        for j in range(10):
            a = tau * j / 10
            seat = hub + 0.046 * axis + 0.092 * (Y * cos(a) + Z * sin(a))
            retainer = bolt("Rotor bobbin " + tag, spin, "alloy", seat, axis, 0.007, 0.004, 8)
            retainer["assembly"] = "brakes"
        fixed_caliper(tag, hub, axis)


def fixed_caliper(tag, hub, axis):
    # The disc lies between 24 and 42 mm from the wheel centre. Reserve
    # 10 mm on each face for the moving brake pad and the running clearance.
    old = bpy.data.objects["Four piston fixed caliper " + tag]
    corner, name = old.parent, old.name
    bpy.data.objects.remove(old, do_unlink=True)
    mid = hub + 0.033 * axis + 0.020 * Y - 0.158 * Z
    label = next(o for o in corner.children if o.name.startswith("Caliper name"))
    mat = label.matrix_world.copy()
    mat.translation.x = hub.x + 0.0879 * axis.x
    label.matrix_world = mat
    # Inboard saddle extends from the wheel bearing to both caliper ears.
    for sign in SIDES:
        start = hub - 0.049 * axis + sign * 0.043 * Y - 0.034 * Z
        end = mid + sign * 0.060 * Y - 0.050 * axis + 0.025 * Z
        turn(
            "Inboard caliper bracket " + tag,
            corner,
            "cast",
            start,
            end - start,
            [(-0.01, 0.016), (0.028, 0.021), ((end - start).length, 0.013)],
            10,
        )
        pin("Inboard caliper stud " + tag, corner, end - 0.005 * axis, -axis, 0.009)
    for direction in SIDES:
        outward = axis * direction
        cheek = block(
            name if direction == 1 else "Inboard caliper " + tag,
            corner,
            "red",
            mid + 0.037 * outward,
            (0.035, 0.162, 0.076),
            0.009,
        )
        cheek["componentCategory"] = "brakeCooling"
        cheek["sensor"] = "brakes"
        for height in (-0.049, 0.049):
            center = mid + height * Y
            turn(
                "Opposed piston casing " + tag,
                corner,
                "red",
                center,
                outward,
                [(0.021, 0.028), (0.050, 0.033), (0.060, 0.029), (0.064, 0.021)],
                16,
            )
            bolt("Piston retainer " + tag, corner, "metal", center + 0.064 * outward, outward, 0.009, 0.002, 10)
        block(
            "Caliper bridge " + tag,
            corner,
            "red",
            mid + direction * 0.036 * Y - 0.040 * Z,
            (0.098, 0.032, 0.024),
            0.005,
        )
        pin(
            "Caliper bridge pin " + tag,
            corner,
            mid + 0.055 * axis + direction * 0.036 * Y - 0.031 * Z,
            axis,
            0.005,
        )
    bolt("Bleeder screw " + tag, corner, "alloy", mid + 0.043 * axis + 0.080 * Y, Y, 0.006, 0.012)
    bolt("Bleeder screw dust cap " + tag, corner, "rubber", mid + 0.043 * axis + 0.091 * Y, Y, 0.006, 0.006, 10)
    port = mid - 0.058 * axis + 0.05 * Y
    # Link the original inboard flex line to the banjo fitting.
    end = hub - 0.12 * axis + 0.070 * Y - 0.150 * Z
    turn(
        "Crossover tube " + tag,
        corner,
        "rubber",
        port,
        end - port,
        [(0, 0.004), ((end - port).length, 0.004)],
        10,
    )
    bolt("Crossover tube union " + tag, corner, "gold", port, -axis, 0.009, 0.016)


def corner_parts():
    """Build on the solver's actual rest axes. No moving part is attached to
    a static detail group, and no new solver/force approximation is needed.
    """
    discard("CV boot convolution")
    chassis = bpy.data.objects["Chassis"]
    suspension = bpy.data.objects["Suspension"]
    for anchor in [obj for obj in bpy.data.objects["Aurora_S1"].children_recursive if obj.get("native_motion")]:
        role = anchor.get("native_motion")
        tag = anchor.get("wheel_tag")
        if not role or not tag:
            continue
        front = tag[0] == "f"
        side = 1 if tag[1] == "l" else -1
        face = side * X
        if role == "wheel_carrier":
            hub = Vector(G.wheel_center(tag))
            joint = Vector(G.corner(tag)["ball_joint"])
            # Bearing retainer, flange, rubber lip and four captive nuts.
            band("Bearing seal " + tag, anchor, "rubber", hub - 0.113 * face, face, 0.053, 0.011)
            band("Upright flange " + tag, anchor, "metal", hub - 0.081 * face, face, 0.075, 0.016, 24, 0.023)
            for i in range(4):
                a = tau * (i + 0.5) / 4
                bolt(
                    "Bearing bolt " + tag,
                    anchor,
                    "gold",
                    hub - 0.089 * face + 0.064 * (Y * cos(a) + Z * sin(a)),
                    -face,
                    0.007,
                    0.008,
                )
            turn(
                "Joint dust cap " + tag,
                anchor,
                "rubber",
                joint,
                Y,
                [(-0.016, 0.025), (0.007, 0.036), (0.015, 0.033), (0.020, 0.036), (0.027, 0.027)],
                12,
            )
            bolt("Ball pin locknut " + tag, anchor, "gold", joint - 0.016 * Y, -Y, 0.014, 0.017)
            # Structural bridge from the bearing to the ball joint.
            loft(
                "Knuckle web " + tag,
                anchor,
                "cast",
                [
                    [
                        hub + h * Y + face * x + w * z * Z
                        for x, z in [(-0.091, -1), (-0.012, -1), (-0.012, 1), (-0.091, 1)]
                    ]
                    for h, w in [(-0.046, 0.024), (0.01, 0.048), (0.043, 0.024)]
                ],
                smooth=True,
                bevel=0.004,
            )
            continue
        if "rest_start" not in anchor:
            continue
        start, end = Vector(anchor["rest_start"]), Vector(anchor["rest_end"])
        axis = (end - start).normalized()
        if role == "damper_body":
            r = 0.034 if front else 0.027
            turn(
                "Strut forged foot " + tag,
                anchor,
                "cast",
                start,
                axis,
                [(-0.016, r), (0.021, r + 0.010), (0.071, r + 0.010), (0.087, r + 0.005)],
                16,
            )
            for h in (0.027, 0.063):
                pin("Strut clevis " + tag, anchor, start + h * axis + (r + 0.009) * Z, Z, 0.009)
            if front:
                # The upper end of the drop link rides with the lower strut.
                from aurora_suspension import anti_roll_hardpoints

                tab = Vector(anti_roll_hardpoints(G, tag)["upper"])
                root = start + (tab - start).dot(axis) * axis
                turn(
                    "Drop link mounting ear " + tag,
                    anchor,
                    "cast",
                    root,
                    tab - root,
                    [(0, 0.028), (0.052, 0.026), ((tab - root).length, 0.015)],
                    12,
                )
                band("Drop link collar " + tag, anchor, "cast", root, axis, 0.039, 0.037, 16, 0.006)
            # Threaded sleeve, preload and separate jam nut.
            turn(
                "Threaded shock sleeve " + tag,
                anchor,
                "metal",
                end,
                axis,
                [(-0.153, r + 0.001), (-0.145, r + 0.003), (-0.028, r + 0.003), (-0.019, r + 0.001)],
                16,
            )
            for n in range(7):
                band(
                    "Preload thread " + tag,
                    anchor,
                    "cast",
                    end - axis * (0.142 - 0.007 * n),
                    axis,
                    r + 0.004,
                    0.0025,
                    12,
                    0.003,
                )
            for h, mat in [(0.071, "gold"), (0.055, "black")]:
                turn(
                    "Coilover lock ring " + tag,
                    anchor,
                    mat,
                    end - axis * h,
                    axis,
                    [(-0.007, r + 0.006), (-0.004, r + 0.013), (0.004, r + 0.013), (0.007, r + 0.006)],
                    16,
                )
            band("Shock wiper seal " + tag, anchor, "rubber", end + 0.002 * axis, axis, r, 0.010, 16, r - 0.014)
            band("Damper identification " + tag, anchor, "blue", start + axis * 0.165, axis, r + 0.001, 0.053)
        elif role == "damper_rod":
            turn(
                "Progressive bump stop " + tag,
                anchor,
                "gold",
                end,
                axis,
                [(-0.074, 0.020), (-0.065, 0.024), (-0.058, 0.020), (-0.047, 0.024), (-0.033, 0.022)],
                12,
            )
            band("Top mount sleeve " + tag, anchor, "alloy", end - 0.036 * axis, axis, 0.026, 0.008)
        elif role.startswith("spring_seat"):
            low = role.endswith("lower")
            p = (start if low else end) + axis * (-0.006 if low else 0.006)
            r = 0.078 if front else 0.082
            band("Rolled spring perch " + tag, anchor, "metal", p, axis, r + 0.002, 0.011, 24, 0.007)
            band(
                "Coil isolator " + tag,
                anchor,
                "rubber",
                p + axis * (0.006 if low else -0.006),
                axis,
                r - 0.005,
                0.005,
                24,
                0.017,
            )
            if not front:
                # Attach the separate rear spring to the beam and the tower.
                # A shallow fork clears the driven shaft below the lower seat.
                if low:
                    for side_offset in (-0.033, 0.033):
                        land = p + face * side_offset - 0.005 * Y - 0.033 * Z
                        beam_end = Vector((side * 0.526, 0.29, -1.401)) + side_offset * face
                        turn(
                            "Axle spring saddle " + tag,
                            anchor,
                            "cast",
                            land,
                            beam_end - land,
                            [(0, 0.015), (0.061, 0.021), ((beam_end - land).length, 0.018)],
                            10,
                        )
                else:
                    crown = Vector(G.corner(tag)["strut_top"])
                    turn(
                        "Rear spring upper cup " + tag,
                        anchor,
                        "cast",
                        p,
                        crown - p,
                        [(0.003, 0.060), (0.025, 0.051), (0.063, 0.033), ((crown - p).length, 0.032)],
                        18,
                    )
        elif role == "suspension_link":
            if anchor.name.startswith("Steering"):
                # Bellows and tie-rod end share the rotating link, away from
                # the wheel pivot so rack travel never detaches a rubber boot.
                profile = [(0.004, 0.024)]
                for i in range(7):
                    r = 0.028 - 0.0017 * i
                    profile.extend([(0.011 + i * 0.013, r), (0.016 + i * 0.013, r - 0.005)])
                profile.append((0.105, 0.013))
                turn("Rack steering gaiter " + tag, anchor, "rubber", start, axis, profile, 12)
                for t, r in [(0.006, 0.026), (0.101, 0.015)]:
                    band("Gaiter strap " + tag, anchor, "metal", start + axis * t, axis, r, 0.005, 12)
                bolt("Toe adjuster " + tag, anchor, "gold", end - 0.103 * axis, axis, 0.016, 0.047)
                turn(
                    "Track rod end " + tag,
                    anchor,
                    "cast",
                    end,
                    Y,
                    [(-0.020, 0.016), (-0.013, 0.025), (0.012, 0.025), (0.018, 0.014)],
                    12,
                )
                bolt("Rod end nut " + tag, anchor, "gold", end + 0.018 * Y, Y, 0.012, 0.014)
                continue
            # Box-section pressed links with raised flanges and an elastomer
            # bush on their individual, existing lower-arm constraints.
            bar = next(o for o in anchor.children if o.type == "MESH")
            name = bar.name
            bpy.data.objects.remove(bar, do_unlink=True)
            transverse = axis.cross(Y).normalized()
            up = transverse.cross(axis).normalized()
            stations = [(0.035, 0.035, 0.021), (0.19, 0.048, 0.019), (0.64, 0.032, 0.016), (0.94, 0.022, 0.021)]
            outline = [
                (-1, -0.60),
                (-0.74, -1),
                (0.74, -1),
                (1, -0.6),
                (1, 0.6),
                (0.74, 1),
                (-0.74, 1),
                (-1, 0.6),
            ]
            loft(
                name,
                anchor,
                "cast",
                [
                    [start.lerp(end, t) + transverse * (u * w) + up * (v * h) for u, v in outline]
                    for t, w, h in stations
                ],
            )
            for s in SIDES:
                loft(
                    "Pressed arm gusset " + tag,
                    anchor,
                    "metal",
                    [
                        [
                            start.lerp(end, t) + transverse * (s * 0.68 * w + u * 0.002) + up * (h + v * 0.003)
                            for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                        ]
                        for t, w, h in stations
                    ],
                )
            band("Arm bushing eye " + tag, anchor, "cast", start, Z, 0.042, 0.049, 16, 0.014)
            band("Bonded rubber bushing " + tag, anchor, "rubber", start, Z, 0.029, 0.054, 16, 0.018)
            bolt("Arm pivot pin " + tag, anchor, "metal", start - 0.036 * Z, Z, 0.011, 0.072, 12)
            for s in SIDES:
                bolt("Pivot castle nut " + tag, anchor, "gold", start + 0.028 * s * Z, s * Z, 0.017, 0.013)
            turn(
                "Spherical arm socket " + tag,
                anchor,
                "metal",
                end - axis * 0.058,
                axis,
                [(-0.019, 0.025), (0.025, 0.025), (0.055, 0.014)],
                12,
            )
        elif role in ("anti_roll_arm", "anti_roll_link"):
            for p in (start, end):
                turn(
                    "Stabilizer rod eye " + tag,
                    anchor,
                    "cast",
                    p,
                    face,
                    [(-0.015, 0.014), (-0.01, 0.021), (0.01, 0.021), (0.015, 0.014)],
                    12,
                )
                bolt("Stabilizer rod bolt " + tag, anchor, "gold", p + 0.014 * face, face, 0.009, 0.009)
            if role == "anti_roll_link":
                bolt("Adjustable drop link " + tag, anchor, "red", start.lerp(end, 0.26), axis, 0.012, 0.106)
        elif role.startswith("plunge_shaft"):
            inner = role.endswith("inner")
            origin, d = (start, axis) if inner else (end, -axis)
            turn(
                "Tripod CV housing " + tag,
                anchor,
                "cast",
                origin,
                d,
                [(-0.008, 0.037), (0.005, 0.046), (0.034, 0.046), (0.043, 0.038)],
                16,
            )
            profile = [(0.038, 0.037)]
            for j in range(6):
                r = 0.040 - 0.003 * j
                profile.extend([(0.046 + 0.013 * j, r), (0.052 + 0.013 * j, r - 0.006)])
            profile.append((0.127, 0.020))
            turn("Halfshaft bellows " + tag, anchor, "rubber", origin, d, profile, 14)
            for h, r in [(0.04, 0.04), (0.125, 0.021)]:
                band("CV clamp " + tag, anchor, "metal", origin + d * h, d, r, 0.007)
    for tag in ("fl", "fr", "rl", "rr"):
        side = 1 if tag[1] == "l" else -1
        p = Vector(G.corner(tag)["strut_top"])
        turn(
            "Fixed strut tower spherical bearing " + tag,
            chassis,
            "cast",
            p,
            Y,
            [(0.005, 0.036), (0.012, 0.036), (0.019, 0.024)],
            18,
        )
        bolt("Strut tower stud damper adjuster " + tag, chassis, "gold", p + 0.018 * Y, Y, 0.012, 0.008)
        for tier in (1, 2):
            upgrade = bpy.data.objects["Damper upgrade tier " + str(tier)]
            front = tag[0] == "f"
            c = Vector((side * 0.49, 0.78, 1.25)) if front else Vector((side * 0.425, 0.734, -1.31))
            if not front:
                turn(
                    "Remote damper reservoir " + tag,
                    upgrade,
                    "gold",
                    c,
                    Y,
                    [(-0.133, 0.019), (-0.125, 0.023), (-0.004, 0.023), (0, 0.021)],
                    16,
                )
            for h in (-0.11, -0.035):
                band("Reservoir band " + tag, upgrade, "black", c + h * Y, Y, 0.025, 0.009)
            turn(
                "Compression adjuster " + tag,
                upgrade,
                "blue" if tier == 1 else "red",
                c,
                Y,
                [(-0.004, 0.024), (0.005, 0.024), (0.009, 0.014), (0.021, 0.014)],
                12,
            )
            bolt("Reservoir set screw " + tag, upgrade, "alloy", c + 0.020 * Y, Y, 0.007, 0.004)
            if tier == 2:
                bolt(
                    "External rebound dial " + tag,
                    upgrade,
                    "red",
                    c - 0.019 * Y + 0.018 * Z,
                    Z,
                    0.012,
                    0.022,
                    12,
                )
            if not front:
                axis = (p - c).normalized()
                turn(
                    "Rear reservoir hose " + tag,
                    upgrade,
                    "rubber",
                    c,
                    axis,
                    [(0, 0.005), ((p - c).length, 0.005)],
                    8,
                )
    for s in SIDES:
        p = Vector((s * 0.44, 0.25, 1.5))
        band("Stabilizer D bushing", suspension, "rubber", p, X, 0.025, 0.062, 16, 0.014)
        band("Stabilizer clamp", suspension, "metal", p, X, 0.029, 0.030, 16, 0.005)
        block("Anti roll pedestal", suspension, "cast", p - 0.021 * Y, (0.062, 0.019, 0.082), 0.003)
        for z in SIDES:
            pin("Clamp retainer", suspension, p + z * 0.035 * Z - 0.012 * Y, Y)


def arches():
    shell = bpy.data.objects["Shell"]
    discard(
        "Rolled wheel arch lip",
        "Wheelhouse liner edge",
        "White touring stripe",
        "Conformal race number livery",
        "Door race number",
        "Door race plate header",
        "Flush door handle",
        "Handle metal inset",
        "Roof bonnet white stripe",
    )
    for s in SIDES:
        side = X * s
        # The arch return follows a larger ellipse than the jounced tyre.
        # Its inner turn-down conceals the hollow wheelhouse from the side.
        for axle in (-1.25, 1.25):

            def arc(q, w, h, dx, axle=axle, s=s):
                z = axle + w * cos(q)
                y = 0.210 + h * sin(q)
                return Vector(G.side_point(s, z, y, dx))

            for name, mat, section in [
                (
                    "Riveted touring overfender",
                    "base",
                    [
                        (0.411, 0.540, 0.022),
                        (0.407, 0.535, 0.059),
                        (0.414, 0.542, 0.070),
                        (0.428, 0.553, 0.070),
                        (0.465, 0.592, 0.048),
                        (0.486, 0.619, 0.015),
                        (0.490, 0.622, 0.005),
                        (0.487, 0.621, -0.009),
                        (0.428, 0.552, -0.012),
                    ],
                ),
                (
                    "Arch rubber return",
                    "rubber",
                    [
                        (0.412, 0.549, 0.057),
                        (0.408, 0.545, 0.052),
                        (0.414, 0.557, -0.022),
                        (0.428, 0.565, -0.021),
                    ],
                ),
                (
                    "Overfender perimeter welt",
                    "rubber",
                    [
                        (0.488, 0.620, 0.006),
                        (0.493, 0.625, 0.007),
                        (0.495, 0.628, -0.003),
                        (0.487, 0.62, -0.003),
                    ],
                ),
            ]:
                cage = loft(
                    name, shell, mat, [[arc(i * pi / 40, *p) for p in section] for i in range(41)], smooth=True
                )
                m = len(section)
                for e in cage.data.edges:
                    a, b = e.vertices
                    if a % m == b % m and a % m in (0, 1, 3, m - 1):
                        e.use_edge_sharp = True
            # Keep the inner tub behind the swept outer shoulder, including
            # 60 degree Ackermann lock and full compression on the front.
            skin(
                "Inner wheelhouse",
                shell,
                "rubber",
                lambda u, t, s=s, axle=axle: (
                    s * (0.887 - 0.473 * t),
                    0.186 + 0.622 * sin(pi * u),
                    axle + 0.464 * cos(pi * u),
                ),
                36,
                3,
                -Y,
            )
            block("Inboard wheelhouse lining", shell, "rubber", (s * 0.408, 0.498, axle), (0.009, 0.588, 0.891))
            for i in range(9):
                q = 0.095 + (pi - 0.19) * i / 8
                p = arc(q, 0.469, 0.598, 0.045)
                normal = (side + Vector((0, 0.83 * sin(q), 0.83 * cos(q)))).normalized()
                pin("Overfender stud", shell, p, normal, 0.006)
        for mat, y, w, h in [
            ("base", 0.209, 0.073, 0.098),
            ("black", 0.154, 0.095, 0.023),
            ("metal", 0.169, 0.087, 0.006),
        ]:
            block("Deep sill extrusion", shell, mat, (0.884 * s, y, -0.007), (w, h, 1.693), min(0.004, 0.18 * h))
        for i in range(8):
            pin("Rocker attachment", shell, (s * 0.920, 0.215, -0.746 + i * 0.213), side, 0.0058)
        # Split the waist stripe around the bib instead of stacking nearly
        # coincident decals. Map the digit onto the door curvature as well.
        for lo, hi in [(-0.766, -0.264), (0.071, 0.594)]:
            skin(
                "Touring side stripe",
                shell,
                "white",
                lambda u, t, s=s, lo=lo, hi=hi: G.side_point(s, lo + (hi - lo) * u, 0.548 + 0.095 * t, 0.002),
                18,
                2,
                side,
            )
        skin(
            "Black race number ground",
            shell,
            "black",
            lambda u, t, s=s: G.side_point(s, -0.266 + 0.34 * u, 0.405 + 0.397 * t, 0.0024),
            12,
            16,
            side,
        )
        for y0, y1, z0, z1, a, b in [
            (0.476, 0.515, -0.159, -0.037, -0.159, -0.037),
            (0.515, 0.69, -0.123, -0.074, -0.123, -0.074),
            (0.69, 0.738, -0.123, -0.040, -0.123, -0.074),
        ]:
            skin(
                "Door number 1",
                shell,
                "white",
                lambda u, t, s=s, z0=z0, z1=z1, a=a, b=b, y0=y0, y1=y1: G.side_point(
                    s,
                    -0.096 + s * ((1 - t) * (z0 + (z1 - z0) * u) + t * (a + (b - a) * u) + 0.096),
                    y0 + (y1 - y0) * t,
                    0.0044,
                ),
                4,
                5,
                side,
            )
        for name, y, dx, sz, mat in [
            ("Door latch gasket", 0.840, 0.003, (0.012, 0.045, 0.174), "rubber"),
            ("Flush door handle", 0.844, 0.012, (0.015, 0.026, 0.153), "metal"),
            ("Handle finger recess", 0.842, 0.021, (0.005, 0.014, 0.134), "black"),
        ]:
            block(name, shell, mat, G.side_point(s, -0.64, y, dx), sz, 0.002)
        pin("Door lock", shell, G.side_point(s, -0.691, 0.79, 0.003), side, 0.011)
        pin("Panel retainer", shell, G.side_point(s, 0.694, 0.828, 0.003), side, 0.008)
        # Seal the shut line and give the base of the glazing a rolled waist.
        for mat, rise, inset in [("base", 0.0, 0.0), ("rubber", 0.007, 0.014)]:
            loops = []
            for j in range(41):
                z = -1.60 + 2.356 * j / 40
                x = G.body_width(z) - inset
                y = G.belt_height(z)
                loops.append(
                    [
                        (s * (x + dx), y + dy + rise, z)
                        for dx, dy in [
                            (0, -0.013),
                            (0.002, 0.001),
                            (-0.012, 0.012),
                            (-0.094, 0.018),
                            (-0.10, -0.01),
                        ]
                    ]
                )
            loft("Cabin beltline " + mat, shell, mat, loops)
        for label, surface in [("bonnet", G.hood_point), ("roof", G.roof_point)]:

            def stripe(u, t, s=s, surface=surface):
                x = (0.114 + u * 0.121) * s
                p = Vector(surface(x / surface(1, t)[0], t))
                return p + 0.0014 * Y

            skin("Roof bonnet white stripe " + label, shell, "white", stripe, 4, 42, Y)
        # Two flush hood pins, their lift rings and louvered cowl intakes.
        z = 1.884
        x = s * 0.671
        t = (z - 0.772) / 1.2105
        p = Vector(G.hood_point(x / G.hood_point(1, t)[0], t))
        normal = Vector((s * 0.065, 1, 0.20)).normalized()
        bolt("Bonnet pin gasket", shell, "rubber", p, normal, 0.041, 0.002, 24)
        bolt("Bonnet pin plate", shell, "metal", p + 0.002 * normal, normal, 0.034, 0.003, 24)
        bolt("Bonnet safety pin", shell, "alloy", p + 0.005 * normal, normal, 0.009, 0.021, 10)
        band("Bonnet retainer loop", shell, "metal", p + 0.023 * normal, X, 0.016, 0.004, 16, 0.003)
        for j in range(4):
            q = tau * j / 4
            bolt(
                "Pin plate screw",
                shell,
                "cast",
                p + 0.005 * normal + 0.025 * (cos(q) * X + sin(q) * Z),
                normal,
                0.003,
                0.0015,
            )

        def vent(u, t, s=s):
            z = 0.868 + 0.163 * t
            x = s * (0.476 + 0.183 * u + 0.036 * t)
            q = (z - 0.772) / 1.2105
            return Vector(G.hood_point(x / G.hood_point(1, q)[0], q)) + 0.002 * Y

        skin("Bonnet heat extractor", shell, "rubber", vent, 6, 9, Y)
        for j in range(6):
            skin(
                "Bonnet cooling louvre",
                shell,
                "black",
                lambda u, t, j=j, vent=vent: (
                    vent(0.035 + 0.93 * u, (j + 0.18 + t * 0.55) / 6) + (0.001 + t * 0.006) * Y
                ),
                6,
                1,
                Y,
            )


def lighting(shell, s, end):
    axis = Z * end
    front = end == 1
    x = s * 0.558
    y = 0.724 if front else 0.729
    z = 2.064

    def rim(name, mat, w, h, depths, radius=0.023):
        return loft(
            name,
            shell,
            mat,
            [
                [
                    (x + dx, y + dy, end * (z + d))
                    for dx, dy in rounded_bumper_loop(
                        w - 2 * inset, h - 2 * inset, max(0.004, radius - inset), 5, 1
                    )
                ]
                for d, inset in depths
            ],
            closed=True,
            smooth=True,
            sharp=(0, 2, 4),
        )

    # Recessed sockets with a painted return, gasket, black reveal and screw heads.
    rim(
        "Lamp body reveal",
        "base",
        0.482,
        0.182,
        [(-0.144, 0), (0.025, 0), (0.040, 0.009), (0.042, 0.015), (0.033, 0.023), (-0.125, 0.023)],
        0.036,
    )
    rim(
        "Lamp seal",
        "rubber",
        0.440,
        0.141,
        [(0.008, 0), (0.036, 0), (0.039, 0.004), (0.035, 0.008), (0.008, 0.009)],
    )
    block(
        "Headlamp smoked housing" if front else "Tail lamp optical housing",
        shell,
        "dark",
        (x, y, end * (z + 0.010)),
        (0.429, 0.132, 0.029),
        0.005,
    )
    for dx in SIDES:
        for dy in SIDES:
            bolt(
                "Lamp pocket fastener",
                shell,
                "metal",
                (x + dx * 0.194, y + dy * 0.044, end * (z + 0.024)),
                axis,
                0.005,
                0.004,
                8,
            )
    if front:
        for j in (-1, 0, 1):
            p = Vector((x + 0.116 * j, y, z + 0.023))
            turn(
                "Projector reflector",
                shell,
                "alloy",
                p,
                axis,
                [(0, 0.048), (0.015, 0.051), (0.019, 0.046), (0.019, 0.042), (0.009, 0.032), (0, 0.030)],
                28,
                True,
                sharp=(0, 2, 3, 5),
            )
            turn(
                "Projector optical lens",
                shell,
                "light",
                p,
                axis,
                [(0.003, 0.033), (0.015, 0.031), (0.021, 0.022), (0.024, 0.012)],
                24,
            )
            band("Projector focus ring", shell, "cast", p + 0.012 * axis, axis, 0.035, 0.005, 24, 0.003)
        block("Turn signal", shell, "amber", (x + s * 0.183, y, z + 0.028), (0.014, 0.048, 0.008), 0.001)
    else:
        for offset in (-0.027, 0.027):
            block("Stop light channel", shell, "red", (x, y + offset, -z - 0.027), (0.37, 0.036, 0.009), 0.002)
            block("Rear LED ribbon", shell, "stop", (x, y + offset, -z - 0.035), (0.347, 0.015, 0.008), 0.002)
        block(
            "Rear amber repeater", shell, "amber", (x + s * 0.188, y, -z - 0.033), (0.009, 0.056, 0.005), 0.001
        )


def ends():
    shell = bpy.data.objects["Shell"]
    discard(
        "Formed front bumper aperture",
        "Formed rear bumper aperture",
        "Registration backing",
        "Bumper lower blade",
        "APEX registration",
        "Recessed grille",
        "Headlamp smoked housing",
        "Tail lamp optical housing",
        "Projector optical lens",
        "Projector reflector",
        "Rear LED ribbon",
        "Headlight light guide",
        "Clear lamp cover",
        "Turn signal",
        "Exhaust polished tip",
        "Exhaust dark bore",
        "Wing endplate",
        "Rear wing aerofoil",
    )
    for s in SIDES:
        f = s == 1

        # The opening is a through-cut with a radiused inner edge. The black
        # core is recessed behind two perpendicular sets of metal grille ribs.
        def loop(w, h, r, y, z, wrap, s=s):
            return [
                (x, y + dy, s * (z - wrap * (abs(x) / 0.867) ** 6))
                for x, dy in rounded_bumper_loop(w, h, r, 6, 9)
            ]

        rings = [
            loop(*args)
            for args in [
                (1.676, 0.646, 0.073, 0.486, 1.861, 0.006),
                (1.747, 0.657, 0.079, 0.487, 2.031, 0.076),
                (1.746, 0.655, 0.077, 0.486, 2.077, 0.072),
                (1.697, 0.643, 0.057, 0.486, 2.095, 0.060),
                (1.267, 0.311, 0.036, 0.379, 2.096, 0.074),
                (1.235, 0.282, 0.024, 0.379, 2.089, 0.066),
                (1.215, 0.264, 0.017, 0.379, 2.073, 0.060),
                (1.203, 0.258, 0.015, 0.379, 2.012, 0.025),
                (1.219, 0.263, 0.016, 0.379, 1.881, 0.008),
            ]
        ]
        loft(
            "Formed " + ("front" if f else "rear") + " bumper aperture",
            shell,
            "base",
            rings,
            closed=True,
            smooth=True,
            sharp=(0, 3, 4, 7, 8),
        )
        # Close off the old gap between the hood/hatch and nose panel.
        if f:

            def return_point(u, t):
                q = 2 * u - 1
                p = Vector(G.hood_point(q, 1))
                edge = Vector((0.792 * q, 0.805 + 0.008 * (1 - q * q), 2.087 - 0.064 * q**4))
                return p.lerp(edge, t) + Y * (0.003 * sin(pi * t))

            skin("Rolled bonnet nose", shell, "base", return_point, 36, 5, Y)
            for sign in SIDES:
                skin(
                    "Bonnet leading stripe",
                    shell,
                    "white",
                    lambda u, t, sign=sign: (
                        return_point(0.5 + 0.5 * sign * (0.114 + 0.121 * u) / (0.730 + t * 0.062), t)
                        + 0.0016 * Y
                    ),
                    4,
                    5,
                    Y,
                )
        block("Cooler shadow box", shell, "dark", (0, 0.379, s * 2.013), (1.228, 0.277, 0.018))
        for j in range(57):
            block(
                "Recessed grille transverse web",
                shell,
                "black",
                ((j - 28) * 0.0215, 0.379, s * 2.045),
                (0.004, 0.264, 0.016),
            )
        for j in range(13):
            block("Grille louvre", shell, "cast", (0, 0.379 + (j - 6) * 0.021, s * 2.056), (1.209, 0.004, 0.006))
        for sign in SIDES:
            lighting(shell, sign, s)
            for y in (0.215, 0.295, 0.517):
                pin("Bumper quarter turn", shell, (sign * 0.661, y, s * 2.074), s * Z, 0.008)
        # Wraparound splitter with a bright edge wear strip.
        for mat, y, h, width, lip in [
            ("black", 0.143, 0.031, 1.843, 0.352),
            ("metal", 0.151, 0.003, 1.847, 0.354),
        ]:
            loft(
                "Bumper lower blade " + mat,
                shell,
                mat,
                [
                    [(x, y + dy, s * (1.983 + z)) for x, z in rounded_bumper_loop(width, lip, 0.114, 8, 2)]
                    for dy in (-h / 2, h / 2)
                ],
            )
        for sign in SIDES:
            block(
                "Bumper lower return",
                shell,
                "base",
                (sign * 0.806, 0.203, s * 1.852),
                (0.132, 0.093, 0.328),
                0.015,
            )
    # Wing and hatch use the two load-bearing, author-checked upright feet.
    # Reinforce the two tapering pylons. The lower edges follow the hatch.
    for obj in [o for o in shell.children if o.name.startswith("Wing upright")]:
        obj.modifiers[0].thickness = 0.021
    section = [
        (-0.159, 0.020),
        (-0.157, 0.034),
        (0.119, 0.021),
        (0.158, 0.010),
        (0.163, -0.004),
        (0.145, -0.019),
        (0.09, -0.027),
        (-0.008, -0.027),
        (-0.106, -0.009),
    ]
    loft(
        "Rear wing aerofoil",
        shell,
        "black",
        [[(s * 0.90, 1.446 + y, -1.80 + z) for z, y in section] for s in SIDES],
        smooth=True,
        bevel=0.004,
    )
    for s in SIDES:
        loft(
            "Wing endplate",
            shell,
            "black",
            [
                [(s * x, 1.452 + y, -1.80 + z) for z, y in rounded_bumper_loop(0.352, 0.136, 0.021, 5, 1)]
                for x in (0.895, 0.910)
            ],
        )
        for dz in (-0.115, 0.115):
            pin("Wing adjustment", shell, (s * 0.910, 1.455, -1.8 + dz), X * s, 0.006)
        for z in (-1.71, -1.82):
            t = (z + 2.0105) / 0.42
            y = 0.84 + 0.14 * t + 0.024 * (1 - (0.64 / (G.body_width(z) - 0.035)) ** 2)
            block("Wing pedestal saddle", shell, "black", (s * 0.64, y, z), (0.089, 0.019, 0.071), 0.003)
            for dx in SIDES:
                pin("Pedestal fixing", shell, (s * 0.64 + 0.027 * dx, y + 0.010, z), Y, 0.0075)
        p = Vector((-0.514 + s * 0.056, 0.266, -2.059))
        turn(
            "Exhaust polished tip",
            shell,
            "alloy",
            p,
            -Z,
            [(-0.160, 0.040), (0.083, 0.049), (0.090, 0.046), (0.091, 0.041), (0.085, 0.039), (-0.16, 0.035)],
            32,
            True,
        )
        bolt("Exhaust dark bore", shell, "dark", p + 0.041 * (-Z), -Z, 0.042, 0.005, 24)
    for i in range(-2, 3):
        block("Diffuser vane", shell, "black", (0.167 * i, 0.121, -1.92), (0.012, 0.065, 0.413), 0.002)


def hard_trim():
    shell = bpy.data.objects["Shell"]
    cockpit = bpy.data.objects["Cockpit"]
    # Close corners under the aero uprights and land the wing on the pillars.
    for s in SIDES:
        block("Wing spar socket", shell, "black", (s * 0.64, 1.416, -1.80), (0.039, 0.039, 0.221), 0.006)
        for z in (-1.71, -1.86):
            pin("Wing spar rivet", shell, (s * 0.66, 1.418, z), X * s, 0.006)
        for a, b in [
            ((0.796, 0.958, 0.755), (0.65, 1.39, 0.337)),
            ((0.809, 0.966, -1.604), (0.643, 1.394, -1.033)),
        ]:
            p, q = (Vector((s * x, y, z)) for x, y, z in (a, b))
            turn("Window pillar moulding", shell, "black", p, q - p, [(0, 0.019), ((q - p).length, 0.018)], 10)
        # A painted sill return bridges the rising hatch between the two
        # glazing datums. Dark seam strips back the stamped openings.
        skin(
            "Quarter deck return",
            shell,
            "base",
            lambda u, t, s=s: (
                s * (G.body_width(-1.61 + 0.84 * u) - 0.007 - 0.11 * t),
                G.belt_height(-1.61 + 0.84 * u) + (0.008 + 0.084 * (1 - u)) * t,
                -1.61 + 0.84 * u,
            ),
            24,
            3,
            Y,
        )

        def join(u, t, s=s):
            z = 0.771 + 1.211 * u
            return (s * (G.body_width(z) - 0.037 + 0.007 * t), G.hood_point(1, u)[1] - 0.005, z)

        skin("Bonnet seam gasket", shell, "rubber", join, 40, 1, Y)
        # The back stays run to the rear hoop, clear of the hatch pane.
        p, q = Vector((s * 0.583, 0.805, -1.40)), Vector((-s * 0.559, 1.247, -0.911 + 0.055 * s))
        turn("Rear cage cross brace", cockpit, "metal", p, q - p, [(0, 0.018), ((q - p).length, 0.018)], 12)
        for f in (0.055, 0.941):
            band("Cage sleeve", cockpit, "black", p.lerp(q, f), q - p, 0.021, 0.052, 12, 0.004)
    # The reflected metal of the wheels should still be legible against
    # a black indoor floor. Use a distinct satin finish for spoke faces.
    satin = bpy.data.materials["Brushed aluminium"].copy()
    satin.name = "S1 forged satin silver"
    node = satin.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value = (0.72, 0.723, 0.735, 1)
    node.inputs["Metallic"].default_value = 0.59
    node.inputs["Roughness"].default_value = 0.37
    for obj in bpy.data.objects["Aurora_S1"].children_recursive:
        if obj.name.startswith(("Forged split spoke", "Flow formed rim", "Forged wheel hub")):
            obj.data.materials[0] = satin
        if obj.name.startswith("Fitted mirror cup"):
            obj.data.materials[0] = bpy.data.materials["exterior_paint"]
    # Warm, lower energy lamp cores retain an edge even with the lights on.
    lamp = bpy.data.materials["Warm white LED"].node_tree.nodes.get("Principled BSDF")
    lamp.inputs["Emission Color"].default_value = (0.96, 0.79, 0.60, 1)
    lamp.inputs["Emission Strength"].default_value = 1.0
    lamp.inputs["Base Color"].default_value = (0.53, 0.47, 0.42, 1)


def cockpit_trim():
    from aurora_cabin import CabinBuilder, _drilled_pedal

    cockpit = bpy.data.objects["Cockpit"]
    wheel = bpy.data.objects["cockpit_steering"]
    shifter = bpy.data.objects["Six speed H-pattern lever"]
    discard(
        "Steering brushed spoke",
        "Blue steering centre band",
        "Manual gear knob",
        "Leather shifter gaiter",
        "Shifter gaiter seam",
        "Climate rotary index",
        "Rear diagonal brace",
    )
    b = CabinBuilder(cockpit, G)
    hub = Vector((0.36, 0.76, 0.22))
    for angle in [pi * 0.021, pi * 0.979, 1.5 * pi]:
        u = Vector((cos(angle), sin(angle), 0))
        _drilled_pedal(
            b,
            "Steering brushed spoke",
            wheel,
            hub + 0.101 * u,
            0.041,
            0.134,
            cols=1,
            rows=3,
            hole_radius=0.0105,
            direction=(u.x, u.y),
        )
    band("Wheel centre bezel", wheel, "metal", hub - 0.015 * Z, Z, 0.046, 0.006, 40, 0.017)
    bolt("Padded horn button", wheel, "leather", hub - 0.016 * Z, -Z, 0.028, 0.008, 36)
    # Stitch arc, contrasting straight-ahead index and return springs.
    for i in range(84):
        q = tau * i / 84
        tangent = Y * cos(q) - X * sin(q)
        c = hub + 0.163 * (X * cos(q) + Y * sin(q)) - 0.0127 * Z
        turn("Hand stitched rim", wheel, "cast", c, tangent, [(-0.0038, 0.00094), (0.0038, 0.00094)], 5)
    bolt("Wheel centre stripe", wheel, "white", hub + 0.175 * Y - 0.004 * X, X, 0.0182, 0.008, 24)
    for s in SIDES:
        p = hub + s * 0.19 * X + 0.01 * Y + 0.07 * Z
        turn(
            "Column stalk grip",
            cockpit,
            "black",
            p,
            s * X,
            [(-0.032, 0.009), (-0.028, 0.012), (0.007, 0.012), (0.012, 0.009)],
            12,
        )
        band("Stalk cap", cockpit, "metal", p, s * X, 0.0125, 0.002, 12, 0.003)
    # A folded bellows is stationary. The shaft, ferrule and aluminium
    # sphere use the existing six-speed lever pivot.
    loops = []
    for y, r, t in [
        (0.584, 0.076, 0),
        (0.592, 0.074, 0.1),
        (0.603, 0.060, 0.5),
        (0.613, 0.059, 0.3),
        (0.624, 0.043, 0.6),
        (0.634, 0.04, 0.5),
        (0.643, 0.023, 0.8),
        (0.651, 0.013, 1),
    ]:
        row = []
        for i in range(32):
            a = tau * i / 32
            p = r * (1 - 0.055 * cos(a * 8)) / (cos(a) ** 4 + sin(a) ** 4) ** 0.25
            row.append((p * cos(a), y + 0.002 * t * sin(6 * a), 0.010 + p * sin(a)))
        loops.append(row)
    loft("Leather shifter gaiter", cockpit, "leather", loops, smooth=True, sharp=(0, 7))
    for s in SIDES:
        path = [row[20 if s < 0 else 28] for row in loops]
        b.tube("Shifter gaiter seam", path, 0.001, "stitch", cockpit)
        for t in SIDES:
            pin("Shift bezel screw", cockpit, (s * 0.078, 0.584, 0.01 + t * 0.077), Y, 0.0046)
    turn(
        "Gear lever ferrule",
        shifter,
        "black",
        (0, 0.648, 0.01),
        Y,
        [(0, 0.015), (0.012, 0.014), (0.017, 0.010)],
        18,
    )
    turn(
        "Manual gear knob",
        shifter,
        "metal",
        (0, 0.717, 0.01),
        Y,
        [(0.031 * cos(i * pi / 16), 0.031 * sin(i * pi / 16)) for i in range(15, 1, -1)],
        32,
    )
    bolt("Shift cap", shifter, "alloy", (0, 0.745, 0.01), Y, 0.012, 0.002, 24)
    # The three original interactive rotaries retain their exact hit targets.
    for j, key in enumerate(("FAN", "AIR", "TEMP")):
        control = bpy.data.objects["Climate " + key]
        center = Vector((0.104 * (1 - j), 0.754, 0.385))
        bolt("Rotary face", control, "black", center, Z, 0.021, 0.003, 24)
        for k in range(13):
            a = 0.75 * pi + 1.5 * pi * k / 12
            vec = cos(a) * X + sin(a) * Y
            turn(
                "Scale engraving",
                control,
                "white",
                center + 0.019 * vec - 0.0006 * Z,
                vec,
                [(-0.0036 if k % 3 == 0 else -0.0018, 0.00064), (0, 0.00064)],
                5,
            )
        vec = Vector((-0.7, 0.714, 0))
        turn(
            "Climate rotary index",
            control,
            "red",
            center - 0.0018 * Z,
            vec,
            [(-0.004, 0.0016), (0.015, 0.0016)],
            8,
        )
        bolt("Rotary shaft", control, "metal", center - 0.0025 * Z, -Z, 0.003, 0.0015, 10)
    for s in SIDES:
        # Rounded lateral support pads, seatbelt slots, harness edging,
        # buckle tongue, adjuster clasps and sill plates on both sides.
        driver = "driver" if s == 1 else "passenger"
        seat = bpy.data.objects["Aurora bucket seat " + driver + "_seat"]
        px = 0.36 * s
        for t in SIDES:
            b.loft(
                "Deep seat shoulder bolster",
                [
                    (y, w, d, px + t * x, z)
                    for y, w, d, x, z in [
                        (0.488, 0.027, 0.090, 0.158, -0.633),
                        (0.62, 0.048, 0.095, 0.175, -0.668),
                        (0.81, 0.054, 0.096, 0.2, -0.714),
                        (0.965, 0.060, 0.108, 0.216, -0.749),
                        (1.049, 0.045, 0.086, 0.211, -0.778),
                        (1.111, 0.026, 0.057, 0.185, -0.821),
                    ]
                ],
                "soft",
                seat,
                22,
            )
            block(
                "Harness threading surround",
                seat,
                "rubber",
                (px + t * 0.068, 1.064, -0.750),
                (0.078, 0.044, 0.019),
                0.003,
            )
            block(
                "Harness shoulder loop",
                seat,
                "orange",
                (px + t * 0.072, 1.062, -0.743),
                (0.040, 0.012, 0.025),
                0.002,
            )
            for u in SIDES:
                block(
                    "Belt adjuster keeper",
                    seat,
                    "metal",
                    (px + t * 0.08 + u * 0.021, 0.79, -0.640),
                    (0.006, 0.047, 0.009),
                    0.001,
                )
                b.tube(
                    "Harness woven selvedge",
                    [
                        (px + t * 0.073 + u * 0.018, 1.074, -0.743),
                        (px + t * 0.085 + u * 0.018, 0.88, -0.693),
                        (px + t * 0.071 + u * 0.018, 0.67, -0.628),
                        (px + t * 0.013 + u * 0.011, 0.495, -0.333),
                    ],
                    0.00085,
                    "orange",
                    seat,
                )
            block("Harness tongue", seat, "metal", (px + t * 0.032, 0.498, -0.335), (0.022, 0.007, 0.036), 0.001)
        block("Quick release lever", seat, "red", (px, 0.521, -0.334), (0.046, 0.008, 0.012), 0.0013)
        door = bpy.data.objects["Door interior trim " + str(s)]
        for y in (0.562, 0.831):
            block("Door card piping", door, "stitch", (s * 0.805, y, -0.12), (0.003, 0.003, 1.113))
        for t in SIDES:
            pin("Door pull stud", door, (s * 0.781, 0.702, 0.15 + t * 0.052), -X * s, 0.004)
        for k in (0.588, 0.794):
            block(
                "Threshold brightwork", cockpit, "metal", (s * k, 0.291, -0.115), (0.022, 0.004, 0.994), 0.00065
            )
    for s in SIDES:
        for dy in SIDES:
            pin(
                "Digital cluster mounting screw",
                cockpit,
                (0.36 + s * 0.183, 0.94 + dy * 0.071, 0.469),
                -Z,
                0.0035,
            )
    for x in (-0.193, 0.193):
        block("Console edge trim", cockpit, "leather", (x, 0.704, 0.461), (0.025, 0.183, 0.059), 0.004)
    # Dark seam along the pad top and subtle leather top-stitching.
    for y, mat in [(0.92, "rubber"), (0.925, "stitch")]:
        block("Passenger fascia welt", cockpit, mat, (-0.296, y, 0.487), (0.793, 0.002, 0.003))
    for key in ("Aurora cabin blue fascia", "Aurora cabin leather", "Harness orange"):
        bs = bpy.data.materials[key].node_tree.nodes.get("Principled BSDF")
        bs.inputs["Base Color"].default_value = {
            "Aurora cabin blue fascia": (0.070, 0.278, 0.52, 1),
            "Aurora cabin leather": (0.025, 0.029, 0.035, 1),
            "Harness orange": (0.93, 0.18, 0.025, 1),
        }[key]
    bpy.context.view_layer.update()


def drivetrain_trim():
    """Powertrain and rear axle service details, in their own assemblies."""
    from aurora_mechanics import gearbox_layout

    engine = bpy.data.objects["Engine"]
    gearbox = bpy.data.objects["Gearbox"]
    drive = bpy.data.objects["Driveline"]
    beam = bpy.data.objects["Rear De Dion carrier motion"]
    for side in SIDES:
        direction = side * X
        # Beam tube changes direction at the outboard weld.
        outer = Vector((side * 0.70, 0.28, -1.25))
        inward = Vector((-side * 0.20, 0.01, -0.17)).normalized()
        turn(
            "De Dion end forging",
            beam,
            "cast",
            outer,
            inward,
            [(-0.022, 0.038), (0.005, 0.047), (0.049, 0.047), (0.070, 0.035)],
            18,
        )
        band("De Dion weld bead", beam, "metal", outer + inward * 0.070, inward, 0.037, 0.006)
        diff = Vector((side * 0.145, 0.34, -1.25))
        turn(
            "Differential side flange",
            drive,
            "metal",
            diff,
            direction,
            [(-0.01, 0.067), (0.012, 0.067), (0.019, 0.052), (0.024, 0.043)],
            20,
        )
        band("Output oil seal", drive, "rubber", diff + 0.024 * direction, direction, 0.043, 0.005, 16, 0.018)
        for i in range(6):
            a = tau * i / 6
            bolt(
                "Differential flange stud",
                drive,
                "gold",
                diff + 0.014 * direction + 0.058 * (Y * cos(a) + Z * sin(a)),
                direction,
                0.006,
                0.008,
            )
    bolt("Drain plug", drive, "gold", (0, 0.20, -1.25), -Y, 0.014, 0.008)

    layout = gearbox_layout()
    center = Vector(layout["case_center"])
    # Inspection covers sit inside the available space in the tunnel.
    for side in SIDES:
        direction = side * X
        face = center + direction * (layout["case_width"] / 2 + 0.005)
        hatch = block("Transmission inspection plate", gearbox, "cast", face, (0.009, 0.12, 0.233), 0.004)
        hatch["cutawayOpacity"] = 0.18
        for height in SIDES:
            for z in (-0.10, 0, 0.10):
                pin(
                    "Inspection cap fastener",
                    gearbox,
                    face + direction * 0.004 + height * 0.048 * Y + z * Z,
                    direction,
                    0.006,
                )
    y = layout["shaft_axes"][0][1]
    flange = Vector((0, y, 0.63))
    band("Bellhousing split flange", gearbox, "metal", flange, Z, 0.214, 0.018, 32, 0.022)
    for j in range(12):
        p = flange + 0.204 * (X * cos(tau * j / 12) + Y * sin(tau * j / 12)) + 0.009 * Z
        pin("Bellhousing fastener", gearbox, p, Z, 0.008)

    # Replaceable injectors, plug locks and rail feed. Keep the existing
    # piston/cam/turbo/fan animation hierarchy and cutaway properties.
    rail = Vector((0.172, 0.832, 0.872))
    turn(
        "Fuel rail", engine, "alloy", rail, Z, [(-0.012, 0.013), (0, 0.018), (0.551, 0.018), (0.568, 0.014)], 16
    )
    for i in range(4):
        t = 0.92 + 0.155 * i
        c = Vector((0.172, 0.832, t))
        turn(
            "Injector body",
            engine,
            "black",
            c,
            -Y,
            [(0.005, 0.012), (0.021, 0.017), (0.03, 0.017), (0.040, 0.010)],
            12,
        )
        band("Injector collar", engine, "gold", c - 0.021 * Y, Y, 0.019, 0.005, 12)
        block("Ignition connector", engine, "cast", (0.056, 0.876, t), (0.037, 0.023, 0.032), 0.003)
        block("Ignition connector latch", engine, "red", (0.065, 0.888, t), (0.012, 0.006, 0.015), 0.001)
        for s in SIDES:
            point = Vector((s * 0.19, 0.73, t))
            band("Manifold retaining flange", engine, "metal", point, X, 0.038, 0.009, 16, 0.017)
            for sign in SIDES:
                bolt(
                    "Manifold stud",
                    engine,
                    "gold",
                    point + 0.032 * sign * Z + s * 0.004 * X,
                    s * X,
                    0.005,
                    0.009,
                )
    for s in SIDES:
        p = Vector((0.172, 0.832, 1.15 + s * 0.235))
        band("Rail support", engine, "cast", p, Z, 0.022, 0.015, 16)
        block("Rail bracket", engine, "cast", p - 0.021 * Y, (0.017, 0.041, 0.016), 0.002)
    filler = Vector((-0.093, 0.865, 1.24))
    turn(
        "Oil filler",
        engine,
        "black",
        filler,
        Y,
        [(0, 0.033), (0.008, 0.033), (0.010, 0.036), (0.019, 0.035)],
        18,
    )
    block("Oil filler grip", engine, "gold", filler + Y * 0.021, (0.052, 0.008, 0.009), 0.002)
    turbo = Vector((-0.36, 0.57, 1.11))
    band("Compressor joint band", engine, "metal", turbo, Z, 0.115, 0.014, 32, 0.006)
    band("Inlet hose", engine, "rubber", turbo - Z * 0.094, Z, 0.051, 0.071, 20, 0.009)
    for z in (-0.119, -0.073):
        band("Compressor inlet clamp", engine, "metal", turbo + z * Z, Z, 0.054, 0.008, 20)
        bolt("Inlet clamp worm drive", engine, "gold", turbo + z * Z + Y * 0.053 - X * 0.012, X, 0.006, 0.024, 8)
    for i in range(8):
        p = turbo + 0.08 * (X * cos(tau * i / 8) + Y * sin(tau * i / 8)) - 0.032 * Z
        pin("Compressor through bolt", engine, p, -Z, 0.006)
    for z in (0.80, 0.96):
        p = Vector((0.48, 0.707, z))
        band("Battery terminal clamp", engine, "gold", p, Y, 0.019, 0.012, 16, 0.006)
        bolt("Terminal nut", engine, "metal", p + 0.005 * Y, Y, 0.009, 0.009)


def apply_touring():
    root = bpy.data.objects["Aurora_S1"]
    if root.get("design_version") == "S1 Touring 01":
        raise ValueError("This source already has Touring detailing")
    bpy.context.view_layer.update()
    # These are 24 adjoining single-sided veneer patches and two livery
    # strips in the original cockpit, each an intentionally open quad.
    for obj in bpy.data.objects["Cockpit"].children_recursive:
        if (
            obj.name.startswith(("Blue dashboard fascia", "Passenger fascia white stripe"))
            and obj.type == "MESH"
            and len(obj.data.polygons) == 1
            and len(obj.data.vertices) == 4
        ):
            obj["qa_open_surface"] = True
    wheel_set()
    corner_parts()
    arches()
    ends()
    hard_trim()
    cockpit_trim()
    drivetrain_trim()
    root["design_version"] = "S1 Touring 01"
    bpy.context.view_layer.update()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--master", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    if args.output.exists() or args.output.suffix != ".blend":
        parser.error("Use a new .blend candidate path")
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    apply_touring()
    args.output.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=False)


if __name__ == "__main__":
    main()
