"""Two APEX Park landscape destinations; Godot metres, -Z is the road side.

Run: blender -b --python tools/godot-assets/apex_park_full_lap_landscape.py
The editable source keeps architectural parts separately. One vertex-painted
opaque mesh per destination is exported at its independently usable grade pivot.
"""
from pathlib import Path
import math
import random
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import module, box, beam, solid, label

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/tracks/apex-park/apex-park-full-lap-landscape.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-full-lap-landscape.glb"

INK = "283339"
STEEL = "455257"
STONE = "7D8173"
CEMENT = "B0ADA1"
LIMESTONE = "CBC8B8"
CEDAR = "8A5E40"
HONEY = "B27D51"
GLASS = "365760"
LIGHT_GLASS = "6E9096"
BIRCH = "DDD2B7"
WHITE = "F0EEE0"
TEAL = "3E877E"
GOLD = "D7A764"

def roof(name, corners, underside, color):
    # Ordered in X/Z around the roof starting at front-left.
    bottom = [(x,y-underside,z) for x,y,z in corners]
    faces = [(3,2,1,0), (4,5,6,7), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7)]
    vertices = corners + bottom
    return solid(name, vertices, faces, color)

def gable(name, x, span, z, depth, ridge, eave, color):
    a=x-span/2
    b=x+span/2
    f=z-depth/2
    r=z+depth/2
    for edge in [a,b]:
        roof(name, [(a if edge==a else x, eave if edge==a else ridge, f),
                    (x if edge==a else b, ridge if edge==a else eave, f),
                    (x if edge==a else b, ridge if edge==a else eave, r),
                    (a if edge==a else x, eave if edge==a else ridge, r)], .18, color)
    solid("Crafted front gable", [(a,eave-.15,f+.13),(x,ridge-.13,f+.13),
                                   (b,eave-.15,f+.13)], [(2,1,0)], HONEY)
    solid("Rear gable", [(a,eave-.15,r-.13),(x,ridge-.13,r-.13),
                          (b,eave-.15,r-.13)], [(0,1,2)], CEDAR)

def masonry(x0, x1, z, y0, courses, seed, height):
    rng = random.Random(seed)
    palette = ("5D6661","737C70","9D9B88","8D8E81","737770","A8A392")
    for row in range(courses):
        x=x0
        y=y0+height*(row+.5)
        while x<x1-.04:
            length=min(x1-x,rng.uniform(.31,.91))
            if x+length>x1-.12: length=x1-x
            box("Individual split stone face",(x+.5*length,y,z),(max(.02,length-.027),height-.021,rng.uniform(.07,.17)),
                rng.choice(palette), .014)
            x+=length

def plank_wall(start,end,y0,levels,z):
    for i in range(levels):
        box("Staggered cedar lap siding", ((start+end)/2,y0+i*.26,z),
            (end-start,.24,.082), (CEDAR,HONEY,"805536","976B4B","946748")[i%5])

def window(x, y, z, width, height):
    box("Window jamb recess",(x,y,z+.035),(width+.19,height+.17,.115),INK,.023)
    box("Cool grey reflected glazing",(x,y,z-.035),(width,height,.088),GLASS)
    box("Light on upper glass",(x,y+height*.27,z-.082),(width*.94,height*.26,.012),LIGHT_GLASS)
    for dx in [-width*.17,width*.17]:
        box("Narrow vertical timber glazing bar",(x+dx,y,z-.09),(.046,height+.03,.037),BIRCH)
    box("Oak sill",(x,y-height*.52,z-.10),(width+.19,.069,.17),HONEY,.01)

def bench(x,y,z,length):
    box("Oiled timber seat",(x,y+.43,z),(length,.085,.38),HONEY,.02)
    box("Separate timber back",(x,y+.75,z+.19),(length,.15,.058),CEDAR)
    for dx in [-length*.36,length*.36]:
        box("Bench seat carrier",(x+dx,y+.22,z),(.11,.38,.29),INK)
        box("Bench back post",(x+dx,y+.59,z+.20),(.065,.48,.07),INK)

def station():
    module("WoodlandRangerStation")
    box("Continuous battered foundation",(0,-.44,.36),(11.95,1.30,7.28),STONE,.10)
    box("Forest path facing porch bed",(-.15,.12,-2.61),(12.32,.26,2.50),CEMENT,.08)
    box("Sheltered cedar building",(-.22,1.65,.91),(10.08,3.10,4.90),"755942",.05)
    box("Smaller stone service bay",(4.84,1.48,.93),(2.43,2.91,4.86),STONE,.055)
    masonry(-5.65,5.75,-1.62,.25,3,62,.21)
    plank_wall(-5.22,3.39,.99,9,-1.579)
    plank_wall(3.60,6.03,1.0,8,-1.53)
    for x,w in [(-4.00,1.48),(-1.95,1.56),(1.72,2.05),(4.86,1.18)]:
        window(x,1.92,-1.64,w,1.23)
    box("Ranger station door",(-.28,1.37,-1.64),(1.10,2.17,.145),INK,.035)
    box("Tall amber entrance panel",(-.28,1.77,-1.727),(.61,1.08,.042),GOLD,.027)
    box("Threshold",(-.28,.25,-1.80),(1.36,.18,.40),LIMESTONE,.03)
    gable("Standing seam canopy shell",(-1.18),8.36,.03,6.54,5.63,2.94,"414C48")
    roof("Tapered lower service wing",[(2.40,3.77,-2.26),(6.37,3.46,-2.26),
                                       (6.29,3.07,3.95),(2.55,3.42,3.95)],.20,INK)
    for j in range(12):
        z=-3.08+j*.56
        beam("Hand-folded near roof seam",(-5.33,2.97,z),(-1.18,5.666,z),.040,.048,"535E54")
        beam("Hand-folded far roof seam",(-1.18,5.666,z),(3,2.97,z),.040,.048,"535E54")
    for x in [-4.91,2.53]:
        box("Deep timber arcade post",(x,1.62,-2.99),(.26,2.72,.29),CEDAR,.026)
        box("Rough stone porch post footing",(x,.38,-2.99),(.40,.39,.45),STONE,.034)
        beam("Knee brace", (x,2.21,-2.99),(x+(.51 if x<0 else -.51),3.12,-2.99),.13,.15,HONEY)
    beam("Gable A left",(-5.33,2.96,-3.265),(-1.18,5.63,-3.265),.15,.17,HONEY)
    beam("Gable A right",(-1.18,5.63,-3.265),(3,2.96,-3.265),.15,.17,HONEY)
    beam("Gable king post",(-1.18,3.01,-3.253),(-1.18,5.39,-3.253),.12,.15,CEDAR)
    box("Broad timber sign plate",(-1.18,3.55,-3.32),(5.01,.70,.14),INK,.045)
    label("RANGER STATION",-1.18,3.55,-3.40,.43,4.55,WHITE,rear=True)
    box("Red brown chimney with stone collar",(4.90,3.12,2.11),(.92,3.22,.81),"7A6253",.08)
    box("Tapered chimney cowl",(4.90,4.76,2.11),(1.08,.18,.92),INK,.03)
    bench(4.62,.27,-2.70,2.28)
    for x in [-5.47,3.16]:
        box("Copper porch light case",(x,2.66,-1.82),(.17,.33,.18),INK,.024)
        box("Warm protected glazing",(x,2.64,-1.921),(.115,.17,.036),GOLD,.015)
    for j in range(3):
        box("Wide forecourt stone steps",(-.17,.034+j*.065,-4.21+j*.28),
            (4.80,.13,.47),("9B9786","A39D8D",LIMESTONE)[j],.023)

def gallery():
    module("RidgeViewingGallery")
    box("Deep landside gallery bed",(0,-.44,.33),(11.31,1.26,6.71),STONE,.10)
    slab=[(-5.32,.65,-3.13),(4.57,.65,-4.27),(6.31,.65,-2.03),(5.87,.65,3.82),(-5.91,.65,3.49)]
    n=len(slab)
    vertices=slab+[(x*.965,.29,z*.969) for x,_,z in slab]
    faces=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    solid("Faceted projecting viewpoint terrace",vertices,faces,LIMESTONE)
    masonry(-4.93,4.23,-3.06,-.67,4,95,.29)
    for x1,x2 in [(-4.8,-1.0),(-.54,3.20)]:
        box("Panoramic glazing member frame",((x1+x2)/2,1.82,.19),(x2-x1,2.19,.25),STEEL,.03)
        for i in range(4):
            w=(x2-x1)/4
            x=x1+(i+.5)*w
            box("Glacier blue reflected glazing",(x,1.82,.035),(w-.11,1.97,.086),GLASS)
            box("High elevation glazing reflection",(x,2.28,-.022),(w-.15,.72,.035),
                (LIGHT_GLASS,"627F88","7C9B9D","5D7D83")[i])
    box("Pale concrete service core",(-.77,1.93,2.58),(8.64,2.55,2.14),CEMENT,.04)
    box("Asymmetric wood screening wall",(3.65,1.94,1.89),(1.12,2.52,3.44),STEEL,.035)
    for i in range(10):
        box("East wall shading fin",(4.24,1.99,.37+i*.34),(.18,2.58,.075),CEDAR if i%2 else HONEY)
    roof_corners=[(-5.87,3.16,-2.32),(5.96,4.98,-3.37),(5.42,3.95,3.79),(-5.34,2.90,3.42)]
    roof("Ridge lookout asymmetrical wing",roof_corners,.26,STEEL)
    # Amber soffit reveals the lightweight roof above the glass and stays
    # recognisable against both sky and darker trees in fast camera pans.
    for j in range(23):
        t=(j+.5)/23.0
        f=tuple(roof_corners[0][i]*(1-t)+roof_corners[1][i]*t for i in range(3))
        r=tuple(roof_corners[3][i]*(1-t)+roof_corners[2][i]*t for i in range(3))
        beam("Timber soffit linear lath", (f[0],f[1]-.265,f[2]+.16),(r[0],r[1]-.27,r[2]-.16),.10,.047,HONEY if j%2 else BIRCH)
    beam("Raised white prow fascia", roof_corners[0],roof_corners[1],.20,.18,WHITE)
    beam("Rear wing fascia", roof_corners[3],roof_corners[2],.14,.12,CEMENT)
    beam("West wing metal edge",roof_corners[0],roof_corners[3],.09,.12,INK)
    beam("East wing metal edge",roof_corners[1],roof_corners[2],.14,.12,TEAL)
    for x,y,z in [(4.92,4.54,-2.76),(2.02,4.18,-2.41),(-4.80,3.16,-1.88)]:
        beam("Slender raking terrace column",(x-.25,.68,z+.34),(x,y,z),.13,.19,INK)
    for a,b in [((-5.20,-3.07),(3.8,-4.11)),((4.8,-3.91),(6.19,-2.01)),((6.19,-2.01),(5.78,3.54))]:
        for height in [1.71,1.33,1.01]:
            beam("Gallery safety railing", (a[0],height,a[1]),(b[0],height,b[1]),
                 .052,.052, STEEL if height<1.6 else "6E7D79")
        count=math.ceil(math.dist(a,b)/1.20)
        for j in range(count+1):
            t=j/count
            x=a[0]+(b[0]-a[0])*t
            z=a[1]+(b[1]-a[1])*t
            box("Galvanized baluster",(x,1.20,z),(.075,1.06,.075),INK)
    for i in range(3):
        box("Path stairs fill railing break",(4.37,.282+i*.106,-3.83+i*.269),
            (.85,.185,.51),LIMESTONE,.022)
    box("Park wayfinding lintel",(-.65,2.78,-.083),(5.26,.45,.105),TEAL,.026)
    label("RIDGE VIEW",-.65,2.78,-.143,.36,4.35,WHITE,rear=True)
    bench(-3.45,.65,-1.53,2.10)
    bench(1.00,.65,-1.49,2.42)
    box("Bronze summit marker",(5.07,1.05,-2.79),(.62,.85,.39),"877353",.062)
    box("Dark plaque under compass medallion",(5.07,1.48,-2.79),(.58,.065,.37),INK,.025)

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Painted architecture | matte timber, stone and galvalume")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.79
    shader.inputs["Specular IOR Level"].default_value=.27
    attr=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name="Finish"
    kit.paint.node_tree.links.new(attr.outputs["Color"],shader.inputs["Base Color"])
    font_file=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    station()
    gallery()
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    # Keep both buildings independently inspectable in the source.
    for obj in bpy.data.collections["RidgeViewingGallery"].objects:
        obj.location.x+=17.5
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for obj in bpy.data.collections["RidgeViewingGallery"].objects:
        obj.location.x-=17.5
    for group in scene.collection.children:
        objects=list(group.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=group.name
        scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        points=[(v.co.x,v.co.z,-v.co.y) for v in ob.data.vertices]
        lo=tuple(round(min(p[i] for p in points),3) for i in range(3))
        hi=tuple(round(max(p[i] for p in points),3) for i in range(3))
        tri=len(ob.data.loop_triangles)
        print(f"{group.name}: {tri} triangles, bounds {lo} to {hi}",flush=True)
        assert tri<6000 and lo[0]>=-6.5 and hi[0]<=6.5 and lo[2]>=-4.5 and hi[2]<=4.5
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)

if __name__=="__main__":
    main()
