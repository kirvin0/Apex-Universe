"""Port Aurora's harbor service fleet, drawn at actual metres.
Run Blender --background --python tools/godot-assets/port_aurora_harbor_watercraft.py.
Editable parts in the source; single-surface opaque GLB modules.
Axis reference: waterline at Y=0, bow/facade forward along local -Z.
"""
from pathlib import Path
import math
import sys
import bpy

sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, module

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/port-aurora/port-aurora-harbor-watercraft.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/port-aurora-harbor-watercraft.glb"

WINE="733A41"; OXIDE="9F5755"; RED="AD5845"; BURGUNDY="66323B"
KEEL="4B3237"; INK="262E34"; RUBBER="333C3D"; DECK="4E5955"
CREAM="E9DBC0"; SHADE="B9B09B"; WHITE="F0E7CB"; GLASS="304E58"
LIGHT_GLASS="729398"; TEAL="4C827B"; SEA_GREEN="436866"; STEEL="586969"
ALLOY="8E9C91"; AMBER="D1A156"; ORANGE="C67144"; WOOD="8B7760"

def radial(name,x,z,rings,color,sides=12,turn=.0):
    points=[]
    for y,r in rings:
        points.extend((x+r*math.cos(a),y,z+r*math.sin(a))
                      for a in (turn+i*math.tau/sides for i in range(sides)))
    faces=[tuple(range(sides))]
    for n in range(len(rings)-1):
        a,b=n*sides,(n+1)*sides
        faces.extend((a+i,b+i,b+(i+1)%sides,a+(i+1)%sides) for i in range(sides))
    faces.append(tuple(reversed(range((len(rings)-1)*sides,len(rings)*sides))))
    return solid(name,points,faces,color)

def life_ring(name,x,y,z,r,thickness,color,plane):
    # Low-count toroidal life ring / tyre placed in an explicit mounting plane.
    verts=[]
    n,m=12,5
    for i in range(n):
        u=math.tau*i/n
        for j in range(m):
            v=math.tau*j/m
            w=r+thickness*math.cos(v)
            c,s=math.cos(u)*w,math.sin(u)*w
            d=thickness*math.sin(v)
            verts.append((x+c,y+s,z+d) if plane=="bow" else (x+d,y+c,z+s))
    faces=[(i*m+j, ((i+1)%n)*m+j, ((i+1)%n)*m+(j+1)%m, i*m+(j+1)%m)
           for i in range(n) for j in range(m)]
    return solid(name,verts,faces,color)

outline=[(0,-14.5),(1.72,-13.75),(3.00,-11.98),(3.95,-9.41),
         (4.39,-5.27),(4.57,-1.47),(4.53,4.87),(4.01,8.35),
         (3.40,11.02),(2.18,13.07),(0,13.80),(-2.18,13.07),(-3.40,11.02),
         (-4.01,8.35),(-4.53,4.87),(-4.57,-1.47),(-4.39,-5.27),
         (-3.95,-9.41),(-3.00,-11.98),(-1.72,-13.75)]
def hull_band(name,lower,upper,color):
    points=lower+upper
    n=len(lower)
    faces=[tuple(range(n-1,-1,-1))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    faces.append(tuple(range(n,n*2)))
    return solid(name,points,[tuple(reversed(f)) for f in faces],color)

def hull_ring(xscale,zscale,y,flare=0):
    return [(x*xscale,y+flare*(max(0.,(-z-4.0)/10.5)**1.37),z*zscale) for x,z in outline]

def rail(points,base=.1,posts=1,shade=STEEL):
    for i,(p,q) in enumerate(zip(points,points[1:])):
        for h in (.48,.99):
            beam("Welded steel tubular rail",(p[0],p[1]+h,p[2]),(q[0],q[1]+h,q[2]),.07,.07,shade)
        for k in range(posts):
            u=k/posts
            x,y,z=[a+(b-a)*u for a,b in zip(p,q)]
            box("Rail stanchion",(x,y+(.99+base)*.50,z),(.095,.99-base,.10),shade)
    x,y,z=points[-1]
    box("Final rail stanchion",(x,y+(.99+base)*.50,z),(.095,.99-base,.10),shade)

def tug():
    module("AuroraHarborTug")
    low=hull_ring(.72,.93,-1.59)
    chine=hull_ring(.91,.97,-.63)
    waterline=hull_ring(1.0,1.0,.13,.16)
    rubline=hull_ring(1.012,1.015,.69,.52)
    freeboard=hull_ring(.994,1.005,1.45,.95)
    hull_band("Welded lower hull",low,chine,KEEL)
    hull_band("Warm anti-fouling below waterline",chine,waterline,WINE)
    hull_band("Rust burgundy working tug freeboard",waterline,rubline,OXIDE)
    hull_band("Burgundy topside and cambered foredeck",rubline,freeboard,BURGUNDY)
    hull_band("Warm gray non-slip working deck",freeboard,hull_ring(.987,1.001,1.49,.95),DECK)
    n=len(outline)
    for i,(p,q) in enumerate(zip(freeboard,freeboard[1:]+freeboard[:1])):
        a,b=(p[0]*1.008,p[1]-.42,p[2]*1.008),(q[0]*1.008,q[1]-.42,q[2]*1.008)
        beam("Black protective rub strake",a,b,.18,.27,RUBBER)
        if i not in (7,8,11,12):
            beam("Fore and aft bulwark toe",(p[0],p[1]+.28,p[2]),(q[0],q[1]+.28,q[2]),.12,.26,WINE)
            beam("Painted steel gunnel",(p[0],p[1]+.53,p[2]),(q[0],q[1]+.53,q[2]),.10,.14,TEAL)
    for sign in (-1,1):
        for j,z in enumerate((-8.00,-5.32,-2.70,0.12,3.06,5.84,8.11)):
            x=sign*(4.42 if -5.40<=z<=4.88 else 4.07)
            life_ring("Side-mounted rubber tyre fender",x,1.15,z,.55,.204,RUBBER,"side")
            box("Tyre pendant",(x,1.79,z),(.11,.79,.11),STEEL)
        rail([(sign*3.47,1.49,8.61),(sign*2.85,1.49,10.55),(sign*1.65,1.49,12.42)],shade=STEEL)
    for x in (-1.1,-.38,.38,1.1):
        life_ring("Doubled bow fender",x,1.60,-13.6+abs(x)*.38,.56,.215,RUBBER,"bow")
    # Compact two-level tug cabin; wide clear glass band facing the channel.
    cabin_a=[(-2.53,1.48,-4.92),(2.53,1.48,-4.92),(2.74,1.48,-.78),
             (2.60,1.48,4.74),(-2.60,1.48,4.74),(-2.74,1.48,-.78)]
    cabin_b=[(x*.975,4.37,z*.975) for x,_,z in cabin_a]
    hull_band("Main cabin with chamfered prow",cabin_a,cabin_b,CREAM)
    box("Bridge level overhang",(0,4.41,-.49),(5.97,.25,8.80),TEAL,.13)
    wheel_a=[(0,4.46,-5.11),(1.95,4.46,-4.88),(2.43,4.46,-3.93),(2.34,4.46,.86),
             (-2.34,4.46,.86),(-2.43,4.46,-3.93),(-1.95,4.46,-4.88)]
    wheel_b=[(x*.963,6.42,z*.976) for x,_,z in wheel_a]
    hull_band("Navigation wheelhouse",wheel_a,wheel_b,CREAM)
    for a,b in zip(wheel_a,wheel_a[1:]+wheel_a[:1]):
        # Follow facet for wraparound continuous glass, broken by pale mullions.
        def sample(t,y):
            return (a[0]+(b[0]-a[0])*t,y,a[2]+(b[2]-a[2])*t)
        n=max(1,round(math.hypot(b[0]-a[0],b[2]-a[2])/1.36))
        for i in range(n):
            t0=(i+.05)/n
            t1=(i+.95)/n
            beam("Wheelhouse glass panel",sample(t0,5.53),sample(t1,5.53),1.01,.087,GLASS)
            beam("Upper glass sky reflection",sample(t0,5.92),sample(t1,5.92),.19,.102,LIGHT_GLASS)
    roof_a=[(x*1.09,6.36,z*1.06) for x,_,z in wheel_a]
    roof_b=[(x*1.09,6.58,z*1.055) for x,_,z in wheel_a]
    hull_band("Raised cream bridge sun brow",roof_a,roof_b,WHITE)
    for sign in (-1,1):
        for z in (-3.55,-1.70,.22,2.24):
            box("Lower cabin side glass",(sign*2.69,3.12,z),(.10,.82,1.06),LIGHT_GLASS,.034)
        box("Black cabin door frame",(sign*2.59,2.52,3.51),(.145,2.04,1.06),SEA_GREEN,.058)
        box("Ship call sign plaque",(sign*2.72,2.53,-2.62),(.20,.41,1.98),TEAL,.045)
        life_ring("Visible cabin life ring",sign*2.78,2.89,1.15,.42,.097,ORANGE,"side")
        beam("Wheelhouse steel railing",(sign*2.67,4.99,-4.44),(sign*2.67,4.99,1.33),.069,.072,ALLOY)
    box("Tug name fascia",(0,3.28,-4.944),(2.91,.54,.11),TEAL,.047)
    label("AURORA  |  07",0,3.26,-5.006,.41,2.59,WHITE,rear=True)
    for x in [-1.46,1.46]:
        radial("Exhaust funnel",x,2.01,[(4.29,.49),(6.37,.43)],SEA_GREEN,10)
        radial("Black exhaust collar",x,2.01,[(6.24,.47),(6.53,.47)],RUBBER,10)
    box("Towing winch machine bed",(0,1.69,7.53),(4.74,.44,2.63),SEA_GREEN,.13)
    for x in (-1.94,1.94):
        box("Towing winch cheek brace",(x,2.15,7.51),(.37,1.29,1.71),AMBER,.082)
    beam("Winch drum barrel",(-1.95,2.22,7.54),(1.95,2.22,7.54),1.01,.99,RUBBER)
    beam("Amber tow line fairlead bar",(-.88,2.31,10.34),(.88,2.31,10.34),.22,.39,AMBER)
    for x,z in [(-1.40,-8.39),(1.40,-8.39),(-2.91,8.32),(2.91,8.32)]:
        radial("Twin dock cleat",(x),z,[(1.52,.25),(2.08,.24),(2.16,.33)],INK,8)
    radial("Anchor cable windlass",0,-9.35,[(2.03,.82),(2.59,.67),(2.74,.74)],SEA_GREEN,12)
    radial("Jacked navigation mast",0,-2.76,[(6.52,.174),(9.92,.109)],TEAL,8)
    beam("Radar cross arm",(-1.59,8.53,-2.76),(1.59,8.53,-2.76),.135,.121,STEEL)
    beam("Radar antenna plate",(-.92,9.98,-2.76),(.92,9.98,-2.76),.091,.139,WHITE)
    for x,tint in [(-1.46,RED),(1.46,"68977C")]:
        box("Port or starboard running lantern",(x,8.68,-2.76),(.28,.29,.26),tint,.048)
    box("Black rear aerial box",(0,6.71,-.81),(1.02,.37,.73),INK,.07)
    beam("Aft radio whip",(.69,6.54,-1.1),(.98,8.93,-.7),.064,.061,ALLOY)

def pontoon():
    module("HarborPontoon")
    for z in [-1.61,1.61]:
        box("Floating polymer twin chamber",(0,-.10,z),(14.12,1.00,1.73),RUBBER,.18)
    box("Floating steel and timber deck frame",(0,.38,0),(14.30,.31,5.19),SEA_GREEN,.09)
    for i in range(27):
        x=-6.93+i*.53
        box("Individual salt-treated walking plank",(x,.56,0),(.502,.088,5.02),
            ("918170","97836D","9D8F77","83745F","A19680")[(i*7)%5])
    for x in [-6.11,-3.60,0,3.60,6.11]:
        radial("Heavy marine mooring bollard",x,-2.09,[(.59,.18),(1.15,.19),(1.28,.28)],INK,8)
    for x in [-5.8,-3.62,-1.39,1.39,3.62,5.8]:
        box("Orange no-slip deck marker",(x,.614,-2.34),(.19,.035,.29),AMBER)
        life_ring("Rail edge tyre fender",x,.37,-2.63,.32,.115,RUBBER,"bow")
    rail([(-6.87,.61,2.43),(-4.10,.61,2.43),(-1.35,.61,2.43),(1.35,.61,2.43),(4.10,.61,2.43),(6.87,.61,2.43)],shade=TEAL)
    for x in [-5.5,5.5]:
        radial("Deep seawall mooring guide",x,2.06,[(-.86,.19),(1.92,.19),(2.09,.24)],STEEL,8)
    box("Low harbor shore-power box",(3.98,.97,1.90),(.88,.77,.71),AMBER,.062)

def buoy():
    module("OuterChannelBuoy")
    radial("Ballasted mooring flotation base",0,0,[(-.80,.62),(-.19,1.25),(.54,1.44),(.83,1.26)],BURGUNDY,12)
    radial("Orange enameled buoy dome",0,0,[(.54,1.44),(.91,1.14),(1.26,.66),(1.29,.58)],ORANGE,12)
    radial("White identification band",0,0,[(.87,1.18),(1.00,1.04)],CREAM,12)
    DARK_METAL="67483E"
    for i in range(4):
        a=i*math.tau/4+.70
        x,z=math.cos(a),math.sin(a)
        beam("Raked navigation frame",(x*.51,1.19,z*.51),(x*.21,2.69,z*.21),.12,.13,DARK_METAL)
        b=a+math.tau/4
        beam("Cage horizontal tie",(x*.36,2.31,z*.36),(math.cos(b)*.36,2.31,math.sin(b)*.36),.08,.08,DARK_METAL)
    radial("Lantern base",0,0,[(2.56,.31),(2.74,.31)],INK,10)
    radial("Daylight warm signal cell",0,0,[(2.74,.23),(3.01,.23)],"E3B66F",10)
    radial("Lantern hood",0,0,[(3.01,.31),(3.17,.23)],BURGUNDY,10)

def freighter(far=False):
    module("AuroraContainerFreighterLOD" if far else "AuroraContainerFreighter")
    # Forward is +Z here to match the berth along the existing coastline.
    plan=[(0,-65),(7.7,-62),(10.9,-51),(11.3,-32),(11.3,36),
          (10.4,49),(7.6,58),(3.3,65),(0,69),(-3.3,65),(-7.6,58),
          (-10.4,49),(-11.3,36),(-11.3,-32),(-10.9,-51),(-7.7,-62)]
    def ring(xscale,zscale,y,rise):
        return [(x*xscale,y+rise*max(0,(z-41)/28)**1.5,z*zscale) for x,z in plan]
    keel=ring(.69,.94,-4.05,.46)
    water=ring(.91,.97,-.85,.30)
    upper=ring(1.,1.,.04,.42)
    deck=ring(.99,.996,4.76,1.10)
    hull_band("Corrosion-red hull with raked bow",keel,water,"944d44")
    hull_band("Cream load line and bumper band",water,upper,"a38c67")
    hull_band("Blue-green container hull plating",upper,deck,"2c5660")
    # A shallow raised forecastle hides the panel line from the racing approach.
    box("Forecastle forward deck",(0,5.25,44),(15.77,.27,12.9),DECK,.2)
    box("Anchor locker",(0,5.88,51),(3.02,1.26,3.8),TEAL,.2)
    for x in (-5.6,5.6):
        beam("Forward weather rail",(x,5.73,44),(x*.52,6.27,57),.14,.18,CREAM)
    for side in (-1,1):
        for i in range(0 if far else 13):
            z=-51+i*7.82
            x=side*(11.12-.07*max(0,abs(z)-35))
            box("Dark scupper recess",(x,3.97,z),(.11,.35,.87),INK,.03)
        for z in (-33,-2,31):
            x=side*10.48
            box("Painted mooring bollard",(x,5.26,z),(.53,.80,.62),INK,.09)
    uppercolors=("996252","6c9694","b28d55","687c72","ada995")
    for bay in range(7):
        z=-33.0+bay*10.92
        for column in range(3):
            x=(column-1)*6.32
            levels=((2,3,2),(3,3,2),(3,2,2),(2,3,2),(3,2,1),(2,2,1),(1,2,0))[bay][column]
            for level in range(levels):
                h=5.96+level*2.39
                paint=uppercolors[(bay*2+column+level*2)%len(uppercolors)]
                box("Color-coded cargo container",(x,h,z),(5.97,2.29,10.48),paint,0.0 if far else .061)
                if not far: box("Weathered lower container rail",(x,h-1.10,z),(6.06,.105,10.58),"535c56")
                if column!=1 and not far:
                    side=-1 if column==0 else 1
                    for rib in (-3.81,-2.52,-1.23,.06,1.35,2.64,3.93):
                        box("Broad side corrugation",(x+side*2.99,h,z+rib),(.088,1.95,.13),paint)
    for row in range(4):
        y=6.13+row*2.54
        w=17.64-row*1.71
        z=-48.0-row*.40
        box("Stepped aft accommodation",(0,y,z),(w,2.56,12.52),CREAM,.15)
        box("Projecting promenade rail molding",(0,y+1.175,z),(w+.71,.24,13.07),ALLOY,.058)
        for side in (-1,1):
            box("Ribbon bridge glazing",(side*(w*.5+.026),y+.39,z),(.11,.87,10.31),GLASS)
            for k in range(0 if far else 5):
                box("Wide cabin glass mullion",(side*(w*.5+.098),y+.39,z-4.1+k*2.05),(.12,1.,.14),CREAM)
    box("Raked wheelhouse",(0,16.53,-49.1),(13.7,2.50,9.96),CREAM,.25)
    box("Forward wraparound wheelhouse glaze",(0,16.95,-44.09),(12.47,1.33,.16),GLASS,.09)
    for k in range(0 if far else 8):
        box("Wheelhouse forward mullion",(-5.96+k*1.702,16.95,-43.96),(.126,1.39,.14),ALLOY)
    box("Wide positive bridge-wing roof",(0,17.92,-48.98),(16.21,.38,11.31),TEAL,.078)
    radial("Merchant line tapered stack",0,-58.4,[(7.30,2.45),(19.9,2.05),(20.5,1.81)],
           "a56a45",10,.16)
    radial("Soot rim",0,-58.4,[(19.77,2.07),(20.56,1.82)],INK,10,.16)
    beam("Radar mast",(0,18.05,-48.3),(0,24.28,-48.3),.28,.29,CREAM)
    beam("Radome support",(-2.51,22.17,-48.3),(2.51,22.17,-48.3),.18,.19,CREAM)
    box("Nav radar bar",(0,24.20,-48.22),(3.17,.23,.39),CREAM,.055)
    for side in (-1,1):
        box("Closed orange lifeboat",(side*8.15,10.18,-51.8),(2.37,1.79,7.15),ORANGE,.38)
        box("Lifeboat pale canopy",(side*8.15,11.03,-51.8),(2.07,.45,6.57),CREAM,.18)
        for z in () if far else (-49.4,-54.1):
            beam("Boat deck side davit",(side*6.4,11.49,z),(side*8.71,12.74,z),.19,.22,ALLOY)
        for z in () if far else (-24.35,27.17):
            label("AURORA LINE",0,2.41,0,1.85,13.9,CREAM)
            title=bpy.context.object
            title.location=kit.xyz((side*11.31,2.41,z))
            title.rotation_euler.rotate_axis("Y",side*math.pi/2)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Port Aurora | painted harbor fleet")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.79
    shader.inputs["Specular IOR Level"].default_value=.26
    color=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name="Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],shader.inputs["Base Color"])
    font_file=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    tug()
    pontoon()
    buoy()
    freighter()
    freighter(far=True)
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    ART.parent.mkdir(parents=True,exist_ok=True)
    EXPORT.parent.mkdir(parents=True,exist_ok=True)
    for i,group in enumerate(scene.collection.children):
        for obj in group.objects:
            obj.location.x+=15.0*i
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
    for i,group in enumerate(scene.collection.children):
        objects=list(group.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.location.x-=15.0*i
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
        lo=tuple(round(min(p[d] for p in points),3) for d in range(3))
        hi=tuple(round(max(p[d] for p in points),3) for d in range(3))
        tri=len(ob.data.loop_triangles)
        print(f"{group.name}: {tri} triangles; bounds {lo} to {hi}",flush=True)
        assert tri < (12500 if group.name=="AuroraContainerFreighter" else 7000) and lo[1] < 0.
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)

if __name__=="__main__":
    main()
