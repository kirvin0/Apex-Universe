"""Build the 02/A & 02/B high detail kit against the original Veloce GT rig."""

import argparse
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from veloce_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/veloce/Veloce-GT.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    for name in (
        "Cockpit",
        "car-veloce",
        "gt-shifter",
        "wheel_spin_fl",
        "left-door-mirror",
        "gt-cluster_screen",
    ):
        assert bpy.data.objects[name] in master
    if args.only != "cabin":
        body()
        save_parts(out / "body.npz", list(frames))
    if args.only != "body":
        from veloce_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.editable:
        target = out / "Veloce-GT-02.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = o.name.startswith(
                (
                    "window-tinted",
                    "clear-windshield",
                    "mirror-",
                    "cockpit-instrument-display",
                    "articulated-wiper",
                    "blade-carrier",
                    "windscreen-squeegee",
                    "wiper-spindle",
                    "fixed-caliper",
                    "caliper-bridge",
                )
            )
            if (
                o.parent
                and o.parent.name.startswith("wheel_spin_")
                and o.active_material
                and o.active_material.name in ("Material_29", "Material_30", "Material_33")
            ):
                keep = True
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        bpy.data.objects["cabin-rearview-mirror"].location.z = 1.158
        for group, side in (("RimL", 1), ("RimR", -1)):
            if group not in frames:
                continue
            for ob in tuples(group):
                second = ob.copy()
                frames[group].objects.link(second)
                ob.location = (0.79 * side, -1.35, 0.35)
                second.location = (0.78 * side, 1.35, 0.35)
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=False)


if __name__ == "__main__":
    main()
