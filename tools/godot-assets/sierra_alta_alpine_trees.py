"""Sierra Alta's wind-shaped alpine conifer ecotypes, with manually authored distance LODs.
Run Blender --background --python tools/godot-assets/sierra_alta_alpine_trees.py.
The editable atlas separates all eight models. GLB pivots are centered at grade.
"""
import math
import random
from pathlib import Path
import bpy

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/sierra-alta/sierra-alta-alpine-trees.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-trees.glb"

SPECIES={
    "AlpineSpruce": (16.7,3.55,-.58,"756456",["29483F","395E53","496F5B","5A826B","729682"],.20),
    "SilverFir": (18.8,3.40,.42,"948878",["3D5639","506648","617D55","789365","A3AE73"],.19),
    "RidgePine": (10.7,4.0,1.92,"8E644C",["344F39","446B50","617A51","6D8355","829666"],.30),
    "YoungConifer": (5.8,1.47,.16,"76664C",["435B3E","527247","628350","749161","86A174"],.12),
}

def shade(value,mult):
    rgb=[int(value[n:n+2],16)/255 for n in (0,2,4)]
    return tuple(min(1.,mult*(x/12.92 if x<.04045 else ((x+.055)/1.055)**2.4)) for x in rgb)+(1.,)

class Crown:
    def __init__(self,seed):
        self.vertices,self.faces,self.paint=[],[],[]
        self.random=random.Random(seed)
    def vert(self,p):
        idx=len(self.vertices)
        self.vertices.append((p[0],-p[2],p[1]))
        return idx
    def face(self,idx,color,value=1.):
        self.faces.append(idx)
        self.paint.append(shade(color,value))
    def tube(self,centers,colors,sides):
        rings=[]
        for i,(x,y,z,rx,rz) in enumerate(centers):
            rings.append([self.vert((x+rx*math.cos(j*math.tau/sides+i*.10),y,
                z+rz*math.sin(j*math.tau/sides+i*.10))) for j in range(sides)])
        for k,(a,b) in enumerate(zip(rings,rings[1:])):
            for i in range(sides):
                nxt=(i+1)%sides
                self.face((a[i],b[i],b[nxt],a[nxt]),colors[k%len(colors)],.86+.25*(.5+.5*math.sin(i*2.7)))
        self.face(tuple(rings[0]),colors[0],.72)
        self.face(tuple(reversed(rings[-1])),colors[-1],1.1)
    def bough(self,root,az,length,wide,rise,sway,palette,detail,full=True):
        # Sculpted needle fans: asymmetric shoulders, raised crease, recessed
        # underside. Closed geometry casts no silhouette-breaking card shadows.
        ca,sa=math.cos(az),math.sin(az)
        def p(s,t,d):
            return self.vert((root[0]+ca*length*s-sa*wide*t,
                root[1]+length*(rise*s+d),root[2]+sa*length*s+ca*wide*t))
        if detail:
            edge=[p(0,0,0),p(.30,-.91,-.085),p(.72,-.60+sway*.09,-.090),
                  p(1,sway*.17,-.047),p(.68,.87,-.065),p(.23,.72,-.031)]
        else:
            edge=[p(0,0,0),p(.43,-.86,-.070),p(1,sway*.14,-.024),p(.56,.85,-.045)]
        peak=p(.40,-sway*.11,.206 if full else .052)
        under=p(.45,.025,-.188 if full else -.055)
        phase=self.random.random()*.15
        for i,a in enumerate(edge):
            c=edge[(i+1)%len(edge)]
            self.face((a,peak,c),palette[2+(i+int(sway>0))%3],.95+phase)
            self.face((a,c,under),palette[i%2],.80+phase)
    def make(self,name,mat):
        mesh=bpy.data.meshes.new(name+" geometry")
        mesh.from_pydata(self.vertices,[],self.faces)
        mesh.materials.append(mat)
        mesh.update()
        attr=mesh.color_attributes.new(name="Ecotype",type="FLOAT_COLOR",domain="CORNER")
        for p,c in zip(mesh.polygons,self.paint):
            for i in p.loop_indices:
                attr.data[i].color=c
        mesh.color_attributes.active_color=attr
        ob=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(ob)
        mesh.calc_loop_triangles()
        return ob

def conifer(name,seed,detail,mat):
    rng=random.Random(seed)
    h,w,lean,bark,palette,diameter=SPECIES[name]
    b=Crown(seed+32)
    pine=name=="RidgePine"
    young=name=="YoungConifer"
    spruce=name=="AlpineSpruce"
    # Alpine snow loading bends trunks downhill in the lower third,
    # then vertical replacement leaders recover above the old bend.
    def bend(t):
        sway=(.57 if pine else .26)*math.sin(t*6.2)
        return (lean*t*t+sway,h*t,-lean*.26*t+.12*math.sin(4.6*t))
    trunk=[]
    for i,t in enumerate((-.037,.04,.32,.61,.81,1.00)):
        q=bend(t)
        thick=diameter*(1.18,.92,.72,.48,.28,.05)[i]
        trunk.append((*q,thick,thick*.88))
    b.tube(trunk,[bark],6 if detail else 4)
    if pine:
        stations=[.45,.54,.63,.69,.76,.82,.88,.935,.97] if detail else [.45,.59,.73,.85,.951]
    elif young:
        stations=[.18,.27,.39,.51,.60,.69,.77,.84,.92,.97] if detail else [.19,.32,.47,.65,.79,.92,.974]
    else:
        stations=[.24,.32,.40,.48,.57,.65,.73,.80,.86,.92,.971] if detail else [.25,.39,.53,.66,.79,.89,.97]
    for i,t in enumerate(stations):
        center=bend(t)
        # Each species has its own needle disposition and width profile.
        if pine:
            width=w*max(.19,math.sin((t-.38)*math.pi*1.50))*(1.14 if .54<t<.87 else .83)
        elif spruce:
            width=w*(max(.04,1.015-t)/.8)**.85
        elif young:
            width=w*(max(.04,1.075-t)/.88)**.64
        else:
            width=w*(max(.04,1.035-t)/.83)**.64*(.88+.12*math.sin(t*10))
        if i==len(stations)-1: width=min(width,w*.23)
        # A few narrower, overlapping sprays read as a dense crown in motion;
        # the previous three/four broad blades left a repeated paper-fan edge.
        n=(5 if i<8 else 4) if detail else 4
        for j in range(n):
            angle=seed*.09+i*2.40+j*math.tau/n+rng.uniform(-.24,.24)
            ax,az=math.cos(angle),math.sin(angle)
            lee = math.cos(angle-(.8 if pine else -.45))
            length=width*rng.uniform(.84,1.27)*(1.+lee*(.28 if pine else .14))
            rise=(-.24 if spruce else .085 if not pine else .15)+(lee*.089 if pine else .025*math.sin(i*1.6))
            if young: rise=-.07+.24*t
            offset=(j-.5*n)*(.19 if pine else .11)+rng.uniform(-.24,.24)*width
            if detail and (i<5 or pine):
                # Small exposed branch below first fan; enclosed, tapered.
                start=(center[0]+ax*.04,center[1]+offset,center[2]+az*.04)
                end=(center[0]+ax*length*.68,center[1]+offset+length*(rise-.07),center[2]+az*length*.68)
                b.bough(start,angle,length*.70,.06,rise-.09,0,[bark]*5,False,False)
            main_fraction=(.28 if pine else .11 if spruce else .09)
            main_start=(center[0]+ax*length*main_fraction,
                center[1]+offset,center[2]+az*length*main_fraction)
            broad=(.46 if spruce else .57 if pine else .54)
            b.bough(main_start,angle,length*(1.0-main_fraction+.07),length*broad,
                rise-.013,1 if j%2 else -1,palette,detail)
            if detail and t<.91:
                start=(center[0]+ax*length*.52,center[1]+offset+length*(rise-.04)*.55,center[2]+az*length*.52)
                for side in (-1,1):
                    theta=angle+side*(.51 if spruce else 1.05 if pine else .82)
                    smaller=length*(.55 if side<0 else .44)
                    b.bough(start,theta,smaller,smaller*(.42 if spruce else .50),
                        -.25 if spruce else .18 if pine else .04,side,palette,True)
    # Several closed inner whorls connect the previously separate branches.
    # Outermost living fans still make the shape, rather than a smooth cone.
    # The long-necked pine carries its mantle much higher, with a round cap.
    if pine:
        mantle=((.525,.17),(.625,.46),(.743,.69),(.825,.79),(.910,.64),(.967,.34),(.997,.10))
    elif spruce:
        mantle=((.28,.27),(.355,.55),(.483,.43),(.578,.49),(.709,.34),(.865,.24),(.985,.053))
    elif young:
        mantle=((.16,.30),(.29,.64),(.43,.61),(.59,.57),(.72,.42),(.85,.28),(.982,.07))
    else:
        mantle=((.28,.31),(.375,.54),(.49,.51),(.595,.46),(.716,.36),(.856,.24),(.982,.061))
    if not detail:
        mantle=mantle[::2]
    core=[]
    for i,(t,r) in enumerate(mantle):
        x,y,z=bend(t)
        core.append((x+math.sin(i*1.35)*r*w*.105,y,z+math.cos(i*1.7)*r*w*.14,
                     r*w,r*w*(.83+.18*math.sin(1.47*i))))
    b.tube(core,palette[1:4],7 if detail else 6)
    # Upright leaders round off the tip instead of leaving exposed dead poles.
    for j in range(3 if detail else 2):
        s=.915+j*.022
        leader=bend(s)
        a=seed*.08+j*2.40
        b.bough(leader,a,w*.21,w*.089,(h*(1.013-s))/(w*.21),1,palette,detail)
    # Match the approved horizontal silhouettes' envelopes for verge clearance
    # and keep the two LODs from widening their outer footprint unpredictably.
    extent={
        "AlpineSpruce": ((-3.843,3.499,-3.660,3.465),(-3.303,2.480,-3.618,3.120)),
        "SilverFir": ((-3.684,3.119,-3.114,3.656),(-2.137,2.936,-3.023,3.601)),
        "RidgePine": ((-5.366,6.003,-5.637,5.714),(-4.936,5.094,-4.082,6.272)),
        "YoungConifer": ((-1.456,1.729,-1.697,1.686),(-1.304,1.657,-1.728,1.313)),
    }
    lx,hx,lz,hz=extent[name][0 if detail else 1]
    lo_x=min(p[0] for p in b.vertices)
    hi_x=max(p[0] for p in b.vertices)
    lo_z=min(p[1] for p in b.vertices)
    hi_z=max(p[1] for p in b.vertices)
    b.vertices=[(x*min(1.0,hx/hi_x if x>=0.0 else lx/lo_x),
                 z*min(1.0,-lz/hi_z if z>=0.0 else -hz/lo_z), y)
                for x,z,y in b.vertices]
    return b.make(name+("Near" if detail else "Far"),mat)

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat=bpy.data.materials.new("Sierra Alta | seasonal needle paint")
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.92
    shader.inputs["Specular IOR Level"].default_value=.20
    vc=mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name="Ecotype"
    mat.node_tree.links.new(vc.outputs["Color"],shader.inputs["Base Color"])
    atlas=[]
    for i,name in enumerate(SPECIES):
        for j,detail in enumerate((True,False)):
            ob=conifer(name,892+i*223,detail,mat)
            points=[(v.co.x,v.co.z,-v.co.y) for v in ob.data.vertices]
            lo=tuple(round(min(p[d] for p in points),3) for d in range(3))
            hi=tuple(round(max(p[d] for p in points),3) for d in range(3))
            tri=len(ob.data.loop_triangles)
            print(ob.name,tri,"triangles; bounds",lo,hi,flush=True)
            assert tri<=(2450 if detail else 420)
            assert abs(lo[1])<.8 and abs(hi[1]-SPECIES[name][0])<.8
            atlas.append((ob,i,j))
    EXPORT.parent.mkdir(parents=True,exist_ok=True)
    ART.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)
    for ob,i,j in atlas:
        ob.location.x=i*12
        ob.location.y=j*11
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)

if __name__=="__main__":
    main()
