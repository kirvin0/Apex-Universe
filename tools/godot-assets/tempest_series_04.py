"""Build the 04/A & 04/B high detail kit against the original Tempest X rig."""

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
    for group in ("Sun", "Ivory", "Bumper", "Vanes", "Back", "Wing", "Shadow"):
        for ob in tuples(group):
            # Master sections share an origin. Tyres cast from their own pivots.
            if max(ob.dimensions) >= 0.095:
                shape.from_mesh(ob.data)
    mesh = bpy.data.meshes.new("Tempest race shadow")
    shape.to_mesh(mesh)
    shape.free()
    proxy = bpy.data.objects.new("Tempest race shadow", mesh)
    frame = bpy.data.collections.new("Tempest X / Caster")
    bpy.context.scene.collection.children.link(frame)
    frame.objects.link(proxy)
    proxy["trim_finish"] = 4
    reduction = proxy.modifiers.new("Sun silhouette", "DECIMATE")
    reduction.ratio = min(0.095, 5500 / max(1, sum(len(face.vertices) - 2 for face in mesh.polygons)))
    reduction.use_collapse_triangulate = True
    PIGMENTS["Caster"] = "000000"
    frames["Caster"] = frame
    return proxy


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from tempest_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/tempest/Tempest-X.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    assert "cockpit_steering" in bpy.data.objects and "wheel_spin_fl" in bpy.data.objects
    if args.only != "cabin":
        body()
        proxy = make_caster()
        save_parts(out / "body.npz", list(frames))
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from tempest_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.editable:
        target = out / "Tempest-X-04.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = (
                o.name.startswith("mirror-")
                or o.parent
                and o.parent.name
                in ("Glass", "left-door-mirror", "right-door-mirror", "exterior-laminated-glass")
                or o.active_material
                and o.active_material.name == "Material_37"
            )
            # The two unlit quads keep their original UVs. Godot replaces their
            # textures every time a live cockpit is mounted.
            if o.name in ("cockpit-instrument-display", "track-console-display"):
                main = o.name == "cockpit-instrument-display"
                o.location = (0.344, -0.340, 0.822) if main else (0, -0.415, 0.798)
                o.scale = (1, 1, 1.30) if main else (0.802, 1, 0.802)
                keep = True
            if o.name == "mirror-centre-surface":
                o.parent.location.z = 1.028
            if o.parent and o.parent.name in ("left-door-mirror", "right-door-mirror"):
                if o.name in ("mirror-left-surface", "mirror-right-surface"):
                    o.parent.location.y = -0.485
                    o.parent.location.z = 0.882
                    o.scale = (1.17, 1.0, 1.30)
                else:
                    keep = False
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        for group, frame in frames.items():
            frame.name = "Tempest X / " + group
        for group, side in (("RimL", 1), ("RimR", -1), ("BrakeL", 1), ("BrakeR", -1)):
            if group not in frames:
                continue
            for ob in tuples(group):
                second = ob.copy()
                frames[group].objects.link(second)
                ob.location = (0.88 * side, -1.275, 0.36)
                second.location = (0.89 * side, 1.275, 0.36)
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)


if __name__ == "__main__":
    main()
