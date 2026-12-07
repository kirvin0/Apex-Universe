"""Build the Sierra Alta race equipment kit: blender -b -t 2 -P this_file."""
import math
from pathlib import Path
import bpy
from mathutils import Vector

REPO = Path(__file__).resolve().parents[2]
ART = REPO / "art/tracks/sierra-alta/sierra-alta-alpine-safety.blend"
EXPORT = REPO / "games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-safety.glb"
ART.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
material = bpy.data.materials.new("Alpine equipment / linear pigment")
material.diffuse_color = (.16, .168, .17, 1)
material.use_nodes = True
nodes = material.node_tree.nodes
bsdf = nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = .73
vc = nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Pigment"
material.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])

IRON = (.092, .106, .109)
MID = (.152, .173, .177)
STEEL = (.326, .371, .393)
LIME = (.61, .361, .085)  # Amber enamel and reflective pins
MILK = (.725, .760, .727)
GLASS = (.104, .188, .202)
RUBBER = (.031, .034, .032)
CONCRETE = (.292, .279, .235)
SHADOW = (.027, .031, .029)
ORANGE = (.68, .214, .03)
letters = {
    "A": ("010","101","111","101","101"), "L": ("100","100","100","100","111"),
    "P": ("110","101","110","100","100"), "T": ("111","010","010","010","010"),
    "V": ("101","101","101","101","010"), "0": ("111","101","101","101","111"),
    "7": ("111","001","010","010","010"), "2": ("111","001","111","100","111"),
}


class Mesh:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def surfaces(self, verts, faces, color):
        offset = len(self.v)
        self.v.extend(verts)
        for i, face in enumerate(faces):
            self.f.append(tuple(offset + k for k in face))
            tone = (.92, .85, 1.06, 1.01, .96, .91)[i % 6]
            self.c.append(tuple(min(1, k * tone) for k in color))

    def beam(self, a, b, w, d, color):
        delta = Vector(b) - Vector(a)
        mat = delta.to_track_quat("Z", "Y").to_matrix()
        center = (Vector(a) + Vector(b)) * .5
        zz = delta.length * .5
        vv = [(x*w*.5, y*d*.5, z*zz) for z in (-1, 1) for x,y in
              [(-1,-1),(1,-1),(1,1),(-1,1)]]
        self.surfaces([center + mat @ Vector(v) for v in vv],
                      [(3,2,1,0),(0,1,5,4),(4,5,6,7),(1,2,6,5),(2,3,7,6),(3,0,4,7)],color)

    def box(self, x, y, z, w, d, h, color):
        self.beam((x,y,z-h/2),(x,y,z+h/2),w,d,color)

    def rings(self, a, b, rings, color, n, cap):
        delta = Vector(b) - Vector(a)
        mat = delta.to_track_quat("Z", "Y").to_matrix()
        origin = Vector(a)
        vv = [origin + mat @ Vector((r*math.cos(2*math.pi*i/n),
                                    r*math.sin(2*math.pi*i/n),z*delta.length))
              for z,r in rings for i in range(n)]
        jn = len(rings)-1
        ff = [(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i)
              for j in range(jn) for i in range(n)]
        if cap:
            ff += [tuple(reversed(range(n))),tuple(jn*n+i for i in range(n))]
        self.surfaces(vv,ff,color)

    def tube(self, a, b, r, color, n=8, end=None):
        self.rings(a,b,[(0,r),(1,r if end is None else end)],color,n,True)

    def sign(self, label, y, z, size, color, x=0):
        start = x - size * (4*len(label)-1) * .5
        for char in label:
            for j,row in enumerate(letters.get(char,())):
                i=0
                while i < 3:
                    if row[i] == '0':
                        i += 1
                        continue
                    e=i+1
                    while e < 3 and row[e]=='1':
                        e+=1
                    self.box(start+size*(i+e-1)/2,y,z+size*(2-j),size*(e-i)-.003,.015,size-.003,color)
                    i=e
            start += 4*size

    def bake(self, name):
        data = bpy.data.meshes.new(name)
        data.from_pydata(self.v, [], self.f)
        data.update()
        data.materials.append(material)
        attr = data.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
        for poly, color in zip(data.polygons, self.c):
            for i in poly.loop_indices:
                attr.data[i].color = (*color, 1)
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        return obj


m = Mesh()
# Anchored foot, taper mast and ladder bay at back.
m.box(0,0,.03,1.66,1.57,.26,CONCRETE)
m.box(0,0,.17,.89,.86,.12,STEEL)
m.tube((0,0,.16),(0,0,5.25),.208,IRON,n=10,end=.129)
for z in (.40, .80, 4.52, 4.82):
    m.tube((0,0,z),(0,0,z+.065),.236 if z<1 else .166,LIME,10)
for x in (-.22,.22):
    m.tube((x,-.31,.45),(x,-.31,5.19),.030,STEEL)
for i in range(13):
    z=.56+i*.37
    m.tube((-.22,-.31,z),(.22,-.31,z),.018,STEEL,6)
for x in (-.35,.35):
    for y in (-.34,.34):
        m.tube((x,y,.224),(x,y,.281),.067,IRON,6)
m.box(0,0,5.11,1.44,1.24,.15,IRON)
m.box(0,.61,5.11,1.45,.055,.17,LIME)
for x in (-.70,.70):
    m.beam((0,-.06,4.52),(x,.42,5.1),.072,.09,MID)
    for y in (-.58,.57):
        m.tube((x,y,5.20),(x,y,5.70),.025,STEEL)
    m.tube((x,-.58,5.69),(x,.57,5.69),.024,STEEL)
m.tube((-.70,-.58,5.69),(.70,-.58,5.69),.026,STEEL)
# PTZ gimbal supports and a box-lens broadcast camera under a flared shade.
m.tube((.04,.15,5.17),(.04,.15,5.57),.22,MID,12)
for x in (-.26,.34):
    m.beam((x,.17,5.57),(x,.17,6.01),.101,.113,IRON)
    m.tube((x-.04,.17,5.97),(x+.045,.17,5.97),.111,STEEL)
m.box(.04,.12,6.00,.553,.63,.364,MID)
m.box(.04,.375,6.02,.475,.345,.415,IRON)
m.tube((.04,.555,6.024),(.04,.570,6.024),.148,SHADOW,16)
m.tube((.04,.571,6.024),(.04,.578,6.024),.116,GLASS,16)
m.tube((.04,.579,6.024),(.04,.58,6.024),.071,(.061,.107,.120),16)
m.beam((-.26,.17,6.23),(-.26,.536,6.24),.03,.026,LIME)
m.box(-.25,-.155,5.90,.08,.28,.13,MILK)
m.tube((.235,-.20,6.16),(.273,-.28,6.54),.015,IRON)
m.box(0,.293,4.24,.43,.075,.29,IRON)
m.sign("TV",.338,4.24,.041,MILK)
mast=m.bake("AlpineCameraMast")

m=Mesh()
# Split concrete service plinth with a raised working platform and broad windbreaks.
m.box(0,0,.045,2.88,2.45,.28,CONCRETE)
m.box(0,.16,.245,2.72,2.34,.16,MID)
m.box(0,-.62,1.19,2.60,.12,1.74,IRON)
for x in (-1.24,1.24):
    m.box(x,.13,1.19,.13,1.70,1.70,MID)
    m.box(x,.145,2.09,.105,1.60,.57,GLASS)
    m.box(x,.145,2.49,.129,1.63,.18,IRON)
    m.box(x,.85,1.64,.148,.115,2.65,STEEL)
    m.box(x,-.62,1.64,.148,.115,2.65,IRON)
    m.box(x+.002,.17,1.55,.146,1.57,.10,LIME)
m.box(0,.785,.72,2.59,.195,1.02,IRON)
m.box(0,.897,.98,2.35,.045,.09,LIME)
m.box(0,.782,1.296,2.72,.35,.095,STEEL)
m.box(0,-.62,2.09,2.57,.12,.58,GLASS)
m.beam((0,-.99,2.841),(0,1.18,3.148),2.93,.145,IRON)
m.box(0,1.18,3.079,2.95,.10,.19,MID)
for x in (-1.20,1.20):
    m.beam((x,.68,2.26),(x,1.04,3.04),.079,.088,STEEL)
m.box(-.93,1.237,3.077,.48,.012,.158,LIME)
m.sign("ALP",1.25,3.08,.026,IRON,-.91)
m.sign("07",1.237,3.08,.031,MILK,.98)
m.box(-.64,.305,1.149,.74,.447,.109,MID)
m.box(-.65,.254,1.323,.30,.101,.224,IRON)
# Simplified watchkeeper, tabard distinguishes from booth equipment.
m.box(.54,.155,1.60,.39,.245,.47,ORANGE)
m.box(.54,.285,1.51,.40,.02,.061,LIME)
m.tube((.54,.166,1.83),(.54,.166,2.06),.140,(.37,.252,.152),8,end=.126)
m.tube((.54,.184,2.025),(.54,.184,2.094),.15,MILK,10)
m.beam((.364,.177,1.72),(.333,.48,1.38),.107,.11,IRON)
m.beam((.713,.177,1.72),(.749,.491,1.40),.105,.111,IRON)
for x in (.438,.632):
    m.box(x,.143,1.165,.14,.181,.48,IRON)
    m.box(x,.187,.901,.147,.260,.084,SHADOW)
booth=m.bake("AlpineMarshalBooth")

m=Mesh()
# Twin rows of horizontal moulded tyres; visible holes, molded shoulders, rear anchor and carriage bolts.
for row in range(2):
    for i in range(6):
        x=(i-2.5)*.775+.065*row
        y=.37-.70*row
        for q in range(3 if row == 0 else 2):
            z=.087+q*.261-.029*row
            r=.401-.006*(i%3)
            c = LIME if row==0 and q==2 and i in (0,5) else RUBBER
            m.rings((x,y,z),(x,y,z+.238),
                    [(0,r*.62),(0,r*.86),(.16,r*.98),(.75,r),(.97,r*.89),
                     (1,r*.69),(.91,r*.60),(.15,r*.60),(0,r*.62)],c,n=10 if row == 0 else 6,cap=False)
m.box(0,.746,.362,4.66,.102,.189,IRON)
m.box(0,.752,.433,4.65,.118,.049,MID)
for i in range(6):
    x=(i-2.5)*.775
    for z in (.316,.399):
        m.tube((x,.799,z),(x,.824,z),.028,STEEL,n=6)
    if i%2==0:
        m.box(x,-.746,.408,.08,.109,.62,MID)
        m.box(x,-.776,.067,.201,.40,.095,STEEL)
m.box(0,.809,.366,.63,.026,.153,LIME)
m.sign("T2",.828,.366,.020,IRON)
tyres=m.bake("AlpineTyreProtection")

objs=[mast,booth,tyres]
for o in objs:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",use_selection=True,
                          export_texcoords=False,export_normals=True,export_materials="EXPORT")
for obj, x in zip(objs, (-4,0,5)):
    obj.location.x=x
    obj.data.calc_loop_triangles()
    print(f"ALPINE {obj.name} triangles={len(obj.data.loop_triangles)}")
bpy.context.view_layer.objects.active=mast
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ART))
