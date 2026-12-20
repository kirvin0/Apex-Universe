"""Blender -b --factory-startup --python tools/godot-assets/port_aurora_yard.py

Static foreground only. Layout coordinates (x, z, height) are in track metres.
The blend preserves individual pieces. Export joins each operating area, not
the entire port, so the camera can cull nearby and distant yards separately.

Detail study: Prithvi-Web/cinematic-city-blender, examples/harbour. Its
corner castings, door gear and gantry bracing informed this independent,
game-scale mesh kit. No upstream meshes or source files are copied here.
"""
import math
from pathlib import Path
import random
import struct
import zlib

import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
ASSET = ROOT / "games/apex-grand-prix-godot/assets/tracks"
STEM = "port-aurora-harbor-yard"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
mat = bpy.data.materials.new("Enamel and galvanized steel")
mat.use_nodes = True
paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
paint.layer_name = "Coating"
bsdf = mat.node_tree.nodes.get("Principled BSDF")
mat.node_tree.links.new(paint.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = .83

rng = random.Random(5748)
INK, STEEL, GLASS, WHITE, LIMESTONE = "223039", "526573", "1a404d", "eee7cf", "afa99c"
GOLD, OXIDE, TEAL, BLUE, TIRE = "e9a43c", "b64931", "247e80", "43678a", "202328"
FREIGHT = (OXIDE, TEAL, "8c3932", "315575", "326577", "b98538", "d3cdc0", "615350", "457166")
zones = {}
# UV.x reserves an integer for each finish. UV.y runs from bottom to top in Blender.
PLAIN, RIBS, CARGO, DOORS, WINDOW, PAVING, SHUTTER, HAZARD = range(8)


def rgb(code):
    return tuple(((int(code[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))


def zone(name):
    global group
    group = bpy.data.collections.new(name)
    scene.collection.children.link(group)
    zones[name] = group


class Kit:
    def __init__(self, label, x, z, y=0, angle=0):
        self.label, self.origin, self.angle = label, (x,-z,y), angle
        self.v, self.f, self.colors, self.uv = [], [], [], []

    def face(self, points, c, k=0, gain=1):
        start = len(self.v)
        self.v.extend([(x,-z,y) for x,z,y in points])
        self.f.append(tuple(range(start,len(self.v))))
        self.colors.extend([tuple(a*gain for a in rgb(c))+(1.,)]*len(points))
        self.uv.extend([(k+.05+.9*u,v) for u,v in
                        ([(0,0),(1,0),(1,1),(0,1)] if len(points)==4 else [(0,0)]*len(points))])

    def solid(self, bottom, top, c, k=0, roof=None, ends=None):
        for i in range(len(bottom)):
            j=(i+1)%len(bottom)
            self.face([bottom[i],bottom[j],top[j],top[i]],c,ends if ends and i%2 else k)
        self.face(top,roof or c,RIBS if k==CARGO else 0)
        self.face(bottom[::-1],c,0,.58)

    def box(self,x,z,y,w,d,h,c,k=0,roof=None):
        ring=[(x-w/2,z+d/2),(x+w/2,z+d/2),(x+w/2,z-d/2),(x-w/2,z-d/2)]
        self.solid([(a,b,y) for a,b in ring],[(a,b,y+h) for a,b in ring],c,k,roof,DOORS if k==CARGO else None)

    def flat(self,x,z,y,w,d,c,k=0):
        self.face([(x-w/2,z+d/2,y),(x+w/2,z+d/2,y),(x+w/2,z-d/2,y),(x-w/2,z-d/2,y)],c,k)

    def beam(self,a,b,width,c,depth=None):
        a,b = Vector(a),Vector(b)
        axis=(b-a).normalized()
        u=axis.cross(Vector((0,0,1) if abs(axis.z)<.95 else (1,0,0))).normalized()
        v=u.cross(axis)*(depth or width)*.5
        u *= width*.5
        rim=[u+v,v-u,-u-v,u-v]
        self.solid([a+r for r in rim],[b+r for r in rim],c)

    def tube(self,x,z,y,r,length,c,axis=2,n=12):
        def ring(t):
            out=[]
            for j in range(n):
                u=math.tau*j/n
                a,b=r*math.cos(u),-r*math.sin(u)
                out.append([(x+t,z+a,y+b),(x+b,z+t,y+a),(x+a,z+b,y+t)][axis])
            return out
        self.solid(ring(0),ring(length),c)

    def sign(self,x,z,y,text,h,side=1):
        # Stencil numerals on both approaches, with no mirrored back faces.
        self.box(x,z,y-.19*h,len(text)*.84*h+.32*h,.24,1.38*h,INK)
        for i,ch in enumerate(text):
            u=x+side*(i-(len(text)-1)*.5)*.84*h
            for n in ["012345","12","01643","01623","5612","05623","054326","012","0123456","012356"][int(ch)]:
                dx,dy,w,d=[(0,.94,.58,.12),(.25,.73,.11,.44),(.25,.27,.11,.44),
                           (0,.06,.58,.12),(-.25,.27,.11,.44),(-.25,.73,.11,.44),(0,.5,.56,.11)][int(n)]
                a,b=u+side*h*(dx-w/2),u+side*h*(dx+w/2)
                lo,hi=y+h*(dy-d/2),y+h*(dy+d/2)
                f=z+side*.16
                self.face([(a,f,lo),(b,f,lo),(b,f,hi),(a,f,hi)],WHITE)

    def finish(self):
        mesh=bpy.data.meshes.new(self.label)
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        col=mesh.color_attributes.new(name="Coating",type="FLOAT_COLOR",domain="POINT")
        col.data.foreach_set("color",[v for c in self.colors for v in c])
        mesh.color_attributes.active_color=col
        uv=mesh.uv_layers.new(name="Finish")
        uv.data.foreach_set("uv",[v for loop in mesh.loops for v in self.uv[loop.vertex_index]])
        obj=bpy.data.objects.new(self.label,mesh)
        obj.location=self.origin
        obj.rotation_euler.z=self.angle
        group.objects.link(obj)
        mesh.materials.append(mat)


def pad(x,z,w,d):
    p=Kit("Marshalling slab",x,z)
    p.flat(0,0,-.056,w,d,"777879",PAVING)
    for s in (-1,1):
        p.flat(0,s*(d/2-1),-.012,w-2,.27,"d9b469")
        p.flat(s*(w/2-1),0,-.012,.27,d-2,"d9b469")
    p.finish()


def lane(x,z,w,d):
    p=Kit("Service aisle",x,z)
    along=w>d
    for i in range(3,int(max(w,d))-2,9):
        a=i-max(w,d)/2
        p.flat(a if along else 0,0 if along else a,.014,4 if along else .23,.23 if along else 4,"ded5b4")
    p.finish()


def fence(x,z,w):
    p=Kit("Guard rail",x,z)
    for y in (.63,1.45):
        p.box(0,0,y,w,.15,.13,STEEL)
    count=math.ceil(w/5)
    for i in range(count+1):
        p.box(w*(i/count-.5),0,-.12,.21,.21,1.8,GOLD)
    p.finish()


def mast(x,z,h=26):
    p=Kit("Apron lights",x,z)
    p.box(0,0,-.2,2,2,1.7,LIMESTONE)
    p.box(0,0,1.5,.57,.57,h-1.5,STEEL)
    p.box(0,0,h-.4,6,1,.48,INK)
    for u in (-2.25,-.75,.75,2.25):
        p.box(u,0,h,1.35,.8,1,STEEL)
        for s in (-1,1):
            p.box(u,s*.42,h+.1,1.21,.07,.8,WHITE)
    p.finish()


def cargo_box(p,x,z,y,length,colour,serial):
    """One low-poly ISO box, built up from the corrugated body and hardware.

    The harbour example's useful detail is concentrated at corner castings,
    door gear and a few strong ribs. Keep that silhouette at game scale, with
    no unique materials or render-time shadows.
    """
    width,height=2.55,2.7
    p.box(x,z,y,length-.05,width-.045,height,colour,CARGO)
    # Keep a quarter of the repeated boxes as hero detail. The rest resolve
    # their ribs and door panels in the shared shader at a lower triangle cost.
    if serial % 4 != 0:
        return
    # Corner castings and longitudinal rails make stacked loads read as steel.
    for end in (-1,1):
        cx=x+end*(length/2-.19)
        for side in (-1,1):
            cz=z+side*(width/2-.16)
            for level in (.10,2.38):
                p.box(cx,cz,y+level,.38,.38,.29,STEEL)
            p.box(cx,cz,y+1.24,.22,.28,.18,colour,RIBS)
        # Door frame, locking bars and the center seam. The opposite end
        # stays closed, so the stack does not turn into a cage of bright trim.
        face_x=x+end*(length/2+.06)
        for side in (-1,1):
            p.box(face_x,z+side*.83,y+1.34,.105,.10,2.50,STEEL)
            for level in (.27,.79,1.31,1.83,2.35):
                p.box(face_x,z+side*.83,y+level,.14,.13,.12,"c5c0ae")
        p.box(face_x,z,y+1.34,.085,.075,2.48,INK)
        for level in (.66,1.76):
            p.box(face_x,z,y+level,.115,1.68,.065,STEEL)
    for side in (-1,1):
        rail_z=z+side*(width/2-.055)
        for level in (.12,2.50):
            p.box(x,rail_z,y+level,length-.40,.10,.12,STEEL)
        if serial % 8 == 0:
            p.sign(x,z+side*(width/2-.025),y+1.72,"%02d"%(serial%90+10),.34,side)


def block(x,z,cols,rows,levels,angle=0):
    p=Kit("ISO stacks",x,z,angle=angle)
    serial=round(abs(x)*29+abs(z)*17)
    for i in range(cols):
        for j in range(rows):
            # A few intentionally vacant bays break the otherwise rigid grid.
            if rng.random()<.105:
                serial+=1
                continue
            u,v=(i-(cols-1)/2)*13.2,(j-(rows-1)/2)*3.1
            n=max(1,levels-rng.choice([0,0,0,1,1,2]))
            halves=rng.random()<.19
            for t in range(n):
                for a in ([-3.08,3.08] if halves else [0]):
                    cargo_box(p,u+a,v,-.07+t*2.7,6 if halves else 12.2,
                              rng.choice(FREIGHT),serial+t*7+i*3)
            serial+=1
    p.finish()


def portal(x,z,code,paint,wide=32,h=24):
    p=Kit("Rail-mounted gantry "+code,x,z)
    for s in (-1,1):
        v=s*wide/2
        p.box(0,v,.5,16,2,1.5,INK)
        for u in (-6,6):
            p.box(u,v,-.14,3,2.6,1.6,STEEL)
            p.box(u,v,1,2.6,2.3,1.4,GOLD,HAZARD)
            for axle in (-1,1):
                p.tube(u+axle*1.0,v,.52,.62,.48,INK,0,10)
                p.tube(u+axle*1.0,v,.52,.30,.50,STEEL,0,8)
            p.beam((u,v,2),(u*.56,v,h),1.75,paint,2)
            p.beam((u,v,3),(-u*.54,v,h-.5),.40,paint)
            p.beam((u*.57,v,h-6),(u*.57,v-s*6,h),.86,paint)
        p.beam((-5.7,v,4.1),(5.7,v,4.1),.72,paint,1.8)
        p.beam((-5.5,v,4.4),(5.5,v,h-2.6),.48,paint,.7)
        p.beam((5.5,v,4.4),(-5.5,v,h-2.6),.48,paint,.7)
        p.box(0,v,h-1,10,2.2,2.2,paint)
        p.sign(0,v+s*1.38,h-1.12,code,2.4,s)
        p.box(s*3.4,0,h,2.24,wide+14,2.55,paint)
        p.box(s*3.4,0,h+2.55,2.4,wide+14,.33,WHITE)
        p.box(s*3.4,0,h+2.9,.18,wide+14,.76,STEEL)
    # A narrow service deck, handrails and rung ladder across the portal.
    p.box(0,0,h-2.8,13.4,wide+9,.24,STEEL)
    for z in (-wide/2-3.1,wide/2+3.1):
        p.box(0,z,h-1.7,13.2,.12,.12,GOLD)
        for u in range(-6,7,2):
            p.box(float(u),z,h-2.35,.10,.12,1.25,GOLD)
    for x in (-5.8,-4.6):
        p.beam((x,-wide/2,h-3),(x,-wide/2,h-13),.12,GOLD)
        p.beam((x,-wide/2-0.8,h-3),(x,-wide/2-0.8,h-13),.12,GOLD)
        for i in range(1,10):
            p.box(x,-wide/2-0.4,h-3-i,.12,.92,.11,STEEL)
    # Trolley, cab and four reeving lines over the clear centre aisle.
    p.box(0,0,h+2.92,10,6,1.1,STEEL)
    p.box(-1.3,0,h+4,5.9,4,2.7,WHITE,RIBS)
    p.box(4.75,.5,h-3,3.2,4.1,3.55,GLASS)
    p.box(4.75,.5,h-3.6,3.45,4.35,.87,GOLD)
    p.box(4.75,.5,h+.5,3.55,4.4,.45,WHITE)
    for a in (-1,1):
        for b in (-1,1):
            p.beam((a*2.2,b*1.5,h+3),(a*4.8,b*1.1,12),.095,INK)
    p.box(0,0,11.4,12.4,2.7,.87,GOLD,HAZARD)
    p.box(0,0,8.7,12.2,2.55,2.7,OXIDE,CARGO)
    for a in (-1,1):
        for b in (-1,1):
            p.box(a*5.25,b*1.0,8.9,.24,.25,1.8,STEEL)
            p.box(a*5.25,b*1.0,11.1,.35,.35,.30,WHITE)
    p.finish()


def line(x,z,cols,levels):
    width=cols*13.2
    for s in (-1,1):
        block(x,z+s*8,cols,3,levels)
        p=Kit("Gantry runway",x,z+s*16)
        p.box(0,0,-.09,width+7,.6,.18,STEEL)
        p.flat(0,-s*3,.04,width+5,.27,GOLD)
        p.finish()
    lane(x,z,width,5)

def hall(x,z,code,h,c,style=0,angle=0):
    p=Kit("Transit hall "+code,x,z,angle=angle)
    p.box(0,0,-.2,57,36,h+.2,c,RIBS,STEEL)
    p.box(0,0,-.2,57.6,36.4,2.1,"706f69")
    for s in (-1,1):
        p.box(0,s*18.15,h-5,56,.6,3,GLASS,WINDOW)
        p.box(s*28.62,0,h-5,.52,35,3,GLASS,WINDOW)
        p.box(0,s*18.3,h-1.6,58,.65,.86,WHITE)
        p.box(s*28.62,0,h-1.6,.68,36,.86,WHITE)
        for i in range(-27,28,9):
            p.box(i,18.42*s,0,.61,.8,h-.1,STEEL)
        for i in (-16,0,16):
            p.box(s*28.71,i,0,.72,.84,h,STEEL)
        p.sign(22*s,19.1*s,h-5,code,2.9,s)
        p.box(0,19.9*s,-.2,51,3.8,1.56,STEEL)
        p.box(0,21.82*s,1.05,51,.24,.31,GOLD,HAZARD)
        p.box(0,20.45*s,8.35,53,5.2,.54,"48616a")
        p.box(0,23.05*s,8.37,53,.22,.52,GOLD)
        for i in (-22,-13,0,13,22):
            p.box(i,18.5*s,1.35,6.65,.3,6.5,INK)
            p.box(i,18.69*s,1.4,6,.12,6,rng.choice([INK,"829093","607783"]),SHUTTER)
            p.box(i,18.95*s,7.63,2,.22,.27,WHITE)
            for u in (-3.46,3.46):
                p.box(i+u,19.12*s,1.38,.26,.38,1.64,GOLD)
        for i in (-18,-6,6,18):
            p.box(i,21.15*s,1.25,.39,.39,7.2,INK)
            p.beam((i,21.15*s,6.7),(i,22.9*s,8.4),.26,STEEL)
    # A sawtooth roof, north lights or a pair of broad gables.
    bays=[3,2,1][style]
    span=58/bays
    for j in range(bays):
        a,b=-29+j*span,-29+(j+1)*span
        mid=a+span*(.88 if style==0 else .5)
        for s in (-1,1):
            p.face([(a,s*18.4,h-.1),(b,s*18.4,h-.1),(mid,s*18.4,h+3)],c)
        for lo,hi,left,right,t in [(a,mid,h-.1,h+3,"596d76"),(mid,b,h+3,h-.1,GLASS if style==0 else "829494")]:
            p.face([(lo,18.8,left),(hi,18.8,right),(hi,-18.8,right),(lo,-18.8,left)],t,RIBS)
        p.box(mid,0,h+3,.65,38,.22,WHITE)
        for i in (-11,0,11):
            p.box(mid-2.7,i,h+1.6,3,5,1.6,"839496",RIBS)
    p.finish()


def ramp(x,z):
    p=Kit("Loading ramp",x,z)
    p.solid([(-3,6,-.2),(3,6,-.2),(3,-6,-.2),(-3,-6,-.2)],
            [(-3,6,1.36),(3,6,1.36),(3,-6,.05),(-3,-6,.05)],LIMESTONE)
    for s in (-1,1):
        p.beam((3*s,5.96,1.43),(3*s,-5.95,.11),.19,GOLD)
    p.finish()


def machine(x,z,angle,reach=True):
    p=Kit("Reach stacker" if reach else "Forklift",x,z,angle=angle)
    L=4.5 if reach else 2.4
    r=1.25 if reach else .79
    for a in (-1,1):
        for b in (-1,1):
            u,v=a*L*.66,b*(r+.58)
            p.tube(u,v-.46,r-.08,r,.92,TIRE,1,10)
            p.tube(u,v+b*.46-.08,r-.08,r*.55,.16,GOLD,1,8)
    p.box(0,0,r,L*2,r*2.7,1.6,GOLD,SHUTTER)
    p.box(-L,0,r,1.4,r*2.8,2.18,OXIDE,HAZARD)
    p.box(.35,0,r+1.58,2.28,2.35,2.34,GLASS)
    p.box(.35,0,r+3.89,2.62,2.6,.28,WHITE)
    for s in (-1,1):
        p.box(1.38,s*1.14,r+1.58,.2,.2,2.4,STEEL)
        if reach:
            p.beam((-3,s*1.1,2.3),(3,s*1.1,7.16),.52,STEEL)
            p.beam((-4,s*1.1,3.2),(8,s*1.1,9.25),.8,GOLD)
        else:
            p.box(L+.2,s*1.1,.08,.51,.44,6.18,INK)
            p.box(L+1.66,s*.83,.24,3.5,.27,.25,STEEL)
    if reach:
        p.box(8,0,8.56,2,10,1.04,INK)
        p.box(8,0,7.8,2.7,12.4,.78,GOLD,HAZARD)
    else:
        p.box(L+.23,0,5.7,.48,2.55,.47,STEEL)
    p.finish()


def trailer(x,z,angle,c):
    p=Kit("Terminal tractor",x,z,angle=angle)
    p.box(0,0,.82,17,2.6,.61,INK)
    p.box(-2,0,1.43,12.2,2.55,2.7,c,CARGO)
    p.box(6.76,0,1.25,3.48,2.92,1.83,WHITE)
    p.box(6.58,0,3.08,3.21,2.86,1.31,GLASS)
    p.box(6.58,0,4.39,3.44,2.94,.26,c)
    p.box(8.55,0,1.16,.19,2.56,1.45,STEEL,SHUTTER)
    for u in (-6.6,-5,3.67,7.2):
        p.tube(u,-1.47,.69,.76,2.94,TIRE,1,8)
    p.finish()


def stores(x,z):
    p=Kit("Cable drums and pallets",x,z)
    for i in (-3,0,3):
        p.tube(i,-1.4,1.35,1,2.8,INK,1)
        for v in (-1.6,1.4):
            p.tube(i,v,1.35,1.42,.19,"bc8c54",1)
            p.tube(i,v-.045,1.35,.4,.29,STEEL,1,8)
        for j in (0,1):
            p.box(i,3,j*1.9,2.65,2.6,.34,"88583d")
            p.box(i,3,j*1.9+.34,2.4,2.38,1.56,"c39962",RIBS)
            p.box(i,3,j*1.9+.37,.19,2.46,1.58,STEEL)
    p.finish()


def silo_bank(x,z):
    p=Kit("Grain transfer",x,z)
    p.box(0,0,-.2,46,22,3.6,STEEL)
    for u in (-16,-5.33,5.33,16):
        for v in (-5.25,5.25):
            p.tube(u,v,3.4,5.1,23,"c0c3bb",n=16)
            p.tube(u,v,21,5.17,1.65,TEAL,n=16)
            p.tube(u,v,26.4,5.2,.75,STEEL,n=16)
            p.tube(u,v,27.15,1.8,1.6,WHITE,n=8)
        p.box(u,0,27,1.5,17,1.3,STEEL)
    p.box(-28,0,-.2,10,15,37,TEAL,RIBS)
    p.box(-28,0,31,11,16,3,GLASS,WINDOW)
    p.box(-28,0,35,12,17,2,WHITE)
    p.box(-2,0,28.25,51,4.6,3.2,"859591",RIBS)
    p.beam((-27,0,31),(-64,0,8),4.6,STEEL,3)
    p.beam((-27,0,33),(-64,0,10),4.8,GOLD,.38)
    p.box(-51,0,0,1.3,2,16,STEEL)
    p.box(-65,0,-.1,10,16,9,"a7a48e",RIBS)
    p.finish()


def berth(x,z,hand,code):
    p=Kit("Luffing crane "+code,x,z,angle=hand*math.pi/2)
    for s in (-1,1):
        p.box(0,6*s,-.1,15,1.8,1.6,INK)
        for u in (-5.6,-2.8,0,2.8,5.6):
            p.tube(u,6*s,.55,.49,1.8,STEEL,1,10)
            p.tube(u,6*s,.55,.29,1.88,INK,1,8)
        for u in (-5,5):
            p.beam((u,6*s,1),(u*.61,3.9*s,9),1.6,STEEL)
        p.beam((-4,4*s,10),(-1,2*s,32),1.18,TEAL)
        p.beam((5,4*s,10),(-1,2*s,32),1.18,TEAL)
        p.beam((-1,2*s,32),(25,1.2*s,36),.17,INK)
        p.beam((25,1.2*s,36),(25,1.2*s,13),.125,INK)
    p.tube(0,0,8,7.3,2,GOLD)
    p.box(-4,0,10,12,9,5,TEAL,RIBS)
    p.box(-9,0,11,6,10,5,WHITE)
    p.box(4,0,12,5,6,4,GLASS,WINDOW)
    p.box(4,0,16,5.5,6.5,.52,WHITE)
    # Triangulated lattice and sheaves.
    for s in (-1,1):
        for y in (0,2.9):
            p.beam((3,1.2*s,11.1+y),(25,1.2*s,34.65+y),.43,GOLD)
        for j in range(10):
            p.beam((3+j*2.2,s*1.2,11.1+j*2.355+(j%2)*2.9),
                   (5.2+j*2.2,s*1.2,13.455+j*2.355+(1-j%2)*2.9),.29,GOLD)
        # Bolt the inspection walk directly to each side of the lattice.
        for j in range(11):
            a=3+j*2.2
            level=11.1+j*2.355
            p.beam((a,1.2*s,level),(a,2.25*s,level),.15,STEEL)
            p.beam((a,2.17*s,level),(a,2.17*s,level+1.12),.068,GOLD)
        p.beam((3,1.77*s,11.12),(25,1.77*s,34.67),.91,STEEL,.13)
        for up in (.56,1.12):
            p.beam((3,2.17*s,11.1+up),(25,2.17*s,34.65+up),.078,GOLD)
        # Motor intake louvers, cab sunshades and the counterweight gallery.
        p.box(-8.98,5.055*s,11.48,4.92,.17,3.98,INK)
        for j in range(8):
            p.box(-9,5.18*s,11.62+j*.44,4.72,.24,.14,STEEL)
        p.sign(-8.96,s*5.42,12.71,code,1.64,s)
        p.box(-5.4,s*5.53,10.96,13.8,1.41,.2,STEEL)
        for u in (-11.99,-9,-6,-3,0,1.38):
            p.box(u,6.17*s,11.14,.095,.095,1.12,GOLD)
            p.beam((u,4.35*s,9.95),(u,6.12*s,10.96),.17,STEEL)
        for up in (11.72,12.25):
            p.box(-5.4,6.17*s,up,13.65,.084,.085,GOLD)
        for u in (1.55,3.17,4.83,6.44):
            p.box(u,3.06*s,12,.14,.17,4.07,INK)
        p.box(4,3.21*s,15.78,5.52,.88,.18,TEAL)
        p.box(4,3.08*s,12.05,5.2,.25,.79,TEAL)
    p.box(-12.03,0,11.62,.12,8.52,3.45,STEEL)
    for j in range(8):
        p.box(-12.16,0,11.81+j*.4,.26,8.15,.105,INK)
    for j in range(4):
        p.box(-9.0,-3+j*2,16.0,4.53,1.46,.38,STEEL)
        p.box(-9.0,-3+j*2,16.38,4.16,1.06,.08,INK)
    p.box(25,0,35.6,1.5,3.6,2.2,OXIDE)
    p.box(25,0,12,1.6,4.2,1,GOLD,HAZARD)
    p.finish()

# Four existing waterfront footprints. Doors face the marshalling court.
for i,(x,h,wall,style) in enumerate([(-275,17,"8e9b97",1),(-115,25,"b05e40",0),
                                     (45,16,"729592",2),(205,23,"acaa98",1)]):
    zone("Transit%02d"%(i+1))
    pad(x,109,66,72)
    hall(x,120,"0"+str(i+1),h,wall,style)
    ramp(x,92)
    for s in (-1,1):
        for k in (7,17,26):
            p=Kit("Reverse bay",x+k*s,86)
            p.flat(0,0,.01,.23,18,WHITE)
            p.finish()
    stores(x+21,88)
    trailer(x-12,86,math.pi/2,rng.choice(FREIGHT))
    machine(x+9,84,math.pi/2,False)

# Cross aisles remain open between rail tracks and between neighbouring yards.
for i,(x,z,n,levels,offset,c) in enumerate([
        (-91,-72,9,4,-21,OXIDE),(-91,-12,9,3,33,TEAL),(-91,45,9,4,-40,GOLD),
        (54,-70,9,3,19,GOLD),(54,-12,9,5,-18,OXIDE),(54,45,9,3,36,TEAL),
        (216,-69,10,4,-31,TEAL),(216,-11,10,3,27,GOLD),(216,46,10,4,-11,OXIDE),
        (-306,36,11,3,41,TEAL)]):
    zone("RailBlock%02d"%(i+1))
    pad(x,z,n*13.2+16,46)
    line(x,z,n,levels)
    if i not in (1,3,7):
        portal(x+offset,z,str(11+i),c,h=23+2*(i%3))
    if i in (0,1,3,5,7,9):
        trailer(x-22 if offset>0 else x+25,z,math.pi if i%2 else 0,rng.choice(FREIGHT))
    fence(x,z-20,n*10)
    if i%3==0:
        mast(x+n*6.6+4,z+19)

zone("WestInspection")
pad(-365,109,95,84)
hall(-370,109,"05",12,"697f88",1,math.pi/2)
block(-331,116,4,3,3,math.pi/2)
trailer(-345,97,-math.pi/2,TEAL)
machine(-402,113,math.pi/2)
stores(-399,85)
mast(-323,79)
fence(-369,149,74)

zone("Customs")
pad(-203,101,68,80)
block(-218,95,5,4,4,math.pi/2)
block(-189,103,4,4,3,math.pi/2)
machine(-201,80,-math.pi/2)
trailer(-188,50,math.pi/2,OXIDE)
stores(-204,122)
fence(-205,138,52)
mast(-230,68,21)

zone("WestLift")
pad(-191,-101,48,48)
block(-199,-110,2,3,3)
block(-199,-93,2,2,2)
machine(-180,-102,math.pi/2)
stores(-179,-118)
zone("WestGate")
pad(-351,-93,89,52)
block(-353,-104,6,3,3)
block(-345,-84,4,2,2)
trailer(-355,-94,0,GOLD)
mast(-388,-111,23)

zone("GrainElevator")
pad(-65,-142,166,63)
silo_bank(-64,-142)
trailer(-66,-119,0,TEAL)
block(-8,-142,3,3,3,math.pi/2)
stores(-116,-121)
fence(-61,-169,133)
mast(-142,-162)
zone("NorthDispatch")
pad(66,-145,86,61)
hall(65,-148,"06",14,"9e7960",0)
stores(45,-120)
machine(97,-152,-math.pi/2,False)
zone("NorthColdChain")
pad(251,-145,127,59)
block(233,-159,6,4,4)
block(257,-130,7,3,3)
trailer(240,-144,math.pi,WHITE)
portal(225,-145,"24",BLUE,wide=45,h=25)
mast(310,-166)
fence(253,-172,103)
zone("EastSorting")
pad(358,-124,71,78)
hall(358,-130,"07",15,"638682",2)
machine(355,-97,0)
stores(379,-98)
zone("EastCrossdock")
pad(314,-72,39,48)
block(311,-72,3,4,3,math.pi/2)
machine(326,-71,-math.pi/2,False)
zone("EastYard")
pad(281,108,75,68)
block(261,105,4,3,3,math.pi/2)
block(301,108,4,3,4,math.pi/2)
machine(279,103,math.pi/2)
mast(312,78)
fence(280,139,65)
zone("EastRepair")
pad(524,-101,68,106)
hall(527,-108,"08",12,"958671",0,math.pi/2)
block(520,-65,4,3,3)
trailer(497,-117,-math.pi/2,TEAL)
zone("EastGate")
pad(519,64,50,82)
block(508,64,5,4,4,math.pi/2)
block(534,54,4,4,2,math.pi/2)
trailer(521,71,math.pi/2,BLUE)
mast(540,96)

# Working quays are behind the seawall. Keep sightlines to the channel.
for i,(x,z,w) in enumerate([(-319,260,86),(-171,253,66),(-74,257,49),(246,259,59)]):
    zone("Wharf%02d"%(i+1))
    pad(x,z,w,30)
    if i in (0,3):
        berth(x+(17 if i==0 else 0),z,-1,str(31+i))
        block(x-19,z,1,3,3)
        stores(x+(32 if i==0 else 17),z+5)
        machine(x+(32 if i==0 else 17),z-7,0,False)
    else:
        block(x,z+7,3,2,2)
        trailer(x,z-2,0,OXIDE)
        stores(x+12,z-9)
    fence(x,z-13,w-8)
zone("PierCargo")
for x in (132,164):
    p=Kit("Bound for export",x,273,.108)
    for u in (-6.5,6.5):
        for v in (-3,0,3):
            for j in range(1 if v==0 else 2):
                p.box(u,v,j*2.7,12.2,2.55,2.7,rng.choice(FREIGHT),CARGO)
    p.finish()


# Single shunting track between the two north blocks. End stops keep the
# siding wholly inside the yard. Crossings stay level with the service lanes.
zone("RailSiding")
p=Kit("Freight siding",64,-41)
p.flat(0,0,-.06,440,7,"5b6060",PAVING)
for s in (-1,1):
    p.box(0,s*1.14,-.07,440,.17,.22,"9d9990")
    p.box(219*s,0,0,.7,3.8,1.4,OXIDE,HAZARD)
for i in range(-216,218,3):
    p.flat(i,0,.018,.48,3.9,"413f39")
p.finish()
for i in range(13):
    p=Kit("Intermodal flatcar",-131+i*15,-41)
    p.box(0,0,.84,14.9,3.3,.55,OXIDE)
    for axle in (-5.2,5.2):
        p.box(axle,0,.1,3.5,2.95,.85,INK)
    if i!=7:
        p.box(0,0,1.39,12.2,2.55,2.7,rng.choice(FREIGHT),CARGO)
    p.finish()
p=Kit("Shunter",65,-41)
p.box(0,0,.89,17,3.5,.75,INK)
p.box(-2,0,1.64,12,3,2.88,GOLD,SHUTTER)
p.box(4,0,1.64,5,3.3,4,OXIDE)
p.box(4,0,4.35,5.1,3.38,1.26,GLASS)
p.box(4,0,5.61,5.5,3.7,.32,WHITE)
for axle in (-5,5):
    p.box(axle,0,.1,4,3.2,.9,TIRE)
p.finish()

# Truck exchange areas fill the gaps between the four transit halls.
for i,x in enumerate((-35,125),1):
    zone("Exchange%02d"%i)
    pad(x,110,82,69)
    lane(x-31,110,5,56)
    if i==1:
        block(x-14,115,4,4,3,math.pi/2)
        machine(x+2,100,-math.pi/2)
        block(x+21,115,4,4,4,math.pi/2)
        mast(x+33,137)
    else:
        for j in range(4):
            u=x-17+j*13
            p=Kit("Trailer stand",u,113)
            for s in (-1,1):
                p.flat(4*s,0,.015,.22,46,WHITE)
            p.finish()
            if j!=2:
                trailer(u,103+j*6,math.pi/2,rng.choice(FREIGHT))
        stores(x+12,132)
        machine(x+12,91,math.pi/2,False)
        fence(x,141,69)
        mast(x+36,80,20)

zone("Reefer")
pad(-551,123,52,105)
hall(-553,125,"09",13,"739497",1,math.pi/2)
trailer(-551,86,0,TEAL)
zone("TankService")
pad(190,-280,109,48)
for j in range(3):
    p=Kit("Day tank",159+j*26,-282)
    p.tube(0,0,-.2,10,14,LIMESTONE,n=20)
    p.tube(0,0,11.3,10.05,1.2,OXIDE,n=20)
    p.tube(0,0,13.8,10.23,.54,STEEL,n=20)
    p.tube(0,0,14.34,2,1.2,WHITE)
    p.box(0,10,0,.8,1.2,15,STEEL)
    p.finish()
trailer(188,-263,0,WHITE)
mast(233,-296)
zone("OuterWest")
pad(-351,-175,54,76)
block(-364,-172,5,3,4,math.pi/2)
block(-337,-172,4,4,3,math.pi/2)
machine(-351,-178,math.pi/2)
zone("CustomsStore")
pad(-163,-267,100,60)
hall(-170,-273,"10",14,"9c7967",0)
machine(-132,-247,0)
stores(-130,-280)



# Straddle carriers bridge a single row. The open lower frame keeps
# transverse sight lines at the eastern chicane and customs gate.
def carrier(x,z,code,colour):
    p=Kit("Straddle carrier "+code,x,z)
    for s in (-1,1):
        p.box(0,s*3.1,1.7,14,.9,1,STEEL)
        for u in (-5.3,5.3):
            p.tube(u,s*3.1-.49,.94,1,.98,TIRE,1,10)
            p.box(u,s*3.1,2.4,.95,1.04,11.3,colour)
            p.beam((u,s*3.1,8.5),(u*.42,s*3.1,13.2),.48,colour)
            p.beam((u*.9,s*1.1,13.2),(u*.9,s*1.1,8.8),.12,INK)
        p.box(0,s*3.1,13,14,1.54,1.43,colour)
        p.sign(0,s*4,13.13,code,1.04,s)
    p.box(0,0,13.1,12,5.8,.73,STEEL)
    p.box(0,0,8.5,12,2.8,.56,GOLD,HAZARD)
    p.box(4.5,0,13.8,3.8,4.6,2.63,GLASS)
    p.box(4.5,0,16.43,4,4.9,.26,WHITE)
    p.box(-2.6,0,13.8,5.3,3.7,1.8,"9caca7",RIBS)
    p.finish()


zone("ChicaneLift")
# Keep the two wheel tracks clear of the cargo cells on either side.
carrier(406.1,136,"41",GOLD)
zone("WestCheck")
pad(-524,-90,83,56)
block(-541,-102,3,3,3)
block(-514,-77,4,3,2)
trailer(-521,-90,0,WHITE)
portal(-517,-90,"25",TEAL,wide=40,h=21)
fence(-523,-115,65)

# Painted routes for trucks, separate from the racing surface and markings.
zone("TruckLanes")
for x,z,w,d in [(-18.5,16,8,102),(131,14,16,112),(53,16.8,132,9),(213,17,141,8),(-93,16.5,126,8),(66,-102,440,11)]:
    p=Kit("Truck lane",x,z)
    p.flat(0,0,-.056,w,d,"686c6c",PAVING)
    p.finish()
    lane(x,z,w,d)


def bake_shade():
    # Project static structures onto a half-metre occupancy chart. Only the
    # new yard slabs sample it. Neither the circuit nor the sea receives it.
    size=2304
    image=np.zeros((1280,size),np.uint8)
    bpy.context.view_layer.update()
    for group in zones.values():
        for obj in group.objects:
            world=obj.matrix_world
            vv=[world@v.co for v in obj.data.vertices]
            for p in obj.data.polygons:
                if max(vv[k].z for k in p.vertices)<.5:
                    continue
                points=[(round(1152+2*(v.x+1.73*v.z)),round(640-2*(v.y+1.26*v.z)))
                        for v in (vv[k] for k in p.vertices)]
                edges={}
                a,b=points[-1]
                for x,y in points:
                    for j in range(min(y,b),max(y,b)):
                        edges.setdefault(j,[]).append(round(a+(j-b+.5)*(x-a)/(y-b)))
                    a,b=x,y
                for j,u in edges.items():
                    if 0<=j<len(image):
                        image[j,max(0,min(u)):max(0,max(u))]=255
    def chunk(tag,raw):
        return struct.pack(">I",len(raw))+tag+raw+struct.pack(">I",zlib.crc32(tag+raw))
    raw=b"".join(bytes(1)+row.tobytes() for row in image)
    (ASSET/(STEM+"-shade.png")).write_bytes(bytes.fromhex("89504e470d0a1a0a")+
        chunk(b"IHDR",struct.pack(">IIBBBBB",size,len(image),8,0,0,0,0))+
        chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))


bake_shade()
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"art/tracks/port-aurora"/(STEM+".blend")),compress=True)
triangles=0
for name,collection in zones.items():
    bpy.ops.object.select_all(action="DESELECT")
    items=list(collection.objects)
    for obj in items:
        obj.select_set(True)
    bpy.context.view_layer.objects.active=items[0]
    if len(items)>1:
        bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj=bpy.context.object
    obj.name=obj.data.name=name
    obj.data.calc_loop_triangles()
    triangles+=len(obj.data.loop_triangles)
print(len(zones),"yard sections;",triangles,"triangles")
bpy.ops.export_scene.gltf(filepath=str(ASSET/(STEM+".glb")),export_format="GLB",
                          export_animations=False,export_vertex_color="ACTIVE",export_yup=True)
