"""New five-district architecture for APEX Park (Blender; coordinates x/y/z
are along the facade / up / into the site; the track is in front at -z)."""
from pathlib import Path
import sys
import bpy

sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, module
from apex_park_full_lap_arrival import prism, facade_label as sign

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/apex-park/apex-park-circuit-architecture.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/apex-park-circuit-architecture.glb"
DARK="25333A"
LIME="D2CBB6"
GRAY="81867D"
GLASS=["345762","54777B","678786","456972"]
RUST="AB5342"
GOLD="C8934D"

def strip(name,points,z0,z1,tone,depth=.23):
    for (x,y),(xx,yy) in zip(points,points[1:]):
        prism(name,[(x,y,z0),(xx,yy,z0),(xx,yy-depth,z0),(x,y-depth,z0)],(0,0,z1-z0),tone)

def sill(x1,x2,y,z,tone=GRAY):
    box("Projecting sill",((x1+x2)/2,y,z),(x2-x1,.12,.19),tone)

def glazing(x,y,z,w,h,panes,frame=DARK):
    box("Recess beyond opaque glazing",(x,y,z+.08),(w+.14,h+.16,.23),frame)
    for i in range(panes):
        px=x-w*.5+(i+.5)*w/panes
        step=w/panes-.073
        box("Glazed bay", (px, y, z-.06), (step, h, .07), GLASS[i%4], .012)
        box("Clerestory glass insert", (px, y+h*.32, z-.103), (step-.052, h*.24, .017), GLASS[(i+2)%4], .005)
        box("Insulated horizontal glazing mullion", (px, y+h*.185, z-.119),
            (step+.028, .047, .04), "26363C", .006)
        box("Lower window pressure cap", (px, y-h*.455, z-.122),
            (step*.87, .036, .037), "7B8A89", .005)
        if i < panes-1:
            edge = px+w/(2*panes)
            box("Metal channel between bays", (edge, y, z-.113), (.066, h+.066, .070),
                frame, .009)
    sill(x-w*.5-.13,x+w*.5+.13,y-h*.51,z-.13,frame)

def slab(width=12.4,depth=7.6):
    box("Cast terrace slab",(0,-.24,.15),(width,.75,depth),"858478",.06)

def columns(xs,low,top,z,style=DARK):
    for i,x in enumerate(xs):
        box("Pedestal",(x,low+.09,z),(.46,.20,.43),GRAY,.012)
        beam("Tapered facade support",(x,low+.18,z),(x+.16*(-1)**i,top,z+.10),.22,.21,style)

def rib_roof(points,front,back,skin,fascia,count=7):
    strip("Standing seam canopy",points,front,back,skin)
    strip("Canopy fascia ribbon",[(x,y-.03) for x,y in points],front-.045,front+.10,fascia,.39)
    for i in range(count):
        z=front+.42+i*(back-front-.84)/max(1,count-1)
        for (x,y),(xx,yy) in zip(points,points[1:]):
            beam("Expressed canopy rib",(x,y-.22,z),(xx,yy-.22,z),.14,.12,DARK)

def arena():
    module("ArenaMediaCenter")
    slab()
    box("Media lobby masonry",(.02,1.58,.65),(10.55,2.77,5.25),"697068",.09)
    glazing(.10,1.65,-2.03,9.60,1.93,7)
    box("Media mezzanine belt",(-.15,3.09,-.04),(11.22,.38,6.03),RUST,.04)
    box("Broadcast core",(-.11,4.52,1.50),(10.14,2.50,3.58),DARK,.067)
    glazing(-.22,4.65,-.42,9.97,1.94,8)
    for i in range(9):
        x=-5.16+i*1.25
        beam("Sun visor brackets",(x,4.93,-.61),(x,5.38,-2.94),.11,.105,DARK)
    rib_roof([(-6.19,5.61),(-3.04,6.13),(2.63,6.29),(6.16,5.54)],-3.54,3.54,"777C79",LIME)
    sign("MOTERRAIN  /  MEDIA",-.02,3.11,-3.14,.28,7.8,LIME)

def ranger():
    module("WoodlandRangerStation")
    slab(11.9,7.1)
    box("Rough stone rear core",(.6,1.80,1.29),(9.5,3.26,4.18),"7D7970",.078)
    box("Timber classroom wing",(-3.94,1.59,.18),(3.16,2.85,4.24),"795D47",.055)
    glazing(.72,1.83,-.90,7.63,2.27,5)
    columns([-5.25,-2.58,2.73,5.23],.15,3.07,-2.62,"654B3D")
    rib_roof([(-6.14,3.56),(-1.60,5.63),(2.64,4.70),(5.93,3.30)],-3.55,3.58,"435653","AD8059")
    for x in [-5.20,-4.78,-4.36,-3.95,-3.53,-3.10]:
        box("Cedar vertical battens",(x,1.65,-2.02),(.12,2.5,.10),"947556")
    sign("WOODLAND  /  STATION",1.82,2.92,-1.06,.21,5.57,LIME)

def gallery():
    module("RidgeViewingGallery")
    slab(12.25,7.3)
    box("Stone anchor and stair",(-2.87,.64,.59),(5.22,1.15,5.67),"777E79",.12)
    box("Cantilever box",(.57,1.25,-.53),(10.65,.42,5.49),LIME,.06)
    glazing(.68,2.66,-1.06,9.92,2.35,8)
    box("Gallery rear support",(.40,2.38,1.57),(9.92,2.68,2.96),"5A6664",.06)
    for x in (-5.58,-3.02,0,3.02,5.58):
        beam("Trapezoid steel frame",(x,1.40,-2.69),(x*.95,4.20,-1.87),.14,.15,DARK)
    rib_roof([(-5.95,4.46),(-1.75,4.74),(2.24,4.96),(6.19,5.54)],-3.15,3.55,"718483","CBD1BE",5)
    sign("RIDGE  /  03",.78,1.27,-3.31,.28,5.4,DARK)

def control():
    module("ChicaneRaceControl")
    slab(11.48,7.35)
    box("Cast race control stem",(-2.25,2.34,.53),(5.36,4.33,4.74),"737C78",.12)
    glazing(-2.30,1.64,-1.96,4.86,1.87,4)
    box("Offset control room",(.17,4.61,.39),(9.62,2.28,5.73),DARK,.035)
    glazing(.13,4.65,-2.52,9.20,1.94,7)
    rib_roof([(-5.81,5.93),(-.78,6.47),(5.81,6.09)],-3.41,3.56,"737F7E",RUST,5)
    for x in (-4.65,-2.9,2.74,4.4):
        beam("Visible diagonal braces",(x*.73,2.28,-1.89),(x,3.53,-2.19),.14,.14,DARK)
    sign("RACE CONTROL  /  04",.10,3.48,-2.69,.28,8.0,LIME)

def crossing():
    module("WoodlandBridgeApproach")
    slab(11.2,6.85)
    box("Fieldstone shelter wall",(0,1.40,1.14),(9.25,2.79,3.44),"787A6E",.06)
    glazing(.45,1.67,-.68,7.45,1.75,5)
    columns([-4.93,-2.41,2.40,4.95],.14,2.82,-2.65,"614D3E")
    rib_roof([(-5.67,3.18),(-2.34,4.72),(1.60,4.56),(5.64,3.29)],-3.32,3.43,"4B5C53","AD8454",5)
    sign("CROSSING  /  05",.37,2.91,-.76,.26,6.8,LIME)

def finish():
    module("FinishServicePavilion")
    slab()
    box("Pavilion service core",(.24,1.53,1.26),(10.84,2.98,3.52),"697879",.08)
    glazing(.19,1.75,-.53,10.22,2.03,6)
    columns([-5.65,-2.82,.15,3.02,5.65],.15,3.07,-2.87,DARK)
    rib_roof([(-6.27,3.47),(-3.42,4.16),(.54,4.98),(3.30,4.30),(6.27,3.59)],-3.60,3.62,"7A8380",LIME)
    strip("Lower contrasting steel fascia",[(-6.1,3.38),(-3.41,3.80),(.54,4.52),(3.30,3.92),(6.1,3.53)],-3.50,-3.33,RUST,.19)
    sign("RETURN  /  PADDOCK",.19,2.96,-.73,.26,8.1,LIME)

def marshal():
    module("MarshalPost")
    slab(4.4,3.8)
    for x in (-1.6,1.6):
        for z in (-1.22,1.2):
            beam("Angled marshal tower leg",(x,.13,z),(x*.89,1.68,z*.85),.16,.16,DARK)
    box("Marshal room floor",(0,1.73,0),(3.8,.26,3.02),GRAY)
    box("Insulated marshal room",(0,2.52,.17),(3.49,1.66,2.65),DARK,.055)
    glazing(.02,2.86,-1.16,3.34,.80,3)
    rib_roof([(-2.01,3.51),(.38,3.98),(2.03,3.70)],-1.62,1.68,"657778",RUST,2)
    sign("MARSHAL",0,2.17,-1.22,.23,2.75,LIME)

def sector_board():
    module("SectorBoard")
    for x in (-2.77,2.77):
        beam("Splayed sign upright",(x,.06,.36),(x*.94,2.08,.005),.16,.17,GRAY)
    box("Rounded slate sign plate",(0,1.62,0),(6.64,1.67,.20),DARK,.055)
    box("Copper lower spine",(0,.81,-.105),(6.27,.13,.08),RUST,.02)
    box("Raised circuit stamp area",(2.29,1.61,-.12),(1.13,1.24,.08),"4a645e",.03)
    sign("MOTERRAIN PARK",-0.65,1.80,-.13,.54,4.35,LIME)
    sign("CIRCUIT",-0.66,1.27,-.13,.25,3.52,"A0B1A2")
    sign("AP",2.32,1.61,-.177,.43,.80,LIME)

def brace():
    module("FenceBracket")
    box("Baseplate",(0,.07,0),(.32,.14,.35),"666A62",.02)
    box("Thin galvanised splice",(0,.57,0),(.11,1.0,.13),GRAY)
    beam("Backstay",(.015,.07,.63),(0,1.48,0),.075,.082,"ACB2A7")
    box("Folded splice collar",(0,.72,-.04),(.195,.08,.19),DARK)
    box("Warm marker",(0,.35,-.091),(.08,.18,.06),GOLD,.01)

bpy.ops.wm.read_factory_settings(use_empty=True)
kit.paint=bpy.data.materials.new("Park Architecture • opaque painted metal, stone and timber")
kit.paint.use_nodes=True
bsdf=kit.paint.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value=.79
attr=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name="Finish"
kit.paint.node_tree.links.new(attr.outputs["Color"],bsdf.inputs["Base Color"])
file=Path("C:/Windows/Fonts/arialbd.ttf")
kit.font=bpy.data.fonts.load(str(file)) if file.exists() else bpy.data.fonts["Bfont"]
for build in (arena,ranger,gallery,control,crossing,finish,marshal,sector_board,brace):
    build()
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
for group in scene.collection.children:
    obs=list(group.objects)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in obs: obj.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]
    bpy.ops.object.join()
    ob=bpy.context.object
    ob.name=group.name
    scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    ob.data.calc_loop_triangles()
    assert len(ob.data.loop_triangles)<5800
    print(ob.name,len(ob.data.loop_triangles))
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_animations=False)
