"""Build the 05/A & 05/B high detail kit against the original Pinnacle V12 rig."""

import argparse
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


def make_caster(model="Pinnacle V12"):
    """Strip fittings from the sun silhouette before reducing the fixed coachwork."""
    import bmesh
    from veloce_form import frames, tuples, PIGMENTS

    bpy.context.view_layer.update()
    shape = bmesh.new()
    for group in ("Jade", "Vanes", "Back", "Carbon"):
        for ob in tuples(group):
            # Master sections share an origin. Tyres cast from their own pivots.
            if max(ob.dimensions) >= 0.095:
                shape.from_mesh(ob.data)
    mesh = bpy.data.meshes.new(model + " race shadow")
    shape.to_mesh(mesh)
    shape.free()
    proxy = bpy.data.objects.new(model + " race shadow", mesh)
    frame = bpy.data.collections.new(model + " / Caster")
    bpy.context.scene.collection.children.link(frame)
    frame.objects.link(proxy)
    proxy["trim_finish"] = 4
    reduction = proxy.modifiers.new("Sun silhouette", "DECIMATE")
    reduction.ratio = min(0.2, 3600 / max(1, sum(len(face.vertices) - 2 for face in mesh.polygons)))
    reduction.use_collapse_triangulate = True
    PIGMENTS["Caster"] = "000000"
    frames["Caster"] = frame
    return proxy


def bind_editable_cockpit(frames, tuples):
    """Preserve the game axes in the editable scene without baking transforms."""
    from math import radians
    from mathutils import Vector

    cockpit = bpy.data.objects["Cockpit"]
    wheel = bpy.data.objects["cockpit_steering"]
    wheel.location = (0.282, -0.091, 0.610)
    axes = {
        "Rim": (282, 610, 91),
        "shifter": (0, 470, 40),
        "pedal_brake": (292, 410, 609),
        "pedal_clutch": (421, 410, 609),
        "pedal_throttle": (183, 410, 609),
        "paddle_up": (178, 595, 137),
        "paddle_down": (386, 595, 137),
        "oil_needle": (-168, 573, 225),
        "water_needle": (-238, 573, 225),
        "brake_needle": (-308, 573, 225),
    }
    for i, button in enumerate(("lights", "wipers", "hazard", "dim", "lamp")):
        axes[button + "_lever"] = (42 * (2 - i), 573, 242)
    for i, dial in enumerate(("fan", "temperature", "distribution")):
        axes[dial + "_spindle"] = (68 * (1 - i), 484, 180)
    for group, (x, y, z) in axes.items():
        pivot = wheel
        if group != "Rim":
            pivot = bpy.data.objects.new("05 / " + group, None)
            pivot.empty_display_size = 0.02
            frames[group].objects.link(pivot)
            pivot.parent = cockpit
            pivot.location = Vector((x, -z, y)) * 0.001
        bpy.context.view_layer.update()
        for part in tuples(group):
            part.parent = pivot
            part.matrix_parent_inverse = pivot.matrix_world.inverted()
    bpy.data.objects["active_wing"].rotation_euler.x = radians(10)


def light_variants(out):
    """Make a low-setting body, cockpit and opponent silhouettes from the same master.

    Do not merge the actuators, their local axes or tyre contact geometry.
    Protect the border vertices where the roof, glass and wing skins meet.
    """
    from veloce_form import frames, tuples, save_parts, PIGMENTS
    original = dict(frames)
    parts = {g: tuples(g) for g in original}
    simplified, copies = {}, []
    visible = {"Continuous cabin floor", "Rear compartment", "Seat shell", "Head pad",
               "Woven shoulder web", "Seat bolster", "Carbon instrument beam",
               "Quilted backrest", "Door inner panel", "Leather crash pad"}
    preserve = {"Gate recess", "Shifter guide", "Carbon console bridge", "Driver stop",
                "Instrument recess", "Instrument ink", "Front footwell seal",
                "Roof headliner", "Window reveal", "Canopy return", "Carbon door cartridge",
                "Continuous cabin floor", "Door inner panel", "Rear compartment",
                "Upper rear closeout", "Front footwell seal", "Rear bulkhead seal"}
    skip = {"Grip stitch", "Harness slide", "Belt binding", "Seat twin stitch",
            "Mat grooves", "Door seam", "Seat pleat", "Armrest welt",
            "Pedal insert", "Paddle grip", "Bobbin", "Rotor drilling", "Grip seam",
            "Tunnel fine welt", "Hand cross stitch", "Leather welt", "French topstitch",
            "Knurled selector neck", "Countersunk cap", "Hex recess", "Socket"}
    try:
        for group, objects in parts.items():
            body = group in PIGMENTS
            for source in objects:
                name = source.name.split(".")[0]
                if name in skip and group != "Bright":
                    continue
                destinations = [group]
                if group == "Tub" and name in visible:
                    destinations.append("Harness" if name == "Woven shoulder web" else "Cabin")
                for dst in destinations:
                    if dst not in simplified:
                        simplified[dst] = bpy.data.collections.new("Road / " + dst)
                        bpy.context.scene.collection.children.link(simplified[dst])
                    obj = source.copy()
                    copies.append(obj)
                    simplified[dst].objects.link(obj)
                    if (len(obj.data.polygons) <= 8 or group in ("Caster", "Stop", "Pearl", "Leds")
                            or (name in preserve and group==dst)):
                        continue
                    ratio = .34 if body else .53
                    if dst in ("Cabin","Harness"):
                        ratio = .17
                    elif group.startswith(("Rim","Tyre")) and group!="Rim":
                        ratio = .29
                    elif group in ("Jade","Carbon","Clear","SideL","SideR"):
                        ratio = .29
                    elif name in ("Seat bolster","Anatomical suede grip"):
                        ratio = .35 if name=="Seat bolster" else .62
                    dec = obj.modifiers.new("Lightweight", "DECIMATE")
                    dec.ratio=ratio
                    dec.use_collapse_triangulate=True
                    if name in ("Coachwork pontoon","Spine scuttle","Rolled arch","Panoramic windscreen",
                                "Roof cap","Bodyside pane","Door and return","Wing cheek"):
                        # DECIMATE has no boundary-lock flag. Mark the shared
                        # boundaries as expensive to collapse using a vertex group.
                        import bmesh
                        obj.data=obj.data.copy()
                        bm=bmesh.new()
                        bm.from_mesh(obj.data)
                        bm.verts.index_update()
                        border=[v.index for v in bm.verts if v.is_boundary]
                        bm.free()
                        vg=obj.vertex_groups.new(name="Joint")
                        vg.add(border,1.0,"REPLACE")
                        dec.vertex_group=vg.name
                        dec.invert_vertex_group=True
                        dec.vertex_group_factor=100.
        frames.update(simplified)
        def external(group):
            return group in PIGMENTS or group in ("Harness","Cabin")
        save_parts(out / "grid.npz", [g for g in simplified if external(g)])
        save_parts(out / "lite.npz", [g for g in simplified if not external(g)])
    finally:
        frames.clear()
        frames.update(original)
        for obj in copies:
            bpy.data.objects.remove(obj, do_unlink=True)
        for collection in simplified.values():
            bpy.data.collections.remove(collection)


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from pinnacle_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/pinnacle/Pinnacle-V12.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    assert "cockpit_steering" in bpy.data.objects and "wheel_spin_fl" in bpy.data.objects
    if args.only == "cabin":
        from veloce_form import COLORS

        COLORS.update({3: "00c6c1", 5: "282932", 12: "08afa9", 18: "009592"})
    if args.only != "cabin":
        body()
        proxy = make_caster()
        save_parts(out / "body.npz", list(frames))
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from pinnacle_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.only is None:
        light_variants(out)
    if args.editable:
        target = out / "Pinnacle-V12-05.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = o.name.startswith("mirror-") or (
                o.parent
                and o.parent.name == "windscreen-wiper-pivot"
            )
            if o.name in ("cockpit-instrument-display", "pinnacle-aero-display"):
                main = o.name == "cockpit-instrument-display"
                o.location = (0.282, -0.221, 0.750) if main else (-0.238, -0.236, 0.513)
                o.scale = (1, 1, 1.14) if main else (0.83, 1, 0.64)
                keep = True
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        for group, frame in frames.items():
            frame.name = "Pinnacle V12 / " + group
        bpy.data.objects["active_wing"].location = (0, 2.1, 1.016)
        for mirror in ("left-door-mirror", "right-door-mirror"):
            bpy.data.objects[mirror].location.y = -0.402
            bpy.data.objects[mirror].location.z = 0.785
        for name, anchor in {
            "PodL": "left-door-mirror",
            "PodR": "right-door-mirror",
            "Wing": "active_wing",
            "WingLip": "active_wing",
        }.items():
            if name in frames:
                for ob in tuples(name):
                    ob.parent = bpy.data.objects[anchor]
        for group, side in (("RimL", 1), ("RimR", -1), ("TyreL",1), ("TyreR",-1), ("BrakeL", 1), ("BrakeR", -1)):
            if group not in frames:
                continue
            for ob in tuples(group):
                second = ob.copy()
                frames[group].objects.link(second)
                axle = "wheel_spin_" if group.startswith(("Rim","Tyre")) else "wheel_"
                suffix = "l" if side > 0 else "r"
                ob.parent = bpy.data.objects[axle + "f" + suffix]
                second.parent = bpy.data.objects[axle + "r" + suffix]
                if group.startswith("Tyre"):
                    second.scale.x=282/245
        from veloce_form import materials

        if "Rim" in frames:
            bind_editable_cockpit(frames, tuples)
        for group in ("RimL", "RimR"):
            if group not in frames:
                continue
            for part in tuples(group):
                # Match the in-game per-vertex finishes while editing the rims.
                finish = part["trim_finish"]
                if finish in materials:
                    part.data.materials[0] = materials[finish]
        for g in ("Clear", "SideL", "SideR"):
            if g in frames:
                mat = tuples(g)[0].active_material
                mat.diffuse_color = (0.21, 0.29, 0.34, 0.18)
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)


if __name__ == "__main__":
    main()
