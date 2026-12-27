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
    "Inn": (("d8b684", 1), ("3a7970", 7), 8),
    "Chalet": (oak, ("496554", 7), 4.8),
    "Ranger": (("7c5938", 8), ("315148", 7), 3.5),
    "Aero": (("c5c6bb", 5), ("275c7e", 7), 9.5),
    "Clubhouse": (("48545a", 5), ("c64326", 7), 7.8),
}
homes = {"Ranger", "Chalet"}
office = {"DispatchLab", "Office", "Clubhouse", "Inn", "Weigh"}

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

# New structures use the same metre grid as the street addresses. Doors face
# local +Z, sills sit at zero. Large silhouette pieces live in the first
# batch. Handrails, fixings, mullions and fittings fade with the trim batch.
marine, spruce, copper = ("197486",2), ("315443",2), ("b76d42",2)
orange, rescue, ice = ("e36c28",2), ("b63126",2), ("e6e2d7",2)
larch, slate, rubber = ("c18e57",8), ("374148",5), ("232528",6)
safety, signal = ("edb635",2), ("ef4631",4)

def tube(a,b,r,mat,n=12,detail=False,end=None):
    """Round stock in any orientation, including tapered reducers."""
    a,b=Vector(a),Vector(b)
    v=(b-a).normalized()
    x=v.orthogonal().normalized()
    y=v.cross(x)
    ring=[x*cos(i*tau/n)+y*sin(i*tau/n) for i in range(n)]
    verts=[p+q*radius for p,radius in ((a,r),(b,end if end is not None else r)) for q in ring]
    faces=[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    layers[detail].shape(verts,faces+[tuple(reversed(range(n))),tuple(range(n,n*2))],mat)

def link(points,r,paint,detail=False):
    for a,b in zip(points,points[1:]):
        tube(a,b,r,paint,10,detail)

def hoop(x,y,z,r,bar,color,n=18,detail=True):
    link([(x+r*cos(tau*i/n),y+r*sin(tau*i/n),z) for i in range(n+1)],bar,color,detail)

def ladder(x,z,y0,y1):
    for s in (-1,1):
        box(x+s*.29,(y0+y1)/2,z,.06,y1-y0,.08,iron)
    for i in range(int((y1-y0)*3.1)):
        box(x,y0+i*.32,z,.61,.038,.06,zinc,True)

def fence(x,y,z,length,color):
    n=max(2,round(length/1.76))
    for j in range(n+1):
        box(x+length*(j/n-.5),y+.51,z,.077,1.08,.085,color,True)
    for dy in (.48,1.03):
        box(x,y+dy,z,length+.05,.073,.092,color,True)

def vent(x,y,z,w,h,paint=iron):
    box(x,y,z+.08,w+.16,h+.18,.16,paint)
    box(x,y,z+.175,w,h,.051,dark)
    for k in range(1,int(h*6)+1):
        box(x,y-h*.5+k*.155,z+.214,w,.054,.1,paint,True)

def fan(x,y,z,r):
    tube((x,y,z),(x,y,z+.14),r,zinc,18)
    tube((x,y,z+.13),(x,y,z+.17),r*.895,ink,18)
    for j in range(7):
        a=j*tau/7
        girder((x,y,z+.18),(x+r*.78*cos(a),y+r*.78*sin(a),z+.18),.24*r,.047,iron,True)
    tube((x,y,z+.17),(x,y,z+.235),r*.19,zinc,10,True)
    for k in range(-2,3):
        w=r*(1.68-.108*k*k)
        box(x,y+r*k*.28,z+.25,w,.03,.044,ink,True)

def drum(x,y,z,r,length,body,cap):
    # Cable or hose reel, face towards the road.
    for s in (-1,1):
        zz=z+s*length*.5
        tube((x,y,zz-.034),(x,y,zz+.034),r,cap,18)
        tube((x,y,zz-.056),(x,y,zz+.056),r*.24,iron,12)
        for k in range(6):
            a=k*tau/6
            dx,dy=r*.58*cos(a),r*.58*sin(a)
            tube((x+dx,y+dy,zz),(x+dx,y+dy,zz+s*.049),r*.093,ink,8,True)
    tube((x,y,z-length/2),(x,y,z+length/2),r*.83,body,16)
    for k in range(1,8):
        zz=z+length*(k/8-.5)
        tube((x,y,zz-.013),(x,y,zz+.013),r*.844,iron,14,True)

def bay_door(x,d,w,h,tone):
    # Recessed service doors. The top rail is close to the lintel instead
    # of projecting a loading-dock canopy over a neighbouring window.
    box(x,h/2,d+.074,w+.34,h+.38,.236,ink)
    box(x,h/2,d+.216,w,h,.101,(tone[0],9))
    box(x,h+.164,d+.238,w+.416,.302,.547,iron)
    for s in (-1,1):
        box(x+s*(w*.5+.086),h/2,d+.227,.13,h,.15,zinc,True)
        box(x+s*(w*.5+.083),.625,d+.257,.17,1.25,.23,warning,True)
    for j in range(3):
        q=x+(j-1)*w*.278
        box(q,h*.611,d+.286,w*.232,.466,.059,ink,True)
        box(q,h*.611,d+.33,w*.199,.339,.036,glass,True)
    box(x,.26,d+.292,w-.06,.16,.058,tar,True)
    box(x,1.03,d+.309,.42,.092,.129,ink,True)

def cabin(w,d,y,clad,accent,house=False):
    # Single flush volume from the rear to the entry, including a buried
    # stone course for the terrain fall. Sign face matches premises.gd.
    box(0,(y-1.42)*.5,0,2*w,y+1.42,2*d,clad)
    box(0,-.52,0,2*w+.2,1.91,2*d+.18,pad if not house else ("7e7869",11))
    box(0,y-.18,0,2*w+.16,.32,2*d+.2,accent)
    box(0,1.31,d+.081,2.1,2.71,.19,ink)
    for side in (-1,1):
        x=side*.473
        box(x,1.32,d+.203,.906,2.54,.063,accent,True)
        box(x,1.68,d+.252,.746,1.52,.045,glass,True)
        box(side*.122,1.15,d+.32,.049,.4,.083,zinc,True)
        box(side*(w-.12),y/2,d+.082,.203,y,.22,iron if not house else oak)
        box(side*1.25,2.18,d+.115,.21,.53,.26,ink,True)
        box(side*1.25,2.19,d+.26,.148,.36,.065,lamp,True)
        girder((side*1.33,2.28,d+.055),(side*1.33,2.84,d+.86),.084,.093,iron,True)
    box(0,2.88,d+.48,3.55,.14,1.14,ink)
    box(0,.039,d+.25,2.41,.132,.57,pad,True)
    sw=min(w*1.1,7.8)
    # The name panel is carried on the leading edge of the porch. Keep
    # every garage hood behind its plane, including oblique approaches.
    box(0,3.01,d+.636,sw+.08,.105,1.58,oak if house else iron)
    box(0,3.57,d+1.317,sw,.965,.195,ink)
    box(0,4.087,d+1.307,sw+.12,.092,.393,accent)
    box(0,3.087,d+1.362,sw+.05,.061,.17,accent,True)
    for s in (-1,1):
        a=s*sw*.403
        girder((a,4.04,d+.051),(a,3.13,d+1.276),.096,.092,iron,True)
        box(a,4.103,d+1.546,.46,.123,.36,ink,True)
        box(a,4.035,d+1.617,.38,.032,.144,lamp,True)
        # Recessed door pulls, aluminum kick plates and safety band on glass.
        box(s*.473,.22,d+.253,.882,.218,.048,zinc,True)
        box(s*.473,1.58,d+.286,.733,.048,.014,stone,True)
        box(s*.115,1.47,d+.317,.046,.53,.069,zinc,True)
        for t in (1,3):
            wall(t,s*d*.8,y*.51,w+.21,.13,y*.97,.18,oak if house else iron,True)
    if not house:
        box(-1.519,1.54,d+.111,.453,.63,.127,white,True)
        box(-1.519,1.72,d+.191,.431,.198,.047,rescue,True)
        for k in range(3):box(-1.519,1.529-.078*k,d+.182,.294,.033,.044,ink,True)
        box(1.508,1.33,d+.12,.345,.57,.131,ink,True)
        box(1.508,1.46,d+.191,.258,.174,.017,glass,True)
    else:
        for i in (-1,1):
            box(i*(w-.2),y*.51,-d-.084,.198,y,.22,oak)
            box(i*w,y-.45,0,.24,.31,d*2+.73,oak)
            box(i*(w+.15),y-.66,0,.19,.16,d*2+.81,zinc,True)
            tank(i*(w+.16),.14,-d*.92,.082,y-.77,zinc,9,detail=True)
    for k in (1,2,3):
        a,b=(w,d) if k==2 else (d,w)
        if house:
            for i in (-1,1):
                glazing(k,i*a*.46,1.97,b,min(a*.68,2.41),1.46,3,oak)
            wall(k,0,y-.37,b+.07,2*a,.15,.19,larch,True)
        else:
            glazing(k,-a*.18,y-.98,b,1.22*a,1.07,max(3,int(a*.82)))
            for i in (-1,1):
                wall(k,i*(a-.44),y*.5,b+.14,.12,y,.17,zinc,True)
            if k==2:
                wall(k,.5*w,1.48,b+.16,2.22,2.99,.23,ink)
                wall(k,.5*w,1.42,b+.3,2.,2.85,.068,("738082",9))
        if k!=2:
            wall(k,-a+.18,y/2,b+.16,.145,y,.18,iron,True)
        if not house and k==1:
            utility(k,a*.73,b,y-.18)

def cantilever(w,d,y,shade):
    box(0,y+.04,0,2*w+.93,.17,2*d+1.43,ink)
    box(0,y+.17,0,2*w+1.14,.19,2*d+1.53,shade)
    for k in (-1,1):
        box(0,y-.054,(d+.44)*k,w*1.62,.056,.11,lamp,True)

def pinwheel(x,y,z,tall):
    tank(x,y,z,.073,tall,zinc,9)
    tank(x,y+tall-.24,z,.121,.22,iron,9)
    for j in range(3):
        a=tau*j/3
        ex,ez=x+.51*cos(a),z+.51*sin(a)
        tube((x,y+tall,z),(ex,y+tall,ez),.036,iron,6,True)
        tank(ex,y+tall-.096,ez,.137,.199,ice,9,detail=True)
    box(x,y+tall-.64,z,1.27,.05,.058,zinc,True)
    box(x+.46,y+tall-.64,z,.33,.32,.053,orange,True)

def lookout(w,d,y,h,accent,wood):
    # Cross-braced watch room or concrete control cabin. The open part is
    # always on top of a closed ground floor, outside the vehicle envelope.
    top=h-3.54
    if wood:
        for i in (-1,1):
            for j in (-1,1):
                box(i*w*.53,(top+y)*.5,j*d*.57,.36,top-y,.36,oak)
            for s in (-1,1):
                girder((w*.53*s,y,d*.57*i),(-w*.53*s,top,d*.57*i),.2,.18,larch)
                girder((w*.53*i,y,d*.57*s),(w*.53*i,top,-d*.57*s),.19,.18,larch)
        ladder(-1.,d*.57+.29,y,top+.95)
    else:
        box(0,(top+y)*.5,0,w*1.06,top-y,d*1.12,precast)
    a,b=w*.695,d*.65
    box(0,top,0,2*a+1.72,.34,2*b+1.72,iron)
    box(0,top+1.48,0,2*a,2.92,2*b,accent)
    for k in range(4):
        length,back=(a,b) if k%2==0 else (b,a)
        glazing(k,0,top+1.78,back,2*length-.39,1.69,round(length*1.76))
    for i in (-1,1):
        fence(0,top+.13,(b+.78)*i,2*a+1.5,zinc)
    cantilever(a,b,h-.55,accent)
    tank(-a*.67,h-.38,0,.117,.4,signal,10)

def countryside(kind,w,d,h):
    if kind not in ("Survey","Winter","Patrol","WaterLab","Weather","Watch","Hide","Rescue","Saw","Launch"):
        return False
    timber=kind in ("Watch","Hide","Launch","Saw","WaterLab","Rescue")
    tone={"Winter":orange,"Patrol":marine,"Survey":safety,"Watch":spruce,
          "Weather":copper,"WaterLab":marine,"Rescue":rescue,"Launch":marine,
          "Hide":spruce,"Saw":oak}[kind]
    y=4.36
    clad=oak if timber else (stone if kind in ("Weather","Patrol") else ("768386",5))
    cabin(w,d,y,clad,tone,timber)
    if kind in ("Watch","Rescue"):
        cantilever(w,d,y,tone)
        lookout(w,d,y+.27,h,tone,kind=="Watch")
    elif kind in ("Winter","Saw","Launch","Hide"):
        gable(w,d,y,h-.22,clad,slate if kind!="Winter" else ("8e4230",5))
        if kind!="Hide":glazing(0,0,4.91,d,2.6,.6,3)
        for j in (-1,1):
            girder((j*w*.33,y-.19,d+.4),(j*w*.59,y+.76,d+.4),.15,.12,oak,True)
    else:
        cantilever(w,d,y,tone)
    for s in (-1,1):
        x=3.12*s
        if kind in ("Saw","Winter") or (s<0 and kind in ("Patrol","Launch","Rescue")):
            bay_door(x,d,2.71,3.04,tone)
        elif s>0 and kind in ("Launch","Rescue"):
            for j in range(6):
                box(x-.99+j*.393,1.66,d+.08,.316,2.38,.123,oak,True)
            box(x,2.93,d+.22,2.59,.138,.414,tone)
        elif kind=="Hide":
            glazing(0,x,2.02,d,2.78,.76,4,ink)
            for j in (-1,1):
                box(x,2.02+j*.64,d+.16,3.,.31,.27,larch)
            for i in range(8):
                box(x-1.28+i*.363,1.,d+.14,.13,1.22,.19,oak,True)
        else:
            glazing(0,x,1.97,d,2.38,1.5,3,tone)
            box(x,2.88,d+.34,2.91,.132,.84,tone)
        if kind in ("Weather","Survey","WaterLab","Patrol"):
            box(x,1.,d+.17,2.37,.11,.07,iron,True)
    if kind in ("WaterLab","Weather","Survey"):
        pinwheel(-2.81,y+.26,d-.84,h-y-.45)
        for j in range(3):
            p=Vector((.56+j*1.12,y+.65,1.))
            solid(p,Vector((.529,0,0)),Vector((0,.042,.016)),Vector((0,-.28,.72)),ink)
            solid(p+Vector((0,.066,.028)),Vector((.486,0,0)),Vector((0,.011,.004)),Vector((0,-.25,.68)),glass)
            box(p.x,y+.47,.92,.16,.55,.18,zinc,True)
        if kind=="Survey":
            for j in range(3):
                x=1.84+j*.39
                box(x,.65,d+.29,.31,1.21,.22,zinc,True)
                for n in range(5):box(x,.21+.22*n,d+.416,.29,.145,.05,[iron,oak,larch,stone,pad][n],True)
    if kind in ("Launch","Rescue"):
        # Nested clinker hulls, clinker seams and an oar tied to the gable wall.
        for j in range(2 if kind=="Launch" else 1):
            y0=1.39+j*.68
            tube((w+.2,y0,-1.2),(w+.2,y0,1.2),.29,(orange if not j else marine),10)
            for s in (-1,1):
                tube((w+.2,y0,s*1.2),(w+.2,y0+.17,s*2.35),.29,ice,10,end=.035)
                box(w+.25,y0-.35,s*.91,.67,.097,.12,iron,True)
        hoop(3.13,1.52,d+.4,.49,.114,orange,16,False)
        for s in (-1,1):
            box(3.13+s*.49,1.52,d+.4,.25,.18,.21,ice,True)
        box(3.13,1.52,d+.16,1.37,1.42,.16,marine)
    if kind=="Winter":
        for s in (-1,1):
            for j in range(8):
                box(s*4.68,.22+.38*j,d+.24,.16,.38,.16,orange if j%2==0 else ice,True)
    if kind=="Saw":
        tank(-3.,5.,-.8,.57,1.9,zinc,12)
        tank(-3.,6.87,-.8,.72,.68,iron,12,.25)
        tank(-3.,7.53,-.8,.24,.46,zinc,10)
        fan(0,6.21,d+.1,.75)
    if kind=="WaterLab":
        ladder(4.62,d+.31,.35,5.)
        for k in (-1,1):
            tank(2.53,y+.16,k*1.64,.72,1.59,zinc)
            tank(2.53,y+1.62,k*1.64,.763,.24,marine)
        link([(2.53,6.,-1.64),(2.53,6.54,-1.64),(2.53,6.54,1.64),(2.53,6.,1.64)],.113,iron)
    if kind=="Patrol":
        plant(-1.,4.62,-1.)
        for i in (-1,1):
            box(i*4.72,1.42,d+.22,.15,2.78,.089,warning)
    return True

def industry(kind,w,d,h):
    if kind not in ("Compressor","Grid","PortWatch","Pipeworks","KilnWorks","Coil","Plant","Quarry","Works"):
        return False
    tint={"PortWatch":safety,"Compressor":marine,"Grid":orange,"Coil":spruce,
          "Works":orange,"Pipeworks":marine,"KilnWorks":copper,"Plant":safety,"Quarry":orange}[kind]
    y=4.63 if h<11 else 5.52
    coating=brick if kind=="KilnWorks" else (precast if kind in ("Grid","Quarry") else ("818682",5))
    cabin(w,d,y,coating,tint)
    parapet(w,d,y)
    for s in (-1,1):
        x=s*(w*.5+.98)
        if kind in ("PortWatch","Works"):
            glazing(0,x,2.1,d,w-2.27,1.71,4)
        elif kind in ("Grid","Compressor") or (kind=="Pipeworks" and s>0):
            vent(x,2.,d,w-2.42,2.24,ink)
        else:
            bay_door(x,d,min(5.96,w-2.76),3.22 if y<5 else 3.78,tint)
        if kind!="PortWatch":
            box(s*(w-.47),1.,d+.19,.24,2.04,.2,warning,True)
    if kind=="PortWatch":
        lookout(w,d,y+.23,h,tint,False)
        for s in (-1,1):
            box(s*4.28,3.22,d+.54,4.87,.17,1.21,tint)
    elif kind=="Grid":
        # Laminated transformer banks with porcelain bushings and jumpers.
        for s in (-1,1):
            x=s*2.9
            box(x,5.25,-.68,3.2,1.25,2.14,iron)
            for i in range(-5,6):
                box(x+.26*i,5.32,.42,.089,1.16,.41,zinc,True)
            for i in (-1,0,1):
                u=x+.96*i
                tank(u,5.7,-.52,.083,1.14,copper,8)
                for j in range(5):tank(u,5.91+j*.164,-.52,.188,.104,stone,9,detail=True)
                if i==-s:
                    link([(u,6.83,-.52),(0,6.27,-.52)],.048,ink)
    elif kind in ("Compressor","Coil"):
        if kind=="Compressor":
            for i in (-1,1):
                x=w*.55*i
                for j in (-1,1):fan(x+.81*j,2.06,d+.28,.738)
                plant(2.94*i,4.76,-.38)
                link([(x,5.38,1.),(x,5.38,2.4),(i*.84,5.38,2.4),(i*.84,4.77,2.4)],.123,tint)
        else:
            monitor(w*1.14,4.05,y+.11,1.83,tint)
            for i in (-1,1):
                box(i*(w+.18),1.1,0,.24,1.48,d*1.37,iron,True)
                for n in range(4):
                    tube((i*(w+.29),.72+n*.31,-d*.61),(i*(w+.29),.72+n*.31,d*.61),.129,zinc,10,True)
    elif kind=="Works":
        # Offset paired site containers, twist locks and continuous balcony.
        box(0,6.49,-.54,w*1.78,3.28,d*1.36,("eee1c5",5))
        box(0,8.19,-.54,w*1.86,.24,d*1.45,tint)
        for i in (-1,1):
            for j in (-1,1):
                box(i*w*.877,6.53,-.54+j*d*.69,.21,3.43,.2,ink)
            for n in range(2):
                glazing(0,i*(1.71+2.69*n),6.56,d*.68-.54,1.93,1.64,2)
            glazing(1 if i>0 else 3,.55,6.35,w*.89,3.91,1.81,4)
        fence(0,4.92,d-.32,w*1.91,safety)
        ladder(-w+.4,d+.38,.5,5.78)
    elif kind in ("Plant","Quarry"):
        for s in (-1,1):
            x=2.84*s
            # Hopper, reducer, fill pipe, filter cap, inspection rings.
            if kind=="Plant":
                tank(x,5.51,0,.64,1.59,iron,18,1.92)
                tank(x,7.1,0,1.92,5.32,precast,18)
                tank(x,12.42,0,1.92,.94,zinc,18,.64)
                tank(x,13.33,0,.56,.58,iron,12)
                for row in (7.4,11.21,11.84):tank(x,row,0,1.952,.31,tint,18)
                for i in (-1,1):
                    box(x+i*1.41,6.52,.94,.18,2.21,.2,iron)
            else:
                tank(x,5.55,0,.56,2.49,iron,8,2.68)
                tank(x,8.04,0,2.68,1.43,tint,8)
                tank(x,9.475,0,2.36,.063,tar,8)
                for i in (-1,1):
                    box(x+i*1.86,7.,1.43,.25,3.,.25,ink)
                    girder((x,5.5,1.55),(x+i*1.86,8.23,1.55),.18,.16,zinc)
        ladder(-w+.6,2.,y,h-.92)
        if kind=="Quarry":
            for j in range(-2,3):
                x=j*2.12
                box(x,10.64,-2.61,.14,4.92,.14,iron)
                if j<2:
                    girder((x,10.6,-2.4),(x+2.12,12.43,-2.4),.15,.17,orange)
            box(0,10.54,-2.15,10.83,.38,1.86,ink)
            box(0,12.63,-2.22,10.94,.37,1.99,iron)
            box(4.44,12.03,-2.08,2.37,2.87,2.27,tint)
            glazing(0,4.44,12.47,-.92,1.94,.96,2)
        else:
            fence(0,12.54,1.97,10.79,tint)
            box(0,12.48,2.,11.,.19,.96,iron)
    elif kind=="KilnWorks":
        for i in (-1,1):
            x=w*.56*i
            mill_stack(x,y,-1.,h-y-(1 if i>0 else 3))
            link([(x,8.,-.6),(x,8.,2.8),(x*.74,8.,4.11),(x*.74,5.65,4.11)],.53,iron)
            for k in range(3):tank(x*.74,6.+k*.87,4.11,.578,.132,zinc,12,detail=True)
        monitor(6.,d*1.65,y+.11,2.28,tint)
        fence(0,y+.34,d-.17,w*1.79,orange)
    elif kind=="Pipeworks":
        for i in (-1,0,1):
            x=6.48*i
            tank(x,5.57,-1,2.47,4.,zinc,20)
            tank(x,9.57,-1,2.47,1.01,iron,20,.89)
            tank(x,10.57,-1,.91,.52,tint,12)
            for level in (6.6,8.92):tank(x,level,-1,2.49,.28,tint,20)
            link([(x,7.9,.98),(x,7.9,3.3),(x,6.41,4.58),(x,5.63,4.58)],.36,iron)
            for a in (2.,3.):tube((x,7.9,a),(x,7.9,a+.18),.43,tint,12,True)
        ladder(-w+.44,d+.32,.42,y+1.23)
        fence(0,y+.33,d-.33,w*1.92,orange)
    return True

def circuits(kind,w,d,h):
    if kind not in ("AirRescue","Radar","Flight","RaceControl","TyreLab"):
        return False
    air=kind in ("AirRescue","Radar","Flight")
    tint=rescue if kind=="AirRescue" else marine if air else safety
    y=6.87 if kind=="AirRescue" else 4.58
    cabin(w,d,y,("c4c0af",5) if air else slate,tint)
    cantilever(w,d,y,tint)
    for s in (-1,1):
        x=(w*.5+1)*s
        if kind=="AirRescue":
            for i in (0,1):
                x=s*(4.97+i*5.13)
                bay_door(x,d,4.66,4.9,tint)
                # Reflective lintel beacons and hose cabinet on the jamb.
                for side in (-1,1):
                    box(x+side*2.08,4.59,d+.29,.242,.4,.126,ink,True)
                    box(x+side*2.08,4.6,d+.362,.144,.27,.059,lamp,True)
                if i==0:
                    box(s*2.21,1.48,d+.15,.66,.94,.33,rescue,True)
                    box(s*2.21,1.48,d+.336,.48,.74,.05,ice,True)
                    hoop(s*2.21,1.51,d+.375,.173,.044,rescue,12)
                box(x,3.55,d+.42,4.37,.23,.076,ice)
        elif kind=="TyreLab":
            bay_door(x,d,3.68,3.21,iron)
        else:
            glazing(0,x,1.9,d,w-2.2,1.94,int(w*.62),ink)
    if kind in ("AirRescue","RaceControl"):
        lookout(w,d,y+.31,h,tint,False)
        if kind=="RaceControl":
            for side in (-1,1):
                for i in range(10):
                    for j in range(2):
                        box(side*(3.99+i*.266),3.42+j*.266,d+.22,.266,.266,.15,ice if (i+j)%2==0 else ink,True)
        else:
            for k in (-1,1):
                for s in (-1,1):
                    box(k*(w-.38),5.24,d+.24,.49 if s<0 else 1.24,1.24 if s<0 else .49,.16 if s<0 else .17,ice)
    elif kind=="Radar":
        # Lattice aerial with a slanted parabolic reflector and feed horn.
        for k in (-1,1):
            for j in (-1,1):
                girder((k*2.5,y,j*2.5),(k*.86,10.,j*.86),.27,.27,iron)
                girder((k*2.5,y,j*2.5),(-k*.86,10.,j*.86),.14,.12,rescue)
        box(0,10.,0,4.76,.29,4.65,zinc)
        fence(0,10.12,2.22,4.62,rescue)
        tank(0,10.,0,1.,1.45,ink)
        c=Vector((0.,11.67,0.))
        x=Vector((1,0,0))
        v=Vector((0,.63,.777)).normalized()
        yaxis=v.cross(x)
        def dish(a,t):
            return c+t*(x*cos(a)+yaxis*sin(a))+v*(t*t*.085)
        N=32
        verts=[dish(i*tau/N,.18+.81*j) for j in range(5) for i in range(N)]
        faces=[(j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i) for j in range(4) for i in range(N)]
        layers[0].shape(verts,faces,ice)
        for j in range(8):
            a=tau*j/8
            tube(dish(a,3.41),c+v*3.47,.038,iron,7,True)
        tube(c+v*3.1,c+v*3.65,.24,rescue,10)
        plant(-5.17,y+.33,-.74)
    elif kind=="Flight":
        box(0,6.64,-.51,1.71*w,3.48,1.52*d,precast)
        for k in range(4):
            a,b=(w*.855,d*.76) if k%2==0 else (d*.76,w*.855)
            glazing(k,(0,.51,0,-.51)[k],6.78,b+(-.51,0,.51,0)[k],2*a-.52,2.04,int(a*1.15))
        box(0,8.56,-.52,w*1.79,.32,d*1.61,marine)
        fence(0,y+.4,d-.38,1.8*w,zinc)
    else:
        plant(0,y+.28,-.43)
        for k in (-1,1):
            box(k*4.3,5.12,0,3.91,.54,1.48,iron)
            for j in range(4):
                x=k*(3.14+j*.89)
                tank(x,4.81,2.22,.42,.82,tar,12)
                tank(x,5.64,2.22,.25,.02,ink,12)
    return True

def roadside(kind,width,length,height):
    # Ground footprint is a continuous piece of material: no collision over
    # empty space between two poles. Every pad extends down through the verge.
    w,d=width*.5,length*.5
    natural=kind in ("Trail","Cord","Buoys")
    box(0,-.16,0,width,1.02,length,oak if natural else pad)
    box(0,.35,0,width+.048,.14,length+.048,larch if natural else precast)
    if kind=="Trail":
        for s in (-1,1):
            box(s*1.52,1.59,0,.19,2.52,.23,oak)
            box(s*1.52,2.39,0,.237,.21,.25,safety,True)
            girder((0,3.38,0),(s*1.98,2.88,0),.161,2.12,spruce)
            girder((s*1.52,2.27,.14),(s*.82,3.01,.14),.125,.122,larch,True)
            box(0,1.85,s*.08,2.86,1.48,.14,ink)
            box(0,1.86,s*.172,2.59,1.26,.072,precast,True)
            # Relief board, route trace, timber frame and folded bench.
            for j in range(10):
                a=-1.12+j*.209
                v=lambda u:1.75+sin(5*u)*.16+u*.14
                girder((a,v(a),s*.226),(a+.21,v(a+.21),s*.226),.064,.027,marine,True)
            for x in (-1.,-.08,.7):
                box(x,v(x),s*.25,.128,.128,.025,rescue,True)
            for i in range(3):box(.32,2.36-i*.088,s*.226,1.51-i*.11,.044,.036,ink,True)
            box(0,.81,.62*s,2.84,.132,.52,larch)
            for x in (-1.,1.):box(x,.58,.59*s,.22,.46,.39,iron,True)
    elif kind=="Cord":
        for z in (-.68,.64):
            box(0,.53,z,3.81,.22,.19,ink)
            for s in (-1,1):box(s*1.69,1.03,z,.128,1.37,.13,orange)
        for j in range(3):
            for i in range(5-j):
                x=(i-(4-j)*.5)*.636
                y=.912+j*.546
                l=.85+.096*cos(i*4+j*9)
                tube((x,y,-l),(x,y,l),.304,oak,10)
                for s in (-1,1):
                    tube((x,y,s*l),(x,y,s*(l+.024)),.265,larch,10,True)
                    tube((x,y,s*(l+.023)),(x,y,s*(l+.036)),.107,copper,9,True)
    elif kind=="Snow":
        box(0,1.,0,3.35,1.24,1.66,orange)
        box(0,1.68,0,3.63,.18,1.89,ink)
        for s in (-1,1):
            box(s*.851,1.85,0,1.63,.16,1.84,safety)
            box(s*.86,1.88,.89,.34,.11,.14,ink,True)
            box(s*1.593,1.51,-.82,.094,2.43,.094,orange)
            box(s*1.593,2.45,-.82,.1,.26,.1,ice,True)
            box(0,1.,s*.843,3.26,.31,.05,warning,True)
    elif kind=="SurveyBench":
        for x in (-1.53,1.53):box(x,1.54,-.54,.135,2.37,.134,iron)
        box(0,2.93,0,3.62,.175,2.15,safety)
        box(0,2.77,-.52,3.17,.23,.26,ink)
        for x in (-1.,0.,1.):
            box(x,1.04,0,.87,1.26,1.69,iron)
            for z in (-.8,.8):box(x,1.02,z,.76,1.,.139,warning,True)
            tank(x,1.68,0,.37,.11,zinc,12)
            tank(x,1.79,0,.26,.27,[stone,pad,larch][int(x)+1],10,.12)
        box(0,2.74,.22,1.71,.067,.14,lamp,True)
    elif kind=="AirCart":
        box(0,1.19,0,3.27,1.57,1.48,ink)
        box(0,2.07,0,3.51,.21,1.72,marine)
        for s in (-1,1):
            box(s*1.56,1.21,.751,.12,1.45,.049,ice)
            drum(s*.919,1.18,.71,.46,.36,tar,marine)
            hoop(s*.919,1.1,.929,.346,.044,rubber,14)
            link([(s*.919,1.1,.952),(s*.519,.621,.951),(s*.391,1.19,.942)],.029,safety,True)
        box(0,1.5,.841,.74,.87,.21,zinc,True)
        box(0,1.67,.956,.55,.31,.037,glass,True)
        for x in (-.19,0.,.19):box(x,1.29,.963,.079,.084,.052,lamp,True)
        tank(0,2.18,0,.105,.25,orange)
        # Recessed pressure gauges, needles and hose coupling sleeves.
        for s in (-1,1):
            x=s*.20
            tube((x,.966,.81),(x,.966,.89),.132,iron,14,True)
            tube((x,.966,.887),(x,.966,.907),.101,ice,14,True)
            girder((x,.966,.919),(x+s*.058,1.022,.919),.016,.016,rescue,True)
            box(s*1.52,.62,.795,.13,.21,.091,safety,True)
            # Forecourt bay markings wrap the plinth but are not colliders.
            lines(s*(w+.38),1.34,.113,2*d+3.46,safety)
            lines(s*(w-.018),d+3.07,.69,.113,safety)
        lines(0,-d-.39,width+.63,.113,safety)
    elif kind=="Reel":
        for s in (-1,1):
            box(s*.9,.57,0,1.59,.36,1.64,oak)
            drum(s*.9,1.57,0,.82,1.42,copper,larch)
            for x in (-.67,.67):box(s*.9+x,.87,0,.147,.46,1.61,safety,True)
    elif kind=="Buoys":
        for s in (-1,1):box(s*1.73,1.47,-.24,.15,2.13,.14,oak)
        box(0,2.59,-.18,3.88,.193,1.46,marine)
        box(0,1.69,-.34,3.64,1.42,.16,spruce)
        for i in (-1,0,1):
            hoop(1.13*i,1.72,-.075,.424,.105,orange,16,False)
            for s in (-1,1):box(1.13*i+s*.419,1.72,-.068,.217,.151,.22,ice,True)
        for j in range(5):
            tank((j-2)*.66,.44,.49,.263,.53,orange,10,.128)
            tank((j-2)*.66,.73,.49,.204,.107,ice,10,.18,True)
    elif kind=="Anemometer":
        tank(-.82,.29,0,.109,6.,zinc,10)
        tank(-.82,.39,0,.26,.89,ink,10)
        box(.56,.94,0,1.91,1.14,1.53,ice)
        vent(.56,.99,.776,1.5,.68)
        # Swivel cage and five open bands. Slot 29 carries the assembly in
        # the same local coordinates as the mast in finishes.gdshader.
        for j in range(4):
            a=tau*j/4
            tube((-.82,5.89,0),(-.42,5.89+.474*cos(a),.474*sin(a)),.017,(zinc[0],29),7)
        n=16
        for i in range(5):
            ring=[(-.42+.48*j,5.89+(.474-.059*j)*cos(k*tau/n),(.474-.059*j)*sin(k*tau/n))
                  for j in (i,i+1) for k in range(n)]
            faces=[(k,(k+1)%n,n+(k+1)%n,n+k) for k in range(n)]
            layers[0].shape(ring,faces,((orange if i%2==0 else ice)[0],29))
        tank(-.82,6.23,0,.116,.24,signal,9)
    elif kind=="Spare":
        for i in (-1,0,1):
            for j in range(4+i):
                x=i*1.16
                tank(x,.42+.396*j,0,.56,.384,rubber,16)
                tank(x,.62+.396*j,0,.566,.045,iron if j!=2 else safety,16,detail=True)
            tank(x,.42+.396*(4+i)-.012,0,.31,.018,dark,14,detail=True)
        for s in (-1,1):box(0,.681,s*.784,3.71,.25,.13,warning)
    elif kind=="StartWall":
        for s in (-1,1):
            box(s*1.68,1.86,0,.172,3.13,.24,iron)
            box(s*1.68,.91,0,.3,1.07,.38,warning)
        box(0,3.21,0,3.81,1.62,.59,ink)
        box(0,4.08,0,3.84,.174,1.15,safety)
        for i in range(-2,3):
            for j in range(2):
                tube((i*.68,2.86+.688*j,.27),(i*.68,2.86+.688*j,.421),.304,iron)
                tube((i*.68,2.86+.688*j,.415),(i*.68,2.86+.688*j,.46),.226,("742821",3),14)
                box(i*.68,3.13+.688*j,.5,.61,.077,.44,ink,True)
    else:
        raise ValueError(kind)

for key, model in KIT["models"].items():
    layers = [Batch(), Batch()]
    if key in KIT["fascia"]:
        props = (key, model[0]/2, model[1]/2, model[2])
        if not (countryside(*props) or industry(*props) or circuits(*props)):
            raise ValueError(key)
    else:
        make(key,*model)
    layers[0].export("Block"+key)
    layers[1].export("Trim"+key)
for key, model in KIT["features"].items():
    layers = [Batch(), Batch()]
    roadside(key,*model)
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
