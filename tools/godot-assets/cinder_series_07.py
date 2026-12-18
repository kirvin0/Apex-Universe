"""Build the 07/A & 07/B high detail kit against the original Cinder V8 rig."""

import argparse
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


def make_caster():
    """Strip fittings from the sun silhouette before reducing the fixed coachwork."""
    import bmesh
    from veloce_form import frames, tuples, PIGMENTS

    bpy.context.view_layer.update()
    shape = bmesh.new()
    for group in ("Copper", "Black", "Cladding"):
        for ob in tuples(group):
            # Master sections share an origin. Tyres cast from their own pivots.
            if max(ob.dimensions) >= 0.095:
                shape.from_mesh(ob.data)
    mesh = bpy.data.meshes.new("Cinder race shadow")
    shape.to_mesh(mesh)
    shape.free()
    proxy = bpy.data.objects.new("Cinder race shadow", mesh)
    frame = bpy.data.collections.new("Cinder V8 / Caster")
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
    from mathutils import Vector
    from cinder_interior import AXES

    cockpit = bpy.data.objects["Cockpit"]
    wheel = bpy.data.objects["cockpit_steering"]
    axes = AXES
    for group, (x, y, z) in axes.items():
        pivot = wheel
        if group != "Rim":
            pivot = bpy.data.objects.new("07 / " + group, None)
            pivot.empty_display_size = 0.02
            frames[group].objects.link(pivot)
            pivot.parent = cockpit
            pivot.location = Vector((x, -z, y)) * 0.001
        bpy.context.view_layer.update()
        for part in tuples(group):
            part.parent = pivot
            part.matrix_parent_inverse = pivot.matrix_world.inverted()


def race_lod(out, original_body):
    """Cars without a first-person camera share the silhouette and paint breaks.
    Preserve the edges of adjoining painted panels. Reduce mechanical objects
    separately so the rotor, wheel and hub can never weld to one another.
    """
    from veloce_form import frames, tuples, save_parts
    original = dict(frames)
    parts = {g: tuples(g) for g in original}
    groups = {}
    copies = []
    cabin = {"Raked cowl", "Binnacle", "Rear bulkhead", "Luggage shelf", "Seat shell",
             "Head pad", "Quilted backrest", "Woven shoulder web", "Door", "Side hoop",
             "Luggage cross", "Backstay", "Cross tube", "Shoulder mount", "Footwell"}
    exclude = {"Bead", "Sipe", "Fastener", "Serrated washer", "Pin plate", "Pull ring",
               "Lug base", "Lug", "Latch", "Piston boss", "Door shut line", "Rotor drill",
               "Panel gap", "Hinge barrel", "Hat", "Damper", "Perch", "Stub axle",
               "Polished edge", "Top seal", "Weather strip", "Torque box", "Satin edge"}
    try:
        for group, objects in parts.items():
            if group not in original_body and group != "Tub":
                continue
            if group == "Coil":
                continue
            for source in objects:
                name = source.name.split(".")[0]
                dst = group
                if group == "Tub":
                    if name not in cabin:
                        continue
                    dst = "Harness" if name == "Woven shoulder web" else "Black"
                elif name in exclude:
                    continue
                if dst not in groups:
                    groups[dst] = bpy.data.collections.new("Grid / " + dst)
                    bpy.context.scene.collection.children.link(groups[dst])
                obj = source.copy()
                copies.append(obj)
                groups[dst].objects.link(obj)
                if dst == "Caster" or group in ("Clear", "Smoked", "SideL", "SideR", "Pearl", "Wing") or name in (
                    "Competition numeral", "Swept graphic", "Graphite centre stripe", "Returned deck",
                    "Arched fastback roof", "Sail panel", "Flared arch", "Window sill", "Lower return",
                ):
                    continue
                reduction = obj.modifiers.new("Grid mesh", "DECIMATE")
                reduction.ratio = .46 if group == "Copper" else .19 if group.startswith(("Rim","Tyre")) else .25
                reduction.use_collapse_triangulate = True
        frames.update(groups)
        save_parts(out / "grid.npz", list(groups))
    finally:
        frames.update(original)
        for key in groups.keys() - original.keys():
            frames.pop(key)
        for obj in copies:
            bpy.data.objects.remove(obj, do_unlink=True)
        for collection in groups.values():
            bpy.data.collections.remove(collection)


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from cinder_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/cinder/Cinder-V8.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    assert "cockpit_steering" in bpy.data.objects and "wheel_spin_fl" in bpy.data.objects
    if args.only == "cabin":
        from veloce_form import COLORS

        COLORS.update({3: "fc7420", 5: "282932", 12: "ff8132", 18: "f96113"})
    if args.only != "cabin":
        body()
        proxy = make_caster()
        body_groups = list(frames)
        save_parts(out / "body.npz", body_groups)
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from cinder_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.only is None:
        race_lod(out, body_groups)
    if args.editable:
        target = out / "Cinder-V8-07.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = o.name in (
                "mirror-left-surface",
                "mirror-right-surface",
                "mirror-centre-surface",
                "cockpit-instrument-display",
            )
            if o.name in ("mirror-left-surface", "mirror-right-surface"):
                o.location.y = 0.004
                o.scale.z = 1.15
            if keep and o.name == "cockpit-instrument-display":
                o.scale.z = 1.30
                o.location.z = 1.015
            if keep:
                # The game overlays live viewport textures on these four faces.
                o.data.materials.clear()
                o.data.materials.append(bpy.data.materials.new("Unlit screen / " + o.name))
                o.active_material.diffuse_color = (.012, .018, .023, 1)
            else:
                # Keep the original parenting/pivot hierarchy, discard the legacy graphics.
                o.data = bpy.data.meshes.new("Rig anchor")
                o.hide_render = True
                o.hide_set(True)
        bpy.data.orphans_purge(do_recursive=True)
        for group, frame in frames.items():
            frame.name = "Cinder V8 / " + group
        if "Coil" in frames:
            coil = tuples("Coil")[0]
            for i, (x, z) in enumerate([(624, 1420), (-624, 1420), (614, -1420), (-614, -1420)]):
                part = coil if not i else coil.copy()
                if i:
                    frames["Coil"].objects.link(part)
                part.location = (x * 0.001, -z * 0.001, 0.744)
        if "Wing" in frames:
            from math import radians
            hinge = bpy.data.objects.new("07 / Ducktail angle", None)
            bpy.context.scene.collection.objects.link(hinge)
            hinge.location = (0, 2.207, .849)
            hinge.rotation_euler.x = radians(10.0)
            for part in tuples("Wing"):
                part.parent = hinge
        for name, anchor in {"PodL": "left-door-mirror", "PodR": "right-door-mirror"}.items():
            if name in frames:
                for ob in tuples(name):
                    ob.parent = bpy.data.objects[anchor]
        for group, side in (("TyreL", 1), ("TyreR", -1), ("RimL", 1), ("RimR", -1), ("BrakeL", 1), ("BrakeR", -1)):
            if group not in frames:
                continue
            for ob in tuples(group):
                second = ob.copy()
                frames[group].objects.link(second)
                axle = "wheel_spin_" if not group.startswith("Brake") else "wheel_"
                suffix = "l" if side > 0 else "r"
                ob.parent = bpy.data.objects[axle + "f" + suffix]
                second.parent = bpy.data.objects[axle + "r" + suffix]
        from veloce_form import materials

        if "Rim" in frames:
            bpy.data.objects["cockpit_steering"].location.z = .789
            bind_editable_cockpit(frames, tuples)
        for group in ("RimL", "RimR"):
            if group not in frames:
                continue
            for part in tuples(group):
                # Match the in-game per-vertex finishes while editing the rims.
                finish = part["trim_finish"]
                if finish in materials:
                    part.data.materials[0] = materials[finish]
        for g in ("Clear", "Smoked", "SideL", "SideR"):
            if g in frames:
                mat = tuples(g)[0].active_material
                mat.diffuse_color = (0.21, 0.29, 0.34, 0.18)
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)


if __name__ == "__main__":
    main()
