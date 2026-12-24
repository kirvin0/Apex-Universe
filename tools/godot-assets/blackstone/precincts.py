"""Blender background authoring tool for Blackstone Valley, in metres.

The warehouse bays / glazed monitor, retail parapets and timber window
assemblies adapt Prithvi-Web/cinematic-city-blender (warehouse.py, mid.py
and houses.py). MIT notice in ../CINEMATIC_CITY_LICENSE.txt.
The game uses a single vertex-painted surface per module and two ranges.
Run with blender -b --factory-startup --python precincts.py.
"""
from pathlib import Path
from math import sin, cos, pi, tau
import json

import bpy
from mathutils import Vector

GAME = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot"
KIT = json.loads((GAME / "data/blackstone_premises.json").read_text(encoding="utf-8"))
bpy.ops.wm.read_factory_settings(use_empty=True)
paint = bpy.data.materials.new(name="District finishes")
paint.use_nodes = True
nodes = paint.node_tree.nodes
vcol = nodes.new("ShaderNodeVertexColor")
vcol.layer_name = "Finish"
paint.node_tree.links.new(vcol.outputs["Color"], nodes.get("Principled BSDF").inputs["Base Color"])

# (sRGB, finish) follows finishes.gdshader. Local forward is +Z.
ink, iron, zinc = ("263037", 2), ("535b5c", 2), ("b1b1a7", 2)
pad, precast, stone = ("716c65", 1), ("bcb5a7", 1), ("d8cfb9", 1)
glass, dark, tar = ("365367", 3), ("141b20", 0), ("373b3e", 6)
oak, brick = ("96663c", 8), ("ac6447", 11)
gold, lamp, red = ("e5a331", 7), ("ffe6ab", 4), ("b73927", 7)
white, warning = ("e8e4d7", 0), ("ffb932", 10)
# Main siding, fascia and eaves (roof apex is given in the catalogue).
palette = {
    "Transit": (("738592", 5), ("ec792b", 7), 10),
    "Millhouse": (brick, ("366267", 7), 17),
    "Crush": (("a9977d", 5), gold, 8),
    "Depot": (("b9b6aa", 5), ("315d78", 7), 9),
    "DispatchLab": (stone, ("278893", 7), 15),
    "Firetower": (("973f2d", 11), red, 8),
    "Tyre": (("48505b", 5), gold, 5.7),
    "Machine": (("586b6e", 5), red, 7.5),
    "Weigh": (precast, ("b95229", 7), 5.6),
    "Turbine": (("995943", 11), ("d29235", 7), 12),
    "Office": (precast, ("456378", 7), 9.6),
    "Stores": (("8b4838", 5), ("db9b44", 7), 5),
    "Cafe": (("734128", 11), ("b64431", 7), 4.9),
    "Inn": (("d8b684", 1), ("3a7970", 7), 8),
    "Chalet": (oak, ("496554", 7), 4.8),
    "Cottage": (("b98053", 8), ("943f2b", 7), 3.5),
    "Ranger": (("7c5938", 8), ("315148", 7), 3.5),
    "Aero": (("c5c6bb", 5), ("275c7e", 7), 9.5),
    "Clubhouse": (("48545a", 5), ("c64326", 7), 7.8),
}
homes = {"Ranger", "Cottage", "Chalet"}
office = {"DispatchLab", "Office", "Clubhouse", "Inn", "Cafe", "Weigh"}

class Batch:
    def __init__(self):
        self.verts, self.faces, self.rgba, self.uv = [], [], [], []

    def shape(self, vertices, faces, finish):
        index = len(self.verts)
        self.verts.extend((x, -z, y) for x, y, z in vertices)
        color, slot = finish
        rgba = [(int(color[i:i+2], 16) / 255.)**2.2 for i in (0, 2, 4)] + [1.]
        for face in faces:
            self.faces.append(tuple(i+index for i in face))
            self.rgba.extend(rgba * len(face))
            self.uv.extend([slot/32., .5] * len(face))

    def export(self, key):
        mesh = bpy.data.meshes.new(key)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        mesh.materials.append(paint)
        color = mesh.color_attributes.new(name="Finish", type="FLOAT_COLOR", domain="CORNER")
        color.data.foreach_set("color", self.rgba)
        mesh.uv_layers.new(name="Skin").data.foreach_set("uv", self.uv)
        assert not mesh.validate(clean_customdata=False), key
        obj = bpy.data.objects.new(key, mesh)
        bpy.context.collection.objects.link(obj)

FACES = [(0,3,2,1), (4,5,6,7), (0,1,5,4), (3,7,6,2), (0,4,7,3), (1,2,6,5)]

def solid(center, x, y, z, mat, detail=False):
    a = Vector(center)
    layers[detail].shape([a+i*x+j*y+k*z for k in (-1,1) for i,j in
                          ((-1,-1),(1,-1),(1,1),(-1,1))], FACES, mat)

def box(x,y,z,w,h,d,mat,detail=False):
    solid((x,y,z), Vector((w/2,0,0)), Vector((0,h/2,0)), Vector((0,0,d/2)), mat, detail)

def girder(a,b,w,d,mat,detail=False):
    # Beam or roof across a gable, local Z points along the ridge.
    a,b = Vector(a),Vector(b)
    v = (b-a)*.5
    k = Vector((0,0,1)) if abs(v.normalized().z)<.98 else Vector((1,0,0))
    j = k.cross(v).normalized()
    solid((a+b)*.5,v,j*w*.5,v.normalized().cross(j)*d*.5,mat,detail)

def tank(x,y,z,r,h,mat,n=12,top=None,detail=False):
    radii = [r, r if top is None else top]
    vertices = [(x+cos(tau*i/n)*rad,y+j*h,z-sin(tau*i/n)*rad)
                for j,rad in enumerate(radii) for i in range(n)]
    faces = [(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    faces += [tuple(reversed(range(n))),tuple(range(n,n*2))]
    layers[detail].shape(vertices,faces,mat)

def wall(side,x,y,z,w,h,d,mat,detail=False):
    # Four wall-local frames, X points right while outside facing each wall.
    if side==0:
        box(x,y,z,w,h,d,mat,detail)
    elif side==1:
        box(z,y,-x,d,h,w,mat,detail)
    elif side==2:
        box(-x,y,-z,w,h,d,mat,detail)
    else:
        box(-z,y,x,d,h,w,mat,detail)

def glazing(side,x,y,z,w,h,count,frame=ink):
    wall(side,x,y,z+.045,w+.24,h+.24,.15,frame)
    wall(side,x,y,z+.132,w,h,.064,glass)
    wall(side,x,y-h/2-.085,z+.15,w+.37,.12,.34,zinc,True)
    for i in range(1,count):
        wall(side,x+w*(i/count-.5),y,z+.19,.096,h,.12,frame,True)
    if h>1.5:
        wall(side,x,y+h*.23,z+.19,w,.083,.086,frame,True)

def shutter(x,z,w,h,color):
    box(x,h*.5,z+.105,w+.48,h+.55,.27,ink)
    box(x,h*.5-.05,z+.26,w,h+.14,.12,(color[0],9))
    box(x,h+.16,z+.42,w+.82,.4,.73,iron)
    for s in (-1,1):
        a = x+s*(w/2+.065)
        box(a,h*.5,z+.38,.16,h,.22,zinc,True)
        box(a,.71,z+.51,.27,1.42,.24,warning,True)
        girder((a,h-.69,z+.38),(a,h+.58,z+1.6),.105,.12,ink,True)
    box(x,h+.61,z+1.03,w+.96,.15,2.1,iron)
    for sign in (-1,1):
        # Dock seals and impact buffers at wheel height.
        box(x+sign*(w*.5-.27),.42,z+.42,.36,.83,.31,tar,True)
        box(x+sign*(w*.5-.27),.64,z+.586,.29,.135,.04,gold,True)
    box(x,h+.6,z+2.06,w+.96,.19,.09,color)
    for i in (-1,0,1):
        box(x+i*w*.28,h*.61,z+.35,w*.205,.49,.09,dark,True)
        box(x+i*w*.28,h*.61,z+.413,w*.173,.37,.045,glass,True)

def entrance(z,sign_w,color,house):
    # Leave all the space between apron and street open to the vehicle.
    box(0,1.29,z+.135,2.35,2.96,.29,ink)
    for s in (-1,1):
        box(s*.53,1.28,z+.31,.98,2.65,.085,color,True)
        box(s*.53,1.78,z+.37,.82,1.37,.07,glass,True)
        box(s*.175,1.12,z+.456,.058,.61,.09,zinc,True)
        box(s*1.38,1.55,z+.17,.24,.46,.32,iron,True)
        box(s*1.38,1.55,z+.347,.16,.29,.05,lamp,True)
    # Set unit signs beyond the shutter hoods so that even
    # a driver approaching diagonally can see their number.
    reach = .18 if house else 2.26
    box(0,2.91,z+(.83 if house else 1.18),3.8,.15,1.95 if house else 2.67,color)
    box(0,3.56,z+reach,sign_w,1.1,.37,ink)
    box(0,4.11,z+reach,sign_w+.08,.075,.39,color,True)
    if not house:
        for i in (-1,1):
            box(i*1.52,3.07,z+1.17,.12,.17,2.16,ink,True)
            girder((i*1.52,3.97,z+.06),(i*1.52,3.1,z+2.21),.09,.09,zinc,True)
            box(i*sign_w*.32,4.16,z+reach+.24,.49,.11,.44,ink,True)
            box(i*sign_w*.32,4.086,z+reach+.37,.39,.042,.14,lamp,True)
    box(0,.026,z+.42,2.67,.24,.97,pad,True)

def plant(x,y,z):
    box(x,y+.16,z,3.3,.32,2.64,ink)
    box(x,y+.76,z,3.1,.98,2.48,zinc)
    box(x,y+.73,z+1.26,2.55,.65,.1,iron,True)
    for k in range(5):
        box(x,y+.48+.126*k,z+1.336,2.6,.049,.12,ink,True)
    for s in (-1,1):
        tank(x+s*.77,y+1.23,z,.59,.13,ink,10,detail=True)

def utility(side,x,z,y):
    # A service riser, conduit, meter cabinet, roof outlet and weather hood.
    wall(side,x,y/2,z+.19,.19,y,.21,zinc,True)
    wall(side,x-.5,y-.23,z+.13,1.26,.19,.29,zinc,True)
    wall(side,x-.49,1.33,z+.24,1.44,1.83,.5,iron,True)
    wall(side,x-.49,1.33,z+.511,1.23,1.62,.08,zinc,True)
    for k in range(4):
        wall(side,x-.49,1.53+k*.121,z+.562,.79,.063,.046,ink,True)
    wall(side,x-.49,2.31,z+.38,1.68,.13,.98,ink,True)

def gable(w,d,y,apex,clad,roof):
    for s in (-1,1):
        a,b = s*(w+.55),d+.65
        layers[0].shape([(-w,y-.06,d*s),(w,y-.06,d*s),(0,apex,d*s)],
                        [(0,1,2) if s>0 else (2,1,0)],clad)
        girder((0,apex,0),(a,y,0),.24,b*2,roof)
        girder((0,apex,b),(a,y,b),.33,.16,iron,True)
        box(a,y-.1,0,.19,.3,2*b,iron)
    box(0,apex+.08,0,.28,.16,d*2+1.5,iron)

def parapet(w,d,y):
    box(0,y+.04,0,2*w+.21,.16,2*d+.21,tar)
    for s in (-1,1):
        box(w*s,y+.26,0,.25,.6,d*2+.23,zinc)
        box(0,y+.26,d*s,w*2,.6,.25,zinc)

def monitor(w,d,y,h,color):
    box(0,y+h/2,0,w,h,d,iron)
    for side in (1,3):
        glazing(side,0,y+h*.54,w/2,d-.78,h*.65,int(d/2))
    box(0,y+h,0,w+.74,.27,d+.72,color)

def mill_stack(x,y,z,height):
    tank(x,y,z,1.71,height,brick,14,1.14)
    for off in (.63,.78,.92):
        tank(x,y+height*off,z,1.8-.55*off,.64,stone,14)
    tank(x,y+height-.12,z,1.18,.24,ink)
    tank(x,y+height+.12,z,.95,.04,dark)

def grain_elevator(w,d,y,h,color):
    # Three conical silos, a bucket elevator and bridging truss, all inside the plot.
    for i in (-1,0,1):
        x,r = i*w*.623,w*.282
        tank(x,y,-1,r,h-y-6,zinc,20)
        tank(x,h-6,-1,r+.14,2.,iron,20,top=.9)
        for k in (y+.9,h-9):
            tank(x,k,-1,r+.065,.47,color,20)
        for k in range(1,6):
            tank(x,y+(h-y-6)*k/6,-1,r+.039,.126,iron,20,detail=True)
        for s in (-1,1):
            box(x+s*.36,h-3,-1,.16,2.1,.19,ink)
    box(-w*.68,(h+y)/2,d*.58,4.2,h-y,3.8,("657174",5))
    box(-w*.68,h-2,d*.58,4.51,2.02,4.04,color)
    box(-w*.68,h-2,d*.58+2,3.94,1.41,.2,glass)
    box(-w*.68,h-2.8,d*.27,1.78,1.43,d*.66,iron)
    for s in (-1,1):
        box(0,h-2.1+s*.81,-1,1.6*w,.28,2.14,ink)
        for k in range(10):
            girder(((k-5)*.16*w,h-2.85,-1+s*.94),((k-4)*.16*w,h-1.31,-1+s*.94),.16,.19,color)

def lines(x,z,w,d,mat):
    # A segmented ribbon, sampled against the actual valley height texture.
    count = max(1, round(max(w,d)))
    across = w > d
    vertices = []
    for i in range(count+1):
        a = i/count-.5
        for s in (-.5,.5):
            vertices.append((x+w*(a if across else s),.024,z+d*(s if across else a)))
    faces = [(j,j+1,j+3,j+2) if across else (j,j+2,j+3,j+1) for j in range(0,count*2,2)]
    layers[1].shape(vertices,faces,(mat[0],12))

def make(kind,width,length,h):
    w,d = width*.5,length*.5
    clad,color,y = palette[kind]
    box(0,(y-1.54)/2,0,width,y+1.54,length,clad)
    box(0,-.55,0,width+.21,2.31,length+.21,pad)
    box(0,y-.27,0,width+.17,.52,length+.19,color)
    # Downpipes, side-mounted brackets and vents break up the long returns.
    if kind not in homes:
        for k in (1,3):
            wall(k,-d*.85,y*.5,w+.37,.19,y,.21,iron,True)
            for i in range(1,int(y/2)):
                wall(k,-d*.85,i*2,w+.24,.32,.11,.49,zinc,True)
            if kind not in office:
                for j in (-1,1):
                    wall(k,j*d*.34,y*.44,w+.21,2.19,1.39,.38,ink,True)
                    for i in range(6):
                        wall(k,j*d*.34,y*.44-.51+.2*i,w+.45,1.96,.081,.19,zinc,True)
    entrance(d,min(width*.55,7.8),color,kind in homes)
    if kind in homes:
        gable(w,d,y,h,oak,(color[0],5))
        box(-.49*w,h-.42,-.26*d,.77,2.9,.81,brick)
        box(-.49*w,h+1.09,-.26*d,.9,.19,.93,ink)
        for k in range(4):
            a,b = (w,d) if k%2==0 else (d,w)
            for s in (-1,1):
                x = s*(a*.621)
                glazing(k,x,1.78,b,1.42,1.42,2,oak)
                for j in (-1,1):
                    wall(k,x+j*.96,1.78,b+.16,.39,1.62,.16,color,True)
                    wall(k,s*(a-.13),y*.5,b+.045,.21,y,.24,ink)
        # Small wall-side log cradle, well clear of the doorway.
        if kind!="Cottage":
            pos = w*.74
            for i in (-1,1):
                box(pos+i*.92,.31,d+.64,.12,1.32,1.21,iron,True)
            for j in range(3):
                for i in range(5-j):
                    x = pos+(i+j*.5-2)*.34
                    box(x,.09+.29*j,d+.59,.32,.282,1.07,oak,True)
                    box(x,.09+.29*j,d+1.14,.28,.241,.02,("c38759",8),True)
        if kind=="Chalet":
            for k in (0,2):
                glazing(k,0,5.13,d,3.04,1.45,3)
            box(0,4.39,d+.46,4.31,.2,1.2,oak)
            box(0,5.21,d+1,4.31,.15,.13,oak,True)
            for i in range(-5,6):
                box(i*.41,4.78,d+1,.096,.89,.096,oak,True)
        return
    if kind=="Turbine":
        gable(w,d,y,h,brick,("5b6769",5))
        mill_stack(-w*.64,y+1,-d*.61,16)
        glazing(0,0,13.07,d,9.,1.4,6)
        glazing(2,0,13.07,d,9.,1.4,6)
    elif kind=="Aero":
        # Eight full-width ribs form a vaulted roof, with closed end caps.
        pts = [(w*1.04*cos(i*pi/10),y+(h-y)*sin(i*pi/10)) for i in range(11)]
        for a,b in zip(pts,pts[1:]):
            girder((*a,0),(*b,0),.32,length+.89,("88969b",5))
            for s in (-1,1):
                girder((*a,(d+.45)*s),(*b,(d+.45)*s),.39,.19,color)
                layers[0].shape([(*a,d*s),(*b,d*s),(0,y-.06,d*s)],
                                [(0,1,2) if s>0 else (2,1,0)],clad)
        glazing(0,0,10.96,d,24,1.67,16)
    else:
        parapet(w,d,y)
        if kind=="Crush":
            grain_elevator(w,d,y,h,color)
        elif kind=="Transit":
            monitor(w*.62,length*.84,y,h-y,iron)
            for s in (-1,1):
                for i in (-1,1):
                    plant(w*s*.66,y+.13,i*d*.6)
        elif kind=="Millhouse":
            box(0,y+1.61,0,w*.66,3.24,length*.78,brick)
            monitor(w*.54,length*.71,y+3.16,1.56,iron)
            for i in (-1,1):
                plant(-w*.63,y+.14,d*.56*i)
            # Riveted tank carried on a braced rooftop frame.
            for s in (-1,1):
                for j in (-1,1):
                    a,b = w*.58+2*s,2*j
                    box(a,y+2.34,b,.29,4.51,.29,ink)
                    girder((a,y+.1,b),(a,y+4.41,-b),.17,.17,iron)
            tank(w*.58,y+4.41,0,3.12,4.34,("486d71",5),16)
            tank(w*.58,y+8.74,0,3.32,1.18,iron,16,.21)
            for i in (0,3.4):
                tank(w*.58,y+4.65+i,0,3.18,.23,zinc,16)
        else:
            plant(-w*.44,y+.13,-d*.37)
            if w>=10:
                plant(w*.49,y+.13,-d*.37)
            if kind in ("Firetower","DispatchLab","Clubhouse"):
                box(0,y+1.14,0,w*.73,2.42,d*.82,color)
                glazing(0,0,y+1.26,d*.41,w*.61,1.45,4)
                box(0,y+2.49,0,w*.82,.23,d*.91,ink)
                tank(1,y+2.58,0,.11,4.45,zinc,8)
                tank(1,y+6.97,0,.18,.28,("ff3920",4),8)
    if kind in office:
        floors = max(1,round(y/3.65))
        for k in range(4):
            a,b = (w,d) if k%2==0 else (d,w)
            for f in range(floors):
                t = y/floors*(f+.51)
                if f==0 and k==0:
                    for s in (-1,1):
                        glazing(k,s*(a*.5+1.11),2.02,b,a-3.23,1.88,max(2,int(a/2.5)))
                else:
                    glazing(k,0,t,b,2*a-1.88,1.86,int(a/1.1))
                if f>0:
                    wall(k,0,t-1.48,b+.12,a*2,.31,.52,color if f==1 else iron)
            if kind=="DispatchLab":
                for i in (-1,1):
                    wall(k,i*(a-.5),y*.5,b+.23,.44,y,.69,zinc)
        if kind in ("Inn","Cafe","Clubhouse"):
            for s in (-1,1):
                box(s*(w/2+1.16),3.29,d+.98,w-2.16,.24,2.34,color)
                box(s*(w/2+1.16),3.15,d+2.11,w-2.16,.19,.13,white,True)
    else:
        n = 2 if kind in ("Transit","Millhouse","Turbine","Aero","Depot") else 1
        span = (w-2.27)/n
        for sign in (-1,1):
            for i in range(n):
                xx = sign*(2.27+(i+.5)*span)
                shutter(xx,d,min(6.6,span*.79),min(5.83,y*.59),color)
        if kind=="Millhouse":
            for k in range(4):
                a,b = (w,d) if k%2==0 else (d,w)
                bays = round(a*.39)
                for i in range(bays):
                    xx = a*((i+.5)*2/bays-1)
                    for floor in range(3):
                        glazing(k,xx,8.52+floor*3.13,b,a*2/bays-.79,2.11,3)
                    wall(k,xx-a/bays+.11,11.67,b+.13,.39,10.14,.36,brick)
        elif y>7.8:
            glazing(0,0,y-1.45,d,width-2.,1.32,int(w))
        if kind!="Millhouse":
            for k in (1,2,3):
                a,b = (w,d) if k%2==0 else (d,w)
                for s in (-1,1):
                    glazing(k,.49*a*s,y-1.64,b,a-.89,1.48,int(a/1.47))
                for i in range(-2,3):
                    wall(k,a*.48*i,y*.5,b+.11,.23,y,.32,iron)
        # Secondary access faces the service lane. The extraction elbows,
        # loading hatch and heat exchanger all sit close to the plinth.
        if w>=8 and y>=6.:
            a = w*.47
            dock = min(5.41,w*.63)
            wall(2,a,1.91,d+.13,dock+.38,4.14,.28,ink)
            wall(2,a,1.8,d+.285,dock,3.98,.081,("667076",9))
            wall(2,a,3.97,d+.37,dock+.53,.31,.81,color)
            for s in (-1,1):
                wall(2,a+s*(dock/2+.065),.76,d+.333,.23,1.49,.21,warning,True)
            wall(2,-a,2.52,d+.19,dock,1.89,.41,iron)
            for k in range(7):
                wall(2,-a,1.79+.24*k,d+.43,dock-.2,.096,.18,ink,True)
            wall(2,0,2.92,d+.34,width*.11,.41,.42,zinc)
            for s in (-1,1):
                wall(2,s*width*.054,1.51,d+.33,.33,3.11,.36,zinc)
                wall(2,s*width*.054,.88,d+.33,.39,.2,.39,color,True)
                if y>8.6:
                    wall(2,s*a,y*.57,d+.22,dock*.81,.38,.45,ink)
                    wall(2,s*a,y*.57-.04,d+.47,dock*.73,.14,.08,lamp,True)
                    wall(2,s*a,y*.57-.44,d+.16,dock*.88,.16,.28,color)
        if kind in ("Machine","Firetower","Depot","Transit"):
            box(0,y-.69,0,width+.29,.27,length+.29,white)
    # Painted bays with an open centre lane, expansion joints and bump rails.
    if kind not in {"Crush","Stores"}:
        for i in (-1,1):
            a = i*w*.72
            for sign in (-1,1):
                lines(a+sign*1.69,d+3.26,.14,5.86,white if kind in office else gold)
            lines(a,d+.69,3.3,.15,white)
            if kind not in office:
                for j in range(3):
                    lines(a+i*.41*j,d+5.23,.19,1.24,gold)
    for k in (1,3):
        utility(k,d*.69,w,y-.27)
        wall(k,0,1.31,w+.16,length,.23,.09,color,True)
    for s in (-1,1):
        box(s*(w-.17),y/2,d+.17,.27,y,.32,ink)
        box(s*(w-.43),.91,d+.24,.25,1.81,.24,warning,True)

def retrofit(kind,width,length,y):
    # Keep both ends of all existing through-halls completely unobstructed.
    w,d = width*.5,length*.5
    if kind=="Tower":
        for s in (-1,1):
            box(0,1.52,s*(d+.1),2.88,3.54,.21,ink)
            for i in (-1,1):
                box(i*.68,1.62,s*(d+.23),1.25,2.88,.12,glass)
                box(i*1.93,2.66,s*(d+.29),.34,.38,.53,lamp)
            box(0,3.52,s*(d+.72),4.61,.26,1.82,zinc)
        return
    if kind=="Charge":
        # Two rooftop solar arrays. Keep the existing pumps and lanes intact.
        for s in (-1,1):
            for i in range(-4,5):
                box(4.39*i,6.69,s*5.61,4.2,.23,7.82,iron)
                box(4.39*i,6.83,s*5.61,4.04,.09,7.64,glass)
                for k in (-1,0,1):
                    box(4.39*i,6.89,s*5.61+k*1.81,4.13,.052,.045,zinc)
        return
    if kind=="Skeleton":
        for s in (-1,1):
            for y0 in (5.,9.67):
                box(0,y0+.11,s*12.77,37.5,.28,.14,gold)
                box(0,y0+1.01,s*12.77,37.5,.096,.11,gold)
                for k in range(-8,9):
                    box(k*2.26,y0+.54,s*12.77,.091,1.16,.11,iron)
            for k in (-9,0,9):
                box(k,1.29,12.58,1.03,1.66,.35,warning)
        return
    for side in (1,3):
        utility(side,d*.57,w,y-.41)
        if kind=="Shack":
            glazing(side,0,2.18,w,2.2,1.54,2,oak)
            continue
        wall(side,0,3.37,w+.23,1.62,1.38,.49,iron)
        for i in range(5):
            wall(side,0,2.92+i*.22,w+.51,1.35,.105,.17,zinc)
        for s in (-1,1):
            wall(side,s*d*.39,4.48,w+.25,1.02,.37,.69,ink)
            wall(side,s*d*.39,4.36,w+.52,.79,.19,.34,lamp)

for key, model in KIT["models"].items():
    layers = [Batch(), Batch()]
    make(key,*model)
    layers[0].export("Block"+key)
    layers[1].export("Trim"+key)
for key, model in KIT["retrofit"].items():
    service = Batch()
    layers = [service, service]
    retrofit(key,*model)
    service.export("TrimOld"+key)

bpy.ops.export_scene.gltf(
    filepath=str(GAME / "assets/blackstone/precinct.glb"),
    export_format="GLB",export_yup=True,export_animations=False)
