"""Five authored district furnishings and two hero trees for the unified Park pass.
blender -b --python tools/godot-assets/apex_park_full_lap_details.py
The editable library is laid out in two rows; game pivots are at grade.
"""
from pathlib import Path
import math
import random
import sys
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, module, chevron

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/apex-park/apex-park-full-lap-details.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/apex-park-full-lap-details.glb"
INK="263440"
RAIL="75888d"
RED="a92736"
LIME="b8b381"
WHITE="e6e5d9"
WOOD="77634c"
STONE="74786a"

def plate(name,x,y,z,width,height,number,title):
    box(name,(x,y,z),(width,height,.24),INK,.06)
    box("Recessed sign enamel",(x,y,z-.139),(width-.23,height-.27,.045),"424f52",.026)
    box("Track red face",(x+width*.395,y,z-.186),(width*.16,height*.63,.080),RED,.023)
    label(number,x+width*.39,y,z-.232,height*.49,width*.14,WHITE,rear=True)
    label(title,x-width*.10,y,z-.167,height*.37,width*.67,WHITE,rear=True)

def pit_display():
    module("ArenaTimingDisplay")
    box("Timing slab foundation",(0,-.17,0),(7.7,.76,3.8),"8e8f82",.10)
    for x in (-2.72,2.72):
        box("Black steel foot",(x,.38,.50),(.83,.74,.91),STONE,.07)
        beam("Display primary mast",(x,.60,.48),(x*.95,5.08,.32),.25,.32,INK)
        beam("Diagonal rear brace",(x,.72,1.44),(x*.94,4.52,.40),.15,.22,RAIL)
    box("Scoreboard deep insulated rear",(0,4.21,.23),(6.16,2.45,.68),INK,.12)
    box("Scoreboard tucked display face",(0,4.24,-.163),(5.85,2.10,.09),"35465c",.03)
    for i in range(5):
        h=3.63+i*.27
        box("Telemetry layout engraved rule",(0,h,-.224),(5.48,.027,.035),"627682")
    box("Scarlet timing fascia",(0,5.42,-.11),(6.38,.22,.71),RED,.056)
    label("APEX  /  CIRCUIT TIMING",0,4.77,-.227,.38,5.07,WHITE,rear=True)
    label("GRAND PRIX",.12,3.82,-.227,.36,4.95,"b8c2c2",rear=True)
    for x in (-2.42,2.42):
        chevron(x-.24,4.34,-.229,.20,.64,RED,rear=True)
    box("Service deck",(0,2.86,.50),(6.47,.16,1.27),"646f68",.035)
    for x in (-2.96,2.96):
        box("Service cage return",(x,3.48,.93),(.077,1.12,.10),RAIL,.015)

def woodland_board():
    module("WoodlandTrailBoard")
    for x in (-2.26,2.20):
        box("Textured sandstone foundation",(x,.13,.2),(.70,.65,.82),STONE,.072)
        beam("Oak post",(x,.15,.25),(x+.11,3.42,.25),.25,.24,WOOD)
        beam("Bent timber diagonal", (x,1.82,.20),(x*.60,2.75,.22),.15,.16,"907251")
    plate("Ranger diagram",0,2.11,-.06,4.63,.93,"02","WOODLAND TRAIL")
    box("Recessed trail illustration",(0,1.38,.038),(3.38,.51,.069),"526257",.02)
    for i in range(6):
        x=-1.35+i*.47
        beam("Painted topographic trace",(x,1.31+math.sin(i*1.1)*.071,-.011),(x+.48,1.37+math.sin((i+1)*1.1)*.070,-.011),.033,.025,LIME)
    for a in range(11):
        x=-2.72+a*.52
        # A true shallow shingle ridge: two pitched planes with exposed edges.
        beam("Front staggered cedar roof lath",(x,3.13,-.88),(x,3.63,.29),.48,.068,["534d42","686553","5d5c4d"][a%3])
        beam("Rear staggered cedar roof lath",(x,3.63,.29),(x,3.15,1.36),.48,.068,["5e5c4e","6c6756","535648"][a%3])
    box("Ridge trim",(0,3.65,.29),(6.05,.095,.17),"494941",.013)

def panorama_rail():
    module("PanoramaObservationDeck")
    box("Inset observation platform",(0,-.12,.3),(9.70,.69,4.85),"797d78",.12)
    for i in range(13):
        x=-4.53+i*.76
        box("Granite deck cold joint",(x,.237,.17),(.024,.012,4.34),"5d6563")
    points=[(-4.65,.85,.85),(-3.48,.85,1.93),(-1.64,.85,2.22),(1.60,.85,2.24),(3.46,.85,1.95),(4.65,.85,.86)]
    for p in points:
        beam("Curved vista railing stanchion",(p[0],.24,p[2]),(p[0],1.29,p[2]),.11,.11,INK)
    for a,b in zip(points,points[1:]):
        beam("Curved vista top rail",(a[0],1.27,a[2]),(b[0],1.27,b[2]),.093,.12,RAIL)
        beam("Curved vista mid rail",a,b,.077,.077,"627575")
    for x in (-3.17,3.11):
        beam("Viewing scope pedestal",(x,.23,-.52),(x,1.66,-.52),.168,.171,INK)
        beam("Tilted individual spotter",(x,1.60,-.81),(x,1.96,.14),.32,.37,"667b81")
        box("Highland viewfinder glass",(x,1.93,.176),(.18,.22,.04),"74949d",.012)
    plate("Vista identity",0,1.14,-1.47,2.96,.73,"03","RIDGE VIEW")

def technical_board():
    module("TechnicalCameraDeck")
    box("Textured concrete service base",(0,-.15,.25),(5.95,.68,4.15),"888477",.072)
    box("Armoured camera works",(0,1.28,.61),(5.38,1.90,2.99),"565f62",.06)
    for x in (-2.05,-.65,.74,2.08):
        box("Exposed rib on door protection bank",(x,1.29,-.92),(.12,1.66,.15),"899489",.026)
    box("Darkened closed housings",(0,1.41,-.98),(4.34,.83,.09),INK,.037)
    for x in (-1.71,0,1.71):
        box("Hinged shutter grille",(x,1.39,-1.03),(1.27,.56,.11),"727d75",.031)
    box("Upper operator deck",(.32,2.32,.68),(4.91,.37,3.10),"434e50",.06)
    for x in (-1.89,.02,2.2):
        for z in (-.77,2.08):
            box("Safety rail support",(x,2.86,z),(.105,.95,.11),RAIL,.017)
    for z in (-.77,2.08):
        for h in (2.83,3.34):
            beam("Operator rail",(-1.93,h,z),(2.24,h,z),.094,.10,RAIL)
    beam("Camera base tripod",(.55,2.45,.55),(-.27,3.43,.57),.138,.153,INK)
    beam("Camera base tripod brace",(-.98,2.45,.48),(-.27,3.43,.57),.127,.138,INK)
    beam("Camera middle tripod brace",(-.27,2.45,1.34),(-.27,3.43,.57),.127,.138,INK)
    box("Track image camera",(-.28,3.63,.31),(.65,.54,1.01),"34434a",.048)
    box("Camera shade",(-.29,3.91,.03),(.78,.15,.98),"738582",.035)
    box("Camera front lens",(-.28,3.63,-.212),(.32,.33,.13),"5a7b86",.019)
    plate("Technical deck sign",-.02,.71,-1.13,3.25,.59,"04","RACE CONTROL")

def return_stone():
    module("ReturnFinishMonument")
    box("Ribbed monumental foundation",(0,-.14,0),(6.85,.89,3.91),"6d746a",.10)
    for i in range(7):
        x=(i-3)*.65
        h=3.11+1.93*i/6
        beam("Leaning dark aluminium blades",(x,0.22,.15),(x+.89,h,.66),.29,.40,INK if i%2 else "575e63")
        beam("Visible APEX red edge",(x,.35,-.061),(x+.89,h-.34,.442),.071,.078,RED if i>=4 else "92958a")
    plate("Finish district identification",-.05,1.34,-.93,4.16,.83,"05","FINAL APPROACH")
    for x in (-2.1,2.19):
        box("Recessed reflector plinth",(x,.58,-1.11),(.53,.20,.28),"bbaa7f",.031)

def crown(name,p,w,h,d,yaw,tones):
    # Seven unequal branching tips form a solid shaded crown, not cones or cards.
    rng=random.Random(name)
    ring=[]
    for i in range(7):
        a=math.tau*i/7+yaw
        ring.append((p[0]+math.cos(a)*w*rng.uniform(.8,1.12),
                     p[1]+h*rng.uniform(-.28,.24),
                     p[2]+math.sin(a)*d*rng.uniform(.82,1.13)))
    v=ring+[(p[0]-.12*w,p[1]+h*.61,p[2]+.16*d),(p[0]+.23*w,p[1]-h*.55,p[2]-.10*d)]
    for i in range(7):
        j=(i+1)%7
        solid(name+" branch-light",v,[(i,7,j)],tones[i%len(tones)])
        solid(name+" branch-shadow",v,[(i,j,8)],tones[(i+2)%len(tones)])

def woodland_fir():
    module("WoodlandOldFir")
    for a,b,t in [((0,-.33,0),(.07,5.0,.07),.74),((.07,5,.07),(-.20,11.3,.28),.41),((-.20,11.3,.28),(-.38,16.3,.38),.22)]:
        beam("Split old growth trunk",a,b,t,t*.86,"594743")
    p=("314738","415742","526746","66795a")
    rng=random.Random(6324)
    for tier in range(12):
        h=3.14+tier*.97
        n=5 if tier<7 else 4
        reach=3.93*(1-tier/13)**.85
        for i in range(n):
            angle=math.tau*i/n+tier*.57
            x=math.cos(angle)*reach;z=math.sin(angle)*reach
            k=rng.uniform(.81,1.12)
            beam("Radial taper branch",(0,h+.25,.07),(x*k,h-.61,z*k),.105,.121,"6b5b4b")
            crown("Fir needle flare %d %d"%(tier,i),(x*.73,h+(.12 if i%2 else -.15),z*.73),.87*reach,.65+reach*.22,.46*reach,angle,p)
    crown("Drooping fir leader",(-.38,15.58,.40),.74,2.16,.62,.80,p)

def ridge_pine():
    module("RidgeWindPine")
    beam("Bent old grey pine bole",(0,-.23,0),(.31,5.05,.11),.68,.64,"776755")
    beam("North-grown double limb",(.31,5.05,.11),(-.90,11.8,.35),.39,.33,"8a7863")
    beam("Fork with swept leader",(-.16,6.31,-.11),(1.84,11.56,-.63),.28,.27,"867861")
    colours=("395449","4c6455","63786c","758c78")
    for i,(x,y,z,w) in enumerate([(0,3.5,0,2.13),(-1.06,4.7,.71,2.07),(1.43,5.88,1.03,1.92),(-1.95,6.29,-.94,1.95),(2.44,7.44,-.54,1.87),(-2.01,8.48,.85,2.37),(-1.33,9.45,-1.11,2.15),(.47,9.66,1.08,1.93),(2.28,10.31,-1.24,2.05),(-.87,11.78,.34,1.91),(-.46,12.41,-.50,1.48)]):
        beam("Directional reach",(.0,y-.74,-.08),(x*.98,y,z),.106,.102,"887963")
        crown("Wind-pine needle umbrella %d"%i,(x,y,z),w,1.56,w*.77,.39*i,colours)
        crown("Wind-pine outer spray %d"%i,(x*.8+.68,y+.44,z*.89+.24),w*.61,.77,w*.5,.31*i,colours)

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system="METRIC"
    kit.paint=bpy.data.materials.new("APEX / authored district details")
    kit.paint.use_nodes=True
    nd=kit.paint.node_tree.nodes
    base=nd.get("Principled BSDF")
    base.inputs["Roughness"].default_value=.84
    attr=nd.new("ShaderNodeVertexColor")
    attr.layer_name="Finish"
    kit.paint.node_tree.links.new(attr.outputs["Color"],base.inputs["Base Color"])
    f=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(f)) if f.exists() else bpy.data.fonts.get("Bfont")
    for author in (pit_display,woodland_board,panorama_rail,technical_board,return_stone,woodland_fir,ridge_pine):
        author()
    collections=list(bpy.context.scene.collection.children)
    for i, coll in enumerate(collections):
        for o in coll.objects:
            o.location.x += (i%4)*15
            o.location.y -= (i//4)*14
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
    for i, coll in enumerate(collections):
        bpy.ops.object.select_all(action="DESELECT")
        parts=list(coll.objects)
        for obj in parts:
            obj.location.x -= (i%4)*15
            obj.location.y += (i//4)*14
            obj.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        if len(parts)>1: bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=coll.name
        bpy.context.scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        print(ob.name,len(ob.data.loop_triangles),"triangles")
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)

if __name__=="__main__":
    main()
