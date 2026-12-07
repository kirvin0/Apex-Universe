"""Port Aurora modular industrial skyline, in Godot local metres.
Blender --background --python tools/godot-assets/port_aurora_harbor_skyline.py
Part meshes remain editable; each GLB module joins into a shared opaque palette.
"""
from pathlib import Path
import math
import sys
import bpy

sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, module

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/port-aurora/port-aurora-harbor-skyline.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/port-aurora-harbor-skyline.glb"
INK="263339"; STEEL="526168"; DUSK="45545A"; ALLOY="7B9296"
BONE="DDD8C4"; CONC="A49F93"; PIER="777F79"; STONE="79817C"
RUST="AB563F"; AMBER="CB7947"; GINGER="DCA470"; DARK_RUST="794635"
MINT="6B9186"; NEON="BCD0BB"; GLASS="304E55"; BLUE="56747E"
SAND="B4A082"; WHITE="F7EFE0"; WARM="F0C78A"; WALK="494B47"

def radial(name,x,z,rings,color,sides=12,turn=.0):
    """Truncated round/mandrel sections; rings (y, radius)."""
    pts=[]
    for y,r in rings:
        pts.extend((x+r*math.cos(a),y,z+r*math.sin(a))
                   for a in (turn+i*math.tau/sides for i in range(sides)))
    fs=[tuple(range(sides))]
    for n in range(len(rings)-1):
        a,b=n*sides,(n+1)*sides
        fs.extend((a+i,b+i,b+(i+1)%sides,a+(i+1)%sides) for i in range(sides))
    fs.append(tuple(reversed(range((len(rings)-1)*sides,len(rings)*sides))))
    return solid(name,pts,fs,color)

def ramp(name,x0,x1,z0,z1,front,back,thick,c):
    vertices=[(x0,front,z0),(x1,front,z0),(x1,back,z1),(x0,back,z1)]
    vertices += [(x,y-thick,z) for x,y,z in vertices]
    return solid(name,vertices,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],c)

def crane():
    module("HarborRailCrane")
    for x in (-7.0,5.38):
        box("Crane foundation slab",(x,-.26,0),(3.48,.65,12.42),PIER,.13)
        for z in (-5.85,5.85):
            box("Drive bogie",(x,.55,z),(2.42,1.21,.87),INK,.12)
            box("Oxide red reinforced traverse pad",(x,1.04,z),(2.17,.54,1.12),RUST,.08)
            beam("Inboard raking portal leg",(x,1.45,z),(x+(-.74 if x>0 else .90),8.35,z*.60),.62,.75,RUST)
            beam("Knee brace",(x,2.52,z),(x,6.26,z*.60),.43,.44,DARK_RUST)
    for z in (-3.38,3.38):
        box("Laced girder under rotating platform",(-.75,8.48,z),(13.0,.95,.72),RUST,.10)
        for x in (-5.6,-2.14,1.37):
            beam("Cross bracing", (x,8.02,z),(x+2.7,7.20,z),.33,.30,DARK_RUST)
    box("Cross transfer support",(-.75,9.20,0),(13.55,.61,7.40),DUSK,.16)
    radial("Bogie slew ring",-.54,0,[(9.53,2.83),(10.53,2.45)],INK,12)
    box("Rotating engine and hoist block",(-3.13,11.50,.26),(5.10,2.10,3.65),RUST,.16)
    box("High cab facing the loading apron",(-.24,11.69,-2.0),(2.40,2.18,1.61),WALK,.13)
    for k in range(3):
        box("Cab glass porthole",(-1.04+k*.79,11.86,-2.827),(.54,1.29,.061),BLUE,.049)
    box("Cab sun hood",(-.24,12.98,-2.05),(2.49,.21,1.84),AMBER,.053)
    box("Ballast and machine housing tail",(-8.22,11.51,.21),(5.29,1.73,2.58),DARK_RUST,.10)
    for z in (-.81,.81):
        # Distinct unbalanced, telescoped luffing boom. Portal stays short; the
        # inclined chord dominates the skyline and never looks like a copy of
        # Port Aurora's existing container crane.
        xs=[-.60,3.05,7.33,11.62,15.77,20.07]
        heights=[12.15,15.70,18.19,21.14,23.89,26.24]
        spread=[2.09,2.52,2.14,1.76,1.10,.47]
        chord=[(x,y,z*((1-i*.115))) for i,(x,y) in enumerate(zip(xs,heights))]
        upper=[(x-.25,y+spread[i],zc) for i,(x,y,zc) in enumerate(chord)]
        for i in range(len(xs)-1):
            beam("Lower welded boom chord",chord[i],chord[i+1],.32,.30,DARK_RUST)
            beam("Upper oxide boom chord",upper[i],upper[i+1],.32,.30,AMBER)
            beam("Jib diagonal bay",chord[i],upper[i+1],.18,.19,RUST)
            beam("Jib vertical bay",chord[i],upper[i],.18,.19,RUST)
            if z<0:
                beam("Boom sway cross pipe",chord[i],(chord[i+1][0],chord[i+1][1],-chord[i+1][2]),.13,.14,STEEL)
        beam("Slewing mast rear stay",(-7.93,12.36,z),(-4.12,19.92,z*.39),.28,.25,RUST)
        beam("Slewing mast forward stay",(-4.12,19.92,z*.39),(.47,12.47,z),.29,.28,RUST)
        beam("Main tension cable",(-4.12,19.92,z*.39),(15.26,24.45,z*.58),.075,.075,INK)
    beam("Small hoist cable",(20.00,26.42,0),(20.00,17.1,0),.067,.067,INK)
    box("Hoist block",(20,17.17,0),(.66,1.25,.49),AMBER,.10)
    beam("End of empty load hook",(20,16.7,0),(20.31,16.36,0),.17,.15,INK)
    box("Access ladder vertical stringer",(4.93,4.52,-4.74),(.22,7.15,.20),STEEL)
    box("Second access ladder stringer",(5.55,4.52,-4.74),(.17,7.15,.20),STEEL)
    for i in range(13):
        box("Non-slip step rung",(5.24,1.38+i*.50,-4.78),(.65,.094,.13),STEEL)

def ship_to_shore():
    module("HarborShipToShore")
    for x in (-7.8,7.8):
        for z in (-5.2,5.2):
            box("Rail bogie foundation",(x,.14,z),(3.1,.38,2.4),PIER,.12)
            box("Rail wheel housing",(x,.74,z),(2.5,1.05,1.75),DUSK,.10)
            beam("Blue portal leg",(x,1.0,z),(x*.70,20.0,z*.80),.75,1.07,BLUE)
            beam("Diagonal knee support",(x,6.2,z),(x*.30,11.0,z*.87),.43,.57,BLUE)
        beam("Lateral bogie tie",(x,1.52,-5.7),(x,1.52,5.7),.90,.69,DUSK)
    for z in (-4.2,4.2):
        beam("Cross axle I beam",(-7.3,9.3,z),(7.3,9.3,z),1.0,.78,BLUE)
        beam("Creme rigid mast",(-5.47,19.7,z),(-4.05,31.0,z*.5),.64,.77,WALK)
        beam("Mast back stay",(-4.05,31.0,z*.5),(5.4,19.8,z),.34,.42,BLUE)
        for i in range(5):
            beam("Luffing boom diagonal",(i*4.29-7.5,19.28,z*.32),
                 (i*4.29-4.47,21.04,z*.32),.25,.25,AMBER)
        beam("Upper boom flange",(-12.2,21.07,z*.32),(22.9,21.07,z*.32),.45,.42,WALK)
        beam("Lower boom flange",(-12.2,19.24,z*.32),(22.9,19.24,z*.32),.37,.37,BLUE)
        beam("Raised boom cable",(-4.05,31.0,z*.5),(21.72,21.07,z*.32),.088,.093,INK)
        beam("Counterweight tie cable",(-4.05,31.0,z*.5),(-12.0,20.99,z*.32),.087,.093,INK)
    beam("Mast crest",(-4.05,31.0,-2.1),(-4.05,31.0,2.1),.43,.40,AMBER)
    box("Counterweight cassette",(-10.68,19.86,0),(3.21,1.46,3.98),BLUE,.09)
    box("Spreader motion carriage",(17.13,18.95,0),(1.72,.81,4.08),AMBER,.07)
    for z in (-1.35,1.35):
        for x in (16.71,17.58):
            beam("Spreader rope",(x,18.77,z),(x,14.24,z),.059,.063,INK)
    box("Suspended no-load spreader",(17.13,14.20,0),(2.00,.35,3.57),AMBER,.07)
    box("Glazed maintenance cab",(5.98,12.95,-4.95),(2.53,1.76,1.82),WALK,.07)
    box("Maintenance cab glass",(5.98,13.07,-5.88),(2.36,1.11,.07),GLASS,.02)


def beacon():
    module("EastBreakwaterBeacon")
    radial("Piled stone breakwater pedestal",0,0,[(-.84,4.13),(.67,4.13),(1.17,3.75)],PIER,10,.16)
    radial("Chamfered limestone tower plinth",0,0,[(1.01,2.77),(1.37,2.77),(1.62,2.43)],CONC)
    radial("Tapered lower masonry lantern tower",0,0,[(1.35,2.33),(4.20,2.15)],BONE)
    radial("Deep oxide identification ring",0,0,[(4.20,2.15),(5.24,2.08)],DARK_RUST)
    radial("Middle cream tower",0,0,[(5.24,2.08),(9.82,1.75)],BONE)
    radial("Upper oxide identification ring",0,0,[(9.82,1.75),(10.86,1.70)],RUST)
    radial("Upper tapered ash tower",0,0,[(10.86,1.70),(12.48,1.60)],BONE)
    radial("Corbelled gallery ledge",0,0,[(12.38,1.59),(12.69,2.30),(12.91,2.36)],STEEL)
    radial("Flat catwalk apron",0,0,[(12.90,2.38),(13.12,2.38)],DUSK)
    radial("Lantern lower enclosure",0,0,[(13.10,1.43),(13.49,1.43)],STEEL)
    radial("Pale glazed lantern",0,0,[(13.48,1.40),(15.11,1.40)],"8DA49C")
    for i in range(12):
        a=i*math.tau/12
        x,z=math.cos(a),math.sin(a)
        box("Pane mullion",(x*1.41,14.30,z*1.41),(.10,1.68,.105),DUSK)
        c=a+math.tau/12
        beam("Gallery handrail",(x*2.33,14.19,z*2.33),(math.cos(c)*2.33,14.19,math.sin(c)*2.33),.078,.078,STEEL)
        box("Gallery upright",(x*2.33,13.61,z*2.33),(.081,1.09,.081),STEEL)
    radial("Conical copper lantern roof",0,0,[(15.05,1.58),(15.35,1.56),(16.43,.23)],DARK_RUST)
    radial("Copper roof finial",0,0,[(16.39,.16),(16.94,.09)],AMBER,8)
    box("Blue maintenance entry",(0,2.72,-2.24),(.89,2.20,.16),BLUE,.05)
    box("Stone door lintel",(0,3.85,-2.17),(1.17,.31,.26),CONC,.07)
    for y,z in [(6.70,-2.01),(8.70,-1.89),(11.81,-1.68)]:
        box("Narrow recessed observatory slot",(.15,y,z),(.32,.68,.18),GLASS,.025)
    box("Beacon number backing",(0,6.53,-2.05),(1.44,.42,.09),STEEL,.03)
    label("E  04",0,6.53,-2.101,.29,1.11,WHITE,rear=True)

def silos():
    module("BulkTransferSilos")
    box("Long transfer slab",(0,-.31,0),(30.0,.90,11.62),CONC,.16)
    positions=[(-9.78,-.46,12.68,4.06),(-.58,.59,14.03,4.18),(8.55,.11,11.61,4.00)]
    for i,(x,z,y,r) in enumerate(positions):
        radial("Silo concrete skirt",x,z,[(.10,r*1.02),(.88,r*1.02)],PIER,16)
        radial("Folded pale galvanized storage drum",x,z,[(.88,r),(y,r)], ["A89E85","ACAC9D","9FACA6"][i],24)
        radial("Patinated domed silo cap",x,z,[(y,r*1.023),(y+.62,r*.86),(y+1.86,r*.34),(y+1.91,r*.29)],STEEL,16)
        for j in range(5):
            cy=1.27+j*((y-1.6)/4)
            radial("Ring stiffener",x,z,[(cy,r+.04),(cy+.093,r+.09),(cy+.16,r+.04)],ALLOY,20)
        for j in range(16):
            a=math.tau*j/16
            u,v=math.cos(a),math.sin(a)
            beam("Standing galvanized rib",(x+u*r,1.04,z+v*r),(x+u*r,y-.26,z+v*r),.08,.12,
                 ("84857A","9B9D90","B8BDB1")[j%3])
        box("Oxide painted silo serial plate",(x,6.43,z-r-.047),(2.18,1.84,.12),DUSK,.08)
        label(str(i+1).zfill(2),x,6.43,z-r-.112,1.14,1.81,BONE,rear=True)
        for dx in [-.27,.27]:
            box("Service ladder rail",(x+r*.34+dx,y*.51,z-r*.943),(.09,y*.91,.15),DUSK)
        for k in range(11):
            box("Service ladder rung",(x+r*.34,1+k*(y-.74)/11,z-r*.953),(.61,.07,.17),DUSK)
    beam("High continuous conveyor trestle",(-13.50,16.22,-.32),(14.43,16.22,.62),.82,.82,STEEL)
    for i in range(8):
        x=-13.21+i*3.86
        box("High conveyor skin corrugation",(x,16.61,.14),(3.68,.69,1.09),ALLOY if i%2 else DUSK,.045)
    box("Conveyor drive room",(13.30,16.91,.54),(2.28,1.98,2.38),INK,.08)
    beam("Delivery tube angled to service channel",(13.64,16.08,.35),(14.30,6.37,-2.70),.69,.61,STEEL)
    beam("Gallery front leg",(13.90,.28,-2.40),(13.90,16.0,-.02),.26,.31,DUSK)

def shed():
    module("ContainerTransferShed")
    box("Long concrete freight slab",(0,-.42,0),(38.84,1.10,13.55),PIER,.11)
    box("Enclosed freight transfer undercroft",(0,2.71,1.20),(37.31,5.18,9.28),"878D83",.09)
    box("Continuous loading bay skin",(0,2.86,-3.47),(37.31,4.81,.28),DUSK)
    for i in range(5):
        x=-14.84+i*7.42
        box("Roll-up cargo shutter",(x,2.18,-3.68),(5.48,3.73,.19),(DARK_RUST,STEEL,RUST,STEEL,DARK_RUST)[i],.055)
        for k in range(7):
            box("Horizontal shutter roll seam",(x,.73+k*.51,-3.791),(5.31,.07,.041),
                 (AMBER,BLUE,RUST,BLUE,AMBER)[i])
        box("Concrete bay wall pier",(x-3.24,2.55,-3.73),(.49,4.90,.67),CONC,.046)
        box("Loading dock bump protector",(x,1.20,-3.98),(4.62,.22,.27),INK,.044)
        box("Safety stripe keeper",(x-2.37,1.13,-4.00),(.16,1.86,.13),GINGER,.019)
    box("Concrete end wall pier",(18.41,2.58,-3.73),(.51,4.90,.67),CONC,.046)
    ramp("Projected low roof flood apron",-19.27,19.27,-6.52,-2.89,4.48,5.46,.22,STEEL)
    for j in range(3):
        z=-3.11+j*3.10
        ramp("Three repeating tall north-light industrial roof slopes",
             -19.13,19.13,z,z+2.30,5.15,7.95,.23,DUSK)
        ramp("North-light dark tinted clerestory",
             -19.13,19.13,z+2.30,z+3.12,7.93,5.18,.13,BLUE)
        for i in range(19):
            x=-18.82+i*2.08
            beam("East-light metal clerestory mullion",(x,7.91,z+2.31),(x,5.27,z+3.10),.075,.094,INK)
        beam("Long roof top ridge cap",(-19.13,7.91,z+2.30),(19.13,7.91,z+2.30),.13,.15,ALLOY)
    box("Transfer shed sign fascia",(-.72,4.39,-6.494),(12.59,.61,.154),WALK,.025)
    label("AURORA   /   TRANSFER 02",-.72,4.37,-6.583,.45,10.45,BONE,rear=True)
    for i in range(4):
        x=-13.27+i*8.80
        beam("Galvanized canopy column",(x,.12,-6.16),(x,4.63,-6.16),.21,.23,STEEL)
        beam("Canopy diagonal brace",(x,3.08,-6.16),(x,4.63,-4.92),.15,.16,STEEL)
        box("Amber enamel column boot",(x,.54,-6.16),(.27,.53,.30),GINGER,.016)

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Port Aurora | skyline architectural finishes")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.82
    shader.inputs["Specular IOR Level"].default_value=.24
    color=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name="Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],shader.inputs["Base Color"])
    font_file=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    crane()
    ship_to_shore()
    beacon()
    silos()
    shed()
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    ART.parent.mkdir(parents=True,exist_ok=True)
    EXPORT.parent.mkdir(parents=True,exist_ok=True)
    for i,group in enumerate(scene.collection.children):
        for ob in group.objects:
            ob.location.x+=56*i
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
    for i,group in enumerate(scene.collection.children):
        objects=list(group.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for ob in objects:
            ob.location.x-=56*i
            ob.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=group.name
        scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        points=[(v.co.x,v.co.z,-v.co.y) for v in ob.data.vertices]
        lo=tuple(round(min(p[d] for p in points),3) for d in range(3))
        hi=tuple(round(max(p[d] for p in points),3) for d in range(3))
        tri=len(ob.data.loop_triangles)
        print(f"{group.name}: {tri} triangles; bounds {lo} to {hi}",flush=True)
        assert tri<5000 and lo[1]<0.
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)

if __name__=="__main__":
    main()
