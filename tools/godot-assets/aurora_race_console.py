"""Separate S1 auxiliary gauges from the three lower race adjusters (source 20fce82)."""
import argparse
import sys
from math import cos, radians, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from aurora_touring import X, Y, Z, block, bolt, discard, game, loft, turn


def pivot(name, parent, p, role=None, size=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_world = Matrix.Translation(game(p))
    obj["aurora_cabin_owned"] = True
    obj["source_visible"] = True
    if role:
        obj["native_cockpit_role"] = role
    if size:
        obj["interaction_size"] = size
    bpy.context.view_layer.update()
    return obj


def console():
    if bpy.data.objects.get("S1 race console"):
        raise ValueError("The race controls are already on a separate panel")
    discard("Fluted dial edge", "Adjuster enamel inlay")
    # In the upper stack the polished bezel and shaft stay fixed. Only
    # the needle is driven by the temperature signal.
    root = bpy.data.objects["Cockpit"]
    center = Vector((0, .607, .351))
    plate = pivot("S1 race console", root, center)
    # The upper lip meets the lower flange of the toggle bank. The front
    # edge clears the crown of the transmission tunnel by over 2 mm.
    block("S1 adjuster carrier", plate, "black", center + .004 * Z, (.324, .144, .008), .0015)
    block("S1 adjuster inset", plate, "cast", center - .001 * Z, (.314, .134, .002))
    for side in (-1, 1):
        block("S1 console cleat", plate, "metal", center + .160 * side * X, (.004, .140, .005))
        for end in (-1, 1):
            bolt("S1 console fastener", plate, "alloy", center + side * .148 * X + end * .057 * Y
                 - .002 * Z, -Z, .0034, .001, 6)

    for i, (legacy, sensor, role) in enumerate((
            ("FAN", "oil", "fan"), ("AIR", "water", "distribution"), ("TEMP", "brake", "temperature"))):
        upper = bpy.data.objects["Climate " + legacy]
        upper["native_cockpit_role"] = sensor + "_gauge"
        upper.name = "S1 fixed " + sensor + " gauge"
        shaft = bpy.data.objects["Spindle " + legacy]
        del shaft["native_cockpit_role"]
        shaft.name = "S1 fixed " + sensor + " shaft"

        # Build in the carrier plane and tilt the entire assembly, including
        # its pick volumes and local rotary axes, in one transform at the end.
        p = center + .100 * (1-i) * X - .007 * Y
        anchor = pivot("S1 selector " + role, plate, p - .019 * Z, role + "_dial", [.078, .078, .044])
        shaft = pivot("S1 selector rotor " + role, anchor, p - .019 * Z, role + "_spindle")
        turn("Selector steel collar", anchor, "alloy", p, -Z,
             [(.001, .034), (.004, .035), (.007, .032), (.007, .025)], 20, sharp=(0, 1, 2, 3))
        # A scalloped grip, a satin centre and one physical index per shaft.
        grip = []
        for h, r, depth in ((.006, .027, .0015), (.024, .027, .0015), (.028, .023, 0)):
            grip.append([p - h * Z + (r + (k % 2)*depth) *
                         (X * cos(k * tau/36) + Y * sin(k * tau/36)) for k in range(36)])
        loft("Knurled selector grip", shaft, "black", grip, sharp=(0, 1, 2))
        block("Selector white pointer", shaft, "white", p + .017 * Y - .0285 * Z, (.004, .011, .0014))
        for k in range(9):
            angle = radians(33.75 * (k - 4))
            v = Y * cos(angle) - X * sin(angle)
            turn("Selector scale", anchor, "white" if k % 4 == 0 else "metal",
                 p - .0024 * Z, v, [(.036, .0013), (.042 if k % 4 == 0 else .039, .0013)], 4)
    plate.matrix_world = Matrix.Translation(game(center)) @ Matrix.Rotation(radians(72), 4, "X")
    bpy.context.view_layer.update()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--master", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if args.master.resolve() == args.output.resolve():
        parser.error("Use a separate candidate path")
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    bpy.context.view_layer.update()
    console()
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=False)
