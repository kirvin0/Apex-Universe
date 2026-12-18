"""Build the 06/A & 06/B high detail kit against the original Kerbside Turbo rig."""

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
    for group in ("Purple", "Black", "Cladding"):
        for ob in tuples(group):
            # Master sections share an origin. Tyres cast from their own pivots.
            if max(ob.dimensions) >= 0.095:
                shape.from_mesh(ob.data)
    mesh = bpy.data.meshes.new("Kerbside race shadow")
    shape.to_mesh(mesh)
    shape.free()
    proxy = bpy.data.objects.new("Kerbside race shadow", mesh)
    frame = bpy.data.collections.new("Kerbside Turbo / Caster")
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
    from kerbside_interior import AXES

    cockpit = bpy.data.objects["Cockpit"]
    wheel = bpy.data.objects["cockpit_steering"]
    axes = AXES
    for group, (x, y, z) in axes.items():
        pivot = wheel
        if group != "Rim":
            pivot = bpy.data.objects.new("06 / " + group, None)
            pivot.empty_display_size = 0.02
            frames[group].objects.link(pivot)
            pivot.parent = cockpit
            pivot.location = Vector((x, -z, y)) * 0.001
        bpy.context.view_layer.update()
        for part in tuples(group):
            part.parent = pivot
            part.matrix_parent_inverse = pivot.matrix_world.inverted()


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from kerbside_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/kerbside/Kerbside-Turbo.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    assert "cockpit_steering" in bpy.data.objects and "wheel_spin_fl" in bpy.data.objects
    if args.only == "cabin":
        from veloce_form import COLORS

        COLORS.update({3: "84e62a", 5: "282932", 12: "76df31", 18: "63d129"})
    if args.only != "cabin":
        body()
        proxy = make_caster()
        save_parts(out / "body.npz", list(frames))
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from kerbside_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.editable:
        target = out / "Kerbside-Turbo-06.blend"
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
                "rally-tripmeter",
            )
            if o.name in ("mirror-left-surface", "mirror-right-surface"):
                o.location.y = 0.004
                o.scale.z = 1.19
            if keep and o.name in ("cockpit-instrument-display", "rally-tripmeter"):
                o.scale.z = 1.32 if o.name == "cockpit-instrument-display" else 1.15
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        for group, frame in frames.items():
            frame.name = "Kerbside Turbo / " + group
        if "Coil" in frames:
            coil = tuples("Coil")[0]
            for i, (x, z) in enumerate([(696, 1230), (-696, 1230), (696, -1230), (-696, -1230)]):
                part = coil if not i else coil.copy()
                if i:
                    frames["Coil"].objects.link(part)
                part.location = (x * 0.001, -z * 0.001, 0.902)
        if "Wing" in frames:
            from math import radians

            hinge = bpy.data.objects.new("06 / Wing angle", None)
            bpy.context.scene.collection.objects.link(hinge)
            hinge.location = (0, 1.970, 1.589)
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
