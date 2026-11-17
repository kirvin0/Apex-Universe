"""Reference-based Aurora interior and retained, individually addressable controls.

Run in Blender with --master ARTIST.blend --output FRESH_DIRECTORY. Only a new
candidate is saved. The body and mechanical source remain the existing master.
"""
from pathlib import Path
from math import sin,cos,pi,copysign
from collections import Counter
import argparse,hashlib,json,sys
import bpy,bmesh
from mathutils import Vector,Matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
from vehicle_geometry import VehicleGeometry,VehicleDimensions
from vehicle_cabin import CabinLayout,tunnel_mesh

def v(p):return Vector((p[0],-p[2],p[1]))

def parent_keep(obj,parent):
    matrix=obj.matrix_world.copy();obj.parent=parent;obj.matrix_world=matrix

class CabinBuilder:
    def __init__(self,parent,geometry):
        self.parent=parent;self.geometry=geometry;self.layout=CabinLayout(geometry)
        self.parts=[];self.groups=[];self.materials={}
        for key,name,color,metal,rough in [
            ('soft','Aurora cabin leather',(.003,.0045,.0065),0,.88),
            ('cloth','Aurora cabin textile',(.005,.007,.009),0,.97),
            ('black','Aurora cabin satin black',(.009,.013,.019),.12,.38),
            ('blue','Aurora cabin blue fascia',(.035,.085,.14),.15,.44),
            ('white','Aurora cabin ivory stripe',(.78,.81,.81),.05,.50),
            ('metal','Brushed aluminium',(.43,.47,.52),.88,.28),
            ('chrome','Machined metal',(.68,.72,.76),.94,.19),
            ('orange','Harness orange',(.78,.15,.025),0,.83),
            ('red','Aurora hazard red',(.66,.027,.02),.05,.38),
            ('stitch','Aurora blue stitching',(.13,.33,.48),0,.85)]:
            m=bpy.data.materials.get(name)
            if m is None:
                m=bpy.data.materials.new(name)
                if bpy.app.version<(5,0,0):m.use_nodes=True
                bs=m.node_tree.nodes.get('Principled BSDF')
                bs.inputs['Base Color'].default_value=(*color,1)
                bs.inputs['Metallic'].default_value=metal;bs.inputs['Roughness'].default_value=rough
                m.diffuse_color=(*color,1);m.use_backface_culling=True
            if key in ['soft','cloth','blue']:
                bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*color,1);bs.inputs['Roughness'].default_value=rough
                bs.inputs['Specular IOR Level'].default_value=.22
                m.diffuse_color=(*color,1)
            if key in ['soft','cloth']:
                tile='seat_fabric'if key=='cloth'else'dashboard_polymer'
                image_path=Path(__file__).resolve().parents[2]/'art/vehicles/aurora/textures'/(tile+'-normal.png')
                texture=m.node_tree.nodes.get('Cabin baked normal')or m.node_tree.nodes.new('ShaderNodeTexImage');texture.name='Cabin baked normal'
                texture.image=bpy.data.images.load(str(image_path),check_existing=True);texture.image.colorspace_settings.name='Non-Color';texture.image.pack();texture.image.filepath='//textures/'+image_path.name
                normal=m.node_tree.nodes.get('Cabin normal scale')or m.node_tree.nodes.new('ShaderNodeNormalMap');normal.name='Cabin normal scale';normal.inputs['Strength'].default_value=.32 if key=='cloth'else .14
                m.node_tree.links.new(texture.outputs['Color'],normal.inputs['Color']);m.node_tree.links.new(normal.outputs[0],bs.inputs['Normal'])
                m['texture_metres_per_repeat']=1/(9 if key=='cloth'else 18)
            self.materials[key]=m
        mirror=bpy.data.materials.get('Aurora live mirror face')or bpy.data.materials.new('Aurora live mirror face')
        if bpy.app.version<(5,0,0):mirror.use_nodes=True
        mirror.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.11,.13,.15,1)
        mirror.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value=.95
        mirror.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.08
        self.materials['mirror']=mirror

    def group(self,name,parent=None,pos=(0,0,0),role=None,**metadata):
        o=bpy.data.objects.new(name,None);bpy.context.scene.collection.objects.link(o)
        o.matrix_world=Matrix.Translation(v(pos));parent_keep(o,parent or self.parent)
        o['aurora_cabin_owned']=True;o['source_visible']=True
        if role:o['native_cockpit_role']=role
        for key,value in metadata.items():o[key]=value
        self.groups.append(o);return o

    def mesh(self,name,vertices,faces,material,parent=None,smooth=False,bevel=0,role='solid'):
        me=bpy.data.meshes.new(name);me.from_pydata([v(p)for p in vertices],[],faces);me.update()
        bm=bmesh.new();bm.from_mesh(me)
        if bm.edges and all(edge.is_manifold for edge in bm.edges):
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            if bm.calc_volume(signed=True)<0:bmesh.ops.reverse_faces(bm,faces=list(bm.faces))
            bm.to_mesh(me);me.update()
        bm.free()
        o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o)
        if material:me.materials.append(self.materials.get(material,material))
        parent_keep(o,parent or self.parent)
        for poly in me.polygons:poly.use_smooth=smooth
        o['aurora_cabin_owned']=True;o['native_detail']=True;o['source_visible']=True
        o['source_cast_shadow']=True;o['source_name']=name;o['qa_role']=role
        if bevel:
            extents=[max(p.co[i]for p in me.vertices)-min(p.co[i]for p in me.vertices)for i in range(3)]
            width=min(bevel,min(x for x in extents if x>1e-8)*.18)
            mod=o.modifiers.new('Editable upholstery edge radius','BEVEL');mod.width=width;mod.segments=3
            mod.limit_method='ANGLE';mod.angle_limit=.52;mod.use_clamp_overlap=True;mod.harden_normals=True
            mod=o.modifiers.new('Manufactured weighted normals','WEIGHTED_NORMAL');mod.keep_sharp=True
        self.parts.append(o);return o

    def box(self,name,pos,size,material,parent=None,bevel=.006):
        vertices=[tuple(pos[i]+s[i]*size[i]/2 for i in range(3))for s in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
        return self.mesh(name,vertices,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],material,parent,True,bevel)

    def cylinder(self,name,a,b,r,material,parent=None,segments=24):
        aa,bb=Vector(a),Vector(b);axis=(bb-aa).normalized()
        u=axis.cross(Vector((0,1,0))if abs(axis.y)<.9 else Vector((1,0,0))).normalized();w=axis.cross(u)
        vertices=[tuple(p+r*(u*cos(i*2*pi/segments)+w*sin(i*2*pi/segments)))for p in [aa,bb]for i in range(segments)]
        faces=[tuple(reversed(range(segments))),tuple(range(segments,2*segments))]+[(j,(j+1)%segments,(j+1)%segments+segments,j+segments)for j in range(segments)]
        obj=self.mesh(name,vertices,faces,material,parent,True)
        obj.data.polygons[0].use_smooth=False;obj.data.polygons[1].use_smooth=False
        return obj

    def tube(self,name,points,r,material,parent=None,closed=False):
        curve=bpy.data.curves.new(name,'CURVE');curve.dimensions='3D';curve.resolution_u=1
        curve.bevel_depth=r;curve.bevel_resolution=1;curve.use_fill_caps=True
        spline=curve.splines.new('POLY');spline.points.add(len(points)-1)
        for point,p in zip(spline.points,points):point.co=(*v(p),1)
        spline.use_cyclic_u=closed
        obj=bpy.data.objects.new(name,curve);bpy.context.scene.collection.objects.link(obj)
        curve.materials.append(self.materials.get(material,material));parent_keep(obj,parent or self.parent)
        for key,value in {'aurora_cabin_owned':True,'native_detail':True,'source_visible':True,'source_cast_shadow':True,'source_name':name,'qa_role':'closed_tube'}.items():obj[key]=value
        self.parts.append(obj);return obj

    def torus(self,name,pos,major,minor,material,parent=None,axis='z',segments=48):
        d=Vector({'x':(1,0,0),'y':(0,1,0),'z':(0,0,1)}[axis]);u=d.cross(Vector((0,1,0))if axis!='y'else Vector((1,0,0))).normalized();w=d.cross(u)
        vertices=[];n=segments;m=10
        for i in range(n):
            radial=u*cos(i*2*pi/n)+w*sin(i*2*pi/n)
            for j in range(m):vertices.append(tuple(Vector(pos)+radial*(major+minor*cos(j*2*pi/m))+d*minor*sin(j*2*pi/m)))
        return self.mesh(name,vertices,[(i*m+j,((i+1)%n)*m+j,((i+1)%n)*m+(j+1)%m,i*m+(j+1)%m)for i in range(n)for j in range(m)],material,parent,True)

    def label(self,name,string,pos,size,material='white',parent=None,normal=(0,0,-1)):
        curve=bpy.data.curves.new(name,'FONT');curve.body=string;curve.size=size;curve.align_x='CENTER';curve.align_y='CENTER';curve.resolution_u=3;curve.extrude=.00006
        obj=bpy.data.objects.new(name,curve);bpy.context.scene.collection.objects.link(obj)
        obj.matrix_world=Matrix.Translation(v(pos))@v(normal).to_track_quat('Z','Y').to_matrix().to_4x4()
        curve.materials.append(self.materials[material]);parent_keep(obj,parent or self.parent)
        obj['aurora_cabin_owned']=True;obj['qa_role']='text';obj['qa_allow_intersections']=True
        obj['source_visible']=True;obj['source_name']=name;self.parts.append(obj);return obj

    def loft(self,name,sections,material,parent=None,segments=32):
        # Each section is y, half-width, half-depth, x-centre, z-centre.
        vertices=[]
        for y,w,d,x,z in sections:
            for i in range(segments):
                a=i*2*pi/segments
                vertices.append((x+w*copysign(abs(cos(a))**.5,cos(a)),y,z+d*copysign(abs(sin(a))**.5,sin(a))))
        faces=[tuple(reversed(range(segments))),tuple((len(sections)-1)*segments+i for i in range(segments))]
        faces += [(j*segments+i,j*segments+(i+1)%segments,(j+1)*segments+(i+1)%segments,(j+1)*segments+i)for j in range(len(sections)-1)for i in range(segments)]
        return self.mesh(name,vertices,faces,material,parent,True)

    def ribbon(self,name,points,width,material,parent=None,axis=(1,0,0)):
        vertices=[tuple(p[k]+s*axis[k]*(width[i]if isinstance(width,(list,tuple))else width)/2 for k in range(3))for i,p in enumerate(points)for s in [-1,1]]
        obj=self.mesh(name,vertices,[(2*j,2*j+1,2*j+3,2*j+2)for j in range(len(points)-1)],material,parent,True,role='fabric_ribbon')
        mod=obj.modifiers.new('Editable woven belt thickness','SOLIDIFY');mod.thickness=.0012;mod.offset=0
        return obj

    def face(self,name,pos,width,height,material,parent=None,radius=0):
        x,y,z=pos
        if radius:
            from aurora_mirrors import rounded_outline
            vertices=[(x+dx,y+dy,z)for dx,dy in rounded_outline(width,height,radius)]
            faces=[tuple(reversed(range(len(vertices))))]
        else:
            vertices=[(x+width/2,y-height/2,z),(x-width/2,y-height/2,z),(x-width/2,y+height/2,z),(x+width/2,y+height/2,z)];faces=[(0,1,2,3)]
        obj=self.mesh(name,vertices,faces,material,parent,role='interior_sheet')
        obj['qa_open_surface']=True
        obj['native_display_surface']=True
        uv=obj.data.uv_layers.new(name='UVMap')
        for loop in obj.data.loops:
            p=vertices[loop.vertex_index];uv.data[loop.index].uv=(.5-(p[0]-x)/width,.5+(p[1]-y)/height)
        return obj

    def screen_material(self):
        name='Aurora live instrument face'
        material=bpy.data.materials.get(name)or bpy.data.materials.new(name)
        if bpy.app.version<(5,0,0):material.use_nodes=True
        bs=material.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=.32
        image_path=Path(__file__).resolve().parents[2]/'art/vehicles/aurora/textures/aurora-cluster.png'
        if not image_path.is_file():raise FileNotFoundError('Run node tools/godot-assets/cockpit-display.mjs first')
        texture=material.node_tree.nodes.get('Parked instrument texture')or material.node_tree.nodes.new('ShaderNodeTexImage')
        texture.name='Parked instrument texture';texture.image=bpy.data.images.load(str(image_path),check_existing=True);texture.image.pack();texture.image.filepath='//textures/aurora-cluster.png'
        material.node_tree.links.new(texture.outputs['Color'],bs.inputs['Base Color'])
        material.node_tree.links.new(texture.outputs['Color'],bs.inputs['Emission Color']);bs.inputs['Emission Strength'].default_value=.35
        return material

def _drilled_pedal(builder,name,parent,centre,width=.075,height=.115,cols=2,rows=3,hole_radius=.006,direction=(0,1)):
    # Shared rectangular cells, each with a true through-hole. No black decals.
    lookup={};vertices=[];top=[];thickness=.005
    def point(x,y):
        key=(round(x,10),round(y,10))
        if key not in lookup:
            lookup[key]=len(vertices)
            vertices.append((centre[0]+direction[1]*x+direction[0]*y,centre[1]-direction[0]*x+direction[1]*y,centre[2]-thickness/2))
        return lookup[key]
    for row in range(rows):
        for col in range(cols):
            x0=-width/2+col*width/cols;x1=x0+width/cols;y0=-height/2+row*height/rows;y1=y0+height/rows;cx=(x0+x1)/2;cy=(y0+y1)/2
            boundary=[(x0,y0),(cx,y0),(x1,y0),(x1,cy),(x1,y1),(cx,y1),(x0,y1),(x0,cy)]
            outer=[point(x,y)for x,y in boundary];hole=[]
            for x,y in boundary:
                d=Vector((x-cx,y-cy)).normalized();hole.append(point(cx+d.x*hole_radius,cy+d.y*hole_radius))
            for i in range(8):top.append((outer[i],outer[(i+1)%8],hole[(i+1)%8],hole[i]))
    count=len(vertices);vertices.extend([(x,y,z+thickness)for x,y,z in list(vertices)])
    faces=top+[tuple(i+count for i in reversed(face))for face in top]
    edges=Counter(tuple(sorted((a,b)))for f in top for a,b in zip(f,f[1:]+f[:1]))
    for face in top:
        for a,b in zip(face,face[1:]+face[:1]):
            if edges[tuple(sorted((a,b)))]==1:faces.append((b,a,a+count,b+count))
    return builder.mesh(name,vertices,faces,'metal',parent)

def build_cabin(parent,geometry):
    b=CabinBuilder(parent,geometry);g=geometry;a=b.layout.anchors;sx=g.sx;sy=g.sy;cowl=g.cowl_z
    from aurora_enclosure import build_enclosure
    build_enclosure(b)
    # Formed dashboard: one closed, crowned sweep rather than overlapping blocks.
    vertices=[];n=28
    section=[(.775,-.265),(.904,-.265),(.957,-.23),(.963,-.02),(.925,.035),(.780,.035)]
    for i in range(n+1):
        q=2*i/n-1;x=q*b.layout.dash_width/2
        for y,z in section:vertices.append((x,y*sy+.019*(1-q*q),cowl+z+.008*(1-q*q)))
    m=len(section);faces=[tuple(reversed(range(m))),tuple(n*m+j for j in range(m))]
    faces += [(i*m+j,i*m+(j+1)%m,(i+1)*m+(j+1)%m,(i+1)*m+j)for i in range(n)for j in range(m)]
    b.mesh('Aurora dashboard sculpted top',vertices,faces,'soft',smooth=True,bevel=.004)
    for i in range(24):
        x0=(-.70+1.4*i/24)*sx;x1=(-.70+1.4*(i+1)/24)*sx
        b.mesh('Blue dashboard fascia',[(x0,.795*sy,cowl-.271),(x1,.795*sy,cowl-.271),(x1,.917*sy,cowl-.271),(x0,.917*sy,cowl-.271)],[(3,2,1,0)],'blue',role='interior_sheet')
    for x in [-.47,-.41]:
        z=cowl-.273
        b.mesh('Passenger fascia white stripe',[(x*sx,.795*sy,z),((x+.024)*sx,.795*sy,z),((x-.027)*sx,.917*sy,z),((x-.051)*sx,.917*sy,z)],[(3,2,1,0)],'white',role='interior_sheet')
    b.box('Closed passenger glovebox',(-.50*sx,.682*sy,cowl-.15),(.49*sx,.185*sy,.24),'soft',bevel=.018)
    b.box('Glovebox recessed latch',(-.50*sx,.742*sy,cowl-.269),(.09,.018,.011),'black',bevel=.004)
    b.box('Driver knee protection',(a['steering'][0],.687*sy,cowl-.21),(.48,.18,.15),'soft',bevel=.025)
    for index,x in enumerate([-.654,-.086,.086,.654]):
        width=.113 if abs(x)>.5 else .146;pos=(x*sx,.863*sy,cowl-.285)
        b.box('Vent recessed housing',pos,(width,.077,.026),'black',bevel=.006)
        for side in [-1,1]:
            b.box('Vent vertical brushed frame',(pos[0]+side*(width/2-.002),pos[1],pos[2]-.014),(.004,.076,.004),'metal',bevel=.0006)
            b.box('Vent horizontal brushed frame',(pos[0],pos[1]+side*.037,pos[2]-.014),(width,.004,.004),'metal',bevel=.0006)
        pivot=b.group('Adjustable ventilation grille '+str(index),pos=pos,role='vent_'+str(index))
        for j in range(4):b.box('Air vent adjustable louvre',(pos[0],pos[1]-.023+j*.015,pos[2]-.016),(width-.013,.0028,.013),'black',pivot,bevel=.0004)
        b.box('Vent direction tab',(pos[0],pos[1],pos[2]-.025),(.019,.010,.006),'metal',pivot,bevel=.001)
    cluster=a['cluster'];x,y,z=cluster
    b.box('Instrument binnacle',(x,y,z+.017),(.384,.160,.045),'black',bevel=.016)
    b.box('Instrument cluster hood',(x,y+.082,z+.037),(.410,.025,.090),'soft',bevel=.004)
    display=b.group('Aurora digital cluster',pos=cluster,role='cluster_screen')
    b.face('Live instrument glass',(x,y,z-.007),.352,.154,b.screen_material(),display)
    # The reference has no second centre display; the controls sit below vents.
    cx,cy,cz=a['console']
    b.box('Climate panel machined surround',(cx,cy+.020,cz+.014),(.34,.110,.034),'metal',bevel=.009)
    b.box('Climate panel black insert',(cx,cy+.020,cz-.005),(.329,.100,.008),'black',bevel=.006)
    for role,xx,label,ring in [('fan_dial',.104,'FAN','metal'),('distribution_dial',0,'AIR','metal'),('temperature_dial',-.104,'TEMP','red')]:
        pos=(xx,cy+.014,cz-.016);group=b.group('Climate '+label,pos=pos,role=role,interaction_size=[.065,.065,.045])
        b.torus('Climate polished dial bezel',pos,.030,.003,'chrome',group,segments=32)
        b.cylinder('Climate rotary dial',(xx,pos[1],cz-.012),(xx,pos[1],cz-.036),.024,'black',group)
        b.torus('Climate coloured index ring',(xx,pos[1],cz-.037),.020,.0015,ring,group,segments=28)
        b.box('Climate rotary index',(xx,pos[1]+.014,cz-.039),(.002,.008,.002),'white',group,bevel=.0003)
        b.label('Climate label',label,(xx,cy+.057,cz-.009),.009)
    for xx in [-.148,.148]:
        for yy in [cy-.025,cy+.065]:b.cylinder('Console fixing screw',(xx,yy,cz-.008),(xx,yy,cz-.012),.003,'chrome',segments=12)
    b.box('Auxiliary switch surround',(0,cy-.080,cz+.017),(.34,.080,.025),'metal',bevel=.007)
    b.box('Auxiliary switch face',(0,cy-.080,cz+.003),(.329,.070,.006),'black',bevel=.005)
    for side in [-1,1]:
        b.box('Console side support',(side*.172,cy-.0225,cz+.028),(.012,.195,.025),'black',bevel=.001)
        b.box('Console dash mounting bracket',(side*.170,cy+.054,cz+.055),(.016,.040,.110),'black',bevel=.002)
    for xx,role,title in [(.086,'lights_switch','LIGHT'),(.020,'wipers_switch','WIPER'),(-.046,'lamp_switch','CABIN')]:
        pos=(xx,cy-.080,cz-.004);group=b.group('Cabin toggle '+title,pos=pos,role=role,interaction_size=[.047,.047,.04])
        b.cylinder('Toggle retaining ring',(xx,pos[1],cz+.001),(xx,pos[1],cz-.009),.010,'chrome',group,segments=16)
        b.cylinder('Console toggle stem',(xx,pos[1],cz-.008),(xx,pos[1]+.014,cz-.025),.0032,'chrome',group,segments=12)
        b.label('Cabin switch label',title,(xx,cy-.051,cz-.003),.007)
    pos=(-.112,cy-.080,cz-.006);group=b.group('Hazard rocker',pos=pos,role='hazard_switch',interaction_size=[.044,.052,.04])
    b.box('Hazard red rocker',pos,(.025,.038,.016),'red',group,bevel=.003)
    b.label('Hazard triangle','△',(-.112,cy-.080,cz-.016),.015,parent=group)
    # Driver wheel: three flat perforated spokes and a visible centre marker.
    center=a['steering'];steering=b.group('cockpit_steering',pos=center,native_role='cockpit_steering')
    b.torus('Leather steering rim',center,.175,.0175,'soft',steering,segments=64)
    xx,yy,zz=center
    for j in range(8):
        angle=pi/2-.055+j*.11/7
        b.cylinder('Blue steering centre band',(xx+.175*cos(angle),yy+.175*sin(angle),zz-.018),(xx+.175*cos(angle),yy+.175*sin(angle),zz+.018),.0027,'stitch',steering,segments=10)
    for angle in [0,pi,3*pi/2]:
        d=Vector((cos(angle),sin(angle)))
        _drilled_pedal(b,'Steering brushed spoke',steering,(xx+d.x*.090,yy+d.y*.090,zz),.044,.110,cols=1,rows=2,hole_radius=.006,direction=tuple(d))
    b.cylinder('Steering central hub',(xx,yy,zz+.009),(xx,yy,zz-.015),.044,'black',steering,segments=40)
    for j in range(6):
        angle=j*2*pi/6;b.cylinder('Wheel hub socket screw',(xx+.034*cos(angle),yy+.034*sin(angle),zz-.015),(xx+.034*cos(angle),yy+.034*sin(angle),zz-.019),.0027,'chrome',steering,segments=12)
    b.tube('Steering column',[(xx,yy,zz+.01),(xx,yy-.08,zz+.20),(xx,.49,cowl+.02)],.022,'black')
    for side in [-1,1]:b.cylinder('Column stalk',(xx+side*.045,yy,zz+.06),(xx+side*.19,yy+.01,zz+.07),.005,'black')
    # Upholstery follows the same manufactured section profiles for both seats.
    for role in ['driver_seat','passenger_seat']:
        px,py,pz=a[role];seat=b.group('Aurora bucket seat '+role,pos=(px,0,pz))
        for side in [-1,1]:b.box('Seat slider rail',(px+side*.16,.293,pz),(.023,.025,.64),'metal',seat,bevel=.003)
        b.loft('Seat cushion upholstered shell',[(.325,.18,.23,px,pz),(.35,.222,.27,px,pz),(.40,.228,.27,px,pz),(.455,.19,.235,px,pz),(.463,.15,.218,px,pz)],'soft',seat)
        b.loft('Seat cushion textile',[(.448,.145,.211,px,pz),(.469,.153,.217,px,pz),(.480,.142,.206,px,pz)],'cloth',seat)
        for side in [-1,1]:b.loft('Contoured thigh bolster',[(.39,.037,.21,px+side*.192,pz),(.48,.047,.235,px+side*.192,pz),(.525,.028,.19,px+side*.193,pz+.005)],'soft',seat,24)
        profiles=[(.45,.18,.055,px,pz-.25),(.58,.194,.063,px,pz-.27),(.80,.224,.070,px,pz-.31),(1.02,.242,.066,px,pz-.365),(1.10,.22,.060,px,pz-.39),(1.18,.137,.048,px,pz-.40),(1.23,.12,.035,px,pz-.40)]
        b.loft('Contoured bucket backrest',profiles,'soft',seat)
        vertices=[]
        for y,w,d,x,z in profiles[:-1]:
            for i in range(9):
                u=-.70+1.4*i/8;vertices.append((x+w*u,y,z+d*(1-abs(u)**4)**.25+.004))
        insert=b.mesh('Tailored backrest textile insert',vertices,[(j*9+i,j*9+i+1,(j+1)*9+i+1,(j+1)*9+i)for j in range(5)for i in range(8)],'cloth',seat,True,role='interior_sheet')
        mod=insert.modifiers.new('Seat foam inner thickness','SOLIDIFY');mod.thickness=.005;mod.offset=-1
        for side in [-1,1]:
            points=[(px+side*w*.72,y,z+d*.94+.006)for y,w,d,_,z in profiles[:-1]]
            b.tube('Continuous blue seat piping',points,.0011,'stitch',seat)
            b.box('Harness shoulder pass through',(px+side*.067,1.06,pz-.302),(.058,.029,.012),'black',seat,bevel=.006)
            strap=[(px+side*.073,1.075,pz-.285),(px+side*.085,.88,pz-.235),(px+side*.071,.67,pz-.17),(px+side*.013,.493,pz+.125)]
            b.ribbon('Orange shoulder harness',strap,[.041,.041,.041,.026],'orange',seat)
            b.ribbon('Lap belt',[(px+side*.222,.40,pz+.01),(px+side*.15,.497,pz+.08),(px+side*.018,.493,pz+.125)],.043,'orange',seat,axis=(0,0,1))
            b.box('Harness adjuster',(px+side*.080,.79,pz-.19),(.050,.046,.008),'chrome',seat,bevel=.002)
            b.box('Harness adjuster webbing',(px+side*.080,.79,pz-.184),(.036,.024,.003),'orange',seat,bevel=.0003)
        b.cylinder('Harness rotary buckle',(px,.496,pz+.125),(px,.514,pz+.125),.029,'chrome',seat,segments=32)
        b.cylinder('Harness release centre',(px,.514,pz+.125),(px,.518,pz+.125),.018,'black',seat,segments=24)
        b.loft('Carpet fitted foot mat',[(.277,.21,.34,px,.02),(.283,.21,.34,px,.02)],'cloth',seat,32)
        b.tube('Foot mat blue binding',[(px-.205,.285,-.31),(px+.205,.285,-.31),(px+.205,.285,.35),(px-.205,.285,.35)],.0016,'stitch',seat,closed=True)
    # Finished shaped cards and a real handle recess on both doors.
    for side in [-1,1]:
        group=b.group('Door interior trim '+str(side));z0=-.72*g.sz;z1=.48*g.sz
        x=side*(g.side_x(-.10*g.sz,.68)-.060)
        b.box('Door interior upholstered card',(x,.665,(z0+z1)/2),(.028,.48,z1-z0),'soft',group,bevel=.015)
        b.box('Blue door fascia',(x-side*.017,.697,(z0+z1)/2),(.008,.265,z1-z0-.06),'blue',group,bevel=.002)
        b.box('White door inset stripe',(x-side*.022,.668,(z0+z1)/2),(.003,.036,z1-z0-.075),'white',group,bevel=.0004)
        b.box('Door padded armrest',(x-side*.052,.578,-.14*g.sz),(.082,.061,.48),'soft',group,bevel=.011)
        b.box('Door pull recess',(x-side*.028,.702,.15*g.sz),(.017,.077,.14),'black',group,bevel=.010)
        for dy in [-.035,.035]:b.box('Door handle brushed surround',(x-side*.041,.702+dy,.15*g.sz),(.008,.008,.13),'metal',group,bevel=.001)
        for dz in [-.061,.061]:b.box('Door handle brushed end',(x-side*.041,.702,.15*g.sz+dz),(.008,.071,.008),'metal',group,bevel=.001)
        b.box('Door interior release',(x-side*.049,.702,.15*g.sz),(.007,.044,.069),'chrome',group,bevel=.003)
        switch=b.group('Window rocker '+str(side),parent=group,pos=(x-side*.063,.611,-.23*g.sz),role='window_switch_left'if side>0 else'window_switch_right',interaction_size=[.075,.04,.075])
        b.box('Window switch recess',(x-side*.063,.612,-.23*g.sz),(.039,.009,.058),'metal',switch,bevel=.002)
        b.box('Window rocker',(x-side*.063,.618,-.23*g.sz),(.027,.010,.039),'black',switch,bevel=.002)
        for zz in [z0+.065,z1-.065]:
            for yy in [.60,.80]:b.cylinder('Door fascia fixing',(x-side*.022,yy,zz),(x-side*.027,yy,zz),.004,'chrome',group,segments=12)
    # Tunnel, a pleated gaiter and independent, correctly pivoted controls.
    tunnel_vertices,tunnel_faces=tunnel_mesh(g,trim=True)
    tunnel=b.mesh('Centre tunnel trim',tunnel_vertices,tunnel_faces,'soft',smooth=True,role='interior_sheet')
    mod=tunnel.modifiers.new('Interior tunnel trim thickness','SOLIDIFY');mod.thickness=.006;mod.offset=-1
    b.box('Armrest storage base',(0,.493,-.59),(.225,.15,.43),'black',bevel=.015)
    b.box('Rear centre armrest',(0,.600,-.59),(.225,.11,.43),'soft',bevel=.017)
    b.box('Armrest blue insert',(0,.659,-.59),(.178,.009,.37),'blue',bevel=.001)
    for xx in [-.028,.028]:b.box('Armrest ivory stripe',(xx,.665,-.59),(.012,.002,.37),'white',bevel=.0002)
    x,y,z=a['shifter'];shifter=b.group('Six speed H-pattern lever',pos=(x,y,z),role='shifter')
    b.box('Shifter brushed trim ring',(x,y-.006,z),(.181,.012,.179),'metal',bevel=.002)
    b.loft('Leather shifter gaiter',[(y,.071,.068,x,z),(y+.020,.060,.059,x,z),(y+.040,.044,.041,x,z),(y+.062,.012,.012,x,z)],'soft')
    for sign in [-1,1]:b.tube('Shifter gaiter seam',[(x+sign*.065,y+.004,z-.063),(x+sign*.048,y+.028,z-.046),(x+sign*.008,y+.063,z-.008)],.0009,'stitch')
    b.cylinder('Gearshift lever',(x,y+.050,z),(x,y+.122,z),.008,'chrome',shifter)
    b.loft('Manual gear knob',[(y+.113,.018,.018,x,z),(y+.131,.028,.028,x,z),(y+.155,.022,.022,x,z)],'chrome',shifter,32)
    b.label('Shift pattern','1 3 5\n2 4 6',(x,y+.157,z),.008,'black',shifter,normal=(0,1,0))
    x,y,z=a['handbrake'];lever=b.group('Mechanical handbrake pivot',pos=(x,y,z),role='handbrake')
    b.box('Handbrake mounting boot',(x,y,z),(.045,.047,.16),'black',bevel=.006)
    b.tube('Mechanical handbrake',[(x,y,z),(x,y+.07,z+.13),(x,y+.10,z+.22)],.012,'soft',lever)
    b.cylinder('Handbrake release button',(x,y+.10,z+.218),(x,y+.10,z+.231),.008,'chrome',lever,segments=16)
    for role in ['pedal_clutch','pedal_brake','pedal_throttle']:
        from vehicle_cabin import PEDAL_LIMITS
        x,y,z=a[role];pivot=b.group('Pivot '+role,pos=(x,y,z),role=role,cockpit_travel=PEDAL_LIMITS[role])
        b.cylinder('Pedal hinge axle',(x-.04,y,z),(x+.04,y,z),.009,'metal',segments=20)
        for side in [-1,1]:b.box('Pedal hinge support cheek',(x+side*.035,y,z+.020),(.010,.028,.047),'metal',bevel=.001)
        b.cylinder('Pedal arm',(x,y,z),(x,y-.105,z-.025),.008,'black',pivot,segments=16)
        _drilled_pedal(b,'Drilled pedal pad',pivot,(x,y-.122,z-.032),.057 if role=='pedal_throttle'else .077,.145 if role=='pedal_throttle'else .113)
    hinge_y=a['pedal_throttle'][1];front=a['pedal_throttle'][2]+.024;rear=cowl-.030
    b.box('Pedal box mounting rail',(.38*sx,hinge_y,(front+rear)/2),(.42,.045,rear-front),'black',bevel=.004)
    for xx in [.22*sx,.54*sx]:
        b.box('Pedal box mounting shim',(xx,hinge_y,cowl-.031),(.016,.026,.006),'black',bevel=.0006)
        b.cylinder('Pedal box firewall fastener',(xx,hinge_y,cowl-.038),(xx,hinge_y,cowl-.020),.003,'chrome',segments=12)
    # A real lined firewall encloses the footwells; its centre opening follows
    # the shared transmission enclosure, including the clutch bellhousing.
    wall_z=b.layout.tunnel_sections[-1][0];w=b.layout.tunnel_sections[-1][2]+.014;h=b.layout.tunnel_sections[-1][3]+.014
    left=[(-.76*sx,.27,wall_z),(-.76*sx,.88*sy,wall_z),(0,.88*sy,wall_z),(0,h,wall_z),(-w*.69,h-.015,wall_z),(-w,h-.045,wall_z),(-w,.27,wall_z)]
    for side in [-1,1]:
        points=left if side<0 else[(-x,y,z)for x,y,z in left]
        obj=b.mesh('Lined cabin firewall',points,[tuple(range(7))if side<0 else tuple(reversed(range(7)))],'soft',role='interior_sheet')
        mod=obj.modifiers.new('Lined firewall thickness','SOLIDIFY');mod.thickness=.008;mod.offset=-1
        x=side*.765*sx
        obj=b.mesh('Front footwell kick panel',[(x,.27,.45*g.sz),(x,.27,wall_z),(x,.88*sy,wall_z),(x,.88*sy,.45*g.sz)],[(0,1,2,3)if side>0 else(3,2,1,0)],'soft',role='interior_sheet')
        mod=obj.modifiers.new('Kick panel thickness','SOLIDIFY');mod.thickness=.006;mod.offset=-1
    # Mirror uses a dedicated quad: the runtime can bind a real rear view.
    x,y,z=a['mirror_center'];mirror=b.group('Central mirror',pos=(x,y,z),role='mirror_center',mirror_size=[.244,.071],mirror_revision=2)
    b.box('Rear view mirror housing',(x,y,z),(.267,.092,.025),'black',mirror,bevel=.007)
    b.face('Rear view reflective face',(x,y,z-.013),.244,.071,'mirror',mirror,radius=.009)
    from aurora_mirrors import aim_mirror,build_center_mount
    aim_mirror(mirror,g,(x,y,z),(0,y,g.cabin_rear_z-35))
    mirror['mirror_revision']=3;mirror['mirror_radius']=0.0
    build_center_mount(b,mirror)
    x,y,z=a['lamp'];lamp=b.group('Roof lamp',pos=(x,y,z),role='cabin_lamp')
    b.box('Overhead lamp frame',(x,y,z),(.19,.016,.085),'black',lamp,bevel=.003)
    b.box('Overhead lamp diffuser',(x,y-.009,z),(.157,.003,.052),'white',lamp,bevel=.0004)
    parent['vehicle_cabin']=b.layout.contract()
    return b.parts

LEGACY_OWNED=('Dash lower knee','Aurora dashboard','Dashboard aluminium','Recessed dash','Air vent adjustable',
    'Aurora centre display','Centre display','Climate rotary','Dial index','Console toggle','Toggle status','Switch row labels',
    'Instrument','Analogue dial','Matte gauge','Gauge ','Cluster odometer','cockpit_steering','Steering column','Column stalk',
    'Aurora bucket seat','Door interior trim','Centre tunnel trim','Leather shifter','Gearshift lever','Manual gear','Shift pattern',
    'Mechanical handbrake','Pedal arm','Drilled pedal','Pedal grip','Rear view mirror','Rear view reflective','Mirror roof mount')

def replace_cabin(parent,geometry):
    for obj in list(parent.children):
        if obj.get('aurora_cabin_owned')or obj.name.startswith(LEGACY_OWNED):
            for child in reversed(list(obj.children_recursive)):bpy.data.objects.remove(child,do_unlink=True)
            bpy.data.objects.remove(obj,do_unlink=True)
    return build_cabin(parent,geometry)

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--master',required=True,type=Path);parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);source=args.master.resolve();out=args.output.resolve()
    if(out/'Aurora-S1.blend').exists():raise FileExistsError('Cabin generation requires a fresh candidate directory')
    before=hashlib.sha256(source.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False)
    root=bpy.data.objects['Aurora_S1'];contract=root['vehicle_geometry'].to_dict()
    fields=VehicleDimensions.__dataclass_fields__;geometry=VehicleGeometry(VehicleDimensions(**{key:value for key,value in contract.items()if key in fields}))
    parts=replace_cabin(bpy.data.objects['Cockpit'],geometry)
    from aurora_control_fit import fit_footwell_structure
    parts.extend(fit_footwell_structure(root,geometry))
    from aurora_cabin_exterior import attach_body_controls
    parts.extend(attach_body_controls(root,geometry))
    structural=bpy.data.objects.get('Hollow formed transmission tunnel')
    if structural:
        vertices,faces=tunnel_mesh(geometry);data=bpy.data.meshes.new('Shared tapered transmission tunnel')
        data.from_pydata([v(p)for p in vertices],[],faces);data.update()
        for material in structural.data.materials:data.materials.append(material)
        for polygon in data.polygons:polygon.use_smooth=True
        structural.data=data
    from aurora_materials import project_material_uvs
    scales={m.name:1/float(m.get('texture_metres_per_repeat',.1))for m in bpy.data.materials if m.get('texture_metres_per_repeat')}
    project_material_uvs(parts,scales)
    out.mkdir(parents=True,exist_ok=True);bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Aurora-S1.blend'),compress=False)
    if hashlib.sha256(source.read_bytes()).hexdigest()!=before:raise RuntimeError('Artist source changed during candidate generation')
    report={'source_sha256':before,'candidate_sha256':hashlib.sha256((out/'Aurora-S1.blend').read_bytes()).hexdigest(),'source_unchanged':True,'new_parts':len(parts),'contract':CabinLayout(geometry).contract()}
    (out/'cabin-build-report.json').write_text(json.dumps(report,indent=2)+'\n')
    print('AURORA_CABIN '+json.dumps(report))

if __name__=='__main__':main()
