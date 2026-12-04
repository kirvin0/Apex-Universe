"""Author two visual-only trackside landmarks in Blender (metres, +Y faces track)."""
import math
import random
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/apex-park/apex-park-full-lap-works.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-full-lap-works.glb"
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.context.preferences.filepaths.save_version = 0

def linear(hexcolor, value=1.0):
    c = [min(1.0, int(hexcolor[i:i+2],16)/255 * value) for i in (0,2,4)]
    return tuple(n/12.92 if n <= .04045 else ((n+.055)/1.055)**2.4 for n in c)+(1,)

paint = bpy.data.materials.new("Track furniture / opaque pigment")
paint.use_nodes = True
nodes=paint.node_tree.nodes
source=nodes.new("ShaderNodeVertexColor")
source.layer_name="Pigment"
shader=next(n for n in nodes if n.type=="BSDF_PRINCIPLED")
shader.inputs["Roughness"].default_value=.73
paint.node_tree.links.new(source.outputs["Color"],shader.inputs["Base Color"])

class Model:
    def __init__(self,seed):
        self.v=[]; self.f=[]; self.col=[]; self.r=random.Random(seed)
    def face(self,ix,h,shade=1):
        self.f.append(tuple(ix)); self.col.append(linear(h,shade))
    def box(self,p,size,h,taper=1):
        x,y,z=p; w,d,e=(a/2 for a in size); n=len(self.v)
        self.v.extend([(x-w,y-d,z-e),(x+w,y-d,z-e),(x+w,y+d,z-e),(x-w,y+d,z-e),(x-w*taper,y-d*taper,z+e),(x+w*taper,y-d*taper,z+e),(x+w*taper,y+d*taper,z+e),(x-w*taper,y+d*taper,z+e)])
        for ix,shade in [((3,2,1,0),.78),((0,1,5,4),.90),((1,2,6,5),.94),((2,3,7,6),1),((3,0,4,7),.97),((4,5,6,7),1.04)]:
            self.face([n+j for j in ix], h, shade)
    def section(self, xz, y0, y1, h):
        n=len(self.v); m=len(xz)
        self.v.extend((x,y,z) for y in (y0,y1) for x,z in xz)
        self.face((n+i for i in range(m)),h,.87)
        self.face((n+i+m for i in reversed(range(m))),h)
        for i in range(m):
            j=(i+1)%m
            self.face((n+i,n+i+m,n+j+m,n+j),h,.94)
    def beam(self,a,b,w,d,h):
        a,b=Vector(a),Vector(b)
        n=len(self.v)
        v=(b-a).normalized()
        u=v.cross(Vector((0,0,1))) if abs(v.z)<.94 else v.cross(Vector((0,1,0)))
        u=u.normalized()*w/2
        k=v.cross(u.normalized())*d/2
        self.v.extend(tuple(p+u*i+k*j) for p in (a,b) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)])
        for ix,v in [((3,2,1,0),.8),((0,1,5,4),.89),((1,2,6,5),.96),((2,3,7,6),1),((3,0,4,7),.91),((4,5,6,7),1.02)]:
            self.face([n+j for j in ix],h,v)
    def type(self,words,p,height,h):
        data=bpy.data.curves.new(words,'FONT')
        data.body=words
        data.size=height; data.align_x='CENTER'; data.align_y='CENTER'
        data.shear=.16; data.resolution_u=3
        node=bpy.data.objects.new(words,data)
        bpy.context.collection.objects.link(node)
        node.location=p; node.rotation_euler=(math.pi/2,0,math.pi)
        bpy.context.view_layer.update()
        evaluated=node.evaluated_get(bpy.context.evaluated_depsgraph_get())
        geo=evaluated.to_mesh()
        k=len(self.v)
        self.v.extend(tuple(node.matrix_world @ q.co) for q in geo.vertices)
        for f in geo.polygons: self.face([k+i for i in f.vertices],h)
        evaluated.to_mesh_clear()
        bpy.data.objects.remove(node,do_unlink=True)
    def finish(self,name):
        mesh=bpy.data.meshes.new(name+" geometry")
        mesh.from_pydata(self.v,[],self.f); mesh.update()
        mesh.materials.append(paint)
        colors=mesh.color_attributes.new(name="Pigment",type="FLOAT_COLOR",domain="CORNER")
        for p,c in zip(mesh.polygons,self.col):
            for ix in p.loop_indices: colors.data[ix].color=c
        mesh.color_attributes.active_color=colors
        node=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(node)
        mesh.calc_loop_triangles()
        print(name,len(mesh.loop_triangles),"triangles, Godot X/Y/Z extents",[(round(min(p[i]*sign for p in self.v),3),round(max(p[i]*sign for p in self.v),3)) for i,sign in ((0,1),(2,1),(1,-1))])
        assert len(mesh.loop_triangles) <= 6000
        return node

SLATE="303b40"; GRAPHITE="1e272d"; OFFWHITE="d5d9d4"; RED="be292e"; AMBER="db9255"; OAK="795a40"; STONE="8a8477"; PALE="d2c8a9"; ALLOY="717f83"

def control():
    b=Model(29)
    b.box((0,0,-.17),(11.5,7.44,.68),"575c5a")
    # Ground floor has visible separate bays under cantilevered second storey.
    b.box((0,-2.14,1.94),(9.70,2.24,4.12),"9a9990")
    b.box((-3.68,-.19,1.82),(2.72,4.21,3.98),"85847b")
    b.box((4.08,-.06,1.76),(2.05,4.10,3.89),"838681")
    b.box((.65,0,3.52),(8.2,5.55,.37),GRAPHITE)
    b.box((.58,2.10,.07),(8.91,2.8,.22),"777a73")
    for x in (-2.15,1.30,4.43):
        b.box((x,2.66,1.51),(.49,.56,3.03),"a6a69c",.92)
        b.box((x,2.97,.41),(.49,.064,.30),AMBER)
    for x,w in [(-.43,2.5),(2.88,2.49)]:
        b.box((x,.36,1.50),(w,.18,2.94),"32414a")
        for j in range(13):
            b.box((x,.470,.19+j*.215),(w,.055,.052),"4c575c")
        for sx in (x-w/2,x+w/2):
            b.box((sx,.46,1.51),(.085,.15,3.03),ALLOY)
    # Legitimate viewing gallery with angled six-pane front and mullions.
    b.section([(-3.78,3.69),(4.33,3.69),(4.63,6.80),(-4.3,6.80)],-2.64,.52,SLATE)
    for j in range(7):
        x=-3.51+j*1.22
        b.section([(x-.57,4.49),(x+.57,4.49),(x+.61,6.27),(x-.61,6.27)],.526,.557,("315764","426874","456874","2d4d56")[j%4])
        b.section([(x-.57,5.76),(x+.59,6.14),(x+.61,6.29),(x-.59,5.96)],.558,.573,("729393","6f8e93","66878c")[j%3])
        b.box((x-.62,.586,5.32),(.074,.131,1.91),GRAPHITE)
    for x in (-4.15,4.47):
        b.box((x,.563,5.43),(.27,.20,2.84),SLATE)
    b.box((.17,.77,4.05),(8.38,.29,.88),RED)
    for x in (-3.81,-3.33,-2.85):
        b.section([(x-.13,3.73),(x+.08,3.73),(x+.41,4.36),(x+.19,4.36)],.923,.942,OFFWHITE)
    b.type("RACE CONTROL",(.66,.932,4.09),.59,OFFWHITE)
    b.section([(-4.86,6.63),(5.16,6.83),(5.28,7.15),(-4.94,7.10)],-3.23,1.13,GRAPHITE)
    b.box((.16,.47,7.17),(9.78,.11,.08),ALLOY)
    for x in (-3.31,2.99):
        for y in (-2.69,.67):
            b.beam((x,y,6.47),(x+( .7 if x<0 else -.7),y,7.00),.11,.12,ALLOY)
    b.box((4.85,-1.7,4.18),(.54,1.34,.53),"827e71")
    b.beam((4.83,-1.58,6.78),(4.83,-1.58,8.95),.11,.11,ALLOY)
    b.beam((4.43,-1.58,8.30),(5.20,-1.58,8.30),.08,.08,ALLOY)
    for z in (.67,1.22,1.77,2.32,2.88):
        b.box((-4.88,2.11,z),(.32,.048,.024),"969287")
    for x in (-5.35,5.25):
        b.box((x,1.66,.47),(.19,.28,.97),RED,.78)
    for i in range(18):
        x=b.r.uniform(-4.89,4.44)
        b.box((x,2.77,.195),(b.r.uniform(.045,.17),.018,b.r.uniform(.014,.062)),"b1aca0")
    return b.finish("ChicaneRaceControl")

def woodland():
    b=Model(35)
    b.box((0,-.15,-.40),(11.58,6.86,1.11),"6f7163")
    # Horizontal irregular cut stone, deliberately not the Arena's concrete.
    for row in range(6):
        x=-5.58; z=.04+row*.315
        while x<5.43:
            w=min(5.58-x,b.r.uniform(.72,1.66))
            if w<.17: break
            b.box((x+w/2,2.64+b.r.uniform(-.064,.051),z),(w-.035,.47,.283),b.r.choice(["8e8779","958d7f","a19885","797669","898471","7f7d74"]),b.r.uniform(.87,.99))
            x+=w
    b.box((0,0,1.85),(11.23,6.37,.23),STONE)
    b.box((0,0,2.00),(10.80,5.69,.14),OAK)
    for i in range(14):
        b.box((-5.1+i*.78,0,2.076),(.76,5.49,.018),("9a7758","896b52","82614a")[i%3])
    # Maintenance stairs start behind the apron, ending on the oak balcony.
    for i in range(9):
        x=-5.54+i*.43
        b.box((x,3.03,.095+i*.216),(.53,1.30,.19),["8d887a","827d72","99917f"][i%3])
    for y in (2.43,3.63):
        b.beam((-5.78,y,.87),(-1.91,y,2.89),.104,.097,OAK)
        for i in (0,2,4,6,8):
            b.beam((-5.55+i*.43,y,.19+i*.216),(-5.55+i*.43,y,.97+i*.216),.10,.104,OAK)
    for x in (-3.52,-1.28,1.25,3.85):
        for y in (-2.09,2.09):
            b.box((x,y,3.38),(.24,.22,2.63),OAK,.84)
            b.box((x,y,2.20),(.35,.34,.26),STONE,.88)
            b.beam((x,y,3.86),(x+.46,.76*y,4.74),.17,.16,OAK)
    for x in (-3.5,-1.2,1.24,3.84):
        b.beam((x,2.18,4.64),(x,-.08,5.97),.17,.18,OAK)
        b.beam((x,-.08,5.97),(x,-2.43,4.58),.17,.18,OAK)
    # Standing-seam roof as overlapping shallow pans, long eaves and gable dappling.
    for i in range(12):
        x0=-4.53+i*.75
        for sign,tint in [(-1,"4e625d"),(1,"526560")]:
            hv=5.91
            low=4.52 if sign>0 else 4.44
            sections=[(x0,0,hv),(x0+.746,0,hv),(x0+.746,sign*2.83,low),(x0,sign*2.83,low)]
            start=len(b.v); b.v.extend(sections); b.face((start,start+1,start+2,start+3) if sign>0 else (start+3,start+2,start+1,start),tint)
            b.beam((x0,0,hv+.034),(x0,sign*2.85,low+.031),.040,.041,"68736e")
    for y,z in ((2.83,4.53),(-2.83,4.45),(0,5.97)):
        b.beam((-4.61,y,z),(4.62,y,z),.14,.20,"343e3a")
    b.box((1.17,-1.95,3.45),(3.86,.19,2.52),"796450")
    for x in (-.68,1.18,3.02):
        b.box((x,-1.825,3.43),(.085,.075,2.04),"a58969")
    for x in (.27,2.12):
        b.box((x,-1.826,3.44),(1.60,.021,1.66),"426367")
        for z in (2.95,3.65,4.18):
            b.box((x,-1.800,z),(1.65,.043,.066),"b78d70")
    for y in (2.58,-2.57):
        b.beam((-1.73,y,3.06),(5.16,y,3.06),.118,.11,OAK)
        for x in (-1.71,-.56,.59,1.74,2.89,4.04,5.15):
            b.beam((x,y,2.12),(x,y,3.06),.085,.09,OAK)
        b.beam((-1.78,y,2.49),(5.14,y,2.49),.054,.068,ALLOY)
    b.box((.07,2.655,2.87),(3.24,.095,.46),GRAPHITE)
    b.type("WOODLAND",(.05,2.715,2.91),.37,PALE)
    b.box((4.65,.76,2.26),(.58,.50,.40),"84725f")
    b.box((4.65,.76,2.48),(.47,.37,.09),"af8a5e")
    for x in (-5.2,5.16):
        b.box((x,1.88,.21),(.31,.41,.83),PALE,.90)
    return b.finish("WoodlandBridgeApproach")

objs=[control(),woodland()]
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_yup=True,export_vertex_color="ACTIVE",export_animations=False)
objs[1].location.x=14
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
