"""Blender source for the three background batches used by Port Aurora.
Run blender -b --factory-startup --python tools/godot-assets/aurora_estuary.py
Coordinates in metres: north is Blender +Y, Godot -Z. Sea level is -2.2 m.
"""
import math
from math import sin, cos, pi, tau
from pathlib import Path
import random

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
NAME = "port-aurora-distant-horizon"
rng = random.Random(49031)
pick, rand = rng.choice, rng.uniform
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
bpy.context.preferences.filepaths.save_version = 0
material = bpy.data.materials.new("Aurora vertex palette")
material.use_nodes = True
nodes = material.node_tree.nodes
tint = nodes.new("ShaderNodeVertexColor")
tint.layer_name = "Paint"
material.node_tree.links.new(tint.outputs[0], nodes.get("Principled BSDF").inputs["Base Color"])
layers = {}
for key in ("NearLandscape", "FarLandscape", "AcrossEstuaryTown"):
    layers[key] = bpy.data.collections.new(key)
    scene.collection.children.link(layers[key])

STEEL, INK, MILK, RUST, TEAL, GOLD = "526676", "263b4a", "ded5bc", "b15539", "327681", "d59442"
PAINT = (RUST, TEAL, "934b3e", "435f79", "adb7aa", "bf8648", "386468")
WALL = ("83989d", "b0ac99", "ad9679", "8e999b", "71919a", "b77556")
SUN = Vector((-.78,-.56,.29)).normalized()


def rgb(code):
    return tuple(((int(code[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))


class Part:
    """Keep structures editable in the blend. Join by render layer only for export."""
    def __init__(self, label, x=0, y=0, angle=0, layer="AcrossEstuaryTown"):
        self.layer, self.label = layer, label
        self.xy, self.angle = (x,y,0), angle
        self.v, self.f, self.c, self.uv = [], [], [], []

    def face(self, points, color, kind=0, gain=1):
        p = [Vector(v) for v in points]
        n = (p[1]-p[0]).cross(p[2]-p[0]).normalized()
        a = self.angle
        light = Vector((cos(a)*n.x-sin(a)*n.y,sin(a)*n.x+cos(a)*n.y,n.z)).dot(SUN)
        value = (.39 + .81*max(light,0) + .36*max(n.z,0))*gain
        paint = tuple(min(1.,q*value) for q in rgb(color))+(1.,)
        self.f.append(tuple(range(len(self.v),len(self.v)+len(p))))
        self.v.extend(p)
        self.c.extend([paint]*len(p))
        self.uv.extend([(kind,0.)]*len(p))

    def loft(self, lower, upper, color, kind=0, cap=None):
        for i in range(len(lower)):
            self.face([lower[i-1],lower[i],upper[i],upper[i-1]],color,kind)
        self.face(upper,cap or color,5 if kind==5 else 0)
        self.face(lower[::-1],color)

    def box(self,x,y,z,w,d,h,c,k=0,cap=None):
        ring = [(x+u*w/2,y+v*d/2) for u,v in ((-1,-1),(1,-1),(1,1),(-1,1))]
        self.loft([(i,j,z) for i,j in ring],[(i,j,z+h) for i,j in ring],c,k,cap)

    def drum(self,x,y,z,r,h,c,top=None,n=12):
        def loop(radius,level):
            return [(x+cos(tau*i/n)*radius,y+sin(tau*i/n)*radius,level) for i in range(n)]
        self.loft(loop(r,z),loop(top if top is not None else r,z+h),c)

    def rod(self,a,b,r,c):
        a,b = Vector(a),Vector(b)
        axis = (b-a).normalized()
        u = axis.orthogonal().normalized()*r
        v = axis.cross(u)
        ring = [u+v,v-u,-u-v,u-v]
        self.loft([a+i for i in ring],[b+i for i in ring],c)

    def finish(self):
        mesh = bpy.data.meshes.new(self.label)
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        col = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR",domain="POINT")
        col.data.foreach_set("color",[v for c in self.c for v in c])
        mesh.color_attributes.active_color = col
        uv = mesh.uv_layers.new(name="Facade")
        uv.data.foreach_set("uv",[v for loop in mesh.loops for v in self.uv[loop.vertex_index]])
        obj = bpy.data.objects.new(self.label,mesh)
        layers[self.layer].objects.link(obj)
        obj.location = self.xy
        obj.rotation_euler.z = self.angle
        mesh.materials.append(material)


# Two undulating coastlines with an open shipping lane to the south.
for far in (False,True):
    coast = Part("Ocean headlands" if far else "Estuary islands",layer="FarLandscape" if far else "NearLandscape")
    count = 300 if far else 244
    rings = []
    for i in range(count):
        a = tau*i/count
        r = (1750 if far else 1180)+83*sin(5*a)+52*cos(11*a)+26*sin(23*a)
        ridge = (.49+.24*sin(5*a+.6)+.13*cos(13*a)+.07*sin(31*a)+.038*cos(59*a)+.03*sin(94*a))
        # Independent skylines, with lower saddles beyond the ferry route.
        if far:
            ridge = .47+.22*cos(4*a+.12)+.19*sin(9*a-.3)+.09*cos(16*a)+.038*sin(37*a)+.013*cos(88*a)
        h = (195 if far else 74)*ridge
        channel = max(0.,-sin(a)-.65)/.35
        h *= 1.-channel*(.98 if far else 1.4)
        strait = max(0.,cos(a+.57)-.928)/.072
        h -= strait*(29 if far else 86)
        section = []
        for j,(offset,factor) in enumerate([(-38,-.1),(0,.035),(61,.34),(148,.79),(242,1.),(319,.46),(382,-.12)]):
            fold = sin(17*a+j*.63)+.53*cos(33*a-j*.72)+.34*sin(78*a+j*.97)
            radius = r+offset*(1.38 if far else 1.)+19*fold
            level = -14 if j in (0,6) else h*factor + (4+j)*fold
            section.append((radius*cos(a),radius*sin(a),level))
        rings.append(section)
    for i,b in enumerate(rings):
        a = rings[i-1]
        for j,c in enumerate(["918875","817d68","506c63","4b635e","506862","59746d"]):
            tint = ["b8ada1","adb0a5","8997a0","84929f","89959e","89959e"][j] if far else c
            pts = [a[j],a[j+1],b[j+1],b[j]]
            for tri in (pts[:3],[pts[0],pts[2],pts[3]]):
                coast.face(tri,tint,gain=rand(.96,1.04))
    # Blend adjacent faces at each ridge vertex to avoid horizontal paint bands.
    sums = {}
    for pt,col in zip(coast.v,coast.c):
        acc = sums.setdefault(tuple(pt),[0.,0.,0.,0])
        for k in range(4):
            acc[k] += col[k]
    for i,pt in enumerate(coast.v):
        acc = sums[tuple(pt)]
        coast.c[i] = tuple(.13*coast.c[i][k]+.87*acc[k]/acc[3] for k in range(3))+(1.,)
    coast.finish()


def quay(x,y,w,d):
    p = Part("Quay",x,y)
    p.box(0,0,-6,w,d,7,"505b60",cap="8c8a7c")
    p.box(0,0,.92,w-7,d-7,.18,"777972",5)
    for s in (-1,1):
        p.box(0,s*(d/2-2),1,w,1.2,.65,"c0b79b")
        for i in range(13,int(w)-5,23):
            p.box(i-w/2,s*d/2,-2.4,2.4,1.6,4,INK)
    p.finish()


def shed(x,y,w,d,h,angle=0):
    p = Part("Transit shed",x,y,angle)
    c = pick(WALL)
    p.box(0,0,0,w,d,h,c,3)
    for side in (-1,1):
        p.box(0,side*(d/2+.1),h*.68,w,.45,h*.17,INK)
        p.box(0,side*(d/2+.4),h*.6,w,2,.75,pick([RUST,TEAL,STEEL]))
        for i in range(7,int(w)-4,13):
            p.box(i-w/2,side*d/2,1,7,.6,h*.41,STEEL)
    # North light roof with clerestories.
    for i in range(3):
        a = (i/3-.5)*d
        b = a+d/3
        p.face([(-w/2,a,h),(w/2,a,h),(w/2,b,h+4),(-w/2,b,h+4)],pick([STEEL,"788588","8f9188"]))
        p.box(0,b,h,w,.8,4,INK)
        for s in (-w/2,w/2):
            p.face([(s,a,h),(s,b,h),(s,b,h+4)],c)
    p.finish()


def tank(x,y,r,h,band):
    p = Part("Bulk storage",x,y)
    p.drum(0,0,0,r,h,MILK)
    p.drum(0,0,h*.72,r+.15,h*.105,band)
    p.drum(0,0,h,r+.4,1.2,STEEL)
    p.drum(0,0,h+1.2,r,3,"b4b8af",r*.32)
    p.finish()


def cargo(x,y,n,angle=0):
    p = Part("Freight stacks",x,y,angle)
    for i in range(n):
        for j in range(3):
            for k in range(rng.randint(1,4)):
                p.box(i*13,j*5,1.1+k*3.1,12.6,4.7,3,pick(PAINT),4)
    p.finish()


def crane(x,y,h,angle,c,raised=False):
    p = Part("Luffing crane" if raised else "Ship loader",x,y,angle)
    for s in (-1,1):
        for q in (-1,1):
            p.rod((s*14,q*11,1),(s*8,q*6,h*.65),1.9,c)
            p.box(s*14,q*11,1,8,6,3,INK)
        p.rod((-11,s*9,8),(10,s*7,h*.52),.85,c)
    p.box(0,0,h*.54,28,21,5,c)
    p.box(-6,0,h*.54+5,16,15,7,STEEL)
    p.box(7,0,h*.54+4,9,13,6,MILK)
    p.box(8,0,h*.54+7,9,13.2,2.4,INK)
    end = (h*.73,h*1.25) if raised else (h*1.15,h*.75)
    for s in (-1,1):
        y0 = s*4
        p.rod((-13,s*8,h*.55),(-4,y0,h),1.15,c)
        p.rod((10,s*8,h*.55),(-4,y0,h),1.25,c)
        p.rod((-4,y0,h),(-27,y0,h*.75),.42,INK)
        p.rod((-4,y0,h),(end[0]*.91,y0,end[1]),.41,INK)
        p.rod((-28,y0,h*.75),(3,y0,h*.75),1.6,c)
        p.rod((3,y0,h*.75),(end[0],y0,end[1]),1.45,c)
    p.box(-4,0,h-2,5,11,3,MILK)
    p.box(-25,0,h*.75,12,14,6,INK)
    p.box(end[0],0,end[1]-1,4,12,3,c)
    for q in (-3,3):
        p.rod((end[0],q,end[1]),(end[0],q,h*.38),.25,INK)
    p.box(end[0],0,h*.38,5,12,2,GOLD)
    p.finish()


def tower(x,y,w,d,h,style,base=1):
    p = Part("Waterfront tower",x,y)
    c = pick(WALL)
    glass = pick(["527681","45657b","658894","638084"])
    p.box(0,0,base,w+6,d+5,7,STEEL,1)
    if style == 0:
        p.box(0,0,base+7,w,d,h-7,c,1)
        p.box(0,0,base+h,w+1,d+1,1.3,STEEL)
        p.box(w*.12,0,base+h+1,w*.45,d*.6,4,INK)
    elif style == 1:
        for i in range(3):
            p.box(0,0,base+7+i*(h-7)/3,w*(1-.15*i),d*(1-.12*i),(h-7)/3,c,1)
        p.box(0,0,base+h,w*.46,d*.48,h*.09,glass,2)
    elif style == 2:
        p.box(0,0,base+7,w,d,h-7,glass,2)
        for s in (-1,1):
            p.box(s*(w/2-1),0,base+7,2,d+1.5,h-3,c)
        p.box(0,0,base+h-4,w+1,d+1,2.1,MILK)
    else:
        p.box(0,0,base+7,w,d,h*.64,glass,2)
        p.box(w*.11,0,base+h*.64,w*.78,d*.94,h*.36,glass,2)
        p.box(-w*.26,0,base,.17*w,d+1,h*1.04,c)
        p.drum(-w*.26,0,base+h*1.04,1.3,h*.14,STEEL,.35,6)
    p.finish()


def ship(x,y,length,angle,liner=False):
    p = Part("Island ferry" if liner else "Ocean freighter",x,y,angle)
    w = length*.094
    hull = [(-.5,-.69),(-.43,-1),(.29,-1),(.435,-.67),(.52,0),(.435,.67),(.29,1),(-.43,1),(-.5,.69)]
    def ring(z,s):
        return [(a*length*s,b*w*s,z) for a,b in hull]
    p.loft(ring(-4,.91),ring(.5,.96),RUST)
    p.loft(ring(.5,.96),ring(10,1),MILK if liner else INK,cap=STEEL)
    p.loft(ring(10,1),ring(11,1),TEAL if liner else MILK)
    if liner:
        for i in range(4):
            p.box(-6,0,11+i*5,length*(.8-.075*i),w*1.77,5,MILK)
            p.box(-6,0,13+i*5,length*(.805-.075*i),w*1.81,2.2,INK)
        p.box(-25,0,31,12,10,9,RUST)
        p.box(-25,0,40,12,10,2,INK)
    else:
        for i in range(int(length*.61/13)):
            for j in range(4):
                for k in range(rng.randint(2,5)):
                    p.box(-length*.27+13*i,(j-1.5)*w*.45,11+k*3.1,12.5,w*.43,3,pick(PAINT),4)
        p.box(-length*.37,0,11,21,w*1.42,22,MILK,1)
        p.box(-length*.37,0,33,24,w*1.95,4,INK)
        p.box(-length*.37,0,37,25,w*2,1.3,MILK)
        p.box(-length*.445,0,11,7,10,18,RUST)
    p.drum(length*.405,0,11,1,16,MILK,.4,6)
    p.finish()


def beacon(x,y):
    p = Part("West mole light",x,y)
    p.drum(0,0,-6,39,10,"64605a",26)
    p.drum(0,0,4,15,6,STEEL)
    for i in range(5):
        p.drum(0,0,10+i*8,10-i,8,MILK if i%2==0 else RUST,9-i)
    p.drum(0,0,50,8,2,INK)
    p.drum(0,0,52,5,7,"ffcf76")
    p.drum(0,0,59,7,5,RUST,.8)
    p.drum(0,0,64,.55,6,INK,n=5)
    p.finish()


# Freight railway and sheds immediately beyond the old block row.
for x,y,w,d,h in [(-492,361,144,50,24),(-350,380,99,65,17),(-84,359,176,49,21),
                  (80,373,117,63,15),(439,384,146,52,25),(601,350,112,64,16)]:
    shed(x,y,w,d,h)
for x,y,n in [(-569,411,15),(-134,414,16),(363,333,10),(169,418,12)]:
    cargo(x,y,n)
for x in (-268,-240,-212):
    for y in (350,380):
        tank(x,y,13,44,TEAL)
for x in (194,247,300):
    tank(x,365,23,22,RUST)
p = Part("Grain elevator and conveyor",-240,365)
p.box(0,0,46,87,9,7,STEEL,1)
p.box(0,0,0,18,19,66,"aa9577",3)
p.box(0,0,65,24,21,6,MILK,1)
p.rod((41,0,49),(97,0,22),2.5,STEEL)
p.finish()
p = Part("Freight lines")
for y in (314,321,443):
    p.box(0,y,-.19,1260,6,.22,"46494a")
    for s in (-1,1):
        p.box(0,y+s*1.35,.03,1260,.38,.14,"afa999")
for x in [-455,-100,315]:
    for j in range(rng.randint(6,10)):
        p.box(x+15*j,321,.2,14,4,4,pick(PAINT),4)
p.finish()
# West refinery, distillation towers and coastal causeway.
for x,y in [(-704,164),(-655,155),(-733,88),(-666,54),(-662,-6)]:
    tank(x,y,rand(18,23),rand(22,34),TEAL)
for x,y,h in [(-725,277,94),(-685,285,73),(-647,263,58)]:
    p = Part("Refinery stack",x,y)
    p.drum(0,0,0,8,h,STEEL,5)
    for j in range(4):
        p.drum(0,0,h-j*8,5.9,8,MILK if j%2 else RUST)
    p.box(0,0,0,34,36,23,"978779",3)
    p.finish()
shed(-655,-153,156,62,18,pi/2)
cargo(-760,-230,14,pi/2)
cargo(-699,-237,10)
# East export terminal and a second berth across the basin.
for x,y in [(640,-178),(681,35),(636,216)]:
    cargo(x,y,10)
    cargo(x,y+21,8)
for y,h in [(-134,82),(-36,103),(65,86),(211,71)]:
    crane(770,y,h,0,pick([GOLD,TEAL,RUST]),y==65)
shed(629,20,167,70,23,pi/2)
quay(1130,-11,238,736)
for y in (-267,-154,64,244):
    crane(1037,y,rand(68,99),pi,TEAL,y>0)
    shed(1155,y,94,58,rand(16,26))
ship(906,105,207,pi/2)
ship(767,-536,161,-.37,True)
ship(-131,-571,233,.12)
ship(185,-939,173,-.33,True)
quay(418,-799,376,126)
for x in (310,404,492):
    crane(x,-756,78,pi/2,RUST,x==492)
    cargo(x-39,-823,6)
beacon(-555,-539)
p = Part("Rubble mole")
p.rod((-772,-281,-4),(-555,-539,-4),6,"68625a")
for i in range(87):
    t = i/87
    p.drum(-772+217*t+rand(-9,9),-281-258*t+rand(-8,8),-5,rand(7,15),rand(6,10),"746c61",5,6)
p.finish()
# Twin cable-stayed crossing, set beyond the west quay.
p = Part("Aurora Narrows viaduct",-973,-38)
p.box(0,0,36,26,1320,6,"717a80")
p.box(0,0,42,28,1320,2,MILK)
for side in (-1,1):
    # Sloping approaches tie both ends into the rocky abutments.
    for width,z,depth,paint in [(13,36,6,"717a80"),(14,42,2,MILK)]:
        deck = [(x,y,z-(abs(y)-660)*.12) for x,y in [
            (-width,min(side*660,side*960)),(width,min(side*660,side*960)),
            (width,max(side*660,side*960)),(-width,max(side*660,side*960))]]
        p.loft(deck,[(x,y,h+depth) for x,y,h in deck],paint)
    for t in (755,855):
        p.box(0,side*t,-5,18,10,42-(t-660)*.12,STEEL)
    p.drum(0,side*960,-6,57,15,"616663",36,11)
for y in [-660,-565,-434,428,542,660]:
    p.box(0,y,-5,18,10,42,STEEL)
for y in (-214,214):
    p.box(0,y,-7,43,32,14,STEEL)
    for s in (-1,1):
        p.rod((s*19,y,6),(s*18,y,44),4,MILK)
        p.rod((s*18,y,44),(s*4,y,161),3.7,MILK)
        for sign in (-1,1):
            for i in range(1,10):
                p.rod((s*(11-i*.75),y,91+i*7),(s*13,y+sign*i*22,44),.68,"e4cbaa")
    p.box(0,y,156,18,10,7,RUST)
p.finish()
ship(-853,-246,119,1.34,True)
# Broken line of urban peninsulas, terraces and stepped hotel crowns.
for x,y,w,d in [(-530,790,483,301),(-63,877,454,296),(392,739,441,336),
                 (771,893,332,340),(-1190,255,262,746),(-254,-1128,471,181)]:
    quay(x,y,w,d)
    cols,rows = int(w/59),int(d/64)
    for i in range(cols):
        for j in range(rows):
            u,v = (i+.5)/cols,(j+.5)/rows
            xx,yy = x+(u-.5)*w+rand(-4,4),y+(v-.5)*d+rand(-5,5)
            high = 18+rand(12,65)*(.5+v)
            style = pick([0,0,1,2])
            if j==0:
                high *= .53
            if (i,j) in [(cols//2,rows//2),(cols//2+1,rows//2+1)] and x in [392,-530,-1190]:
                high = rand(137,196)
                style = 3 if i==cols//2 else 2
            if y<0: high *= .64
            tower(xx,yy,rand(28,48),rand(25,49),high,style)
# Stands of maritime pines on the landward edge of the yard.
p = Part("Coastal shelter belts")
for x,y,n in [(-752,394,93),(-363,439,56),(139,451,94),(580,425,100),(734,328,40),(-581,-235,24)]:
    for i in range(n):
        xx,yy=x+rand(-42,42),y+rand(-12,10)
        h=rand(7,20)
        p.drum(xx,yy,0,h*.36,h,pick(["395651","496553","526852","3d584b"]),h*.085,5)
p.finish()


# The external yards stop before the 100 m road apron. A separate cap
# receives baked shadows, leaving the original inner quay untouched.
p = Part("Outer quay revetments")
for x,y,w,d in [(-7,386,1608,144),(-708,18,206,589),(695,18,204,589)]:
    p.box(x,y,-4.5,w,d,4.335,"53626a",5,cap="8c8577")
    for s in (-1,1):
        p.box(x,y+s*(d/2-2),-.14,w,1.3,.44,"b7b09c")
for i in range(-790,800,19):
    p.box(i,457,-3,2,3,4,INK)
for x in [-810,796]:
    p.box(x,80,-3,2,751,3.8,INK)
    for y in range(-270,455,21):
        p.box(x,y,-2.5,4,2.4,4,STEEL)
for x in [-602,589]:
    p.box(x,50,-.19,17,581,.18,"4b5355")
    for y in range(-226,335,19):
        p.box(x,y,0,.6,9,.03,"c8b681")
for y in [303,431]:
    p.box(0,y,-.15,1218,14,.14,"52595b")
    for x in range(-585,584,19):
        p.box(x,y,0,9,.55,.03,"cdc5a3")
for x in [757,784]:
    p.box(x,29,0,1.7,580,.65,STEEL)
p.finish()

p = Part("Pipe gantries and service ring")
for y in [124,213]:
    for x in range(-754,-602,19):
        p.box(x,y,0,1.3,9,13,STEEL)
    for z in (10,13):
        for v in (-3,1):
            p.rod((-757,y+v,z),(-606,y+v,z),.84,"b5ada1")
for x in [-747,-635]:
    p.rod((x,33,12),(x,279,12),1.25,STEEL)
    for y in range(35,276,24):
        p.box(x,y,0,2,3,12,STEEL)
for x in (194,247,300):
    p.drum(x,365,25,2.5,5,STEEL)
    p.rod((x,340,0),(x,342,23),.9,INK)
p.finish()

# A harbour master's tower overlooking the eastern reach.
p = Part("Pilot station",1113,-181)
p.box(0,0,1,45,33,16,"b79b7e",1)
p.drum(0,0,17,13,75,"c0b9a2",8,8)
p.drum(0,0,85,11,9,TEAL,21,8)
p.drum(0,0,94,23,3,MILK)
p.drum(0,0,97,19,10,INK,22)
p.drum(0,0,107,24,3,RUST)
p.drum(0,0,110,7,9,MILK)
p.drum(0,0,119,1.5,23,STEEL,.48,6)
p.rod((-11,0,127),(11,0,127),1.1,INK)
p.finish()
# Break up the coast with low groynes, shoals and rocky promontories.
p = Part("Shore armour")
for x,y,rx,ry in [(-803,424,65,136),(767,451,109,48),(-789,-253,55,33),
                   (-973,922,109,175),(-973,-998,124,151),(919,886,185,119),
                   (559,-1097,88,157),(-562,-1122,130,94)]:
    for i in range(32):
        a = i*tau/32
        r = rand(.26,.86)
        p.drum(x+rx*cos(a)*r,y+ry*sin(a)*r,-6,rand(12,35),rand(7,22),
               pick(["675e53","605d59","827765","5b635b"]),rand(4,12),6)
p.finish()
# Lead-in beacons mark the channel entrance. One light for each hand.
for x,y,c in [(-430,-673,RUST),(177,-725,TEAL)]:
    p = Part("Channel marker",x,y)
    p.drum(0,0,-4,12,6,STEEL,8,8)
    p.drum(0,0,2,4,16,c,3,8)
    p.drum(0,0,18,5,3,MILK)
    p.drum(0,0,21,5,3,c,1,8)
    p.finish()

def bake_estuary():
    """Pack static sunlight, shoreline occupancy and wind into one linear RGB map."""
    import numpy as np
    import struct
    import zlib
    size = 1536  # Two metres per texel, +Z of Godot points down the image.
    data = np.zeros((size,size,3),dtype=np.uint8)

    def stamp(channel, polygon):
        # Project the convex faces onto the chart one scanline at a time.
        x0,y0 = polygon[-1]
        rows = {}
        for x1,y1 in polygon:
            if y1 != y0:
                slope = (x1-x0)/(y1-y0)
                for y in range(min(y0,y1),max(y0,y1)):
                    rows.setdefault(y,[]).append(round(x0+(y-y0+.5)*slope))
            x0,y0 = x1,y1
        for y,xx in rows.items():
            if 0<=y<size:
                data[y,max(0,min(xx)):max(0,max(xx)),channel] = 255

    bpy.context.view_layer.update()
    for obj in layers["AcrossEstuaryTown"].objects:
        world = obj.matrix_world
        points = [world@v.co for v in obj.data.vertices]
        for channel in (0,1):
            cast = 1 if channel==0 else 0
            uv = [(round((v.x+cast*2.7*v.z+size)/2),round((size-v.y-cast*1.95*v.z)/2)) for v in points]
            for f in obj.data.polygons:
                if max(points[i].z for i in f.vertices)<1.9: continue
                stamp(channel,[uv[i] for i in f.vertices])
    # Original quay footprint.
    data[539:907,362:1167,1]=255
    noise = np.random.default_rng(413)
    field = np.zeros((size,size))
    for scale,weight in [(12,.41),(31,.27),(83,.17),(213,.10),(503,.05)]:
        a = noise.random((scale,scale))
        t = np.arange(size)*scale/size
        i = t.astype(int)
        f = t-i
        f = f*f*(3-2*f)
        for _ in range(2):
            a = (a[:,i]*(1-f)+a[:,(i+1)%scale]*f).T
        field += weight*a
    data[:,:,2] = np.clip(field*255,0,255).astype(np.uint8)

    def chunk(tag,raw):
        return struct.pack(">I",len(raw))+tag+raw+struct.pack(">I",zlib.crc32(tag+raw))
    raw = b"".join(bytes(1)+row.tobytes() for row in data)
    target = ROOT/"games/apex-grand-prix-godot/assets/tracks/port-aurora-estuary.png"
    target.write_bytes(bytes.fromhex("89504e470d0a1a0a")+
                       chunk(b"IHDR",struct.pack(">IIBBBBB",size,size,8,2,0,0,0))+
                       chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))


bake_estuary()

# Keep named editable objects in the source. Bake each collection into one
# draw for Godot and retain UV.x as the facade type for the town shader.
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"art/tracks/port-aurora"/(NAME+".blend")),compress=True)
for label,layer in layers.items():
    bpy.ops.object.select_all(action='DESELECT')
    parts = list(layer.objects)
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts)>1:
        bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    obj = bpy.context.object
    obj.name = obj.data.name = label
    obj.data.calc_loop_triangles()
    print(label,len(obj.data.loop_triangles),"triangles")
bpy.ops.export_scene.gltf(filepath=str(ROOT/"games/apex-grand-prix-godot/assets/tracks"/(NAME+".glb")),
                          export_format='GLB',export_animations=False,export_vertex_color='ACTIVE',
                          export_extras=False,export_yup=True)
