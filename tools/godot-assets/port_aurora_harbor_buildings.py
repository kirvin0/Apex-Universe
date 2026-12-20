"""Port Aurora buildings, native metre scale, grade origin, -Z street frontage.

blender -b --python tools/godot-assets/port_aurora_harbor_buildings.py
The editable .blend preserves fabrication layers. Each GLB object is one opaque
COLOR_0 surface; Godot's venue loader enables vertex_color_use_as_albedo.
"""
from pathlib import Path
import math
import sys

import bmesh
import bpy

sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import beam, box, label, module, solid

ROOT=Path(__file__).resolve().parents[2]
BLEND=ROOT/"art/tracks/port-aurora/port-aurora-harbor-buildings.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/port-aurora-harbor-buildings.glb"
INK="242c33"
GRAPHITE="38474f"
ZINC="a1aba8"
ALLOY="718683"
TEAL="326e71"
DARK_TEAL="285359"
PALE_TEAL="749c96"
CREAM="e3dfce"
AMBER="d9953d"
RUST="a04d3f"
CONCRETE="95948a"
GLASS=("406878","477482","567d85","77a1a7")


def prism(name,section,offset,color):
    n=len(section)
    other=[(x+offset[0],y+offset[1],z+offset[2]) for x,y,z in section]
    faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    obj=solid(name,section+other,faces,color)
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def sign(text,x,y,z,h,w,color=CREAM):
    label(text,x,y,z,h,w,color,rear=True)


def signboard(text,x,y,z,w,h,color=INK):
    box("Enamel wayfinding fascia",(x,y,z),(w,h,.145),color,.04)
    sign(text,x,y,z-.084,h*.75,w*.90)


def foundation(w,d):
    box("Chamfered quay plinth",(0,.14,0),(w,.28,d),CONCRETE,.083)
    for x in (-w*.36,-w*.16,w*.16,w*.36):
        box("Quay concrete seam",(x,.282,-d*.487),(.029,.008,.21),GRAPHITE)


def corrugated(w,h,origin,colors=(ALLOY,ZINC,GRAPHITE),rise=0,side=False):
    """Continuous folded sheet with a flat V-channel on a 230 mm pitch."""
    x,y,z=origin
    cells=max(3,round(w/.44))
    p=[]
    for i in range(cells):
        for u,v in ((0,0),(.20,.076),(.64,.076),(.84,0)):
            p.append((i+u,v))
    p.append((cells,0))
    def point(sample,upper):
        u,d=sample
        d=-d
        s=(u/cells-.5)*w
        yy=y+(h/2+rise*s/w if upper else -h/2)
        return (x+d,yy,z+s) if side else (x+s,yy,z+d)
    verts=[point(v,False) for v in p]+[point(v,True) for v in p]
    n=len(p)
    for m,c in enumerate(colors):
        slots=[]
        for i in range(n-1):
            if (i%4 in (0,2) and m==(1 if i%4==0 else 2)) or (i%4 in (1,3) and m==0):
                slots.append((n+i,n+i+1,i+1,i) if not side else (i,i+1,n+i+1,n+i))
        solid("Folded galvanized wall cladding",verts,slots,c)


def pane(x,y,z,w,h,index):
    box("Glazing subframe",(x,y,z),(w+.087,h+.10,.118),INK)
    box("Coated glazing",(x,y,z-.076),(w,h,.042),GLASS[index%3])
    zi=z-.101
    line=(index%4)*.03
    reflection=[(x-w*.49,y+h*(-.16+line),zi),(x+w*.49,y+h*(.07+line),zi),
                (x+w*.49,y+h*.49,zi),(x-w*.49,y+h*.49,zi)]
    solid("Broad sea-sky reflection",reflection,[(3,2,1,0)],GLASS[3])
    box("Slotted anodized sill",(x,y-h*.51,z-.052),(w+.125,.057,.207),ZINC)


def rolling_door(x,y,z,w,h,tag,style=GRAPHITE):
    box("Recess roller opening",(x,y,z),(w+.34,h+.30,.34),INK,.07)
    box("Rolling door face",(x,y-.025,z-.192),(w,h,.068),style)
    n=math.ceil(h/.24)
    for i in range(n):
        yy=y-h*.48+h*.94*i/n
        box("Galvanized shutter seam",(x,yy,z-.236),(w,.029,.045),ALLOY if i%3 else ZINC)
    for side in (-1,1):
        cx=x+side*(w*.5+.07)
        box("Dock-side protective steel jamb",(cx,y-.00,z-.255),(.098,h+.23,.246),ALLOY)
        box("Amber corner guard",(cx+side*.151,y-h*.41,z-.41),(.135,.62,.208),AMBER,.025)
    box("Dock flashing",(x,y-h*.51,z-.27),(w+.23,.086,.39),ZINC)
    signboard(tag,x,y+h*.5+.305,z-.175,.65,.38,RUST)


def seam_roof(path,z0,z1,color,edge,spacing=.90,th=.21):
    for (x0,y0),(x1,y1) in zip(path,path[1:]):
        prism("Profiled standing seam roof",[(x0,y0,z0),(x1,y1,z0),
              (x1,y1-th,z0),(x0,y0-th,z0)],(0,0,z1-z0),color)
        for z in (z0-.037,z1+.037):
            beam("Rolled drip edge",(x0,y0-th*.52,z),(x1,y1-th*.52,z),.14,.085,edge)
        i=1
        while z0+i*spacing<z1-.13:
            z=z0+i*spacing
            beam("Roof standing seam",(x0,y0+.018,z),(x1,y1+.018,z),.043,.044,ALLOY)
            i+=1
    for x,y in (path[0],path[-1]):
        beam("Drainage gutter",(x,y-th*.82,z0),(x,y-th*.82,z1),.093,.13,GRAPHITE)


def chevrons(x,y,z,n):
    for i in range(n):
        sx=x+i*.40
        p=[(sx,y-.14,z),(sx+.18,y-.14,z),(sx+.34,y+.14,z),(sx+.16,y+.14,z)]
        solid("Amber wharf marking",p,[(3,2,1,0)],AMBER)


def side_gallery(x, z, width, level, height, count, trim):
    """Wrap the upper glazing around the end elevation facing approaching cars."""
    side = math.copysign(1,x)
    pitch = width/count
    box("Recessed end gallery",(x,level,z),(.14,height+.22,width+.2),INK)
    for i in range(count):
        centre = z-width*.5+(i+.5)*pitch
        box("Stair glazing",(x+side*.082,level,centre),(.056,height,pitch-.094),GLASS[(i+1)%3])
        box("Frosted transom",(x+side*.121,level+height*.31,centre),(.035,height*.25,pitch-.11),GLASS[3])
        box("Projecting shade fin",(x+side*.16,level,centre-pitch*.5),(.32,height+.21,.066),ZINC)
    for dy in (-.54,.54):
        box("Deep galvanized gallery channel",(x+side*.13,level+height*dy,z),(.51,.119,width+.38),trim)
    box("Window crossbar",(x+side*.15,level+height*.17,z),(.107,.064,width),GRAPHITE)


def end_services(x, z, height, accent):
    side = math.copysign(1,x)
    for dz in (-.17,.17):
        box("Rainwater conductor",(x+side*.11,height*.5,z+dz),(.18,height,.155),accent)
    for y in range(1,int(height),2):
        box("Conductor clamp",(x+side*.11,y,z),(.236,.088,.61),INK)
    box("Louver recess",(x+side*.056,2.14,z+1.40),(.162,1.20,1.72),INK)
    for i in range(7):
        box("Louver return",(x+side*.18,1.67+i*.152,z+1.40),(.24,.065,1.62),ALLOY)


def customs():
    module("HarborCustomsHQ")
    foundation(20.64,10.48)
    box("Customs masonry retaining shell",(-1.27,1.81,.49),(17.10,3.04,8.71),CONCRETE,.11)
    box("Opaque spandrel lower body",(-2.22,4.27,.39),(15.11,2.52,8.49),DARK_TEAL,.12)
    box("Upper bridge deck",(-2.31,5.51,-.08),(15.64,.33,9.12),GRAPHITE,.08)
    box("Customs cantilever clerestory",(-3.31,6.66,-.28),(13.37,2.06,8.52),INK,.08)
    box("Soffit heavy perimeter channel",(-3.30,5.64,-.42),(13.94,.37,9.35),TEAL,.067)
    for i in range(8):
        x=-9.03+i*1.63
        pane(x,6.67,-4.58,1.50,1.56,i)
        box("Tall anodized structural mullion",(x+.811,6.60,-4.706),(.107,1.75,.246),ZINC)
    for i in range(5):
        z=-3.29+i*1.46
        box("Wrapped observation bay",(3.426,6.62,z),(.096,1.48,1.34),GLASS[i%3])
        box("Wrapped observation mullion",(3.495,6.61,z+.71),(.19,1.65,.083),ALLOY)
    box("Coastguard stair tower",(6.55,3.94,.54),(5.15,7.28,8.88),GRAPHITE,.124)
    box("Raised deep red stair spine",(7.63,4.1,-3.959),(1.15,6.75,.28),RUST,.059)
    side_gallery(9.14,-.38,6.53,5.47,2.31,5,TEAL)
    side_gallery(-10.01,-.30,7.63,6.67,1.51,5,TEAL)
    end_services(9.14,-3.37,7.48,RUST)
    for i in range(6):
        box("Cast glass stair slit",(6.07,2.26+i*.74,-3.991),(.63,.27,.11),GLASS[(i+1)%3])
    box("Raised amber tower ID",(6.67,7.50,-4.11),(4.65,.49,.21),INK,.048)
    sign("PORT CONTROL",6.64,7.51,-4.23,.40,4.05)
    for y in (1.21,1.48,1.75):
        box("Powder-coated vent",(7.63,y,-4.12),(.63,.067,.054),INK)
    seam_roof([(-10.22,7.89),(-3.46,8.43),(3.80,7.91)],-5.22,4.47,TEAL,ZINC)
    seam_roof([(3.95,7.93),(9.42,8.17)],-4.74,4.73,GRAPHITE,ZINC)
    beam("Harbor radio mast",(7.65,8.10,2.83),(7.65,8.89,2.83),.086,.096,GRAPHITE)
    box("Radio mast tip",(7.65,8.92,2.83),(.10,.09,.10),AMBER)
    signboard("PORT AURORA   /   CUSTOMS",-3.30,5.55,-4.933,12.84,.61,INK)
    for x in (-8.4,-5.69,-2.98,-.27,2.44):
        beam("Exposed cantilever stiffener",(x,4.62,-3.89),(x,5.29,-4.909),.17,.18,ALLOY)
    for i in range(4):
        pane(-8.40+i*1.68,2.39,-3.91,1.51,1.65,i)
    rolling_door(2.15,1.76,-4.0,2.87,2.68,"01")
    for x in (4.72,5.24):
        box("Temporary amber inspection bollard",(x,.71,-4.70),(.136,.89,.137),AMBER,.021)
    box("Customs desk wall",(-5.84,1.24,-3.90),(7.42,.34,.19),ALLOY,.03)
    chevrons(-8.8,1.23,-4.005,4)
    # Distinct harbourmaster observation crown, visible above the racing approach.
    for x in (4.38,8.39):
        for z in (-2.72,1.28):
            beam("Raised bridge crown support",(x,7.96,z),(x,8.95,z),.18,.19,ALLOY)
    box("Harbourmaster lantern floor",(6.38,8.32,-.72),(4.79,.24,4.76),GRAPHITE,.08)
    box("Harbourmaster lantern cabin",(6.38,8.99,-.72),(4.40,1.03,4.34),TEAL,.11)
    for i in range(5):
        pane(4.62+i*.88,9.08,-2.93,.77,.77,i)
    seam_roof([(4.02,9.64),(6.38,10.18),(8.76,9.70)],-3.13,1.89,"945843",ZINC)
    for x in (4.23,8.57):
        box("Painted bridge wing",(x,8.54,-1.25),(.28,.47,3.98),CREAM,.03)



def terminal():
    module("HarborLoadingTerminal")
    foundation(23.84,12.64)
    box("Main dock facade mass",(0,2.04,.26),(22.88,3.54,10.72),DARK_TEAL,.07)
    for x in (-10.9,-5.5,0,5.5,10.9):
        box("Galvanized facade pilaster",(x,2.23,-5.15),(.249,3.88,.21),ALLOY)
    for i,x in enumerate((-8.10,-2.72,2.72,8.10)):
        rolling_door(x,1.93,-5.12,4.45,3.05,str(i+1).zfill(2),GRAPHITE if i%2==0 else DARK_TEAL)
    # Twin north-light roofs and narrow skylights make a genuine loading shed.
    profile=[(-11.92,5.72),(-6.43,7.91),(-5.18,5.93),
             (.47,8.10),(1.67,5.86),(11.92,6.35)]
    points=[(x,y-.20,-4.96) for x,y in profile] + [(11.92,3.91,-4.96),(-11.92,3.91,-4.96)]
    prism("Sawtooth clerestory shell",points,(0,0,10.75),GRAPHITE)
    seam_roof(profile,-5.75,6.47,"4e6267",ZINC)
    for k,(x,y) in enumerate(((-7.59,6.08),(-.83,6.19),(5.82,5.34))):
        for j in range(4):
            pane(x+j*.88-1.32,y,-5.013,.81,.76,k+j)
    corrugated(5.68,.78,(-8.87,4.72,-5.016))
    corrugated(5.65,.78,(-2.96,4.72,-5.016))
    corrugated(5.65,.78,(2.96,4.72,-5.016))
    corrugated(5.67,.78,(8.87,4.72,-5.016))
    # Dock hood is shallow: gives strong depth without consuming apron.
    prism("Open loading ledge canopy",[(-11.70,4.08,-5.04),(-11.70,3.82,-6.20),
          (-11.70,3.66,-6.20),(-11.70,3.92,-5.04)],(23.4,0,0),TEAL)
    for x in (-10.59,-5.41,0,5.41,10.59):
        beam("Canopy anchor tension pair",(x,4.69,-5.09),(x,3.86,-6.17),.085,.10,ALLOY)
    box("Warehouse rust red number block",(8.81,5.59,-5.08),(3.89,.63,.142),RUST,.04)
    sign("T 02",8.81,5.60,-5.164,.55,2.78)
    signboard("AURORA FREIGHT TERMINAL",-4.79,4.75,-5.175,9.05,.54,INK)
    for side in (-1,1):
        side_gallery(side*11.94,.39,9.12,4.76,.94,7,TEAL)
        end_services(side*11.45,-4.47,3.83,ALLOY)
        x=side*11.52
        for z in (-3.82,-1.34,1.14,3.62):
            box("Warehousing side rib",(x,2.6,z),(.19,4.21,.17),ALLOY)
    for x in (-10.31,10.31):
        chevrons(x-.51,.84,-5.65,3)
    # Roof-mounted mechanical skyline breaks up the warehouse from across the basin.
    for x,y,z in ((-6.57,7.63,2.4),(.13,7.76,-.8),(6.10,6.02,2.2)):
        box("Contrasting ventilation curb",(x,y,z),(1.54,.41,1.88),GRAPHITE,.07)
        box("Zinc extraction head",(x,y+.39,z),(1.22,.55,1.54),"b8834e",.10)
        box("Leeward extraction grille",(x,y+.42,z-.795),(.84,.34,.094),INK,.03)
        for k in range(4):
            box("Ventilation grille blade",(x,y+.29+k*.086,z-.85),(.91,.028,.042),ZINC)
    for x in (-10.2,-4.3,1.9,7.8):
        box("Industrial safety-orange fascia",(x,3.79,-6.249),(2.28,.19,.11),AMBER,.019)



def waterfront():
    module("HarborWaterfrontOps")
    foundation(19.81,11.86)
    box("Quay terrace retaining box",(0,.72,.10),(19.20,1.03,11.31),CONCRETE,.073)
    box("Opaque service wing",(4.99,2.31,.86),(9.25,2.53,8.38),GRAPHITE,.12)
    box("Landside services",(-4.2,2.13,1.44),(9.38,2.18,6.91),DARK_TEAL,.083)
    box("Cantilever sea-facing gallery slab",(-1.28,3.63,-.52),(16.21,.45,10.11),TEAL,.105)
    box("Opaque spectator steel frame",(-1.39,4.96,-.24),(15.68,2.40,9.26),INK,.11)
    for z in (-3.53,-2.03,-.53,.97,2.47,3.97):
        box("Wrapped promenade glass pane",(-9.28,4.96,z),(.104,1.72,1.39),GLASS[1])
        box("Wrapped promenade vertical seam",(-9.36,4.96,z+.74),(.207,1.91,.083),ZINC)
    for i in range(10):
        x=-8.28+i*1.528
        pane(x,5.03,-4.92,1.41,1.84,i)
        if i%2==0:
            box("Taller galvanized mullion",(x+.754,5.03,-5.07),(.132,1.98,.241),ZINC)
    box("Horizontal structural transom",(-1.42,5.42,-5.059),(15.54,.063,.071),INK)
    # Tall zinc superstructure narrows into a distinct harbour-bridge prow.
    prism("Sloping observation prow",[(6.36,3.42,-5.33),(9.70,3.62,-5.33),
          (9.70,7.37,-5.33),(7.28,8.56,-5.33),(6.36,6.88,-5.33)],(0,0,8.72),TEAL)
    side_gallery(9.71,-.87,7.65,5.79,1.83,6,CREAM)
    end_services(9.63,-2.84,3.41,ALLOY)
    box("Side mast stripe",(8.98,5.55,-5.386),(.44,3.49,.117),RUST,.028)
    for i in range(3):
        box("Prow ventilation separator",(9.01,4.02+i*.19,-5.452),(.24,.048,.036),INK)
    seam_roof([(-9.91,6.55),(-4.46,6.78),(2.93,6.72),(6.61,7.14)],
              -5.69,5.20,ZINC,GRAPHITE)
    for x in (-8.82,-6.18,-3.54,-.90,1.74,4.38):
        beam("Y promenade overhang support",(x,1.05,-4.88),(x-.39,3.42,-4.61),.153,.171,GRAPHITE)
        beam("Y outward head", (x-.17,2.07,-4.69),(x+.46,3.42,-5.37),.128,.159,ALLOY)
    signboard("WATERFRONT   /   OPERATIONS",-1.27,6.52,-5.77,12.26,.52,INK)
    for x in (-7.92,-5.91,-3.90,-1.89,.12,2.13,4.14):
        box("Marina balcony stanchion",(x,1.57,-5.45),(.072,.73,.11),ALLOY)
    beam("Quay balcony handrail",(-8.09,1.95,-5.45),(4.31,1.95,-5.45),.072,.081,CREAM)
    for i in range(5):
        pane(-7.60+i*1.47,2.25,-2.09,1.35,1.44,i)
    # Ribbed sun screen and timber-faced promenade make the public sector stand apart.
    box("Public promenade timber skirt",(-3.13,1.05,-5.54),(12.51,.59,.19),"987558",.04)
    for x in (-8.94,-6.92,-4.90,-2.88,-.86,1.16,3.18,5.20):
        beam("Warm wooden brise soleil",(x,5.63,-5.87),(x+.34,6.84,-5.52),.115,.21,"b39370")
    beam("Long terrace pergola front rail",(-9.37,6.75,-5.82),(6.17,6.94,-5.82),.19,.15,TEAL)
    box("Wraparound sea-facing public directory",(-8.72,1.65,-5.62),(.83,1.09,.17),TEAL,.04)



def logistics():
    module("HarborLogisticsDepot")
    foundation(16.74,9.68)
    box("Logistics side workshop",(1.07,1.82,.54),(13.89,2.99,7.90),GRAPHITE,.08)
    box("Welded equipment office",(-6.11,2.17,.43),(4.12,3.73,7.53),TEAL,.08)
    path=[(-8.35,4.16),(-4.39,4.58),(-3.64,5.92),(4.45,5.92),(8.44,4.38)]
    points=[(x,y-.18,-3.61) for x,y in path]+[(8.44,3.24,-3.61),(-8.35,3.24,-3.61)]
    prism("Offset shed steel roof backing",points,(0,0,7.80),GRAPHITE)
    seam_roof(path,-4.89,4.74,GRAPHITE,ALLOY)
    for x in (-7.63,-4.47,6.77):
        beam("Outrigger steel strut",(x,1.21,-3.29),(x+.38,4.02,-4.80),.121,.165,ALLOY)
    corrugated(9.92,.92,(1.59,4.38,-3.647),(PALE_TEAL,ZINC,TEAL),rise=.30)
    for i,x in enumerate((-.98,3.07,6.50)):
        rolling_door(x,1.66,-3.52,3.0 if i==2 else 3.45,2.64,str(7+i).zfill(2),DARK_TEAL)
    for i in range(3):
        pane(-7.49+i*1.25,2.39,-3.41,1.085,1.36,i)
    box("Depot under-roof projecting fascia",(1.42,3.96,-3.86),(12.48,.53,.26),RUST,.039)
    sign("RETURN GATE   /   LOGISTICS",1.20,3.98,-4.003,.43,9.86)
    box("Office depot number panel",(-6.27,3.53,-3.49),(3.18,.58,.135),INK,.036)
    sign("SERVICE 04",-6.27,3.52,-3.573,.42,2.93)
    side_gallery(-8.18,.40,6.87,2.92,1.25,4,ALLOY)
    side_gallery(8.02,.51,7.1,2.52,1.17,5,RUST)
    for x in (-7.865,7.83):
        box("Depot concrete impact block",(x,.55,-4.10),(.72,.49,.44),CONCRETE,.073)
        chevrons(x-.31,.57,-4.331,2)
    for i in range(6):
        box("Square capped roof service duct",(2.87,5.80+i*.116,2.69),
            (.72,.09,.81),GRAPHITE if i%2==0 else ALLOY,.031)
    box("Hinged roof duct cap",(2.87,6.46,2.69),(.86,.153,.97),RUST,.03)
    # Depot roof silhouettes and a contrasting return-gate service entrance.
    box("Raised service clerestory",(-4.52,4.80,1.53),(2.47,1.69,4.52),INK,.07)
    for i in range(3):
        pane(-5.31+i*.70,5.12,-.77,.62,.66,i)
    seam_roof([(-5.89,5.74),(-4.48,6.39),(-3.15,5.74)],-.93,3.95,RUST,ZINC)
    box("Traffic-orange return gate corner",(-7.93,2.16,-3.82),(.52,3.52,.38),"bd763a",.048)
    for i in range(4):
        box("Stowage rack rail",(7.68,.78+i*.43,3.70),(1.0,.07,1.25),ZINC)
    for x in (7.21,8.13):
        beam("Equipment rack upright",(x,.31,3.61),(x,2.41,3.61),.10,.13,TEAL)



def signature_warehouse(name, style):
    module(name)
    styles=(
        ("ab6950","455963","b37d55","AURORA / CARGO TRANSIT",15.6),
        ("627f87","28545d","598d89","02 / NORTH COLD STORE",16.5),
        ("785d54","394c51","ca8245","03 / RAIL TRANSFER",10.9),
        ("40575f","2b464b","c36147","04 / FUEL DISPATCH",8.6),
        ("395965","274653","a99f83","05 / CUSTOMS INSPECTION",12.3),
    )
    facing, roof, accent, title, h=styles[style]
    box("Warehouse foundation and stone skirt",(0,.74,0),(44.5,1.48,18.3),CONCRETE,.11)
    box("Structural enclosure",(0,h*.50,0),(42.1,h,15.2),roof,.15)
    for side in (-1,1):
        side_gallery(side*21.09,.05,12.76,h*.73,1.58,8,accent)
        end_services(side*21.08,-7.11,h-.22,accent)
        for k in range(6):
            z=-6.42+k*2.59
            box("End wall pilaster",(side*21.17,h*.328,z),(.277,h*.585,.186),ALLOY)
            beam("Transfer bay brace",(side*21.15,h*.48,z),
                 (side*21.51,h*.73-1.0,z),.14,.11,ZINC)
        box("Painted gable band",(side*21.14,h-.48,0),(.277,.49,15.2),accent)
    for i,x in enumerate((-16.5,-5.5,5.5,16.5)):
        box("Zinc-framed wall bays",(x,h*.59,-7.72),(10.7,h*.79,.28),facing,.10)
        box("Colored loading bay spine",(x,h*.60,-7.91),(.34,h*.79,.26),accent,.063)
        rolling_door(x,3.54,-8.04,7.58,4.51,str(style+1)+str(i+1),GRAPHITE)
        for side in (-1,1):
            box("Heavy loading bumper",(x+3.99*side,1.0,-8.32),(.32,1.38,.34),
                AMBER if side==1 else INK,.063)
        if h>10:
            for j in range(3):
                pane(x-2.85+j*2.85,h*.73,-7.92,2.60,.91 if style==2 else 1.38,i+j)
    beam("Colored warehouse apron beam",(-21.0,6.42,-8.74),(21.0,6.42,-8.74),.38,.37,accent)
    prism("Draining dock rain hood",[(-21.7,6.52,-8.06),(-21.7,6.21,-10.07),
          (-21.7,6.03,-10.07),(-21.7,6.37,-8.06)],(43.4,0,0),roof)
    for x in (-19.4,-12.,-4.1,4.1,12.,19.4):
        beam("Tension bracket for loading hood",(x,7.27,-7.91),(x,6.29,-10.14),.12,.13,ZINC)
    signboard(title,0,h*.86,-8.27,18.5,.87,INK)
    for x in (-18.0,-11.,-4.,4.,11.,18.0):
        box("Saw-cut loading apron tile seam",(x,.146,-8.85),(.038,.013,.59),INK)
    if style in (0,2):
        roofline=[(-21.8,h+.18)]
        for x in (-18.,-7.5,3.0,12.85):
            roofline += [(x,h+.29),(x+5.9,h+3.70),(x+8.8,h+.55)]
        roofline += [(21.8,h+.21)]
        section=[(x,y,-7.65) for x,y in roofline]+[(21.8,h-.2,-7.65),(-21.8,h-.2,-7.65)]
        prism("Ribbed sawtooth warehouse upper shell",section,(0,0,15.30),facing)
        seam_roof(roofline,-8.05,8.05,roof,ZINC,2.8)
        for x in (-18.,-7.5,3.0,12.85):
            beam("Colored rooftop diagonal", (x,h+.38,-8.11),(x+5.90,h+3.70,-8.11),.18,.19,accent)
    elif style==1:
        seam_roof([(-21.65,h+.56),(-6.,h+2.32),(21.65,h+.41)],-8.06,8.06,roof,ZINC,2.5)
        for x in (-14.,-4.6,4.6,14.):
            box("Cold-store rooftop heat exchange cabinet",(x,h+2.19,1.88),(5.85,3.52,5.33),accent,.16)
            box("Top condenser dark slotted grille",(x,h+3.96,1.88),(5.30,.16,4.76),INK,.07)
            for k in range(5):
                box("Ventilation louvers",(x,h+1.50+k*.37,-.82),(5.46,.17,.12),ZINC)
    elif style==3:
        seam_roof([(-21.7,h+.32),(-11.,h+1.95),(12.,h+1.95),(21.7,h+.32)],-8.08,8.08,roof,ZINC,2.6)
        for ix,x in enumerate((-15.5,-6.0,6.,15.5)):
            height=h+2.14+(ix%2)*1.21
            box("Process ventilation trunk",(x,height,3.4),(2.14,4.21,3.0),accent,.12)
            box("Wide stack rain hood",(x,height+2.16,3.4),(2.44,.37,3.38),ZINC,.045)
            beam("External process manifold riser",(x,6.62,-8.33),(x,h-.28,-8.33),.24,.23,accent)
        beam("Color-coded horizontal manifold",(-19,h-.37,-8.34),(19,h-.37,-8.34),.28,.27,accent)
    else:
        seam_roof([(-21.68,h+.4),(-8.,h+1.08),(9.,h+1.08),(21.68,h+.4)],-8.02,8.02,roof,ZINC,2.7)
        for x in (-16.5,-5.5,5.5,16.5):
            box("Tall customs ventilation lantern",(x,h+1.95,0),(6.97,3.41,6.39),TEAL,.17)
            for k in range(4):
                pane(x-2.48+k*1.65,h+1.94,-3.227,1.44,1.90,k)
            seam_roof([(x-3.66,h+3.64),(x+.46,h+4.38),(x+3.66,h+3.65)],
                      -3.58,3.58,ZINC,accent,2.10)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Port Aurora / dockside opaque vertex finishes")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.73
    color=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name="Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],shader.inputs["Base Color"])
    font=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font)) if font.exists() else bpy.data.fonts.get("Bfont")
    customs()
    terminal()
    waterfront()
    logistics()
    for style,name in enumerate(("HarborCargoTransit","HarborColdStore","HarborRailTransfer",
                                 "HarborFuelDispatch","HarborInspectionHall")):
        signature_warehouse(name,style)
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for collection in bpy.context.scene.collection.children:
        objects=list(collection.objects)
        # Each separated color group uses just its own strip vertices in GLB.
        for obj in objects:
            bm=bmesh.new()
            bm.from_mesh(obj.data)
            loose=[v for v in bm.verts if not v.link_faces]
            if loose:
                bmesh.ops.delete(bm,geom=loose,context="VERTS")
                bm.to_mesh(obj.data)
            bm.free()
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=collection.name
        bpy.context.scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        print(collection.name,len(ob.data.loop_triangles),"triangles",flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE")


if __name__=="__main__":
    main()
