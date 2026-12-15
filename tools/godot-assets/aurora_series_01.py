"""Aurora S1 / design sheet 01. Incremental authoring pass over the studio master.

Run on the source at 1a07850. Export and installation go through build_aurora.mjs.
Coordinates are in metres, +Z forward, +X towards the driver.
"""
import argparse
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from aurora_cabin import CabinBuilder, _drilled_pedal
from aurora_materials import project_material_uvs
from aurora_studio import pipe
from aurora_touring import (G, MATERIALS, X, Y, Z, SIDES, band, block, bolt, discard,
                            loft, turn)


def wheels():
    discard("Forged split spoke")
    for tag in ("fl", "fr", "rl", "rr"):
        spin = bpy.data.objects["wheel_spin_" + tag]
        hub = Vector(G.wheel_center(tag))
        axis = X if tag.endswith("l") else -X
        # The fork roots sit on the forged bell. Dish the branches away from
        # the stationary caliper, then land on the barrel inside the bead.
        for j in range(10):
            for side in SIDES:
                loops = []
                for r, depth, width, bend in [
                        (.062, .100, .009, .131), (.098, .110, .008, .076),
                        (.167, .115, .006, .136), (.237, .115, .005, .210)]:
                    a = tau * (j + .5) / 10 + side * bend
                    radial = cos(a) * Y + sin(a) * Z
                    tangent = cos(a) * Z - sin(a) * Y
                    p = hub + r * radial + depth * axis
                    section = [(-1, -.011), (-1, .001), (-.68, .004),
                               (.68, .004), (1, .001), (1, -.011)]
                    loops.append([p + dx * width * tangent + dy * axis for dx, dy in section])
                loft("Forged split spoke " + tag, spin, "silver", loops)
        band("Bead diamond cut " + tag, spin, "alloy", hub + .122 * axis, axis, .243, .003, 64, .004)
        band("Hub lock collar " + tag, spin, "cast", hub + .117 * axis, axis, .030, .003, 24, .003)
        bolt("Centre lock " + tag, spin, "cast", hub + .117 * axis, axis, .019, .003, 12)


def lighting(shell):
    discard("Projector optical lens", "Projector focus ring", "Reflector flute",
            "Lamp convex inner ring", "Light bar prism")
    for side in SIDES:
        for j in (-1, 0, 1):
            p = Vector((.558 * side + .116 * j, .724, 2.087))
            # The flutes belong to the reflector. Only the central optic emits.
            rings = []
            for r, depth, relief in [(.014, .001, 0), (.027, .008, .0025),
                                     (.043, .018, 0), (.044, .014, 0), (.016, -.002, 0)]:
                rings.append([p + (depth + (k % 2) * relief) * Z +
                              r * (cos(k * tau / 40) * X + sin(k * tau / 40) * Y)
                              for k in range(40)])
            loft("Pressed optical flutes", shell, "metal", rings, closed=True)
            turn("Projector optical lens", shell, "light", p, Z,
                 [(-.002, .015), (.012, .018), (.019, .014), (.021, .009)], 20)
            band("Projector focus ring", shell, "alloy", p + .012 * Z, Z, .019, .004, 20, .002)
        for offset in (-.027, .027):
            block("Stop filament", shell, "filament", (.558 * side, .729 + offset, -2.103),
                  (.338, .005, .002))
        p = Vector((-.514 + .056 * side, .266, -2.141))
        turn("Rolled outlet trim", shell, "alloy", p, -Z,
             [(-.009, .050), (.009, .050), (.013, .043), (.013, .038), (.007, .038)],
             24, True, sharp=(0, 2, 3, 4))
    # Equal exposure on the crossed wires. Original uprights were buried
    # behind the horizontal web when viewed from straight ahead.
    for obj in shell.children_recursive:
        if obj.name.startswith("Recessed grille transverse web"):
            obj.location.y += .002 if obj.location.y > 0 else -.002

    # Keep both pocket floors proud of the crowned bumper at their inboard
    # edge. The reveal stays fixed. The seal overlaps the back of each cup.
    optics = ("Headlamp smoked housing", "Tail lamp optical housing",
              "Projector", "Pressed optical flutes", "Lamp pocket fastener",
              "Turn signal", "Rear amber repeater", "Stop light channel",
              "Rear LED ribbon", "Stop filament")
    for obj in shell.children_recursive:
        if obj.name.startswith(optics):
            obj.location.y += .011 if obj.location.y > 0 else -.011
        if obj.name.startswith("Exhaust polished tip"):
            obj.data.materials[0] = bpy.data.materials[MATERIALS["silver"]]


def pedal_box(b):
    # Larger true perforations on the old hinge axes. The throttle is
    # narrower and longer and needs one fewer column.
    discard("Drilled pedal pad")
    for name in ("clutch", "brake", "throttle"):
        throttle = name == "throttle"
        pivot = bpy.data.objects["Pivot pedal_" + name]
        x, y, z = b.layout.anchors["pedal_" + name]
        _drilled_pedal(b, "Drilled pedal pad", pivot, (x, y - .122, z - .032),
                       .057 if throttle else .077, .145 if throttle else .113,
                       cols=2 if throttle else 3, rows=5 if throttle else 4,
                       hole_radius=.0081)


def instruments(b):
    discard("Climate label", "Climate rotary index")
    for i, (key, name, role) in enumerate([("FAN", "OIL", "oil_needle"),
                                           ("AIR", "H2O", "water_needle"),
                                           ("TEMP", "BRK", "brake_needle")]):
        face = bpy.data.objects["Climate " + key]
        spindle = bpy.data.objects["Spindle " + key]
        p = Vector((.104 * (1 - i), .754, .409))
        b.label("Gauge legend", name, p - .015 * Y - .008 * Z, .008, parent=face)
        # Keep the instrument independent from the concentric adjuster.
        axis = b.group("S1 " + name + " pointer", parent=face, pos=p, role=role)
        bpy.context.view_layer.update()
        turn("Climate rotary index " + name, axis, "scarlet", p - .010 * Z, Y,
             [(-.009, .00165), (.002, .0025), (.027, .0009)], 6)
        bolt("Jewel end cap", axis, "scarlet", p - .012 * Z, -Z, .003, .002, 10)
        block("Adjuster enamel inlay", spindle, "white", p + .035 * Y - .012 * Z, (.003, .005, .001))
        for k in range(21, 25):
            a = tau * (k / 32 - .375)
            turn("Warning arc", face, "scarlet", p - .008 * Z, Y * cos(a) - X * sin(a),
                 [(.029, .0014), (.032, .0014)], 4)


def belts():
    discard("Orange shoulder harness", "Harness woven selvedge", "Harness adjuster",
            "Webbing roller", "Belt adjuster keeper")
    for seat_name, px in [("driver_seat", .36), ("passenger_seat", -.36)]:
        seat = bpy.data.objects["Aurora bucket seat " + seat_name]
        for side in SIDES:
            # One web from the slot, over the pair of rollers and into the tongue.
            rows = []
            for x, y, z, width in [
                    (.072, 1.063, -.741, .020), (.073, 1.050, -.720, .025),
                    (.082, .933, -.682, .025), (.080, .818, -.643, .025),
                    (.080, .809, -.637, .024), (.080, .775, -.632, .024),
                    (.080, .761, -.639, .025), (.069, .660, -.610, .025),
                    (.052, .555, -.516, .024), (.037, .508, -.400, .020),
                    (.032, .500, -.339, .010)]:
                p = Vector((px + side * x, y, z))
                rows.append([p + width * i * X + .0013 * j * Z
                             for i, j in [(-1, -1), (-1, 1), (1, 1), (1, -1)]])
            loft("Orange shoulder harness", seat, "orange", rows)
            cx = px + .080 * side
            for i in SIDES:
                pipe("Harness woven selvedge", seat, "orange",
                     [row[1 if i < 0 else 2] for row in rows], .0011, 4)
                block("Belt adjuster keeper", seat, "metal",
                      (cx + .027 * i, .789, -.638), (.006, .054, .009), .001)
                turn("Webbing roller", seat, "alloy", (cx, .789 + i * .023, -.634), X,
                     [(-.030, .0045), (.030, .0045)], 10)
            block("Harness adjuster", seat, "cast", (cx, .789, -.643), (.055, .045, .004))


def shifter(cabin, b):
    # Keep the sewn folds and their UVs together under a dedicated flex anchor.
    boot = b.group("S1 shift boot", parent=cabin, pos=(0, .584, .010), role="shift_boot")
    bpy.context.view_layer.update()
    for obj in list(cabin.children):
        if obj.name.startswith(("Leather shifter gaiter", "Shifter gaiter seam")):
            world = obj.matrix_world.copy()
            obj.parent = boot
            obj.matrix_world = world
    discard("Shaft grip rib")
    lever = bpy.data.objects["Six speed H-pattern lever"]
    profile = [(.662, .010), (.665, .011)]
    for k in range(7):
        y = .666 + .003 * k
        profile.extend([(y, .0104), (y + .001, .011)])
    profile.extend([(.687, .011), (.690, .013)])
    turn("Machined shifter shaft", lever, "metal", (0, 0, .010), Y, profile, 16)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--master", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if args.master.resolve() == args.output.resolve():
        parser.error("A separate candidate file is required")
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()))
    bpy.context.view_layer.update()
    if bpy.data.objects.get("S1 shift boot"):
        parser.error("Use the studio master before the 01 refit")
    before = set(bpy.context.scene.objects)
    filament = bpy.data.materials["Ruby LED guide"].copy()
    filament.name = "S1 brake filament"
    MATERIALS.update(silver="S1 forged satin silver", scarlet="S1 scarlet", filament=filament.name)
    cabin = bpy.data.objects["Cockpit"]
    b = CabinBuilder(cabin, G)
    wheels()
    lighting(bpy.data.objects["Shell"])
    pedal_box(b)
    instruments(b)
    belts()
    shifter(cabin, b)
    bpy.context.view_layer.update()
    project_material_uvs(set(bpy.context.scene.objects) - before, {
        m.name: 1 / float(m["texture_metres_per_repeat"]) for m in bpy.data.materials
        if m.get("texture_metres_per_repeat")})
    args.output.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()), compress=False)


if __name__ == "__main__":
    main()
