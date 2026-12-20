"""Build the Port Aurora harbor equipment: blender -b -t 2 -P this_file."""
import math
from pathlib import Path
import bpy
from mathutils import Vector

REPO = Path(__file__).resolve().parents[2]
ART = REPO / "art/tracks/port-aurora/port-aurora-harbor-works.blend"
EXPORT = REPO / "games/apex-grand-prix-godot/assets/tracks/port-aurora-harbor-works.glb"
ART.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
material = bpy.data.materials.new("Dockside painted steel / linear pigment")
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
LIME = (.303, .579, .035)
MILK = (.725, .760, .727)
GLASS = (.104, .188, .202)
RUBBER = (.031, .034, .032)
CONCRETE = (.292, .279, .235)
SHADOW = (.027, .031, .029)
ORANGE = (.68, .214, .03)
letters = {
    "M": ("101","111","111","101","101"),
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



TEAL=(.024,.233,.220)
LT_TEAL=(.085,.329,.297)
AMBER=(.904,.421,.028)
OXIDE=(.221,.133,.086)
PAINT=(.561,.559,.497)
WHITE=(.859,.837,.744)
LENS=(.894,.764,.478)
letters.update({
 "O":("111","101","101","101","111"),"R":("110","101","110","101","101"),
 "U":("101","101","101","101","111"),"S":("111","100","111","001","111"),
 "I":("111","010","010","010","111"),"N":("101","111","111","111","101"),
 "D":("110","101","101","101","110"),"C":("111","100","100","100","111"),
 "K":("101","101","110","101","101"),"B":("110","101","110","101","110"),
 "X":("101","101","010","101","101"),"1":("010","110","010","010","111"),
 "4":("101","101","111","001","001"),
 "E":("111","100","110","100","111"),"G":("111","100","101","101","111"),
})


def badge(m,label,y,z,size,color,x=0):
    start = -(4*len(label)-1)*size*.5
    facing = -1 if y > 0 else 1
    for char in label:
        for j,row in enumerate(letters.get(char,())):
            i=0
            while i < 3:
                if row[i]=='0':
                    i+=1
                    continue
                e=i+1
                while e < 3 and row[e]=='1':
                    e+=1
                m.box(x+facing*(start+size*(i+e-1)/2),y,z+size*(2-j),
                      size*(e-i)-.006,.018,size-.006,color)
                i=e
        start += 4*size


def bolts(m,x,z,y,pitch,n,col=STEEL):
    for i in range(n):
        xx=x+(i-(n-1)*.5)*pitch
        m.tube((xx,y,z),(xx,y+.04,z),.045,col,6)


def rail(m,x0,x1,y,z):
    for i in range(3):
        x=x0+(x1-x0)*i/2
        m.tube((x,y,z-.73),(x,y,z),.028,STEEL,6)
    for dz in (0,-.34):
        m.tube((x0,y,z+dz),(x1,y,z+dz),.028,TEAL,8)


def equipment(name,m,objects):
    objects.append(m.bake(name))


objs=[]
m=Mesh()
# Clear opening is bounded by the structural legs and a non-sagging truss.
for x in (-15.35,15.35):
    m.box(x,0,.10,2.24,2.96,.45,CONCRETE)
    m.box(x,0,.34,1.52,2.12,.17,OXIDE)
    for y in (-.87,.87):
        m.beam((x,y,.34),(x,y,9.08),.69,.55,TEAL)
        m.box(x,y,.95,.75,.66,.82,AMBER)
        m.box(x,y,.96,.784,.687,.22,IRON)
    for z in (1.45,3.54,5.63,7.72):
        m.beam((x,-.90,z),(x,.9,z+1.50),.15,.22,STEEL)
        m.beam((x,-.90,z+1.5),(x,.9,z),.14,.20,TEAL)
    for y in (-1.12,1.12):
        m.box(x,y,2.60,.79,.05,.51,IRON)
        badge(m,"P2",y*1.029,2.62,.067,WHITE,x=x)
    for dx in (-.59,.59):
        for y in (-1.02,1.02):
            m.tube((x+dx,y,.405),(x+dx,y,.485),.09,IRON,6)
for y in (-.89,.89):
    m.beam((-15.71,y,8.35),(15.71,y,8.35),.29,.40,TEAL)
    m.beam((-15.71,y,10.48),(15.71,y,10.48),.29,.32,LT_TEAL)
    for i in range(18):
        x=-15.3+i*1.70
        m.beam((x,y,8.46 if i%2==0 else 10.37),(x+1.70,y,10.37 if i%2==0 else 8.46),.16,.19,TEAL if i%3 else STEEL)
for i in range(10):
    x=-15.3+i*3.4
    m.beam((x,-.91,10.49),(x,.91,10.49),.15,.16,STEEL)
m.box(0,0,9.40,16.9,2.01,2.08,IRON)
for y in (-1.038,1.038):
    m.box(0,y,9.45,16.34,.04,1.69,TEAL)
    m.box(0,y*1.029,8.65,16.35,.04,.113,AMBER)
    badge(m,"PORT AURORA",y*1.052,9.67,.208,WHITE)
    badge(m,"GATE 02",y*1.057,8.93,.061,AMBER)
    for x in (-7.97,7.97):
        for z in (8.8,10.20):
            m.box(x,y*1.04,z,.052,.045,.052,STEEL)
for x in (-4.65,-2.32,0,2.32,4.65):
    m.box(x,0,8.25,.78,.39,.19,IRON)
    for y in (-.20,.20):
        m.box(x,y,8.25,.59,.025,.095,LENS)
equipment("HarborRaceGantry",m,objs)

m=Mesh()
# Adjacent operational checkpoint, not a lane-spanning collider.
m.box(0,0,-.02,7.05,4.55,.29,CONCRETE)
m.box(-.20,.31,.16,5.68,3.06,.105,IRON)
for i in range(12):
    m.box(-2.70+i*.453,.31,.216,.019,3.00,.013,OXIDE)
for y in (-1.21,1.84):
    m.box(-.20,y,.21,5.66,.08,.096,AMBER)
for x in (-2.70,2.35):
    m.box(x,-1.49,.33,.81,.70,.38,IRON)
    m.beam((x,-1.49,.45),(x,-1.49,4.28),.25,.27,STEEL)
    m.box(x,-1.49,1.21,.278,.31,.51,AMBER)
m.box(-.18,-1.49,4.29,6.12,.43,.98,TEAL)
m.box(-.18,-1.258,4.59,6.04,.05,.104,AMBER)
m.box(-.18,-1.258,3.99,6.04,.05,.076,STEEL)
# Push the badge to the visible side of the rear gantry.
for facing in (-1,1):
    m.box(-.19,facing*.245-1.49,4.29,5.65,.025,.52,IRON)
# Construct the visible-front sign at origin, then offset it toward the back support.
j=len(m.v)
badge(m,"PORT SCALE",1,4.29,.136,WHITE)
for i in range(j,len(m.v)):
    m.v[i].y -= 2.227
m.box(2.97,-.38,.88,.57,.60,1.42,TEAL)
m.box(2.97,-.036,1.15,.41,.097,.40,IRON)
m.box(2.97,.016,1.23,.29,.02,.12,LENS)
for i in range(3):
    m.box(2.84+i*.13,.018,1.052,.049,.025,.045,AMBER if i==0 else STEEL)
for i in range(5):
    m.box(-3.06+i*.195,1.91,.197,.16,.098,.015,IRON)
equipment("HarborWeighStation",m,objs)

m=Mesh()
m.box(0,0,.02,3.28,3.04,.27,CONCRETE)
for x in (-1.22,1.22):
    for y in (-.96,.96):
        m.beam((x,y,.13),(x*.91,y*.96,2.66),.156,.172,TEAL)
        m.box(x,y,.14,.319,.313,.08,OXIDE)
    m.beam((x,-.95,.35),(x,.92,2.49),.096,.10,STEEL)
m.box(0,0,2.52,3.11,2.53,.22,IRON)
m.box(0,1.24,2.54,3.17,.096,.28,TEAL)
m.box(0,1.30,2.57,1.29,.015,.19,AMBER)
badge(m,"TV",1.313,2.566,.035,IRON)
for y in (1.19,-1.17):
    rail(m,-1.45,1.45,y,3.42)
for x in (-1.43,1.43):
    m.tube((x,-1.17,3.42),(x,1.19,3.42),.038,TEAL,8)
# Ladder side and PTZ head.
for x in (-1.34,-.81):
    m.tube((x,1.36,.16),(x,1.36,3.35),.031,STEEL,8)
for i in range(10):
    z=.31+i*.25
    m.tube((-1.34,1.36,z),(-.81,1.36,z),.025,STEEL,6)
m.tube((.72,.60,2.62),(.72,.60,4.09),.073,TEAL,8)
m.box(.72,.55,4.1,.42,.24,.15,STEEL)
m.box(.72,.50,4.26,.60,.59,.33,IRON)
m.box(.72,.74,4.28,.65,.29,.395,TEAL)
for ya,yb,r,c in ((.89,.909,.153,IRON),(.91,.922,.125,GLASS),(.923,.924,.074,STEEL)):
    m.tube((.72,ya,4.26),(.72,yb,4.26),r,c,12)
m.box(.72,.61,4.489,.64,.59,.096,IRON)
m.box(-.80,-.77,3.01,.77,.53,.78,MID)
m.box(-.80,-.48,3.22,.62,.052,.107,AMBER)
equipment("HarborMarshalDeck",m,objs)

m=Mesh()
# Extruded concrete jersey wall with thickened feet and separate bolted fascia.
sections=[(-.54,.02),(.54,.02),(.54,.19),(.393,.23),(.22,.74),(.20,1.04),(-.20,1.04),(-.22,.74),(-.393,.23),(-.54,.19)]
vv=[(x,y,z) for x in (-2.28,2.28) for y,z in sections]
n=len(sections)
m.surfaces(vv,[tuple(reversed(range(n))),tuple(range(n,2*n))]+
           [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],CONCRETE)
for y in (-.228,.228):
    m.box(0,y,.855,4.36,.04,.242,IRON)
    for i in range(10):
        x=-1.944+i*.432
        m.beam((x-.052,y*1.101,.755),(x+.070,y*1.101,.949),.104,.026,AMBER)
    for x in (-2.08,2.08):
        m.box(x,y*1.14,.855,.078,.031,.067,STEEL)
for x in (-1.85,1.85):
    m.box(x,0,1.025,.218,.153,.04,TEAL)
equipment("HarborBarrier",m,objs)

m=Mesh()
m.box(0,0,.015,1.08,1.08,.23,CONCRETE)
m.tube((0,0,.115),(0,0,.231),.429,STEEL,10)
m.rings((0,0,.21),(0,0,.983),[(0,.31),(.28,.28),(.72,.249),(.82,.357),
                             (.96,.355),(1,.293)],IRON,12,True)
for z in (.76,.89):
    m.tube((0,0,z),(0,0,z+.049),.358,AMBER,12)
for i in range(6):
    x=.355*math.cos(i*math.pi/3);y=.355*math.sin(i*math.pi/3)
    m.tube((x,y,.235),(x,y,.32),.054,OXIDE,6)
m.tube((-.19,.06,.925),(.199,.06,.925),.174,TEAL,10)
equipment("HarborDockBollard",m,objs)

m=Mesh()
m.box(0,0,.04,1.01,1.01,.29,CONCRETE)
m.box(0,0,.21,.65,.65,.11,STEEL)
m.tube((0,0,.21),(0,0,8.65),.176,TEAL,10,end=.081)
m.tube((0,0,.24),(0,0,1.37),.207,IRON,10,end=.151)
for z in (.46,.71,1.02):
    m.tube((0,0,z),(0,0,z+.10),.220-(z-.46)*.064,AMBER,10)
for x in (-.25,.25):
    for y in (-.25,.25):
        m.tube((x,y,.26),(x,y,.31),.057,OXIDE,6)
m.beam((0,-.29,8.54),(0,1.09,8.54),.12,.113,STEEL)
m.beam((0,0,7.83),(0,.98,8.51),.073,.081,TEAL)
m.beam((0,1.04,8.58),(0,1.46,8.33),.78,.197,IRON)
m.beam((0,1.08,8.483),(0,1.438,8.265),.60,.046,LENS)
m.box(0,-.17,2.13,.37,.242,.53,MID)
m.box(0,-.023,2.18,.18,.018,.091,AMBER)
equipment("HarborInspectionLight",m,objs)


def container_side_badge(m, label, x, y, z, size, color):
    """Low-profile enamel lettering on the long corrugated sides."""
    facing = 1 if x > 0 else -1
    start = -(4*len(label)-1)*size*.5
    for char in label:
        for row_index,row in enumerate(letters.get(char,())):
            i=0
            while i < 3:
                if row[i]=='0':
                    i+=1
                    continue
                end=i+1
                while end < 3 and row[end]=='1':
                    end+=1
                m.box(x+facing*.012,y+facing*(start+size*(i+end-1)*.5),
                      z+size*(2-row_index),.027,size*(end-i)-.004,
                      size-.004,color)
                i=end
        start += 4*size


def container(name, pigment, serial, accent):
    """One reusable, detailed 40-foot container with real folded side ribs."""
    m=Mesh()
    body=tuple(pigment)
    shadow=tuple(max(.008,c*.64) for c in body)
    light=tuple(min(.95,c*1.22+.025) for c in body)
    # ISO shell and continuous top/bottom rails retain the existing 11.6 x 2.85 x 2.55m envelope.
    m.box(0,0,1.275,2.85,11.60,2.55,body)
    for x in (-1.432,1.432):
        m.box(x,0,.105,.094,11.47,.15,IRON)
        m.box(x,0,2.445,.094,11.47,.16,light)
        # Closely spaced folded sheet ribs; one mesh per colour keeps the yard instanced.
        for index in range(27):
            y=-5.15+index*.394
            rib=light if index%4==0 else shadow
            m.box(x*1.025,y,1.275,.076,.084,2.20,rib)
        for y in (-5.58,5.58):
            for z in (.19,2.36):
                m.box(x*1.06,y,z,.17,.19,.17,STEEL)
        # Factory markings and a small serial panel are geometry, not a flat decal.
        m.box(x*1.055,-3.66,1.79,.035,1.69,.55,IRON)
        container_side_badge(m,"MOTERRAIN",x*1.071,-3.66,1.88,.049,WHITE)
        container_side_badge(m,serial,x*1.071,-3.66,1.60,.064,accent)
        m.box(x*1.055,-.85,.29,.035,1.36,.14,accent)
    # Shallow, wide roof ribs catch light without tessellating the whole roof.
    for y in range(-5,6):
        m.box(0,y,2.568,2.72,.035,.035,STEEL if y%2==0 else MILK)
    # Twin end doors, latch rods, hinges, corner castings and stamped APEX plates.
    for y in (-5.79,5.79):
        m.box(0,y,1.275,2.60,.12,2.27,shadow)
        m.box(-.65,y*1.014,1.275,1.24,.035,2.12,body)
        m.box(.65,y*1.014,1.275,1.24,.035,2.12,body)
        for x in (-1.22,-.92,-.06,.06,.92,1.22):
            m.box(x,y*1.027,1.275,.047,.068,2.13,light if abs(x)>.1 else STEEL)
        for x in (-.99,.99):
            m.box(x,y*1.04,1.27,.075,.11,1.58,STEEL)
            for z in (.53,.82,1.11,1.40,1.69,1.98):
                m.box(x,y*1.02,z,.14,.12,.08,AMBER if z==1.40 else IRON)
        m.box(0,y,2.31,2.68,.09,.13,light)
        m.box(0,y,.24,2.68,.09,.13,light)
        m.box(0,y,1.91,1.22,.035,.45,IRON)
        badge(m,"MOTERRAIN",y*1.015,1.98,.045,WHITE)
        badge(m,serial,y*1.015,1.59,.069,accent)
    equipment(name,m,objs)


def container_lod(name, pigment, accent):
    """Low-polygon freight silhouette for batches beyond close viewing range."""
    m=Mesh()
    body=tuple(pigment)
    shadow=tuple(max(.008,c*.63) for c in body)
    m.box(0,0,1.275,2.85,11.60,2.55,body)
    for x in (-1.432,1.432):
        m.box(x,0,.105,.094,11.47,.15,IRON)
        m.box(x,0,2.445,.094,11.47,.16,STEEL)
        for index in range(10):
            y=-4.95+index*1.10
            m.box(x*1.025,y,1.275,.076,.085,2.20,shadow)
        m.box(x*1.055,-3.66,1.69,.035,1.52,.40,IRON)
        m.box(x*1.056,-.85,.29,.035,1.36,.14,accent)
        for y in (-5.58,5.58):
            for z in (.19,2.36):
                m.box(x*1.06,y,z,.17,.19,.17,STEEL)
    for y in (-5.79,5.79):
        m.box(0,y,1.275,2.60,.12,2.27,shadow)
        m.box(-.65,y*1.014,1.275,1.24,.035,2.12,body)
        m.box(.65,y*1.014,1.275,1.24,.035,2.12,body)
        for x in (-1.22,-.92,-.06,.06,.92,1.22):
            m.box(x,y*1.027,1.275,.047,.068,2.13,STEEL)
        for x in (-.99,.99):
            m.box(x,y*1.04,1.27,.075,.11,1.58,STEEL)
        m.box(0,y*1.04,2.31,2.68,.09,.13,STEEL)
        m.box(0,y*1.04,.24,2.68,.09,.13,STEEL)
    equipment(name,m,objs)


# Four shared colourways; each remains a single opaque surface and a single draw per spatial batch.
container("HarborContainerBlue",(.078,.202,.267),"A02",(.81,.66,.36))
container("HarborContainerOxide",(.355,.142,.094),"B17",(.91,.70,.38))
container("HarborContainerOchre",(.381,.286,.093),"C04",(.94,.82,.52))
container("HarborContainerTeal",(.113,.253,.207),"D11",(.75,.82,.70))
container_lod("HarborContainerBlueLOD",(.078,.202,.267),(.81,.66,.36))
container_lod("HarborContainerOxideLOD",(.355,.142,.094),(.91,.70,.38))
container_lod("HarborContainerOchreLOD",(.381,.286,.093),(.94,.82,.52))
container_lod("HarborContainerTealLOD",(.113,.253,.207),(.75,.82,.70))


def road_train(tanker):
    """Parked cab-over and twin-axle port trailer. Longitudinal axis is Y."""
    m = Mesh()
    shell = ORANGE if tanker else (.052,.295,.324)
    ink, rubber = (.019,.036,.047), (.013,.018,.018)
    window = (.052,.133,.178)
    m.box(0,0,.78,1.71,13.7,.32,IRON)
    m.box(0,-1.34,1.105,2.52,10.99,.22,STEEL)
    m.box(0,5.50,1.25,2.45,2.55,1.02,shell)
    m.box(0,5.48,2.28,2.38,2.44,1.14,ink)
    m.box(0,5.39,3.04,2.46,2.58,.43,shell)
    m.box(0,5.37,3.30,2.39,2.39,.14,MILK)
    m.box(0,6.69,2.27,2.18,.06,.93,window)
    m.box(0,6.76,2.82,2.47,.37,.11,IRON)
    m.box(0,6.79,1.32,1.68,.09,.69,ink)
    m.box(0,6.85,.68,2.51,.21,.33,MID)
    for i in range(5):
        m.box(0,6.85,1.09+i*.106,1.59,.05,.024,STEEL)
    for side in (-1,1):
        m.box(side*1.04,6.84,.92,.35,.08,.23,LENS)
        m.box(side*1.19,5.85,2.29,.047,1.47,.87,window)
        m.box(side*1.19,4.52,2.29,.079,.55,1.14,shell)
        m.box(side*1.23,5.27,1.61,.045,.30,.098,ink)
        m.box(side*1.21,6.71,2.22,.11,.14,1.17,shell)
        m.box(side*1.33,6.42,2.54,.48,.06,.056,MID)
        m.box(side*1.52,6.43,2.34,.19,.16,.52,ink)
        m.tube((side*.83,4.43,3.30),(side*.83,4.43,3.58),.101,AMBER)
        m.box(side*1.23,-1.4,.74,.075,4.04,.23,MILK)
        for k in range(9):
            m.box(side*1.267,-6.45+k*1.26,1.105,.05,.41,.094,AMBER)
        for y in (-5.85,-4.65,3.12,5.57):
            x = side*1.02
            m.rings((x-.215,y,.508),(x+.215,y,.508),
                    [(0,.45),(.12,.51),(.88,.51),(1,.45)],rubber,16,True)
            m.tube((x,y,.508),(side*1.25,y,.508),.29,STEEL,12)
            m.tube((x,y,.508),(side*1.27,y,.508),.164,IRON,10)
    if tanker:
        m.rings((0,-6.74,2.36),(0,3.98,2.36),
                [(0,.78),(.014,1.),(.042,1.18),(.958,1.18),(.986,1.),(1,.78)],MILK,32,True)
        for y in (-5.89,-3.65,-1.38,.88,3.11):
            m.tube((0,y-.06,2.36),(0,y+.06,2.36),1.201,STEEL,32)
        for side in (-1,1):
            m.box(side*1.18,-1.38,2.37,.054,9.91,.37,TEAL)
            m.box(side*1.18,-1.38,2.10,.05,9.91,.064,ORANGE)
            m.tube((side*.31,-6.89,.63),(side*.31,-6.89,3.78),.039,STEEL)
            m.tube((side*.31,-6.89,3.78),(side*.31,-5.24,3.78),.039,STEEL)
            m.box(side*.88,-6.86,.93,.47,.12,.19,ORANGE)
        for i in range(11):
            m.tube((-.31,-6.89,.74+.286*i),(.31,-6.89,.74+.286*i),.029,STEEL)
        m.box(0,-1.48,3.567,.89,9.69,.10,IRON)
        for y in (-4.65,-1.4,1.84):
            m.tube((0,y,3.59),(0,y,3.77),.32,STEEL,12)
    else:
        m.box(0,-1.39,2.59,2.45,10.62,2.76,MILK)
        m.box(0,-1.39,3.99,2.51,10.73,.11,STEEL)
        for side in (-1,1):
            x = side*1.23
            m.box(x,-1.39,2.4,.03,10.63,.93,shell)
            m.box(x,-1.39,1.78,.04,10.63,.15,LT_TEAL)
            for k in range(13):
                m.box(side*1.248,-6.63+k*.874,2.57,.026,.031,2.68,STEEL)
            container_side_badge(m,"PORT AURORA",side*1.265,-1.39,2.41,.105,WHITE)
            for dx in (.18,.96):
                m.tube((side*dx,-6.78,1.32),(side*dx,-6.78,3.89),.038,MID)
            m.box(side*1.14,-6.76,2.58,.17,.13,2.72,TEAL)
            m.box(side*.88,-6.86,.93,.47,.12,.19,ORANGE)
    equipment("QuayTanker" if tanker else "QuayReefer",m,objs)


def lighting_mast():
    m = Mesh()
    m.box(0,0,.26,1.41,1.41,.84,CONCRETE)
    m.box(0,0,.71,1.,1.,.112,IRON)
    m.tube((0,0,.76),(0,0,20.56),.318,STEEL,12,.139)
    for z, radius in ((1.03,.34),(2.21,.33),(9.5,.26),(16.4,.205),(19.9,.19)):
        m.tube((0,0,z),(0,0,z+.155),radius,IRON,12)
    m.box(0,.39,1.69,.76,.41,1.14,MID)
    for dx in (-.37,.37):
        bolts(m,dx,.83,-.39,.35,1)
    for y in (-.28,.28):
        for z in (19.8,20.63):
            m.box(0,y,z,6.45,.12,.132,MID)
        for i in range(10):
            m.beam((-3.2+i*.64,y,19.8+.83*(i%2)),(-2.56+i*.64,y,20.63-.83*(i%2)),.084,.08,STEEL)
        for x in (-2.96,2.96):
            m.beam((0,0,17.92),(x,y,19.82),.12,.14,MID)
    for x in (-2.64,-1.32,0,1.32,2.64):
        m.box(x,0,20.61,.108,.78,.11,STEEL)
        m.beam((x,.45,20.74),(x,.77,21.56),1.17,.23,IRON)
        for i in range(3):
            m.beam((x+(i-1)*.36,.588,20.79),(x+(i-1)*.36,.88,21.47),.318,.067,LENS)
        for j in range(4):
            m.box(x,.365+j*.077,20.90+j*.19,1.11,.12,.049,MID)
    equipment("QuayLightBank",m,objs)


road_train(False)
road_train(True)
lighting_mast()


def container_crane_detail(far=False):
    """Single opaque, vertex-painted gantry crane for the near 225 m LOD."""
    m=Mesh()
    INK=(.027,.031,.029)
    DARK_RUST=(.22,.11,.08)
    RUST=(.56,.19,.10)
    # Rail bogies and four portal legs; z is up in the Blender source.
    for y in (-6.1,6.1):
        m.beam((-14.0,y,.31),(15.0,y,.31),.48,.38,INK)
        m.beam((-14.0,y,.63),(15.0,y,.63),.18,.19,STEEL)
        for x in (-11.0,-5.0,2.0,9.0,14.0):
            m.rings((x,y-.30,.88),(x,y+.30,.88),[(0,.38),(1,.38)],IRON,10,True)
            m.tube((x,y-.34,.88),(x,y+.34,.88),.075,AMBER,8)
    for x in (-7.0,7.0):
        for y in (-5.85,5.85):
            inward = 1.0 if x < 0 else -1.0
            m.beam((x,y,1.0),(x+inward*1.18,y,11.65),.74,.82,OXIDE)
            m.beam((x,y,2.4),(x+inward*.90,y,8.35),.47,.50,DARK_RUST)
            m.beam((x+inward*1.18,y,11.65),(x+inward*.15,y,6.7),.38,.42,STEEL)
        for y in (-6.3,6.3):
            m.beam((x-1.6,y,11.75),(x+1.6,y,11.75),.42,.46,AMBER)
    # Torsionally stiff top portal and longitudinal upper walkways.
    for x in (-7.0,7.0):
        m.beam((x,-6.3,12.0),(x,6.3,12.0),.78,.72,STEEL)
        m.beam((x,-6.3,12.5),(x,6.3,12.5),.40,.38,OXIDE)
        for y in (-5.8,-3.0,0.0,3.0,5.8):
            m.beam((x,y,11.95),(x,y,12.5),.19,.20,AMBER)
    for y in (-6.3,6.3):
        m.beam((-7.0,y,12.25),(9.0,y,12.25),.80,.70,DARK_RUST)
        m.beam((-7.0,y,12.75),(9.0,y,12.75),.32,.30,STEEL)
    # High luffing boom with clear triangular bays and cables.
    lower=[(-5.0,0.0,13.15),(0.0,0.0,15.0),(5.5,0.0,17.1),(11.0,0.0,19.5),(17.0,0.0,21.8),(22.5,0.0,23.8)]
    upper=[(x-.25,y,z+2.35) for x,y,z in lower]
    for i in range(len(lower)-1):
        m.beam(lower[i],lower[i+1],.42,.48,OXIDE)
        m.beam(upper[i],upper[i+1],.39,.42,AMBER)
        m.beam(lower[i],upper[i+1],.22,.25,RUST)
        m.beam(lower[i],upper[i],.19,.22,STEEL)
    m.beam((-3.9,0.0,19.4),(0.0,0.0,13.4),.33,.38,OXIDE)
    m.beam((-3.9,0.0,19.4),(17.2,0.0,24.0),.09,.10,INK)
    # Trolley, hanging cables, hook and operator cab make the silhouette legible.
    m.box(14.2,0.0,21.0,2.3,3.8,1.35,STEEL)
    m.box(14.2,0.0,21.82,2.55,4.0,.22,AMBER)
    for x in (13.55,14.85):
        for y in (-1.6,1.6):
            m.tube((x,y,20.28),(x,y,8.2),.052,INK,6)
    m.box(14.2,0.0,8.0,4.2,7.8,.58,AMBER)
    for x in (13.5,14.9):
        m.rings((x,-3.1,8.0),(x,3.1,8.0),[(0,.18),(1,.18)],INK,8,True)
    m.box(-4.4,-5.1,9.4,3.5,2.0,2.3,TEAL)
    m.box(-4.4,-6.16,9.55,2.8,.12,1.35,GLASS)
    m.box(-4.4,-5.1,10.65,3.9,2.3,.28,AMBER)
    m.sign("MOTERRAIN",-6.25,8.65,.14,WHITE,x=-4.4)
    # The upper deck connects the boom pivot and cab to the portal.
    m.box(0,0,12.76,13.66,11.42,.64,IRON)
    m.tube((-3.9,0,13.),(-3.9,0,13.49),1.96,STEEL,16)
    m.box(-4.4,-5.1,11.42,3.8,1.51,1.37,MID)
    m.box(-5.4,2.7,14.45,3.98,3.35,2.84,TEAL)
    m.box(-5.4,2.7,15.92,4.23,3.62,.21,STEEL)
    # A-frame backstay and return lines. Join both ends of every cable.
    for side in (-1,1):
        m.beam((-6.68,side*4.4,13.04),(-3.9,side*.44,19.36),.34,.4,TEAL)
        m.beam((-3.9,side*.44,19.36),(22.25,0,26.15),.067,.067,INK)
        m.beam((-3.9,side*.44,19.36),(-.57,side*3.1,13.04),.31,.27,STEEL)
    m.box(-3.9,0,19.36,1.24,1.28,.72,AMBER)
    if far:
        equipment("HarborRailCraneLOD",m,objs)
        return
    for side in (-1,1):
        for i in range(5):
            rail(m,-6.8+2.72*i,-4.08+2.72*i,side*5.61,13.79)
        for x in (-7.,7.):
            m.beam((x,side*5.83,1.),(x,side*5.83,2.1),1.04,1.07,AMBER)
            m.beam((x,side*5.83,1.4),(x,side*5.83,1.66),1.08,1.11,INK)
            m.beam((x,side*5.83,4.6),(x,side*2.4,11.96),.25,.25,TEAL)
    for x in (-5.29,-4.4,-3.51):
        m.box(x,-6.24,9.55,.09,.11,1.4,IRON)
    for x in (4.39,5.08):
        m.tube((x,-6.84,1.04),(x,-6.84,13.83),.051,STEEL)
        m.beam((x,-6.84,1.04),(7,-5.8,1.04),.13,.14,IRON)
        m.beam((x,-6.84,13.07),(x,-5.47,13.07),.13,.14,IRON)
    for i in range(36):
        m.tube((4.39,-6.84,1.29+i*.337),(5.08,-6.84,1.29+i*.337),.038,AMBER,6)
    for x in (13.55,14.85):
        for y in (-1.6,1.6):
            m.tube((x,y-.128,20.23),(x,y+.128,20.23),.31,IRON,12)
            m.tube((x,y-.16,20.23),(x,y+.16,20.23),.139,STEEL)
    for y in (-3.57,3.57):
        m.box(14.2,y,7.65,4.46,.39,.28,IRON)
        for x in (12.36,16.04):
            m.box(x,y,7.48,.29,.43,.33,ORANGE)
    equipment("HarborRailCraneDetail",m,objs)


container_crane_detail()
container_crane_detail(True)

for o in objs:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",use_selection=True,
                          export_texcoords=False,export_normals=True,export_materials="EXPORT")
layout=((0,0),(-11,-9),(-3,-9),(2,-9),(6,-9),(10,-9),(-24,-24),(-12,-24),(0,-24),(12,-24),(-24,-37),(-12,-37),(0,-37),(12,-37))
layout += ((-20,-55),(0,-55),(20,-55),(45,0),(45,-32))
for obj,(x,y) in zip(objs, layout):
    obj.location=(x,y,0)
    obj.data.calc_loop_triangles()
    print(f"HARBOR {obj.name} triangles={len(obj.data.loop_triangles)} vertices={len(obj.data.vertices)}")
bpy.context.view_layer.objects.active=objs[0]
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART))
