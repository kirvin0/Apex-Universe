"""Build the 03/A & 03/B high detail kit against the original Nord RS rig."""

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
    for group in ("Pearl", "Bumper", "Vanes", "Back", "Wing", "Shadow"):
        for ob in tuples(group):
            # Master sections share an origin. Tyres cast from their own pivots.
            if max(ob.dimensions) >= 0.095:
                shape.from_mesh(ob.data)
    mesh = bpy.data.meshes.new("Nord race shadow")
    shape.to_mesh(mesh)
    shape.free()
    proxy = bpy.data.objects.new("Nord race shadow", mesh)
    frame = bpy.data.collections.new("Nord RS / Caster")
    bpy.context.scene.collection.children.link(frame)
    frame.objects.link(proxy)
    proxy["trim_finish"] = 4
    reduction = proxy.modifiers.new("Sun silhouette", "DECIMATE")
    reduction.ratio = 0.095
    reduction.use_collapse_triangulate = True
    PIGMENTS["Caster"] = "000000"
    frames["Caster"] = frame
    return proxy


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from nord_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/nord/Nord-RS.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    for name in (
        "Cockpit",
        "car-nord",
        "RS shifter",
        "wheel_spin_fl",
        "left-door-mirror",
        "instrument-display",
    ):
        assert bpy.data.objects[name] in master
    if args.only != "cabin":
        body()
        proxy = make_caster()
        save_parts(out / "body.npz", list(frames))
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from nord_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.editable:
        target = out / "Nord-RS-03.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = o.name.startswith(("mirror-", "RS wiper ", "instrument-display")) or (
                o.parent
                and o.parent.name == "Glass"
                or o.active_material
                and o.active_material.name in ("Material_25", "Material_30")
            )
            if o.name.startswith(("mirror-glass-bezel", "mirror-stalk")):
                keep = False
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        display = bpy.data.objects["instrument-display"]
        display.location = (0.350, -0.258, 0.882)
        display.scale *= 0.8125
        bpy.data.objects["cabin-rearview-mirror"].location.z = 1.177
        bpy.data.objects["cockpit_steering"].location = (0.350, -0.114, 0.831)
        bpy.data.objects["RS shifter"].location = (0, 0.060, 0.489)
        for group, frame in frames.items():
            frame.name = "Nord RS / " + group
        for group, side in (("RimL", 1), ("RimR", -1), ("BrakeL", 1), ("BrakeR", -1)):
            if group not in frames:
                continue
            for ob in tuples(group):
                second = ob.copy()
                frames[group].objects.link(second)
                ob.location = (0.79 * side, -1.36, 0.34)
                second.location = (0.79 * side, 1.36, 0.34)
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=False)


if __name__ == "__main__":
    main()
