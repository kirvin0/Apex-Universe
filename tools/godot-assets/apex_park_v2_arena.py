"""Author the Arena's production modules (metres, existing placement pivots).
blender -b --python tools/godot-assets/apex_park_v2_arena.py
Keep editable per-part Blender meshes; GLB exports one painted surface per module.
"""
from pathlib import Path
import math
import random
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, painted_blocks, module

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/tracks/apex-park/apex-park-v2-arena.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-v2-arena.glb"

INK = "242733"
SLATE = "46515b"
ALLOY = "828b91"
ASH = "a39b90"
PLASTER = "d1c9bb"
PEARL = "e9e9df"
WHITE = "ffffff"
RED = "b11b34"
CORAL = "db3e4d"
GLASS = "385b69"
LIGHT_GLASS = "7195a1"
SKY = "9cafaf"

FACES = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]


def roof_strip(name, profile, half_span, thickness, top, fascia):
    """Folded standing-seam roof, sculpted nose and real metal underside."""
    for (x, y), (x2, y2) in zip(profile, profile[1:]):
        p = [(x,y,-half_span),(x2,y2,-half_span),(x2,y2,half_span),(x,y,half_span)]
        solid(name, p + [(a,b-thickness,c) for a,b,c in p], FACES, top)
    x, y = profile[0]
    box("Folded rim and gutter", (x+.025,y-thickness*.45,0),
        (.22,thickness*1.17,half_span*2), fascia, .025)


def seating(name, club, aisle, detail):
    module(name)
    span = 6.0
    rows = 12 if club else 8
    back_x = .72 + (rows-1)*.92
    top = .74+(rows-1)*.54
    rng = random.Random(7731 if club else 3992)
    box("Terrace concrete raft", (back_x*.50,.07,0),
        (back_x+1.5,1.54,11.99), SLATE, .10)
    if detail:
        shells = []
        people = []
        for i in range(rows):
            x, y = .72+i*.92, .74+i*.54
            box("Casting ledge", (x,y-.23,0), (.924,.47,12), PLASTER)
            box("Revealed concrete riser", (x-.475,y-.112,0), (.045,.32,11.96), ASH)
            for k in range(19):
                z = (k-9)*.615
                if aisle and abs(z) < 1.46:
                    continue
                bright = (i in [1,2,3,8,9] if club else i in [3,4,5])
                tint = rng.choice((RED,CORAL,RED,"80152d") if bright else ("2c3546","3e4a5b","50586a"))
                shells.extend([((x-.08,y+.075,z),(.43,.13,.43),tint),
                               ((x+.09,y+.249,z),(.11,.38,.43),tint)])
                if rng.random() < (.24 if club else .15):
                    jacket = rng.choice(("d17543","4b6584","dcba6c","d5c2a8","3c6160","ad2638","2c3947"))
                    people.extend([((x-.12,y+.368,z),(.255,.39,.29),jacket),
                                   ((x-.134,y+.644,z),(.165,.18,.167),rng.choice(("8e604b","c49b78","c68c6e","4c3a36")))])
            if aisle:
                box("Visible half step", (x-.245,y-.11,0),(.46,.20,2.52), ASH)
                box("Step nosing", (x-.484,y+.014,0),(.025,.038,2.46), PEARL)
        painted_blocks("Seat shells", shells)
        if people:
            painted_blocks("Crowd silhouettes", people)
        for z in (-4.2,-2.8,0,2.8,4.2):
            box("Perimeter railing upright",(-.027,1.20,z),(.085,1.03,.095),ALLOY)
    else:
        for i in range(rows):
            x, y = .72+i*.92, .74+i*.54
            box("Simplified bleacher tier",(x,y-.15,0),(.92,.44,12),ASH)
            tint = RED if i in (1,2,3,8,9) else SLATE
            if aisle:
                for z in (-3.72,3.72):
                    box("Far seat rows",(x,y+.19,z),(.56,.39,4.44),tint)
            else:
                box("Far seat rows",(x,y+.19,0),(.56,.39,11.61),tint)
    box("White chamfered front belt",(.075,.83,0),(.26,.64,11.98),PEARL,.055)
    box("Continuous red front pinstripe",(-.075,.68,0),(.045,.15,11.92),RED)
    box("Front safety rail",(-.034,1.49,0),(.102,.07,11.98),ALLOY)
    box("Back concourse", (back_x+.85,top-.10,0),(1.72,.24,11.99),SLATE)
    box("Concourse guard", (back_x+1.7,top+.59,0),(.13,1.22,11.95),INK)
    if aisle and detail:
        for z in (-1.37,1.37):
            beam("Stepped stair balustrade",(.14,1.40,z),(back_x+.38,top+.86,z),.093,.080,RED)
        box("Entry gate blade",(.06,1.01,0),(.14,.62,2.44),INK)
    if club:
        # Tall aluminium origami roof. Geometry may rise, but retain the
        # original negative-X reach and the 12 m repeat pitch.
        roof = [(-1.48,top+4.30),(.15,top+4.84),(4.20,top+5.25),(7.7,top+4.92),(back_x+1.84,top+3.26)]
        roof_strip("Pearl-aluminium upper roof",roof,span-.018,.32,PEARL,RED)
        for x,y in roof[1:-1]:
            box("Long standing seam", (x,y+.025,0), (.086,.062,11.98), ALLOY)
        for z in ((-5.77,0.0) if detail else (-5.77,)):
            beam("Raked rear steel mast",(back_x+1.54,-.58,z),(back_x+.78,top+3.87,z),.39,.31,INK)
            beam("Taper truss top chord",(-1.36,top+4.03,z),(back_x+.91,top+3.55,z),.23,.20,SLATE)
            beam("Roof thrust diagonal",(back_x+1.52,top+.66,z),(3.04,top+3.85,z),.31,.27,RED)
        if detail:
            for z in (-4,0,4):
                box("Spectator roof luminaires",(1.5,top+4.51,z),(.33,.13,.66),WHITE,.025)
    else:
        # Ridge layout retains an open terrace in front; a stepped
        # slender rear shade ribbon frames the valley without blocking it.
        roof_strip("Ridge concourse sunshade",
                   [(4.18,top+2.67),(5.47,top+2.83),(back_x+1.72,top+2.44)],5.98,.17,PEARL,RED)
        for z in (-5.76, 5.76):
            beam("Ridge frame upright", (back_x+1.58,top-.25,z),
                (back_x+1.46,top+2.38,z),.23,.25,INK)
            if detail:
                beam("Ridge steel brace",(back_x+1.52,top+1.15,z),(5.1,top+2.54,z),.15,.12,RED)


def stand_end(name, reach, height, legend):
    module(name)
    face = [(0.01,-.63),(reach,-.63),(reach,height),(reach-1.6,height),(.01,.94)]
    p = [(x,y,z) for z in (-.16,.06) for x,y in face]
    solid("Raked ventilated end wall",p,[(4,3,2,1,0),(5,6,7,8,9)]+
          [(i,(i+1)%5,(i+1)%5+5,i+5) for i in range(5)],INK)
    for i in range(12):
        x = reach*(i+1)/13
        h = min(height-.08,.94+(height-.94)*x/(reach-1.6))
        box("Raised deep slotted panel",(x,h*.5-.17,-.205),(.13,h+.18,.19),SLATE)
    beam("Pale raked crown datum",(.1,1.02,-.26),(reach-1.73,height+.06,-.26),.17,.18,PEARL)
    box("Wayfinding enamel band",(reach*.52,.86,-.25),(reach*.78,.99,.14),RED,.04)
    label(legend,reach*.52,.85,-.335,.55,reach*.68,PEARL,rear=True)


def glazing(name, width, lo, hi, z, ratio=3):
    low = hi-lo
    n = round(width/ratio)
    step = width/n
    for i in range(n):
        x = (i-(n-1)*.5)*step
        tint = (GLASS,"456a77","42616e","506f79")[i%4]
        box(name,(x,(lo+hi)*.5,z),(step-.16,low,.11),tint,.017)
        box("Upper diffuse sky reflection",(x,hi-low*.19,z-.059),
            (step-.21,low*.28,.018), LIGHT_GLASS)
        box("Façade bronze-capped transom",(x,lo+low*.43,z-.084),
            (step-.14,.052,.11),"a6a8a3")
        box("Protruding steel mullion",(x-step*.5,lo+low*.5,z-.10),
            (.11,low+.11,.23),INK,.012)


def tower():
    module("ControlSuite")
    box("Deep stone and concrete foundation",(0,.06,0),(14.6,2.5,11.8),ASH,.19)
    box("Core services and lift shaft",(0,5.9,.55),(11.8,12.5,10.3),SLATE,.28)
    for y in (2.12,6.20,10.27):
        box("Wraparound concrete floor line",(0,y,-.04),(14.1,.38,11.08),PEARL,.079)
    glazing("Race administration glazing",12.3,2.32,5.75,-5.24,2.05)
    glazing("Operations glazing",12.3,6.47,9.82,-5.24,2.05)
    for x in (-5.95,5.95):
        box("Ribbed tower jamb", (x,6.32,-5.45), (.41,8.52,.46),PEARL,.07)
    for side in (-1,1):
        for i in range(5):
            z=-3.6+1.78*i
            box("Vertical side stair glazing",(side*5.96,6.24,z),(.09,7.50,1.58),GLASS)
            box("Raked steel fin",(side*5.99,6.24,z-.84),(.28,8.20,.12),ALLOY)
    # A crown which projects past the quiet, vertical support shaft.
    for y,w,d,z in [(10.75,16.75,13.3,-.25),(14.52,18.05,13.6,-.39),(18.04,19.40,13.7,-.52)]:
        box("Expressed cantilever slab",(0,y,z),(w,.52,d),PEARL,.16)
    box("Command suite lower steel ring",(0,12.55,-.71),(16.4,3.35,12.44),INK,.21)
    box("Panoramic stewards level",(0,16.25,-.61),(17.4,3.27,12.59),INK,.24)
    glazing("Panoramic timing views",15.89,11.00,14.20,-6.98,2.0)
    glazing("Panoramic steward views",16.75,14.84,17.92,-7.00,2.0)
    for side in (-1,1):
        x=side*8.74
        for i in range(6):
            z=-5.0+1.84*i
            box("Tower panorama at side",(x,16.33,z),(.10,2.79,1.68),GLASS)
            box("Side panorama mullion",(x+side*.053,16.39,z+.87),(.21,3.37,.13),SLATE)
        beam("Command deck diagonal fairing",(side*6.09,9.78,-5.67),(side*8.68,14.48,-6.99),.46,.51,RED)
        beam("Crown exterior mast",(side*8.81,10.86,-7.06),(side*9.17,17.92,-7.04),.41,.46,PEARL)
    box("Broadcast balcony",(0,10.83,-7.31),(15.46,.30,1.33),ALLOY,.055)
    for i in range(10):
        box("Low tinted guard",((i-4.5)*1.5,11.43,-7.92),(1.44,.95,.072),LIGHT_GLASS)
    box("Championship name band",(0,14.53,-7.18),(16.74,.61,.27),INK,.035)
    box("Name band pinstripe",(0,14.25,-7.34),(16.74,.09,.04),RED)
    label("APEX   /   RACE CONTROL",0,14.53,-7.34,.44,14.58,PEARL,rear=True)
    box("Raised radio room",(2.75,19.15,.8),(6.9,1.9,5.5),SLATE,.14)
    box("Raised roof hood",(2.56,20.18,.75),(7.54,.46,6.1),PEARL,.109)
    for x in (-4.54,.72,4.97):
        box("Signal pole",(x,19.32,3.49),(.13,3.62,.13),ALLOY,.018)
    box("Broadcast flag",(-3.78,20.42,3.48),(1.61,.80,.064),RED)
    for x in (-7.15,7.15):
        box("Low control inset stripe",(x,2.2,-5.72),(.28,2.16,.16),RED,.024)


def pit():
    module("PitBay")
    # Keep building shell behind this new layered front; duplicated on
    # established 12.2 m pitch. All protrusions face away from that shell.
    box("Recessed garage interior", (0,2.34,-.185),(10.9,4.67,.205),INK,.053)
    box("Equipment shutter",(-.65,2.08,-.291),(8.24,3.88,.085),SLATE,.028)
    for i in range(12):
        box("Painted shutter slat",(-.65,.42+i*.285,-.349),(8.1,.055,.048),INK)
    box("Pedestrian access inset",(4.47,1.57,-.306),(1.39,3.19,.073),INK,.03)
    box("Northlight inset",(4.47,2.41,-.355),(.86,1.13,.052),LIGHT_GLASS,.021)
    for x in (-5.65,5.65):
        box("Deep folded vertical cladding", (x,2.70,-.31),(.51,5.40,.74),PEARL,.053)
        box("Lower bumper casing", (x,.51,-.75),(.54,1.02,.216),RED,.046)
    for y in (4.78,7.79,10.94):
        box("Continuous ribbon slab", (0,y,-1.34),(12.187,.34,2.74),PEARL,.064)
        box("Dark underside", (0,y-.20,-2.64),(12.165,.107,.173),INK)
    box("Pit level enamel band",(0,5.19,-1.38),(10.75,.45,.21),RED,.037)
    label("APEX  /  PIT LANE",0,5.18,-1.51,.35,9.36,WHITE,rear=True)
    glazing("Team suite glass",11.21,5.62,7.59,-1.47,1.89)
    glazing("Hospitality glazing",11.21,8.03,10.57,-1.46,1.89)
    for x in (-5.52,5.52):
        beam("Angular façade frame",(x,4.9,-2.52),(x*.99,7.6,-2.05),.28,.21,ALLOY)
        beam("Upper blade",(x*.99,7.82,-2.13),(x,10.63,-1.74),.30,.26,PEARL)
    for x in (-3.64,3.64):
        box("Ceiling light", (x,4.51,-1.96),(1.33,.12,.43),WHITE,.045)
    box("Gutter", (0,10.68,-2.66),(12.15,.15,.215),RED,.026)
    for x in (-4.58,-1.54,1.54,4.58):
        box("Balcony safety glazing",(x,8.28,-2.48),(2.97,.71,.075),LIGHT_GLASS,.012)
    box("Aluminium balcony grip", (0,8.65,-2.50),(12.15,.10,.08),ALLOY,.016)

    # Package one separate architecture landmark, not an array of repeated signs.
    module("PitBayMedia")
    # Repeat the production bay itself at this one station; media and lighting
    # are part of the assembly, not individual runtime Decorative nodes.
    previous = bpy.data.collections["PitBay"]
    for part in previous.objects:
        duplicate = part.copy()
        duplicate.data = part.data.copy()
        kit.collection.objects.link(duplicate)
    box("Cantilevered broadcast cabinet", (0,8.52,-2.61),(10.54,4.05,.43),INK,.126)
    box("Red spun aluminium shroud", (0,8.50,-2.87),(10.21,3.83,.12),RED,.056)
    box("Inert display glazing", (0,8.52,-2.95),(9.90,3.52,.083),"182d42",.045)
    # Baked vector signage on the screen. It is intentionally not a promise
    # of live race timing and doesn't need a SubViewport or emissive draw.
    solid("Crimson sweep",
          [(-4.84,7.23,-3.00),(-4.84,7.94,-3.00),(3.8,10.22,-3.00),(4.83,10.22,-3.00),(4.83,9.73,-3.00),(-3.12,7.23,-3.00)],
          [(5,4,3,2,1,0)],"542744")
    label("APEX",.03,9.09,-3.03,1.30,8.15,PEARL,rear=True)
    label("G R A N D   P R I X",.00,7.91,-3.04,.49,8.85,"9bb5c0",rear=True)
    for x in (-5.05,5.05):
        beam("Jumbotron lower brace",(x,6.53,-2.43),(x,6.01,-1.49),.17,.23,ALLOY)
    for k in range(10):
        box("Low resolution display bezel detail", ((k-4.5)*.54,6.675,-3.03),(.30,.017,.025),CORAL)

    module("PitGallery")
    box("Glazed bridge gallery base",(0,-.08,-.204),(15.12,4.72,.28),INK,.038)
    glazing("Box gallery glazing",14.75,-1.78,2.21,-.375,2.05)
    box("Projecting lower separator",(0,-2.20,-.87),(15.14,.28,1.85),PEARL,.051)
    roof_strip("Continuous raised timing-gallery visor",
               [(-7.59,2.69),(-6.87,2.91),(6.87,2.91),(7.59,2.69)],1.48,.235,PEARL,RED)
    box("Red façade blade",(0,2.54,-1.48),(15.15,.13,.18),RED,.023)
    for x in (-6.90,-3.45,0,3.45,6.90):
        beam("Steel visor bracket",(x,1.68,-.46),(x,2.54,-1.32),.157,.19,ALLOY)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint = bpy.data.materials.new("APEX Arena / Baked architectural finishes")
    kit.paint.use_nodes = True
    b = kit.paint.node_tree.nodes.get("Principled BSDF")
    b.inputs["Roughness"].default_value = .79
    color = kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"], b.inputs["Base Color"])
    font_file = Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font = bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    for club, group in [(True, "Club"),(False, "Ridge")]:
        for aisle, name in [(True,"Stairs"),(False,"Grandstand")]:
            seating(group+name,club,aisle,True)
            seating(group+name+"Far",club,aisle,False)
    stand_end("ClubEnd",12.17,6.93,"APEX  /  GRANDSTAND A")
    stand_end("RidgeEnd",8.54,4.96,"APEX  /  RIDGE TERRACE")
    tower()
    pit()
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.length_unit = "METERS"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for collection in bpy.context.scene.collection.children:
        objects = list(collection.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = collection.name
        bpy.context.scene.cursor.location = (0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        geo = ob.data
        geo.calc_loop_triangles()
        print(collection.name, len(geo.loop_triangles), "triangles", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_yup=True)


if __name__ == "__main__":
    main()