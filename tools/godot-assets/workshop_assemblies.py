"""Build detached workshop assemblies from the Aurora and Veloce Blender masters."""

import argparse
import sys
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from asset_metadata import snapshot_properties
from aurora_mechanics import involute_gear, mating_helix, perforated_rotor

REPO = Path(__file__).resolve().parents[2]
MASTERS = {"aurora": "Aurora-S1", "veloce": "Veloce-GT"}
TAGS = ("fl", "fr", "rl", "rr")
SECTIONS = {
    "aurora": ("suspension", "chassis", "gearing", "brakes"),
    "veloce": ("engine", "gearing", "suspension", "chassis", "brakes"),
}


def point(value):
    """Convert a game-space point into Blender coordinates."""
    x, y, z = value
    return Vector((x, -z, y))


def branch(obj):
    return {obj, *obj.children_recursive}


def reparent(obj, parent):
    original = obj.matrix_world.copy()
    obj.parent = parent
    obj.matrix_world = original


def group(name, parent, position=(0, 0, 0), **extras):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_world = Matrix.Translation(position)
    for key, value in extras.items():
        obj[key] = value
    return obj


def material(name, color, metallic, roughness):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


def finish(obj, name, parent, mat, **extras):
    obj.name = name
    obj.data.materials.append(mat)
    reparent(obj, parent)
    for key, value in extras.items():
        obj[key] = value
    return obj


def shaft(name, parent, mat, start, end, radius, *, tip=None, sides=24, **extras):
    axis = end - start
    bpy.ops.mesh.primitive_cone_add(
        vertices=sides, radius1=radius, radius2=radius if tip is None else tip,
        depth=axis.length, location=(start + end) * 0.5,
        rotation=axis.to_track_quat("Z", "Y").to_euler(),
    )
    obj = finish(bpy.context.object, name, parent, mat, **extras)
    for face in obj.data.polygons:
        face.use_smooth = sides > 8 and len(face.vertices) == 4
    return obj


def housing(name, parent, mat, position, size, radius=0.006, **extras):
    bpy.ops.mesh.primitive_cube_add(size=1, location=position)
    obj = bpy.context.object
    obj.data.transform(Matrix.Diagonal((*size, 1)))
    bevel = obj.modifiers.new("Machined edges", "BEVEL")
    bevel.width = radius
    bevel.segments = 2
    obj.modifiers.new("Corner normals", "WEIGHTED_NORMAL")
    return finish(obj, name, parent, mat, **extras)


def pipe(name, parent, mat, points, radius, **extras):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 8
    curve.bevel_depth = radius
    curve.bevel_resolution = 3
    curve.use_fill_caps = True
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for vertex, position in zip(spline.bezier_points, points):
        vertex.co = position
        vertex.handle_left_type = vertex.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj, name, parent, mat, **extras)


def named_materials(car):
    return {
        "cast": material("Workshop cast aluminium", (0.24, 0.28, 0.32), 0.64, 0.41),
        "steel": material("Workshop machined steel", (0.58, 0.64, 0.70), 0.76, 0.26),
        "black": material("Workshop graphite coating", (0.040, 0.052, 0.064), 0.40, 0.45),
        "rubber": material("Workshop rubber", (0.022, 0.025, 0.028), 0.05, 0.58),
        "accent": material(
            "Workshop spring enamel " + car,
            (0.51, 0.24, 0.045) if car == "veloce" else (0.48, 0.026, 0.042),
            0.30, 0.32,
        ),
        "blue": material("Workshop GT oxide blue", (0.046, 0.12, 0.20), 0.48, 0.34),
    }


def category_group(name, parent, category, tier):
    return group(name, parent, componentCategory=category, componentTier=tier)


def spring_mounts(source, metal):
    for spring in list(source.children_recursive):
        if spring.get("native_motion") != "spring":
            continue
        tag = spring["wheel_tag"]
        spring.data.materials[0] = metal["accent"]
        low = point(spring["wheel_mount"])
        top = point(spring["chassis_mount"])
        axis = (top - low).normalized()
        for label, t, role in (("lower", 0.15, "spring_seat_lower"), ("upper", 0.81, "spring_seat_upper")):
            seat = low.lerp(top, t)
            # Unlike the spring, each seat translates with its end of the damper.
            kwargs = {key: snapshot_properties(spring[key]) for key in
                      ("wheel_tag", "wheel_mount", "chassis_mount", "rest_start", "rest_end", "wheel_motion_ratio")}
            shaft(f"Veloce-{tag}-{label}-spring-seat", spring.parent, metal["cast"],
                  seat - axis * 0.009, seat + axis * 0.009, 0.048, native_motion=role, **kwargs)
        shaft(f"Veloce-{tag}-fixed-strut-plate", spring.parent, metal["black"],
              top - axis * .011, top + axis * .017, .060)
        for shift in (-.036, .036):
            fastener = top + Vector((0, shift, .019))
            shaft(f"Veloce-{tag}-tower-stud", spring.parent, metal["steel"],
                  fastener, fastener + Vector((0, 0, .011)), .007, sides=6)


def machined_veloce_rotor(source, spin, tag, lateral, metal):
    # The fitted wheel mesh supplies the envelope, center and rotating parent.
    center = source.matrix_world.translation.copy()
    outer = max(source.dimensions.x, source.dimensions.y)/2
    thickness = source.dimensions.z
    inner = outer*(.53 if tag.startswith("f") else .57)
    verts, faces = perforated_rotor(inner, outer, thickness, 26 if tag.startswith("f") else 22, .0042)
    carrier = group(f"GT-{tag}-rotating-brake-disc", spin, center,
                    explosion=[lateral.x*.20,0,0])
    mesh = bpy.data.meshes.new("GT-cross-drilled-steel-track")
    mesh.from_pydata([point(vert) for vert in verts], [], faces)
    mesh.update()
    disc = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.scene.collection.objects.link(disc)
    disc.parent = carrier
    disc.data.materials.append(metal["steel"])
    disc["sensor"] = "brakes"
    shaft("GT-floating-rotor-bell", carrier, metal["cast"],
          center-lateral*.009, center+lateral*.021, inner+.001)
    for index in range(10):
        angle = index*2*pi/10
        fastener = center+Vector((0,cos(angle)*inner*.88,sin(angle)*inner*.88))
        shaft("Rotor-bell-fastener", carrier, metal["black"],
              fastener+lateral*.020, fastener+lateral*.024, .006, sides=8)
    return carrier


def axle_structure(parent, geometry, metal, car, tier):
    group_root = group("Workshop-subframes", parent)
    for axle in ("f", "r"):
        left = geometry["corners"][axle + "l"]
        right = geometry["corners"][axle + "r"]
        # The crossmember bush centres are the actual chassis ends of the links.
        for location in ("front", "rear"):
            key = f"arm_{location}_mount"
            a, b = point(left[key]), point(right[key])
            center = (a + b) / 2 + Vector((0, 0, -.025))
            if car == "veloce":
                pipe(f"GT-{axle}-{location}-formed-crossmember", group_root, metal["black"],
                     [a, a.lerp(center, .35), center, b.lerp(center, .35), b], .026)
            else:
                housing(f"S1-{axle}-{location}-pressed-crossmember", group_root, metal["black"],
                        center, ((a-b).length, .063, .047))
        for side in ("l", "r"):
            tag = axle + side
            corner = geometry["corners"][tag]
            top = point(corner["strut_top"])
            front = point(corner["arm_front_mount"])
            rear = point(corner["arm_rear_mount"])
            outboard = 1 if side == "l" else -1
            if car == "aurora":
                # Close the pressed frame under the inner arm bushes. The
                # brace foot previously ended between the two crossmembers.
                middle = rear.lerp(front, .5)
                housing(f"S1-{tag}-side-rail", group_root, metal["black"],
                        middle + Vector((0, 0, -.031)), (.073, (rear-front).length+.045, .045))
                foot = rear.lerp(front, .40)
                housing(f"S1-{tag}-brace-foot", group_root, metal["cast"],
                        foot + Vector((0, 0, -.005)), (.081, .085, .045))
                for sign in (-1, 1):
                    head = foot + Vector((outboard*.029, sign*.03, .014))
                    shaft(f"S1-{tag}-foot-bolt", group_root, metal["steel"], head,
                          head + Vector((0, 0, .012)), .008, sides=6)
                if axle == "f":
                    # Bridge the rack housing and the roll-bar mounts to the cradle.
                    inner = point((outboard*.194, .35, 1.15))
                    shaft(f"S1-{tag}-rack-support", group_root, metal["cast"],
                          rear, inner, .022, sides=12)
                    shaft(f"S1-{tag}-rack-band", group_root, metal["steel"],
                          inner-Vector((.012,0,0)), inner+Vector((.012,0,0)), .035)
                    link = point((outboard*.44,.214,1.5))
                    shaft(f"S1-{tag}-anti-roll-outrigger", group_root, metal["black"],
                          front + Vector((0, 0, -.025)), link, .023, sides=12)
            for pivot, end in ((front, "front"), (rear, "rear")):
                # Touring supplies actual sleeves, bushings and bolts on
                # the individual moving arms in its master.
                if car == "aurora" and parent.get("design_version") == "S1 Touring 01":
                    continue
                offset = Vector((0, .025, 0))
                shaft(f"{tag}-{end}-bonded-bush", group_root, metal["rubber"],
                      pivot - offset, pivot + offset, .026)
                shaft(f"{tag}-{end}-pivot-bolt", group_root, metal["steel"],
                      pivot - offset * 1.28, pivot + offset * 1.28, .011, sides=6)
            pipe(f"{car}-{tag}-strut-tower-brace", group_root, metal["black"],
                 [rear.lerp(front,.40), top + Vector((-outboard*.10, .075, -.16)), top], .027)
            if car != "veloce" or not tier:
                continue
            upgrade = category_group(f"damper-reservoir-{tag}", group_root, "dampers", tier)
            reservoir = top + Vector((-outboard * .13, .10, -.09))
            direction = Vector((0, .045 + .008 * tier, 0))
            shaft("Remote-damper-reservoir", upgrade, metal["blue"] if tier == 1 else metal["accent"],
                  reservoir - direction, reservoir + direction, .021 + .002 * tier)
            shaft("Damper-reservoir-adjuster", upgrade, metal["steel"],
                  reservoir + direction, reservoir + direction*1.25, .013, sides=8)
            pipe("Damper-reservoir-hose", upgrade, metal["rubber"],
                 [reservoir + direction, reservoir + Vector((0,.086,.032)), top], .007)
    return group_root


def wheel_parts(geometry, metal, car, tier):
    selected = set()
    for tag in TAGS:
        steer = bpy.data.objects["wheel_" + tag]
        spin = bpy.data.objects["wheel_spin_" + tag]
        hub = point(geometry["corners"][tag]["hub"])
        side = 1 if tag.endswith("l") else -1
        lateral = Vector((side, 0, 0))
        selected.update((steer, spin))
        if car == "aurora":
            for obj in steer.children:
                if obj.get("assembly") == "brakes":
                    selected.update(branch(obj))
            selected.update(obj for obj in spin.children if obj.name.startswith(("Forged wheel hub", "Wheel lug")))
            rotor = next(obj for obj in spin.children if obj.name.startswith("Vented brake disc"))
            track = sum((rotor.matrix_world @ Vector(corner) for corner in rotor.bound_box), Vector())/8
            carrier = group(f"S1-{tag}-rotating-brake-disc", spin, track, explosion=[side*.20,0,0])
            for obj in list(spin.children):
                if obj.get("assembly") == "brakes":
                    reparent(obj, carrier)
            selected.update(branch(carrier))
            caliper = next(obj for obj in steer.children_recursive if obj.name.startswith("Four piston fixed caliper"))
            for obj in steer.children_recursive:
                if obj.name.startswith(("Four piston fixed caliper", "Opposed piston casing",
                                        "Piston retainer", "Caliper bridge", "Bleeder screw",
                                        "Caliper name", "Inboard caliper", "Crossover tube")):
                    obj["explosion"] = [side*.08, .08, .10]
                    obj["sensor"] = "brakes"
            pad_center = caliper.matrix_world.translation.copy()
            pad_center.x = track.x
            for index, width in enumerate((-.015, .015)):
                pad_at = pad_center + lateral*width
                pad = housing(f"S1-{tag}-pad-{index}", steer, metal["black"],
                              pad_at, (.008,.045,.112), .002, native_motion="brake_pad",
                              side=side*(1 if index == 0 else -1), stroke=.002)
                # Pad, shim and both pistons form one sliding assembly on
                # each cheek. The red pressure body stays on the upright.
                outward = lateral * (-1 if index == 0 else 1)
                housing(f"S1-{tag}-pad-shim-{index}", pad, metal["steel"],
                        pad_at + outward * .005, (.002, .047, .116), .0006)
                for end in (-1, 1):
                    seat = pad_at + Vector((0, 0, end * .041))
                    shaft(f"S1-{tag}-hydraulic-piston-{index}", pad, metal["steel"],
                          seat + outward * .006, seat + outward * .025, .017, sides=16)
                    shaft(f"S1-{tag}-piston-seal-{index}", pad, metal["rubber"],
                          seat + outward * .008, seat + outward * .011, .018, sides=16)
                selected.update(branch(pad))
        else:
            # The master contains the casting and rotor as separate wheel meshes.
            for obj in steer.children_recursive:
                source_name = obj.get("source_name", "")
                if source_name.startswith(("fixed-caliper-half", "caliper-bridge")):
                    obj["sensor"] = "brakes"
                    obj["explosion"] = [side*.08, .08, .10]
                    selected.add(obj)
                elif obj in spin.children and obj.type == "MESH" and obj.dimensions.z < .04:
                    selected.update(branch(machined_veloce_rotor(obj, spin, tag, lateral, metal)))
            carrier = group(f"GT-{tag}-wheel-bearing", steer, hub)
            shaft("Machined-wheel-bearing", carrier, metal["cast"],
                  hub - lateral * .102, hub + lateral * .029, .058)
            shaft("Center-lock-hub", spin, metal["steel"],
                  hub + lateral * .020, hub + lateral * .054, .046, sides=12)
            selected.update(branch(carrier))
            selected.add(next(obj for obj in spin.children if obj.name.startswith("Center-lock-hub")))
            for index, width in enumerate((-.032, .055)):
                pad_at = hub + lateral * width + Vector((0, -.162, 0))
                pad = housing(f"GT-{tag}-pad-{index}", steer, metal["black"],
                              pad_at, (.009,.027,.049), .003,
                              native_motion="brake_pad", side=side * (1 if index == 0 else -1), stroke=.002)
                selected.add(pad)
            # Factory and upgraded ducts share a stable parent for mixed installations.
            duct_parent = group(f"GT-{tag}-brake-air-feed", steer, hub)
            duct = category_group("Brake-air-duct", duct_parent, "brakeCooling", tier)
            duct_start = hub - lateral * .17 + Vector((0,-.16,-.027))
            duct_end = hub - lateral * .036 + Vector((0,-.10,0))
            pipe("Brake-duct-hose", duct, metal["rubber"],
                 [duct_start, duct_start.lerp(duct_end,.62)+Vector((0,-.027,-.018)), duct_end], .016 + tier*.005)
            shaft("Brake-duct-collar", duct, metal["blue"] if tier else metal["cast"],
                  duct_start, duct_start + Vector((0,.023,0)), .023 + tier*.006)
            selected.update(branch(duct_parent))
    return selected


def veloce_engine(metal, tier):
    engine = bpy.data.objects["V6-30TT"]
    # The engine assembly ends at the detachable downpipe flanges.
    excluded = {obj for obj in engine.children if obj.get("source_name") == "Downpipe"}
    cooler_names = {"Charge-cooler", "Cooler-fin"}
    cooler = category_group(f"cooling-tier-{tier}", engine, "cooling", tier)
    for obj in list(engine.children):
        name = obj.get("source_name")
        if name in cooler_names:
            reparent(obj, cooler)
            obj["sensor"] = "coolant"
        elif name in ("Crankcase", "Sump", "Intake-plenum"):
            obj["sensor"] = "oil"
            if name != "Intake-plenum":
                obj["cutawayOpacity"] = .38
    cooler["explosion"] = [0, 0, .22]
    fan_center = point((0, .422, 1.950))
    fan = group("V6-radiator-fan", cooler, fan_center, motion="fan")
    shaft("Radiator-fan-motor", fan, metal["black"], fan_center,
          fan_center+Vector((0,-.016,0)), .033)
    for blade in range(7):
        angle = blade*2*pi/7
        radial = Vector((cos(angle),0,sin(angle)))
        sweep = Vector((-sin(angle),0,cos(angle)))
        shaft("Radiator-fan-vane", fan, metal["black"],
              fan_center+radial*.028, fan_center+radial*.078+sweep*.019, .014,
              tip=.007, sides=10)
    if tier:
        for side in (-1, 1):
            x = side * .29
            center = point((x,.40,1.78))
            housing("Auxiliary-liquid-cooler", cooler, metal["black"],
                    center, (.11,.035,.11 + tier*.03), sensor="coolant")
            for row in range(9):
                housing("Oil-cooler-fin", cooler, metal["steel"],
                        center + Vector((0,-.020,(row-4)*.009)), (.095,.008,.003), .001, sensor="oil")
    core = group("V6-cutaway-train", engine, revealAt="working")
    shaft("Forged-V6-crank", core, metal["steel"], point((0,.415,1.105)), point((0,.415,1.625)),
          .021, motion="shaft", axis="z", sensor="oil")
    for side in (-1, 1):
        bank = bpy.data.objects[f"Three-cylinder-bank-{side}"]
        for cover in bank.children:
            if cover.get("source_name") in ("Cam-cover", "Cylinder-head"):
                cover["cutawayOpacity"] = .32
                cover["sensor"] = "oil"
                cover["explosion"] = [side*.16, .16, 0]
                if cover.get("source_name") == "Cam-cover":
                    cover.data.materials[0] = metal["blue"]
        # Use bank-local cylinder axes, so each piston moves on its inclined bore.
        bpy.context.view_layer.update()
        local = bank.matrix_world
        group_root = group(f"V6-bank-{side}-internals", bank)
        group_root["revealAt"] = "working"
        pack = category_group(f"V6-bank-{side}-internals-tier-{tier}", group_root, "internals", tier)
        pack.matrix_world = local
        for index, z in enumerate((-.165,0,.165)):
            phase = index * 4*pi/3 + (pi/3 if side == 1 else 0)
            center = local @ Vector((0, z, .072))
            up = (local.to_3x3() @ Vector((0,0,1))).normalized()
            piston = shaft("V6-piston-crown", pack, metal["accent"] if tier else metal["steel"],
                          center-up*.019, center+up*.027, .036, motion="piston", phase=phase, sensor="oil")
            for offset in (-.009, .006, .017):
                shaft("Piston-ring", piston, metal["black"], center+up*offset, center+up*(offset+.002), .037)
            shaft("V6-connecting-rod", pack, metal["cast"], center-up*.117, center-up*.014,
                  .011, tip=.008, motion="connectingRod", phase=phase, sensor="oil")
            for offset, label in ((-.035, "intake"), (.035, "exhaust")):
                head = local @ Vector((offset, z, .132))
                valve = shaft(f"V6-{label}-valve", pack, metal["cast"], head, head+up*.072,
                              .007, motion="valve", phase=phase, sensor="oil")
                shaft("Valve-poppet", valve, metal["steel"], head, head+up*.004, .015)
        # The visible compressor wheel spins on its physical transverse shaft.
        # The turbine housing and charge pipes remain the exact fitted meshes.
        start = point((side*.388,.47,1.435))
        axis = Vector((side,0,0))
        compressor = group(f"V6-turbo-impeller-{side}", engine, start, motion="shaft",
                           axis="x", ratio=1.85)
        shaft("Compressor-nut", compressor, metal["steel"], start-axis*.015, start+axis*.009, .013, sides=8)
        for blade in range(9):
            angle = blade * 2*pi/9
            radial = Vector((0,cos(angle),sin(angle)))
            shaft("Compressor-impeller-vane", compressor, metal["cast"],
                  start+radial*.014-axis*.007, start+radial*.035, .004, tip=.002, sides=8)
    induction = category_group(f"induction-tier-{tier}", engine, "induction", tier)
    for side in (-1,1):
        nozzle = point((side*.397,.47,1.435))
        direction = Vector((side,0,0))
        shaft("Machined-compressor-inlet", induction, metal["black"] if not tier else metal["blue"],
              nozzle, nozzle+direction*(.016+.006*tier), .034+.003*tier)
        shaft("Intake-clamp", induction, metal["steel"],
              nozzle+direction*.006, nozzle+direction*.010, .035+.003*tier)
    plate = point((0,.646,1.585))
    shaft("V6-throttle-butterfly", induction, metal["steel"], plate+Vector((0,-.004,0)),
          plate+Vector((0,.004,0)), .036, motion="throttle")
    return branch(engine) - excluded


def gear(name, parent, mat, position, teeth, module, twist, **extras):
    verts, faces = involute_gear(teeth, module, thickness=.014, bore=.0095, helix=twist)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world = Matrix.Translation(position) @ Matrix.Rotation(pi/2, 4, "X")
    return finish(obj, name, parent, mat, **extras)


def veloce_gearing(metal, tier):
    drive = bpy.data.objects["Six-speed-DCT-and-final-drive"]
    exact = {obj for obj in drive.children if obj.get("source_name") in
             ("Bell-housing", "Dual-clutch-case", "Gearbox-case-rib")}
    for case in exact:
        case["cutawayOpacity"] = .16
        case["sensor"] = "gearbox"
        case["explosion"] = [0, -.20, 0]
    # 67 mm between shafts. The odd/even layshafts alternate along the input axis.
    pack = group("DCT-service-cutaway", drive, revealAt="working")
    clutches = category_group(f"dual-clutch-tier-{tier}", pack, "clutch", tier)
    for index, radius in enumerate((.094,.066)):
        z = .978 - .043 * index
        start = point((0,.395,z))
        clutch = group(f"DCT-{'odd' if index == 0 else 'even'}-clutch", clutches, start,
                       motion="clutch", axis="z", coupled_to_input=index==0)
        for plate in range(5 + tier):
            center = start + Vector((0, .005 * plate, 0))
            shaft("DCT-clutch-plate", clutch, metal["accent"] if plate % 2 else metal["steel"],
                  center, center + Vector((0,.003,0)), radius, sensor="clutch")
    transmission = category_group(f"transmission-tier-{tier}", pack, "transmission", tier)
    for index, (driven, driving) in enumerate(((47,15),(42,19),(36,21),(31,23),(27,25),(26,29))):
        z = .842 - index*.060
        x = .067 if index%2 == 0 else -.067
        module = .134/(driven+driving)
        twists = mating_helix(driving, driven)
        for shaft_id, (x_pos, teeth, twist) in enumerate(((0, driving, twists[0]), (x, driven, twists[1]))):
            ratio = driving / driven if shaft_id else 1.0
            cog = gear(f"DCT-ratio-{index+1}-{'driven' if shaft_id else 'input'}", transmission,
                       metal["steel"] if shaft_id else metal["cast"], point((x_pos,.395,z)),
                       teeth, module, twist, motion="gearshaft", axis="z", tooth_count=teeth,
                       ratio=ratio, direction=(-1 if shaft_id else 1), sensor="gearbox")
            # At rest, place one flank of the mating gear in the opposing gap.
            if shaft_id:
                cog.matrix_basis = cog.matrix_basis @ Matrix.Rotation(pi/teeth, 4, "Z")
        if tier:
            sleeve = point((x,.395,z-.013))
            shaft("Reinforced-synchronizer", transmission, metal["accent"],
                  sleeve, sleeve + Vector((0,.004+tier*.001,0)), .021+tier*.003, sensor="gearbox")
    for index, x in enumerate((0,.067,-.067)):
        shaft("DCT-input-shaft" if x == 0 else f"DCT-layshaft-{index}", pack, metal["steel"],
              point((x,.395,.49)), point((x,.395,.90)), .009, motion="shaft", axis="z",
              ratio=1.0 if x == 0 else -.61, sensor="gearbox")
    actuator = point((.105,.408,.750))
    selector = group("DCT-selector-drum", pack, actuator, motion="selector")
    shaft("Mechatronic-selector-drum", selector, metal["cast"], actuator,
          actuator+Vector((0,.145,0)), .019, sensor="gearbox")
    for index in range(4):
        pin = actuator + Vector((.015, .027*index, 0))
        shaft("Selector-drum-dog", selector, metal["accent"], pin, pin+Vector((.011,0,0)), .004)
    return {drive, *exact, *branch(pack)}


def choose_aurora(section, tier):
    names = {"suspension": ["Suspension"], "chassis": ["Chassis", "Suspension", "Driveline"],
             "gearing": ["Gearbox"], "brakes": ["Brakes"]}[section]
    selected = set().union(*(branch(bpy.data.objects[name]) for name in names))
    if section == "gearing":
        for obj in selected:
            if obj.name.startswith(("Clutch bellhousing", "Transmission reinforcing rib")):
                obj["cutawayOpacity"] = .18
    if section == "suspension":
        selected.update(obj for obj in bpy.data.objects["Chassis"].children
                        if obj.name.startswith(("Fixed strut tower", "Strut mount rubber", "Strut tower stud")))
    categories = {
        "suspension": {"dampers", "brakeCooling"}, "chassis": {"dampers", "brakeCooling"},
        "gearing": {"clutch", "transmission"}, "brakes": {"brakeCooling"},
    }[section]
    for obj in bpy.data.objects["Upgrade hardware"].children:
        if tier and obj.get("componentTier") == tier and obj.get("componentCategory") in categories:
            obj["source_visible"] = True
            selected.update(branch(obj))
    return selected


def choose_veloce(root, section, tier, metal):
    if section == "engine":
        return veloce_engine(metal, tier)
    if section == "gearing":
        return veloce_gearing(metal, tier)
    if section == "brakes":
        return set()
    suspension = bpy.data.objects["Inboard-suspension"]
    for obj in suspension.children_recursive:
        if obj.get("native_motion") in {"damper_body", "damper_rod"}:
            obj["sensor"] = "damperF" if obj["wheel_tag"].startswith("f") else "damperR"
    spring_mounts(suspension, metal)
    selected = branch(suspension)
    if section == "chassis":
        names = ("flat-undertray", "front-firewall", "rear-cabin-bulkhead", "sealed-cabin-floor",
                 "bent-roll-cage-side-rail", "cage-foot-plate", "windscreen-header-crossmember")
        selected.update(obj for obj in root.children_recursive if obj.name.startswith(names))
        selected.update(branch(bpy.data.objects["Six-speed-DCT-and-final-drive"]))
    return selected


def select_tree(root, container, selected):
    # Retain the nested Blender steering and spin transforms without picking up tyre siblings.
    for obj in list(selected):
        parent = obj.parent
        while parent and parent != root and parent.name != "Upgrade hardware":
            selected.add(parent)
            parent = parent.parent
    for obj in selected:
        if obj.parent not in selected:
            reparent(obj, container)
    selected.add(container)
    return selected


def export(car, section, tier, output, *, staged_master=None):
    master = staged_master or REPO / "art" / "vehicles" / car / (MASTERS[car] + ".blend")
    bpy.ops.wm.open_mainfile(filepath=str(master))
    root = bpy.data.objects["Aurora_S1" if car == "aurora" else "car-veloce"]
    geometry = snapshot_properties(root["vehicle_geometry"])
    metal = named_materials(car)
    container = group(f"{car}-{section}-workshop", None, vehicle_geometry=geometry,
                      asset_id=car, assembly_section=section, workshop_art_source=master.name)
    selected = choose_aurora(section, tier) if car == "aurora" else choose_veloce(root, section, tier, metal)
    if section in {"suspension", "chassis", "brakes"}:
        selected.update(wheel_parts(geometry, metal, car, tier))
    if section in {"suspension", "chassis"}:
        selected.update(branch(axle_structure(root, geometry, metal, car, tier)))
    # Keep the vehicle frame intact for hardpoints. Powertrain assemblies use a
    # fixed offset across all tiers so categories drop onto their stock mounts.
    selected = select_tree(root, container, selected)
    if section == "engine":
        container.location.y = 1.53
    elif section == "gearing":
        container.location.y = .35 if car == "aurora" else .79
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in selected:
        obj.hide_set(False)
        obj.select_set(True)
    filename = section + (f"-tier{tier}" if tier else "") + ".glb"
    target = (output if staged_master else output / car) / filename
    target.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(target), use_selection=True, export_format="GLB",
                             export_yup=True, export_apply=True, export_extras=True,
                             export_normals=True, export_materials="EXPORT",
                             export_cameras=False, export_lights=False, export_animations=False)
    print(f"APEX_WORKSHOP_EXPORT {target}", flush=True)


def main():
    arguments = argparse.ArgumentParser()
    arguments.add_argument("--output", type=Path, required=True)
    arguments.add_argument("--car", choices=(*MASTERS, "all"), default="all")
    arguments.add_argument("--sections", default="")
    arguments.add_argument("--tiers", default="0,1,2")
    args = arguments.parse_args(sys.argv[sys.argv.index("--") + 1:])
    cars = MASTERS if args.car == "all" else (args.car,)
    tiers = tuple(int(value) for value in args.tiers.split(","))
    for car in cars:
        sections = args.sections.split(",") if args.sections else SECTIONS[car]
        for section in sections:
            if section not in SECTIONS[car]:
                arguments.error(f"{car} does not rebuild {section}")
            for tier in tiers:
                export(car, section, tier, args.output)


if __name__ == "__main__":
    main()
