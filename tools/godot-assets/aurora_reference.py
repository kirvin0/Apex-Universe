"""Second pass over Touring 01. Retain the hinges and fixed dial scales in the source."""
import argparse
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from aurora_cabin import CabinBuilder
from aurora_materials import project_material_uvs
from aurora_touring import (G, MATERIALS, X, Y, Z, SIDES, band, block, bolt, discard,
                            game, pin, turn)


def console(cabin, b):
    # The complete heads are the click targets. Only the spindle turns inside
    # the fixed scale, or the lever moves inside the fixed threaded gland.
    discard("Climate polished dial bezel", "Climate rotary dial", "Climate coloured index ring",
            "Rotary face", "Scale engraving", "Climate rotary index", "Rotary shaft",
            "Toggle retaining ring", "Console toggle stem", "Cabin switch label",
            "Hazard red rocker", "Hazard triangle", "Climate label")
    for j, (key, role) in enumerate([("FAN", "fan"), ("AIR", "distribution"), ("TEMP", "temperature")]):
        pivot = bpy.data.objects["Climate " + key]
        p = Vector((.104 * (1 - j), .754, .409))
        pivot["interaction_size"] = [.076, .076, .044]
        turn("Gauge outer lip", pivot, "alloy", p, -Z,
             [(-.009, .036), (.009, .0385), (.012, .036), (.012, .033), (.009, .032), (-.009, .032)],
             40, True, sharp=(0, 2, 3, 5))
        turn("Rotary face", pivot, "dial", p, -Z, [(-.009, .033), (.007, .033)], 36)
        for k in range(25):
            a = tau * (k / 32 - .375)
            v = X * -sin(a) + Y * cos(a)
            large = k % 4 == 0
            tint = "white" if j != 2 or 5 < k < 19 else ("stitch" if k < 6 else "scarlet")
            turn("Scale engraving", pivot, tint, p - .0076 * Z, v,
                 [(.023 if large else .027, .00115 if large else .00065),
                  (.030, .00115 if large else .00065)], 4)
        b.label("Climate label", key, p - .015 * Y - .008 * Z, .009, parent=pivot)
        spindle = b.group("Spindle " + key, parent=pivot, pos=p, role=role + "_spindle")
        turn("Climate rotary index", spindle, "scarlet", p - .010 * Z, Y,
             [(-.009, .0014), (.002, .0024), (.027, .0008)], 6)
        turn("Rotary shaft", spindle, "metal", p, -Z, [(.006, .0045), (.012, .0045), (.013, .003)], 12)
        # Knurled user grip, clear of the stationary scale.
        for k in range(28):
            angle = tau * k / 28
            v = cos(angle) * X + sin(angle) * Y
            bolt("Fluted dial edge", spindle, "metal", p + .0379 * v, -Z, .0011, .009, 4)
    for i, (name, role) in enumerate([("LIGHT", "lights"), ("WIPER", "wipers"), ("CABIN", "lamp"), ("DIM", "dim")]):
        p = Vector((.084 - i * .050, .66, .421))
        if role == "dim":
            pivot = b.group("Cabin toggle DIM", pos=p, role="dim_switch", interaction_size=[.047, .047, .04])
        else:
            pivot = bpy.data.objects["Cabin toggle " + name]
            pivot.matrix_world.translation = game(p)
        turn("Toggle retaining ring", pivot, "metal", p, -Z,
             [(-.005, .012), (.002, .0125), (.004, .011)], 20)
        bolt("Toggle panel nut", pivot, "alloy", p - .004 * Z, -Z, .0105, .004, 6)
        bolt("Toggle ball socket", pivot, "dark", p - .008 * Z, -Z, .007, .001, 16)
        rocker = b.group("Lever " + name, parent=pivot, pos=p - .009 * Z, role=role + "_lever")
        turn("Console toggle stem", rocker, "alloy", p - .009 * Z, -Z,
             [(-.004, .0045), (.009, .0037), (.022, .0057), (.025, .0045), (.026, .002)], 14)
        b.label("Cabin switch label", name, p + .024 * Y + .003 * Z, .008)
        bolt("Switch position dot", pivot, "white", p - .022 * Y, -Z, .0021, .0007, 8)
    button = bpy.data.objects["Hazard rocker"]
    p = Vector((-.119, .66, .419))
    button.matrix_world.translation = game(p)
    button["interaction_size"] = [.049, .049, .038]
    turn("Emergency switch bezel", button, "metal", p, -Z,
         [(-.007, .022), (.005, .022), (.008, .020), (.008, .017), (-.007, .017)], 32, True)
    cap = b.group("Momentary hazard button", parent=button, pos=p, role="hazard_cap")
    turn("Hazard red enamel", cap, "scarlet", p, -Z,
         [(-.005, .0167), (.011, .0167), (.014, .014), (.0158, .009)], 32)
    b.label("Hazard triangle", "△", p - .016 * Z, .016, parent=cap)
    for s in SIDES:
        for y in (.635, .685):
            pin("Switch panel fastener", cabin, (s * .15, y, .425), -Z, .0031)


def finishes(cabin):
    # The older interior's new leather pieces did not have UVs. Keep grain
    # density in metres on the bellows, wheel, tunnel, pads and harnesses.
    chair = bpy.data.materials["Aurora cabin textile"]
    for name, strength, roughness in [
        ("Aurora cabin leather", .43, .64), ("Aurora cabin textile", .56, .90),
        ("Harness orange", .35, .73), ("Aurora cabin blue fascia", .10, .36)
    ]:
        mat = bpy.data.materials[name]
        nodes = mat.node_tree.nodes
        bs = nodes.get("Principled BSDF")
        bs.inputs["Roughness"].default_value = roughness
        normal = nodes.get("Cabin normal scale")
        if not normal:
            normal = nodes.new("ShaderNodeNormalMap")
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = chair.node_tree.nodes["Cabin baked normal"].image
            mat.node_tree.links.new(tex.outputs["Color"], normal.inputs["Color"])
            mat.node_tree.links.new(normal.outputs[0], bs.inputs["Normal"])
            mat["texture_metres_per_repeat"] = .082
        normal.inputs["Strength"].default_value = strength
    for name, rgb, rough in [("dial", (.002, .003, .005), .48), ("scarlet", (.89, .021, .009), .23)]:
        mat = bpy.data.materials["Aurora hazard red"].copy()
        mat.name = "S1 " + name
        bs = mat.node_tree.nodes["Principled BSDF"]
        bs.inputs["Base Color"].default_value = (*rgb, 1)
        bs.inputs["Roughness"].default_value = rough
        MATERIALS[name] = mat.name
    scales = {m.name: 1 / float(m["texture_metres_per_repeat"]) for m in bpy.data.materials
              if m.get("texture_metres_per_repeat")}
    project_material_uvs(cabin.children_recursive, scales)


def brightwork(cabin):
    wheel = bpy.data.objects["cockpit_steering"]
    hub = Vector((.36, .76, .22))
    for k in range(6):
        a = tau * k / 6
        pin("Steering hub countersunk bolt", wheel, hub + .037 * (X * cos(a) + Y * sin(a)) - .018 * Z, -Z, .0038)
    shifter = bpy.data.objects["Six speed H-pattern lever"]
    for k in range(9):
        band("Shaft grip rib", shifter, "metal", (0, .666 + k * .002, .01), Y, .0106, .00085, 16, .0025)
    shell = bpy.data.objects["Shell"]
    # Both directions of the mesh reflect together instead of looking like
    # a stack of horizontal louvres. Each optic has a separate fluted cup.
    for obj in shell.children_recursive:
        if obj.name.startswith("Recessed grille transverse web"):
            obj.location.y += .0056 if obj.location.y > 0 else -.0056
            obj.data.materials[0] = bpy.data.materials[MATERIALS["cast"]]
    for s in SIDES:
        for j in (-1, 0, 1):
            center = Vector((.558 * s + .116 * j, .724, 2.087))
            for k in range(18):
                v = X * cos(tau * k / 18) + Y * sin(tau * k / 18)
                d = .015 * v + .005 * Z
                turn("Reflector flute", shell, "metal", center + .027 * v + .012 * Z, d,
                     [(0, .0014), (d.length, .001)], 4)
            band("Lamp convex inner ring", shell, "alloy", center + .021 * Z, Z, .021, .002, 20, .002)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--master", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if args.output.exists() or args.output.suffix != ".blend":
        parser.error("Use a new .blend candidate path")
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    cabin = bpy.data.objects["Cockpit"]
    if bpy.data.objects.get("Cabin toggle DIM"):
        parser.error("Use a Touring 01 source before the instrument refit")
    b = CabinBuilder(cabin, G)
    finishes(cabin)
    console(cabin, b)
    brightwork(cabin)
    bpy.context.view_layer.update()
    args.output.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=False)


if __name__ == "__main__":
    main()
