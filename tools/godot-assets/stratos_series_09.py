"""Build the 09/A & 09/B high detail kit against the original Stratos R rig."""

import argparse
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


from pinnacle_series_05 import make_caster, light_variants


def bind_editable_cockpit(frames, tuples):
    from math import radians
    from mathutils import Vector
    cockpit = bpy.data.objects["Cockpit"]
    wheel = bpy.data.objects["cockpit_steering"]
    wheel.location = (.300,-.115,.733)
    axes = {
        "Rim": (300,733,115),
        "shifter": (0,416,46),
        "pedal_brake": (300,433,631),
        "pedal_clutch": (441,433,631),
        "pedal_throttle": (173,433,631),
    }
    for i, button in enumerate(("lights","wipers","hazard","dim","lamp")):
        axes[button+"_lever"] = (39*(2-i),619,386)
    for i,dial in enumerate(("fan","temperature","distribution")):
        axes[dial+"_spindle"] = (62*(1-i),732,327)
    for group, (x, y, z) in axes.items():
        pivot = wheel
        if group != "Rim":
            pivot = bpy.data.objects.new("09 / " + group, None)
            pivot.empty_display_size = 0.02
            frames[group].objects.link(pivot)
            pivot.parent = cockpit
            pivot.location = Vector((x, -z, y)) * 0.001
        bpy.context.view_layer.update()
        for part in tuples(group):
            part.parent = pivot
            part.matrix_parent_inverse = pivot.matrix_world.inverted()
    bpy.data.objects["active_wing"].rotation_euler.x = radians(10)


def main():
    from veloce_form import frames, save_parts, tuples, PIGMENTS
    from stratos_coachwork import body

    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only", choices=["body", "cabin"])
    parser.add_argument("--editable", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(HERE.parents[1] / "art/vehicles/stratos/Stratos-R.blend"))
    bpy.context.view_layer.update()
    master = set(bpy.data.objects)
    assert "cockpit_steering" in bpy.data.objects and "wheel_spin_fl" in bpy.data.objects
    if args.only == "cabin":
        from veloce_form import COLORS

        COLORS.update({3: "9952e4", 5: "322c3d", 12: "b688ea", 18: "9243d4"})
    if args.only != "cabin":
        body()
        proxy = make_caster("Stratos R")
        save_parts(out / "body.npz", list(frames))
        proxy.hide_render = True
        proxy.hide_set(True)
    if args.only != "body":
        from stratos_interior import interior

        interior()
        save_parts(out / "trim.npz", [k for k in frames if k not in PIGMENTS])
    if args.only is None:
        light_variants(out)
    if args.editable:
        target = out / "Stratos-R-09.blend"
        if target.exists():
            raise ValueError("Choose a fresh output directory")
        for o in master:
            if o.type != "MESH":
                continue
            keep = o.name.startswith("mirror-") or (
                o.parent
                and o.parent.name == "windscreen-wiper-pivot"
            )
            if o.name == "cockpit-instrument-display":
                o.location = (.300,-.198,.802)
                o.scale = (.71,1,1.28)
                keep = True
            if o.name == "stratos-track-display":
                o.location = (-.268,-.357,.717)
                o.scale = (.97,1,.92)
                keep = True
            if not keep:
                o.hide_render = True
                o.hide_set(True)
        for group, frame in frames.items():
            frame.name = "Stratos R / " + group
        bpy.data.objects["active_wing"].location = (0, 1.777, 1.092)
        for mirror in ("left-door-mirror", "right-door-mirror"):
            bpy.data.objects[mirror].location.y = -0.414
            bpy.data.objects[mirror].location.z = 0.828
            bpy.data.objects[mirror].location.x = .848 if mirror.startswith("left") else -.848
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
                    second.scale.x=210/206
        # Suspension coils are exported once in local space and instanced
        # on all four towers in the editable master as well as the game.
        if "Coil" in frames:
            first = tuples("Coil")[0]
            for i, (x,z) in enumerate(((.524,1.24),(-.524,1.24),(.529,-1.24),(-.529,-1.24))):
                coil = first if not i else first.copy()
                if i:
                    frames["Coil"].objects.link(coil)
                coil.location = (x,-z,.694)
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
