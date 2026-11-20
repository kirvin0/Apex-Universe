"""Build the APEX Park venue modules with Blender, in metres.

Run: blender -b --python tools/godot-assets/apex_park_venue.py
The blend contains editable parts. The GLB combines each module into one
vertex painted mesh so Godot can draw repeated modules with MultiMesh.
"""
from pathlib import Path
import math
import random

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-venue.glb"
SOURCE = ROOT / "art/tracks/apex-park/apex-park-venue.blend"
STEEL = "485563"
BLACK = "222b34"
ALLOY = "788a99"
CONCRETE = "b5b6af"
WHITE = "f3f3eb"
GLASS = "28495d"
GLASS_LIT = "446978"
YELLOW = "dbe54a"
ORANGE = "ea8a21"
RED = "b33832"
BLUE = "406b85"


def rgb(value):
    channels = [int(value[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x < .04045 else ((x + .055) / 1.055) ** 2.4 for x in channels) + (1,)


def xyz(p):
    return p[0], -p[2], p[1]


def module(name):
    global collection
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)


def finish(obj, name, color):
    obj.name = name
    for previous in list(obj.users_collection):
        previous.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.clear()
    obj.data.materials.append(paint)
    attribute = obj.data.color_attributes.new(name="Finish", type="FLOAT_COLOR", domain="CORNER")
    attribute.data.foreach_set("color", rgb(color) * len(attribute.data))
    obj.data.color_attributes.active_color = attribute
    return obj


def box(name, p, size, color, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(p))
    obj = bpy.context.object
    obj.scale = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        modifier = obj.modifiers.new("Folded edge", "BEVEL")
        modifier.width = bevel
        modifier.segments = 1
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return finish(obj, name, color)


def solid(name, vertices, faces, color):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([xyz(p) for p in vertices], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    return finish(obj, name, color)


def beam(name, start, end, width, depth, color):
    a, b = Vector(xyz(start)), Vector(xyz(end))
    middle = (a+b)/2
    obj = box(name, (middle.x, middle.z, -middle.y), (width, (b-a).length, depth), color)
    obj.rotation_euler = (b-a).to_track_quat('Z', 'Y').to_euler()
    return obj


def label(text, x, y, z, height, width, color=WHITE, rear=False):
    curve = bpy.data.curves.new(text, "FONT")
    curve.body = text
    curve.font = font
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.size = height
    curve.resolution_u = 3
    obj = bpy.data.objects.new(text, curve)
    collection.objects.link(obj)
    obj.location = xyz((x, y, z))
    obj.rotation_euler = (math.pi/2, 0, math.pi if rear else 0)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.context.view_layer.update()
    obj.scale.x = min(1, width/max(.01, obj.dimensions.x))
    bpy.ops.object.convert(target="MESH")
    return finish(bpy.context.object, text, color)


def chevron(x, y, z, width, height, color, rear=False):
    # Skewed plates from the APEX track identity.
    shift = height * (.34 if not rear else -.34)
    points = [(x, y, z), (x+width, y, z), (x+width+shift, y+height, z), (x+shift, y+height, z)]
    solid("Diagonal stripe", points, [(3,2,1,0) if rear else (0,1,2,3)], color)


def gantry():
    module("Gantry")
    for side in (-1, 1):
        x = side * 14.5
        box("Reinforced foundation", (x, .32, 0), (2.35, .72, 3.2), CONCRETE, .11)
        box("Main upright", (x, 5.5, 0), (1.68, 11.3, 2.0), STEEL, .16)
        box("Lower armor", (x, 2.55, 0), (1.78, 4.6, 2.13), BLACK, .10)
        beam("Outboard brace", (x+side*.82, 6.6, 0), (x+side*2.25, .41, 0), .36, .40, ALLOY)
        for z, rear in [(-1.078, True), (1.078, False)]:
            for i in range(3):
                chevron(x-.74, 1.15+i*.68, z, .96, .46, ORANGE, rear)
            face = -1 if rear else 1
            solid("Upper hazard panel", [(x-.80, 4.87, face*1.016), (x+.80, 3.23, face*1.016),
                                         (x+.80, 4.55, face*1.016), (x-.80, 6.19, face*1.016)],
                  [(0, 1, 2, 3)], ORANGE)
    box("Torsion beam", (0, 11.12, 0), (31.1, 2.98, 2.46), STEEL, .24)
    box("Upper cap", (0, 12.53, 0), (31.27, .34, 2.68), BLACK, .09)
    for x in (-13.7, -6.8, 0, 6.8, 13.7):
        box("Top service plate", (x, 12.735, 0), (1.12, .085, 1.89), ALLOY, .03)
    box("Timing pod", (0, 9.32, 0), (5.8, .72, 1.36), BLACK, .11)
    for z, rear in [(-1.27, True), (1.27, False)]:
        direction = -1 if rear else 1
        box("Recessed display panel", (0, 11.13, z), (27.4, 2.37, .12), BLACK, .045)
        for i in range(3):
            chevron(direction*(-12.0 + i*.48), 10.72, z+direction*.075, .25, 1.17, YELLOW, rear)
        label("APEX", -7.1*direction, 11.38, z+direction*.075, 2.45, 6.9, rear=rear)
        label("G R A N D   P R I X", 3.75*direction, 11.45, z+direction*.075, 1.03, 11.1, rear=rear)
        label("APEX PARK     /     START - FINISH", 3.75*direction, 10.52, z+direction*.075, .43, 11.1, "c0cad0", rear=rear)
        box("Painted reveal", (0, 10.10, z+direction*.07), (26.8, .085, .02), ORANGE)
        for i in range(5):
            x = -1.6+i*.8
            box("LED lens", (x, 9.34, direction*.693), (.45, .26, .06), "792c31", .035)
        for x in (-10, -6, 6, 10):
            box("Flush luminaire", (x, 9.62, direction*.7), (1.7, .085, .25), WHITE)


def control():
    module("ControlCladding")
    for x in (-5.1, 5.1):
        for z in (-4.6, 4.6):
            box("Corner mullion", (x, 0, z), (.17, 4.3, .18), ALLOY)
    box("Facility fascia", (0, -2.42, -4.56), (10.5, 1.28, .24), BLACK, .04)
    label("RACE CONTROL", 0, -2.39, -4.695, .62, 9.3, rear=True)
    for x in (-3.9, -2.6, -1.3, 0, 1.3, 2.6, 3.9):
        box("Window mullion", (x, .1, -4.64), (.08, 4.24, .12), ALLOY)
    box("Horizontal mullion", (0, .35, -4.64), (10.55, .075, .13), ALLOY)
    box("Observation ledge", (0, -2.96, -4.83), (11.6, .24, .72), ORANGE, .038)
    beam("Radio mast", (-2.5, 2.18, 1.35), (-2.5, 6.4, 1.35), .11, .11, ALLOY)
    beam("Radio dipole", (-3.45, 5.58, 1.35), (-1.55, 5.58, 1.35), .06, .06, ALLOY)
    box("Communications housing", (2.8, 2.5, 1.2), (1.35, .8, .9), STEEL, .07)


def marshal():
    module("MarshalPost")
    box("Leveling slab", (0, .10, 0), (4.5, .26, 3.9), CONCRETE, .05)
    for x in (-1.63, 1.63):
        for z in (-1.25, 1.25):
            box("Leg", (x, .92, z), (.18, 1.7, .18), STEEL)
    box("Deck", (0, 1.57, 0), (3.94, .32, 3.16), ALLOY)
    box("Insulated lower wall", (0, 2.13, 0), (3.6, .99, 2.8), BLACK, .06)
    box("Glazing", (0, 3.08, 0), (3.54, .92, 2.73), GLASS_LIT, .055)
    for x in (-1.74, 0, 1.74):
        for z in (-1.38, 1.38):
            box("Glazing mullion", (x, 3.08, z), (.055, 1.04, .065), STEEL)
    box("Branded roof", (0, 3.75, 0), (4.24, .33, 3.31), STEEL, .07)
    box("Safety band", (0, 3.70, -1.662), (4.05, .14, .03), ORANGE)
    label("MARSHAL", 0, 2.13, -1.41, .51, 3.15, rear=True)
    for i in range(5):
        box("Stair tread", (1, .3+i*.26, 3.0-i*.34), (1.24, .12, .39), ALLOY)
    box("Track signal casing", (-1.52, 2.87, -1.62), (.49, .50, .38), BLACK, .05)
    for i in range(3):
        box("Signal lens", (-1.52, 2.72+i*.12, -1.818), (.30, .055, .024), YELLOW)


def hospitality():
    module("Hospitality")
    box("Base deck", (0, .18, 0), (7.35, .4, 7.4), CONCRETE, .07)
    box("Service wall", (0, 1.33, 3.31), (6.65, 2.51, .17), "d3dad9")
    for x in (-3.29, 3.29):
        for z in (-3.25, 3.25):
            box("Tent leg", (x, 1.85, z), (.1, 3.31, .1), ALLOY)
    points = [(-3.7, 3.47, -3.66), (3.7, 3.47, -3.66), (3.7, 3.47, 3.66), (-3.7, 3.47, 3.66),
              (-1.68, 4.72, -1.39), (1.68, 4.72, -1.39), (1.68, 4.72, 1.39), (-1.68, 4.72, 1.39),
              (0, 5.7, 0)]
    for i in range(4):
        j = (i+1)%4
        solid("Tensioned canopy", points, [(i, i+4, j+4, j), (i+4, 8, j+4)], WHITE if i < 2 else "d6e2e8")
    box("Hospitality valance", (0, 3.25, -3.55), (7.24, .44, .07), BLACK)
    label("APEX  PADDOCK", 0, 3.27, -3.592, .34, 4.4, rear=True)
    box("Service counter", (0, .91, .86), (4.8, 1.08, 1), STEEL, .06)
    box("Counter top", (0, 1.46, .86), (4.95, .14, 1.14), ALLOY, .035)


def banner():
    module("Banner")
    box("Concrete ballast", (0, .14, 0), (.85, .28, .82), CONCRETE, .06)
    box("Flag pole", (.54, 2.76, 0), (.075, 5.4, .075), ALLOY)
    points = [(.53, 1.19, 0), (-.41, 1.59, .17), (-.62, 3.6, -.03),
              (-.54, 5.03, .14), (.53, 5.39, 0), (.06, 3.49, .06)]
    faces = [(0, 5, 1), (1, 5, 2), (2, 5, 3), (3, 5, 4), (4, 5, 0)]
    solid("Printed fabric front", points, faces, BLACK)
    solid("Printed fabric reverse", [(x, y, z-.007) for x, y, z in points],
          [tuple(reversed(poly)) for poly in faces], BLACK)
    for rear in (True, False):
        z = -.21 if rear else .21
        for i, char in enumerate("APEX"):
            label(char, .02, 4.44-i*.62, z, .50, .65, rear=rear)
        box("Flag accent", (.02, 1.98, z*.64), (.62, .14, .035), ORANGE)


def sponsor():
    module("SectorBoard")
    box("Recessed aluminum panel", (0, 1.63, 0), (6.8, 1.84, .20), STEEL, .07)
    box("Print face", (0, 1.63, -.105), (6.57, 1.61, .027), BLACK)
    for x in (-2.71, 2.71):
        box("Sign leg", (x, .49, .05), (.12, 1, .14), ALLOY)
    for i in range(3):
        chevron(2.32-i*.33, 1.27, -.129, .18, .79, YELLOW, True)
    label("APEX PARK", -.41, 1.83, -.128, .62, 4.54, rear=True)
    label("GRAND PRIX CIRCUIT", -.41, 1.31, -.128, .30, 4.55, "c2c8cd", rear=True)
    box("Accent rail", (0, .92, -.13), (6.47, .074, .03), ORANGE)


def fence_brace():
    module("FenceBracket")
    box("Post shoe", (0, .09, 0), (.34, .18, .37), ALLOY, .025)
    box("Post splice", (0, .37, 0), (.14, .63, .14), STEEL)
    beam("Raking brace", (0, .04, .6), (0, 1.55, 0), .10, .1, ALLOY)


def pit_bay():
    module("PitBay")
    for x in (-5.6, 5.6):
        box("Service column", (x, 2.6, -.15), (.30, 5.2, .39), STEEL, .035)
        box("Corner protection", (x, .60, -.35), (.36, 1.16, .16), ORANGE, .028)
    box("Fascia", (0, 5.13, -.27), (11.5, 1.18, .32), BLACK, .08)
    box("Painted edge", (0, 4.60, -.435), (11.25, .12, .025), ORANGE)
    label("APEX  /  PIT SERVICES", -.26, 5.21, -.437, .56, 9.49, rear=True)
    for x in (-3.5, 3.5):
        box("Workshop light", (x, 4.49, -.96), (1.2, .13, .35), WHITE, .035)


def grandstands():
    # Each bay is authored on the same 12-metre pitch. The seating looks
    # inward toward the track (negative X); rear posts leave the view open.
    for name, covered, aisle in (("ClubGrandstand", True, False),
                                  ("ClubStairs", True, True),
                                  ("RidgeGrandstand", False, False),
                                  ("RidgeStairs", False, True)):
        module(name)
        rng = random.Random(7315 if covered else 6337)
        rows = 12 if covered else 8
        width = 12.0
        seat_blocks = []
        for row in range(rows):
            x = .68 + row*.91
            y = .67 + row*.51
            box("Concrete seating tier", (x, (y-.75)/2, 0), (.91, y+.75, width), CONCRETE)
            box("Recessed riser face", (x-.461, y-.365, 0), (.027, .25, width-.05), "717b7e")
            for seat in range(19):
                z = (seat-9)*.616
                if aisle and abs(z) < 1.38:
                    continue
                color = ("d79a38" if row in (2, 3, 9) else "597889") if covered else "8c9a46"
                if rng.random() < .31:
                    color = rng.choice(("dfae54", "405460", "798a92", "b46142") if covered
                                       else ("637d55", "a7a95a", "7e9479"))
                seat_blocks.extend([((x, y+.076, z), (.48, .145, .445), color),
                                    ((x+.204, y+.255, z), (.126, .40, .445), color)])
                if rng.random() < (.21 if covered else .15):
                    jacket = rng.choice(("cf5646", "e5c159", "eceadf", "36657b", "394753", "496e53"))
                    seat_blocks.extend([((x-.055, y+.364, z), (.26, .415, .34), jacket),
                                        ((x-.068, y+.652, z), (.197, .198, .195), rng.choice(("be8664", "e7b893", "845b49", "493b35")))])
            if aisle:
                box("Center aisle tread", (x-.222, y-.122, 0), (.44, .249, 2.25), "969a94")
                for z in (-1.32, 1.32):
                    box("Aisle stanchion", (x, y+.45, z), (.078, .91, .08), ALLOY)
        painted_blocks("Seat shells and spectators", seat_blocks)
        back_x = .68 + (rows-1)*.91
        top = .67 + (rows-1)*.51
        box("Front guard and foundation", (.10, .38, 0), (.24, 2.0, width-.10), STEEL)
        box("Front top rail", (-.051, 1.36, 0), (.13, .095, width-.05), ORANGE)
        for z in (-5.6, -2.8, 2.8, 5.6):
            box("Guard upright", (-.051, .94, z), (.09, .92, .076), STEEL)
        box("Rear walkway", (back_x+.88, top-.11, 0), (1.7, .22, width), "697376")
        box("Rear guard", (back_x+1.71, top+.64, 0), (.12, 1.29, width), STEEL)
        for z in (-5.96, 5.96):
            beam("Outer skirt rail", (.17, 1.34, z), (back_x+.46, top+.94, z), .13, .1, ALLOY)
        if aisle:
            for z in (-1.32, 1.32):
                beam("Stair handrail", (.18, 1.40, z), (back_x+.46, top+1.13, z), .091, .085, ORANGE)
            box("Aisle portal fascia", (.05, .94, 0), (.14, .44, 2.1), BLACK)
            for z in (-.86, .86):
                box("Aisle portal marking", (-.028, .94, z), (.014, .42, .19), ORANGE)
        if covered:
            # Deep folded canopy, with a raised front blade and exposed
            # cantilever frames at the joints between seating bays.
            span = [(-1.48, top+3.44), (-.44, top+3.82), (4.35, top+4.35),
                    (back_x+1.86, top+3.12)]
            for (a, h), (b, k) in zip(span, span[1:]):
                solid("Folded roof plate", [(a,h,-6), (b,k,-6), (b,k,6), (a,h,6),
                                            (a,h-.27,-6), (b,k-.27,-6), (b,k-.27,6), (a,h-.27,6)],
                      [(3,2,1,0), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)], BLACK)
            box("Orange canopy nose", (-1.49, top+3.28, 0), (.082, .14, width-.055), ORANGE)
            box("Canopy light rail", (1.50, top+3.73, 0), (.125, .12, width-.40), WHITE)
            z = -5.77
            beam("Rear cantilever mast", (back_x+1.48, -.75, z), (back_x+1.6, top+3.23, z), .39, .37, STEEL)
            beam("Cantilever chord", (-1.31, top+3.17, z), (back_x+1.62, top+2.91, z), .25, .30, ALLOY)
            beam("Cantilever diagonal", (back_x+1.5, top+1.24, z), (4.18, top+3.16, z), .24, .26, STEEL)
        else:
            for z in (-5.4, 5.4):
                box("Terrace access post", (back_x+1.63, top+.70, z), (.21, 1.77, .19), ORANGE)

    for name, run, top, text in (("ClubEnd", 12.17, 6.65, "APEX  /  CLUB GRANDSTAND"),
                                 ("RidgeEnd", 8.54, 4.61, "APEX  /  RIDGE TERRACE")):
        module(name)
        outline = [(0.02,-.70), (run,-.70), (run,top), (run-1.7,top), (.02,1.01)]
        panels = [(x,y,z) for z in (-.135, .075) for x,y in outline]
        solid("Folded end fascia", panels, [(4,3,2,1,0), (5,6,7,8,9)] + [
            (i,(i+1)%5,(i+1)%5+5,i+5) for i in range(5)
        ], STEEL)
        beam("End facade diagonal rail", (.07, 1.10, -.194), (run-1.69, top+.09, -.194), .16, .13, ALLOY)
        beam("End facade base", (.08, .04, -.192), (run-.05, .04, -.192), .18, .17, BLACK)
        for part in range(1, 7):
            x = part*run/7
            height = min(top, 1.0+(top-1.0)*x/(run-1.7))
            box("Cladding fin", (x, (.15+height)*.5, -.190), (.085, height-.22, .085), "77878a")
        for i in range(3):
            chevron(run-2.54+i*.32, 1.37, -.231, .22, 1.12, ORANGE, rear=True)
        box("Grandstand wayfinding", (run*.55, 1.14, -.233), (run*.71, .82, .11), BLACK, .035)
        label(text, run*.55, 1.15, -.295, .48, run*.65, rear=True)


def painted_blocks(name, blocks):
    vertices, faces, colors = [], [], []
    for (x, y, z), (w, h, d), color in blocks:
        start = len(vertices)
        vertices.extend((x+i*w/2, y+j*h/2, z+k*d/2) for i,j,k in
                        ((-1,-1,-1), (1,-1,-1), (1,1,-1), (-1,1,-1),
                         (-1,-1,1), (1,-1,1), (1,1,1), (-1,1,1)))
        faces.extend(tuple(start+i for i in face) for face in
                     ((0,3,2,1), (4,5,6,7), (0,1,5,4), (3,7,6,2), (0,4,7,3), (1,2,6,5)))
        colors.extend(rgb(color)*24)
    obj = solid(name, vertices, faces, BLACK)
    obj.data.color_attributes["Finish"].data.foreach_set("color", colors)


def trackside():
    module("ControlFront")
    box("Window band", (0, 2.79, 0), (8.50, 2.12, .18), GLASS, .065)
    for x in (-4.2, -2.1, 0, 2.1, 4.2):
        box("Facade mullion", (x, 2.79, .105), (.10, 2.18, .16), ALLOY)
    box("Balcony deck", (0, 1.55, .33), (8.68, .31, .78), STEEL, .07)
    box("Race control fascia", (0, 1.0, .114), (8.36, .60, .097), BLACK, .038)
    label("APEX     /     RACE CONTROL", 0, 1.014, .165, .46, 7.74)
    box("Fascia edging", (0, .634, .169), (8.24, .09, .06), ORANGE)

    module("WallSponsor")
    box("Folded sponsor panel", (0, .0, 0), (5.1, .75, .15), BLACK, .025)
    for i in range(3):
        chevron(2.00-i*.26, -.23, -.080, .14, .44, YELLOW, True)
        chevron(-1.78-i*.23, -.24, -.080, .12, .48, ORANGE, True)
    label("APEX", .16, .04, -.086, .58, 2.02, rear=True)
    for x in (-2.41, 2.41):
        box("Rivet", (x, .25, -.080), (.044, .046, .020), ALLOY)

    module("DirectionPanel")
    box("Black track warning board", (0, 0, 0), (3.35, .61, .14), BLACK, .03)
    for i in range(3):
        x = -.87+i*.87
        solid("Inset chevron", [(x-.35, -.22, -.073), (x+.02, -.22, -.073),
                                (x+.35, 0, -.073), (x+.02, .22, -.073),
                                (x-.35, .22, -.073), (x-.01, 0, -.073)],
              [(0, 1, 2, 3, 4, 5)], ORANGE)

    module("CameraMast")
    box("Mast foot", (0, .21, 0), (.92, .48, .9), CONCRETE, .08)
    box("Galvanized post", (0, 2.77, 0), (.15, 5.5, .15), ALLOY, .02)
    box("Equipment cabinet", (.41, .58, .33), (.51, .92, .42), STEEL, .04)
    beam("Camera arm", (0, 4.87, 0), (0, 5.48, -1.18), .09, .09, ALLOY)
    box("Broadcast camera", (0, 5.32, -1.27), (.40, .32, .84), BLACK, .04)
    box("Hood", (0, 5.54, -1.30), (.51, .10, .92), "d2d7d5", .036)
    box("Lens glass", (0, 5.32, -1.70), (.20, .18, .04), GLASS_LIT, .025)

    module("ServiceIsland")
    box("Deck", (0, .04, 0), (9, .25, 5.3), "848684", .07)
    box("Track equipment", (2.75, .87, .73), (1.4, 1.50, .88), STEEL, .045)
    box("Medical supplies", (-2.2, .62, -.49), (1.26, 1.12, 1.12), WHITE, .04)
    box("Red horizontal stripe", (-2.2, .72, -1.066), (.51, .13, .022), RED)
    box("Red vertical stripe", (-2.2, .72, -1.068), (.13, .51, .022), RED)
    for x in (-3.7, -1.0, 1.7, 3.7):
        box("Safety bollard", (x, .40, -2.17), (.12, .65, .12), ORANGE, .025)
    box("Handrail", (0, .69, 2.25), (7.5, .08, .10), ALLOY, .018)
    box("Tyre crate", (-2.9, .27, 1.16), (1.52, .48, .87), BLACK, .055)

    module("Sunshade")
    for x in (-2.12, 2.12):
        for z in (-1.36, 1.36):
            beam("Canopy post", (x, -.15, z), (x, 2.95, z), .075, .075, ALLOY)
    tents = [(-2.32, 2.95, -1.56), (2.32, 2.95, -1.56), (2.32, 2.95, 1.56),
             (-2.32, 2.95, 1.56), (0, 4.12, 0)]
    for j in range(4):
        solid("Canopy panel", tents, [(j, 4, (j+1)%4)], ORANGE if j%2 else WHITE)
    box("Trackside counter", (0, 1.05, .33), (3.35, 1.0, .75), BLACK, .055)
    label("APEX  CLUB", 0, 1.15, -.05, .46, 2.7, rear=True)

    rng = random.Random(121926)
    for name in ("VergeTuft", "VergeFlowers"):
        module(name)
        for i in range(8):
            x, z = rng.uniform(-.29,.29), rng.uniform(-.22,.22)
            h = rng.uniform(.083,.23)
            w = rng.uniform(.016,.045)
            tilt = rng.uniform(-.095,.095)
            direction = rng.random()*math.tau
            dx, dz = math.sin(direction), math.cos(direction)
            p = [(x-dx*w, -.045, z-dz*w), (x+dx*w, -.045, z+dz*w),
                 (x+dx*w*.59+dz*tilt*.44, h*.56, z+dz*w*.59-dx*tilt*.44),
                 (x+dz*tilt, h, z-dx*tilt)]
            solid("Grass blade", p, [(0, 1, 2, 3)], rng.choice(["597730","7c9638","91a748","a2ad54","6e9139"]))
            if name=="VergeFlowers" and i%2==0:
                cx, cy, cz = p[3]
                solid("Wildflower cluster",
                      [(cx-.035,cy,cz), (cx,cy+.018,cz+.035), (cx+.035,cy,cz), (cx,cy+.018,cz-.035)],
                      [(0,1,2,3)], "f4cf47" if i%4==0 else "eee7ce")

    module("Limestone")
    for i in range(6):
        x, z = rng.uniform(-3.9,3.9), rng.uniform(-2.8,2.8)
        radius = rng.uniform(.84,2.15)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2 if i < 2 else 1, radius=radius,
                                              location=xyz((x,-radius*.17,z)))
        rock = bpy.context.object
        rock.scale = (rng.uniform(1.12,1.65), .87, rng.uniform(.53,.78))
        rock.rotation_euler.z = rng.uniform(0,math.tau)
        finish(rock, "Weathered limestone", rng.choice(["85877d","b1ae98","a6a48f","7e8073"]))

def park_landmarks():
    module("WoodlandBridge")
    for x in (-17.4, 17.4):
        box("Reinforced bridge abutment", (x,1.32,0), (3.5,6.76,5.2), "8d9188", .10)
        box("Bridge support column", (x,4.57,0), (1.05,6.10,3.30), STEEL, .11)
        for z in (-1.76, 1.76):
            box("Pier reflective stripe", (x,2.8,z), (.76,.24,.044), ORANGE)
        direction = math.copysign(1,x)
        for step in range(12):
            y = .41+step*.48
            box("External staircase", (x+direction*(5.42-step*.39), y-.14, .10), (.43,.28,2.36), STEEL)
        for z in (-1.10,1.32):
            beam("Stair rail", (x+direction*5.7,.97,z), (x+direction*.94,6.72,z), .145,.14, ALLOY)
        box("Emergency landing", (x+direction*.94,5.67,.10), (2.46,.40,2.66), STEEL)
    box("Crossing deck plate", (0,6.45,0), (37.72,.54,4.24), BLACK, .110)
    box("Continuous canopy", (0,8.95,0), (38.15,.30,4.56), "455c5b", .105)
    for side in (-1,1):
        z = side*2.04
        box("Guard rail", (0,7.49,z), (37.9,.13,.085), ALLOY)
        for x in range(-18,19,3):
            box("Portal upright", (x,7.78,z), (.135,2.12,.16), STEEL)
            if x < 18:
                beam("Bridge truss brace",(x,6.75,z),(x+3,8.83,z),.115,.11,"73877f")
        box("Painted fascia", (0,8.55,side*2.08), (18.6,.67,.095), BLACK)
        box("Canopy color stripe", (0,8.89,side*2.23), (37.52,.075,.045), ORANGE)
        label("APEX PARK    /    WOODLAND BRIDGE",0,8.54,side*2.142,.47,14.8, rear=side<0)

    module("FanSquare")
    box("Event plaza foundation", (0,-.31,0), (12.7,.76,9.5), "a09682", .10)
    for x in (-3.3,3.3):
        box("Awning edge", (x,2.61,0), (5.95,.28,5.68), "c36b2c", .09)
        solid("Tensioned pavilion roof", [(x-2.95,2.68,-2.83),(x+2.95,2.68,-2.83),(x+2.95,2.68,2.83),
                                        (x-2.95,2.68,2.83),(x,4.18,-.32),(x,4.18,.32)],
              [(0,4,1),(1,4,5,2),(2,5,3),(3,5,4,0)], "e9e4cc")
        for dx in (-2.76,2.76):
            for z in (-2.63,2.63):
                box("Tent mast", (x+dx,1.35,z), (.15,2.69,.15), "565e58")
        for z in (-.85,1.62):
            box("Picnic table top", (x,.88,z), (2.20,.13,.69), "77614a")
            for sx in (-.84,.84):
                box("Picnic table leg", (x+sx,.45,z), (.15,.86,.65), "655746")
            for offset in (-.65,.65):
                box("Bench plank", (x,.46,z+offset), (2.18,.11,.28), "9d815c")
        label("APEX FAN ZONE",x,2.62,2.867,.235,4.65)
    box("Plaza recycling station", (5.36,.58,3.95), (1.06,1.21,.62), "407253", .06)

    module("ForestDeck")
    box("Terrace platform", (0,.77,0), (8.52,.47,5.68), "967a57", .05)
    for x in (-3.91,3.91):
        for z in (-2.44,2.44):
            box("Platform leg", (x,-.12,z), (.29,2.16,.30), "574d40")
            box("Shelter post", (x,2.49,z), (.18,3.02,.21), "574d40")
            beam("Diagonal support", (x,.96,z), (x*.87,2.6,z), .15,.16, "696456")
    for z in (-2.56,2.56):
        box("Railing", (0,1.77,z), (8.13,.12,.14), "78664c")
        for x in (-2.7,-1.36,0,1.36,2.7):
            box("Guard baluster", (x,1.29,z), (.11,.93,.12), "78664c")
    for i in range(5):
        box("Entry steps", (-5.03+i*.23,-.14+i*.18,0), (.24,.30,1.72), "8b7d65")
    solid("Forest shelter gable", [(-4.56,3.65,-2.98),(4.56,3.65,-2.98),(4.56,3.65,2.98),
                                   (-4.56,3.65,2.98),(-4.56,4.71,0),(4.56,4.71,0)],
          [(0,4,5,1),(2,5,4,3),(4,0,3),(5,2,1)], "47584b")
    box("Shelter banner", (0,2.94,2.47), (2.58,.45,.058), "dba353")
    label("WOODLAND VIEW",0,2.95,2.513,.27,2.23,color=BLACK)

    module("ServiceYard")
    box("Truck hardstanding", (0,-.31,0), (13.1,.77,8.3), "9b9c90", .085)
    box("Scene maintenance hut", (2.72,1.5,-1.11), (6.26,3.22,4.52), "777c73", .11)
    box("Utility awning", (2.72,3.26,-.54), (6.7,.23,5.26), "3d4d4c", .085)
    box("Roller shutter", (2.55,1.35,1.16), (3.61,2.43,.055), "a2a59d", .045)
    for y in (.39,.67,.95,1.23,1.51,1.79,2.07,2.35):
        box("Roller shutter seam",(2.55,y,1.202),(3.55,.037,.021),"7a7d77")
    box("Recovery truck cab", (-2.64,1.51,1.92), (2.22,1.73,1.83), "da9f3c", .17)
    box("Truck frame and flat bed", (-2.64,.83,-.48), (2.41,.41,5.90), "424749", .10)
    box("Truck windscreen", (-2.64,2.04,2.855), (1.71,.51,.087), "344f56", .045)
    box("Light bar", (-2.64,2.49,1.66), (.94,.13,.23), "f3ac32", .035)
    for x in (-3.74,-1.54):
        for z in (-2.0,1.6):
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=.46, depth=.29, location=xyz((x,.47,z)))
            wheel = bpy.context.object
            wheel.rotation_euler.y = math.pi*.5
            finish(wheel,"Truck tyre","383939")
    for x in (-5.65,5.65):
        box("Painted service bollard",(x,.64,3.64),(.19,1.23,.19),"daa438",.03)
    box("Recovery sign",(2.7,3.43,1.92),(4.87,.49,.066),BLACK,.04)
    label("APEX   /   TRACK SERVICES",2.7,3.44,1.968,.32,4.5)

    module("MeadowBanks")
    rng = random.Random(164)
    for i in range(11):
        x, z = rng.uniform(-5.8,5.8), rng.uniform(-2.6,2.6)
        radius = rng.uniform(.68,1.65)
        leaf_shell("Stratified limestone slab",rng,(x,rng.uniform(.10,.58),z),
                   (radius*1.40,radius*.62,radius*.79),["6a6e64","8e8b77","aca58b"],7,
                   [(-.54,.59),(-.10,1.0),(.38,.92)])

    module("WoodlandFloor")
    for i in range(7):
        a = i*2.399
        extent = rng.uniform(.39,.92)
        leaf_shell("Ground cover",rng,(math.cos(a)*2.35,.19,math.sin(a)*1.55),
                   (extent,extent*.53,extent*.73),["495d35","647f40","95a453"],6,[(-.52,.71),(-.10,1),(.35,.68)])
    for i in range(21):
        a = rng.uniform(0,math.tau)
        x,z = rng.uniform(-3.25,3.25),rng.uniform(-2.1,2.1)
        height = rng.uniform(.34,.76)
        dx,dz = math.cos(a),math.sin(a)
        solid("Meadow grass blade",[(x-dx*.058,-.12,z-dz*.058),(x+dx*.058,-.12,z+dz*.058),
                                    (x+dx*.024,height*.58,z-dz*.039),(x+dx*.115,height,z-dz*.16)],
              [(0,1,2),(0,2,3)],rng.choice(["798647","a89454","637741","7e8b45"]))


def tapered_branch(name, start, end, r0, r1, color, sides):
    stem = Vector(end) - Vector(start)
    u = stem.normalized().cross(Vector((0, 0, 1))).normalized()
    v = stem.normalized().cross(u)
    vertices = [tuple(Vector(p) + r*(u*math.cos(a) + v*math.sin(a)))
                for p,r in ((start,r0), (end,r1))
                for a in (math.tau*i/sides for i in range(sides))]
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides*2))]
    faces.extend((i, (i+1)%sides, (i+1)%sides+sides, i+sides) for i in range(sides))
    return solid(name, vertices, faces, color)


def leaf_shell(name, rng, center, size, palette, sides, tiers, needles=False):
    x,y,z = center
    w,h,d = size
    vertices = [(x, y-h*.76, z)]
    faces = []
    twist = rng.uniform(0, math.tau)
    for level, (height, span) in enumerate(tiers):
        for i in range(sides):
            a = math.tau*i/sides+twist+level*.11
            branch_tip = 1.0 if not needles or i%2==0 else .63
            wave = span*branch_tip*rng.uniform(.81,1.14)
            vertices.append((x+math.cos(a)*w*wave+height*.20*w,
                             y+h*(height+rng.uniform(-.18,.16)), z+math.sin(a)*d*wave))
    vertices.append((x+w*.19, y+h, z-d*.10))
    for i in range(sides):
        other = (i+1)%sides
        faces.append((0,1+i,1+other))
        for level in range(len(tiers)-1):
            a = 1+level*sides
            b = a+sides
            faces.extend(((a+i,b+i,a+other), (a+other,b+i,b+other)))
        last = 1+(len(tiers)-1)*sides
        faces.append((last+other,last+i,len(vertices)-1))
    obj = solid(name, vertices, faces, palette[1])
    attr = obj.data.color_attributes["Finish"]
    for polygon in obj.data.polygons:
        height = (polygon.center.z-y)/h
        base = rgb(palette[0 if height < -.18 else 2 if height > .34 else 1])
        tint = rng.uniform(.91,1.12)
        color = tuple(c*tint for c in base[:3]) + (1,)
        for corner in polygon.loop_indices:
            attr.data[corner].color = color
    return obj


def trees():
    rng = random.Random(2398)
    signatures = (
        ("Oak", ["436032","638544","849d55"], "584737", 3.9, 3.14),
        ("OakAmber", ["5d6e38","81894b","a49d5a"], "5c4938", 4.35, 3.63),
        ("Birch", ["566a39","76934e","9db167"], "b2aa92", 6.2, 1.71),
        ("Fir", ["3d5638","57734b","7e955f"], "645139", 6.2, 1.91),
        ("FirBlue", ["355546","51775e","769784"], "54483c", 7.13, 1.59),
    )
    for species, palette, bark, height, radius in signatures:
        is_fir = species.startswith("Fir")
        is_birch = species == "Birch"
        for suffix in ("", "Far"):
            module(species+suffix)
            near = not suffix
            stem = [(-.06,-.46,.02), (0,height*.22,0), (.09,height*.53,-.07), (.28,height*.93,.08)]
            trunk = .19 if is_fir or is_birch else .38
            if near:
                for i, (p,q) in enumerate(zip(stem,stem[1:])):
                    tapered_branch("Tapered trunk",p,q,trunk*(1.26-i*.33),trunk*(1.02-i*.32),bark,8)
                for i in range(5 if not is_birch else 9):
                    a = i*2.399
                    length = (.55 if is_birch else 1.03)*rng.uniform(.76,1.23)
                    tapered_branch("Flared root",(0,.26,0),
                                   (math.cos(a)*length,-.32,math.sin(a)*length),trunk*.51,.025,bark,5)
                if is_birch:
                    for i in range(14):
                        a = rng.uniform(0,math.tau)
                        y = rng.uniform(.35,height*.64)
                        r = trunk*max(.45,1.25-y*.075)
                        mark = box("Silver birch bark scar", (.12*y/height+math.cos(a)*r,y,math.sin(a)*r-.015), (.045,.046,.113), "575245")
                        mark.rotation_euler.z = a
            else:
                tapered_branch("Trunk silhouette",stem[0],stem[-1],trunk,.07,bark,5)

            if is_fir:
                bands = 7 if near else 4
                for i in range(bands):
                    f = i/(bands-1)
                    width = radius*(1-.84*f)*rng.uniform(.93,1.12)
                    y = height*(.34+f*.71)
                    leaf_shell("Irregular needle boughs",rng,(.32*f,y,.10*math.sin(i*1.9)),
                               (width,1.04 if near else 1.52,width*.91),palette,12 if near else 8,
                               [(-.62,.96),(-.17,1.02),(.57,.43)] if near else [(-.55,1),(.12,.62)],True)
                    if near and i < 5:
                        a = i*2.399
                        tip = (math.cos(a)*width*.83,y-.51,math.sin(a)*width*.83)
                        tapered_branch("Drooping lower limb",(.12,y-.06,0),tip,.092,.015,bark,5)
            else:
                branches = (14 if is_birch else 12) if near else 4
                for i in range(branches):
                    f = i/(branches-1)
                    a = i*2.399 + rng.uniform(-.19,.19)
                    spread = radius*(1-.72*f)*rng.uniform(.87,1.14)
                    y = height*((.91+f*.42) if is_birch else (.86+f*.58))+rng.uniform(-.20,.23)
                    tip = (math.cos(a)*spread+.23*f,y,math.sin(a)*spread)
                    diameter = radius*rng.uniform(.46,.76)*(1-.27*f)
                    if is_birch:
                        diameter *= 1.15
                    if near:
                        elbow = (tip[0]*.48,y*.78,tip[2]*.54)
                        twig_start = (.08,height*(.39+.40*f),-.03)
                        tapered_branch("Forked scaffold limb",twig_start,elbow,trunk*.42,trunk*.27,bark,6)
                        tapered_branch("Tapered terminal limb",elbow,tip,trunk*.27,.016,bark,5)
                    leaf_shell("Overlapping foliage sprays",rng,tip,
                               (diameter,diameter*(1.15 if is_birch else .71),diameter*.89),
                               palette,8 if near else 6,[(-.56,.62),(-.13,1),(.48,.74)] if near else [(-.19,1),(.44,.69)])


def landscape():
    trees()
    rng = random.Random(9122)
    for species in ("Shrub", "Rock"):
        for detail in ("", "Far"):
            module(species+detail)
            if species == "Shrub":
                parts = [(0, .49, 0, .85), (-.65, .37, .2, .6), (.58, .35, .26, .58)]
                colors = ["628040", "839949", "4f7036"]
            else:
                parts = [(0, .2, 0, .76), (.55, .14, .20, .40), (-.61, .13, -.12, .39)]
                colors = ["827e6e", "a09a85", "6c6b60"]
            if detail:
                parts = parts[:1]
            for i, (x, y, z, radius) in enumerate(parts):
                bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if detail or species=="Rock" else 2, radius=radius, location=xyz((x,y,z)))
                obj = bpy.context.object
                obj.rotation_euler.z = rng.uniform(0, math.tau)
                obj.scale.z = .62 if species == "Shrub" else .45
                finish(obj, "Faceted "+species.lower(), colors[i])


def run():
    global paint, font
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint = bpy.data.materials.new("APEX Venue Finish")
    paint.use_nodes = True
    shader = paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .79
    vertex = paint.node_tree.nodes.new("ShaderNodeVertexColor")
    vertex.layer_name = "Finish"
    paint.node_tree.links.new(vertex.outputs["Color"], shader.inputs["Base Color"])
    font_path = Path("C:/Windows/Fonts/arialbd.ttf")
    font = bpy.data.fonts.load(str(font_path)) if font_path.exists() else bpy.data.fonts.get("Bfont")
    gantry()
    grandstands()
    control()
    marshal()
    hospitality()
    banner()
    sponsor()
    fence_brace()
    pit_bay()
    trackside()
    park_landmarks()
    landscape()
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    if font.users == 0 and font_path.exists():
        bpy.data.fonts.remove(font)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)
    for group in list(bpy.context.scene.collection.children):
        parts = list(group.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in parts:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        joined = bpy.context.object
        joined.name = group.name
        bpy.context.scene.cursor.location = (0, 0, 0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT), export_format="GLB", export_yup=True)


if __name__ == "__main__":
    run()
