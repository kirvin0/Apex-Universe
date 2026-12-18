"""Author the Sierra Alta alpine venue modules (metres; race front is Godot -Z).

blender -b --python tools/godot-assets/sierra_alta_alpine_venue.py
The .blend retains individually editable faces, frame members and signwork.
The GLB reduces each named module to one opaque, vertex-painted surface.
"""
from pathlib import Path
import math
import random
import sys

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import beam, box, label, module, solid

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/tracks/sierra-alta/sierra-alta-alpine-venue.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-venue.glb"
INK = "242a2f"
STEEL = "4f5c61"
ZINC = "899797"
CREAM = "e3dbca"
RED = "a62038"
WOOD = "805a3b"
ENDGRAIN = "ab7d53"
STONE = ("746e66","80786d","908779","a49a87","96897b")
GLASS = ("3e6474","537b87","608695","75959e")


def extrude(name, section, offset, color):
    n = len(section)
    other = [(x+offset[0], y+offset[1], z+offset[2]) for x,y,z in section]
    faces = [tuple(reversed(range(n))), tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    obj = solid(name, section+other, faces, color)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def sign(text, x,y,z,h,w,color=CREAM,rear=True):
    label(text,x,y,z,h,w,color,rear=rear)


def ashlar(x0,x1,y0,y1,z,seed,side=False):
    """Staggered broken coursing over a continuous joint-colored foundation."""
    rng = random.Random(seed)
    rows = math.ceil((y1-y0)/.32)
    step = (y1-y0)/rows
    for row in range(rows):
        x=x0
        while x<x1-.04:
            end=min(x+rng.uniform(.49,.96),x1)
            w=end-x-.025
            center=(x+end)*.5
            y=y0+(row+.5)*step
            if w > .04:
                p=(z,y,center) if side else (center,y,z)
                d=(.12,step-.035,w) if side else (w,step-.035,.12)
                box("Split stone face",p,d,rng.choice(STONE))
            x=end


def roof(path,z0,z1,color,edge,profile=.16,standing_seam=True):
    for (x0,y0),(x1,y1) in zip(path,path[1:]):
        extrude("Alpine standing-seam roof",
                [(x0,y0,z0),(x1,y1,z0),(x1,y1-profile,z0),
                 (x0,y0-profile,z0)],(0,0,z1-z0),color)
        for z in (z0-.027,z1+.027):
            beam("Rolled drip edge",(x0,y0-.075,z),(x1,y1-.075,z),.14,.085,edge)
        if standing_seam:
            for i in range(1,math.ceil((z1-z0)/.77)):
                z = z0+i*.77
                beam("Roof standing seam",(x0,y0+.027,z),(x1,y1+.027,z),.047,.048,ZINC)
    for x,y in (path[0],path[-1]):
        beam("Snow melt gutter",(x,y-.128,z0),(x,y-.128,z1),.115,.12,STEEL)


def glass(x,y,z,w,h,i):
    box("Window frame casting",(x,y,z),(w+.11,h+.13,.115),INK)
    box("Coated window body",(x,y,z-.063),(w,h,.036),GLASS[i%3])
    zi=z-.086
    quad=[(x-w*.49,y+h*(.07+i%3*.033),zi),(x+w*.49,y+h*.16,zi),
          (x+w*.49,y+h*.49,zi),(x-w*.49,y+h*.49,zi)]
    solid("Sky reflection across coating",quad,[(3,2,1,0)],GLASS[3])
    box("Window flashing",(x,y-h*.51,z-.061),(w+.15,.073,.22),ZINC)


def brace(x,y,z,length,side=1,material=WOOD):
    beam("Exposed diagonal knee brace",(x,y,z),(x+side*length,y+length,z),.16,.19,material)


def race_house():
    module("AlpineRaceHouse")
    box("Concrete apron",(0,.11,0),(17.65,.22,9.78),"928e84",.07)
    box("Stone service foundation",(-.2,.96,.20),(16.47,1.52,8.35),"635f58",.06)
    ashlar(-8.34,8.04,.23,1.58,-4.01,141)
    for x in (-8.48,8.08):
        ashlar(-3.85,4.15,.22,1.6,x,int(x*10),side=True)
    box("Service-level wall",(-.2,2.25,.25),(16.26,1.33,8.37),CREAM,.08)
    box("Race-control upper volume",(-1.07,4.10,.34),(12.47,2.55,7.44),WOOD,.08)
    box("Wraparound gallery soffit",(-.94,3.04,.0),(13.84,.32,9.17),INK,.07)
    for x in (-7.15,-3.60,0.,3.55,5.15):
        beam("Cantilever fin weathered timber",(x,4.99,-3.57),(x+.19,5.44,-4.42),.16,.19,ENDGRAIN)
    box("Deck seam trim",(-.94,3.11,-4.56),(13.85,.13,.09),ZINC)
    for i in range(9):
        x=-6.66+i*1.41
        glass(x,4.31,-3.468,1.26,1.48,i)
        box("Glulam dividing frame",(x+.705,4.22,-3.61),(.12,1.82,.20),ENDGRAIN)
    box("Control deck transom",(-1.02,4.68,-3.61),(12.78,.057,.12),INK)
    for x in (-6.5,-4.1,-1.7,.7,3.1,5.5):
        beam("Steel deck corbel",(x,2.41,-4.03),(x,2.91,-4.58),.14,.13,STEEL)
    # The meter-scale fascia groups the track name and official building role.
    box("Media fascia billboard",(-1.02,5.295,-3.61),(12.81,.50,.16),INK,.035)
    box("Scarlet line below title",(-1.02,5.065,-3.713),(12.15,.062,.047),RED)
    sign("SIERRA ALTA   /   RACE CONTROL",-1.02,5.31,-3.714,.48,10.7)
    for x in (-5.75,-1.90,1.95):
        box("Service recess",(x,1.49,-4.15),(3.04,2.45,.29),INK,.055)
        box("Recessed zinc shutter",(x,1.46,-4.316),(2.80,2.17,.063),STEEL)
        for row in range(11):
            box("Folded shutter seam",(x,.47+row*.19,-4.359),(2.80,.027,.039),ZINC)
        box("Crimson bay tag",(x+.91,2.59,-4.36),(.55,.28,.085),RED,.025)
        sign(str(int((x+6)/3.7)+1).zfill(2),x+.91,2.59,-4.41,.25,.49)
    box("Stair turret",(6.43,3.91,.56),(2.74,5.26,7.25),INK,.08)
    box("Branded enamel stair shaft",(6.87,4.04,-3.13),(1.24,4.49,.22),RED,.05)
    for i,c in enumerate("MOTERRAIN"):
        sign(c,6.87,5.4-i*.29,-3.259,.30,.86)
    for i in range(5):
        box("Flashed stair slit",(5.95,2.7+i*.62,-3.117),(.22,.32,.13),GLASS[1])
    path=[(-8.97,5.43),(-3.80,6.28),(-1.86,7.15),(5.07,5.56)]
    roof(path,-4.91,4.63,"435056",ENDGRAIN)
    roof([(4.90,6.05),(8.64,6.79)],-4.17,4.68,"586569",ZINC)
    for x in (-7.16,-5.24,-3.32,-1.4,.52,2.44,4.36):
        beam("Exposed roof purlin",(x,5.47,-4.76),(x,5.34,-3.25),.11,.16,ENDGRAIN)
    for z in (-2.67,-1.53,-.39,.75,1.89,3.03):
        box("Timber end-wall sun fin",(-7.396,4.16,z),(.20,2.30,.083),ENDGRAIN)
    box("Roof vent base",(1.86,5.94,2.89),(1.23,.22,.71),INK,.07)
    box("Snow-raked roof vent cap",(1.86,6.12,2.89),(1.40,.12,.87),ZINC,.032)


def shelter():
    module("AlpineSpectatorShelter")
    box("Spectator terrace footing",(0,.10,0),(13.76,.20,6.69),STONE[2],.062)
    for row in range(4):
        y = .2 + row*.32
        z=-1.42+row*1.13
        box("Concrete terrace tread",(0,y-.12,z),(13.08,.27,1.14),STONE[row%4],.036)
        for x in (-3.82,3.82):
            box("Larch bench on terrace",(x,y+.24,z+.15),(5.26,.12,.39),WOOD,.04)
            box("Bright planed seat edge",(x,y+.265,z-.067),(5.24,.088,.054),ENDGRAIN,.015)
            for dx in (-2.38,0,2.38):
                box("Bench bracket",(x+dx,y+.11,z+.11),(.092,.20,.27),STEEL)
        box("Central access nosing",(0,y+.004,z-.53),(1.53,.031,.087),CREAM)
    for x in (-6.43,-2.36,2.36,6.43):
        for z,y in ((2.78,1.50),(-2.51,.18)):
            beam("Battered glulam column",(x,y,z),(x*.972,4.16,z+.13),.205,.23,WOOD)
        brace(x,3.36,-2.38,.72,(-1 if x>0 else 1))
    # Slender eave over open timber trusses, not a closed venue box.
    # The snow canopy climbs through two asymmetric glulam arches.
    path=[(-6.98,3.94),(-4.18,4.48),(-1.07,5.02),(2.87,4.83),(6.98,4.06)]
    roof(path,-3.35,3.47,"526465","C4B195")
    for x,z,d in [(-6.44,-2.62,1),(-2.33,-2.62,-1),(2.33,-2.62,1),(6.44,-2.62,-1)]:
        beam("Diagonal knee in open canopy",(x,2.38,z),(x+d*1.04,4.13,z+.25),.19,.16,ENDGRAIN)
    for z in (-2.43,.04,2.91):
        beam("Tension tie",(-6.77,3.65,z),(6.77,3.65,z),.09,.12,STEEL)
        for i in range(7):
            x=-6.7+i*1.83
            h=4.05+.73*(1-min(1,abs((x+.93)/7.1)))
            beam("Open-web truss web",(x,3.67,z),(x+.76,h,z),.097,.12,WOOD)
    for x in (-6.6,6.6):
        beam("End terrace upper guard",(x,.94,-1.84),(x,2.06,2.79),.072,.075,INK)
        for j in range(6):
            z=-1.84+j*.92
            y=.89+j*.23
            beam("Terrace corner picket",(x,y-.70,z),(x,y,z),.07,.065,STEEL)
    box("Enamel terrace identification",(0,3.55,-2.54),(5.09,.46,.12),INK,.033)
    sign("ALPINE TERRACE",0,3.55,-2.61,.39,4.57)
    for x in (-4.65,4.65):
        box("Protected seating downlight",(x,3.63,-1.79),(.62,.096,.15),CREAM,.032)


def retreat():
    module("AlpineRidgeRetreat")
    box("Lookout retaining pad",(0,.10,.03),(9.71,.20,6.83),"72675d",.08)
    box("Stone lodge base",(-1.27,.91,.23),(6.75,1.40,5.55),"635d54",.055)
    ashlar(-4.55,2.02,.21,1.56,-2.58,288)
    ashlar(-2.55,2.99,.23,1.56,-4.68,296,side=True)
    box("Weathered timber upper storey",(-1.29,2.305,.24),(6.63,1.57,5.51),WOOD,.10)
    for i in range(11):
        y=1.56+i*.142
        box("Weathered horizontal siding",(-1.29,y,-2.558),(6.60,.051,.035),
            ENDGRAIN if i%3==0 else "69533e")
    for x in (-4.06,-2.68,.78):
        glass(x,2.23,-2.604,1.01,1.148,int((x+4.1)*2))
        box("Sculpted shutter left",(x-.63,2.23,-2.62),(.16,1.20,.092),STEEL,.015)
        box("Sculpted shutter right",(x+.63,2.23,-2.62),(.16,1.20,.092),STEEL,.015)
    box("Entry door frame",(-.95,1.32,-2.655),(1.47,2.23,.20),INK,.048)
    box("Entry plank door",(-.95,1.32,-2.77),(1.27,2.08,.081),"694d3b",.025)
    glass(-.95,1.79,-2.829,.73,.60,1)
    box("Entry door handle",(-.55,1.14,-2.887),(.099,.205,.083),CREAM,.02)
    box("Ridge view deck",(3.32,.66,.05),(2.90,.32,6.20),WOOD,.055)
    # A compact braced sunbreak reads from the road without masking the pass.
    for z in (-2.67,2.78):
        beam("Lodge sunbreak post",(4.55,.80,z),(4.30,2.74,z),.14,.155,WOOD)
        beam("Lodge sunbreak diagonal",(3.14,2.74,z),(4.35,2.09,z),.12,.11,ENDGRAIN)
    roof([(2.03,3.36),(4.63,2.83)],-2.85,3.10,"535951","B99B6B",.10,False)
    for y,z in ((.22,-3.27),(.40,-3.04),(.58,-2.81)):
        box("Porch step",(3.22,y,z),(2.72,.17,.46),ENDGRAIN,.026)
    for z in (-2.78,-1.78,-.78,.22,1.22,2.22,3.02):
        box("Lookout rail post",(4.64,1.25,z),(.123,.94,.13),STEEL)
    for y in (1.13,1.61):
        beam("Lookout side guard",(4.64,y,-2.89),(4.64,y,3.13),.083,.11,CREAM)
    for x in (2.12,4.49):
        beam("Lookout canopy timber",(x,.78,2.83),(x,3.58,2.65),.21,.26,WOOD)
        beam("Lookout canopy timber",(x,.78,-2.46),(x,3.53,-2.40),.21,.26,WOOD)
    extrude("Timber gable backing",[(-4.54,3.01,-2.544),(-2.20,4.88,-2.544),
            (2.06,3.04,-2.544)],(0,0,5.46),ENDGRAIN)
    path=[(-5.04,3.06),(-2.20,5.08),(2.69,3.25)]
    roof(path,-3.19,3.11,"6f5147",CREAM,profile=.22)
    roof([(1.83,3.69),(4.86,3.22)],-3.24,3.33,"5d6466",ENDGRAIN)
    box("Chimney masonry",(-3.17,4.35,1.83),(.68,1.52,.62),STONE[1],.035)
    box("Chimney cap",(-3.17,5.105,1.83),(.87,.15,.84),INK,.045)
    box("Refuge plaque backing",(-1.67,3.20,-2.641),(3.89,.44,.10),INK,.026)
    sign("RIDGE REFUGE",-1.67,3.20,-2.705,.397,3.33)
    # A standalone, readable low plaque on the porch edge.
    for x in (2.64,4.18):
        box("View-point guide leg",(x,1.33,-2.63),(.092,1.40,.11),STEEL)
    box("View-point enamel",(3.41,1.84,-2.7),(1.97,.45,.115),STEEL,.035)
    sign("LOOKOUT",3.41,1.84,-2.767,.27,1.68)


def trail_span():
    module("AlpineTrailSpan")
    for side in (-1,1):
        x=14.37*side
        box("Raked stone foundation",(x,.38,0),(1.97,.76,2.94),STONE[1],.14)
        box("Graphite steel upright",(x,4.03,0),(1.27,7.53,1.26),INK,.10)
        beam("Outboard valley brace",(side*15.25,.51,.73),(side*14.64,5.37,.74),.22,.25,STEEL)
        for z,rear in ((-.698,True),(.698,False)):
            box("Crimson pier ID",(x,3.50,z),(.83,2.83,.11),RED,.037)
            sign("SA",x,4.28,z+(-.068 if rear else .068),.44,.78,rear=rear)
            sign("01",x,2.73,z+(-.068 if rear else .068),.38,.67,rear=rear)
    box("Lower box chord",(0,7.92,0),(29.98,.49,1.67),INK,.106)
    box("Upper box chord",(0,9.03,0),(29.42,.38,1.53),STEEL,.103)
    for i in range(14):
        x=-14.24+i*2.15
        for z in (-.63,.63):
            beam("Open truss web",(x,8.11,z),(x+1.068,8.87,z),.119,.10,ZINC)
            beam("Open truss web",(x+1.068,8.87,z),(x+2.10,8.11,z),.119,.10,ZINC)
    for z,rear in ((-.79,True),(.79,False)):
        d=-1 if rear else 1
        box("Bridge livery sign",(0,8.51,z),(14.36,1.22,.23),INK,.054)
        box("Crimson wayfinding rule",(0,8.06,z+.129*d),(13.73,.102,.06),RED)
        sign("SIERRA ALTA",0,8.68,z+.139*d,.86,10.88,rear=rear)
        sign("A L P I N E   C I R C U I T",0,8.245,z+.139*d,.251,7.94,rear=rear)
    for x in (-9.8,-5.7,5.7,9.8):
        box("Shielded pale downlight",(x,7.619,0),(1.28,.074,.30),CREAM,.02)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Sierra Alta / opaque mineral, timber and coated steel")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.79
    vc=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name="Finish"
    kit.paint.node_tree.links.new(vc.outputs["Color"],shader.inputs["Base Color"])
    font_file=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    race_house()
    shelter()
    retreat()
    trail_span()
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for col in bpy.context.scene.collection.children:
        objects=list(col.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=col.name
        bpy.context.scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        print(col.name,len(ob.data.loop_triangles),"triangles",flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE")


if __name__=="__main__":
    main()
