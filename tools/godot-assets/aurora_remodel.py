"""Aurora S1 native art master. Blender 5.3, metres, helpers use game XYZ.

Run: blender --background --threads 2 --python aurora_remodel.py -- --output DIR
The .blend is editable; every part is named and grouped by real assembly.
"""
import bpy, bmesh, math, json, sys, argparse
from pathlib import Path
from mathutils import Vector, Matrix
from math import sin, cos, pi, sqrt
sys.path.insert(0, str(Path(__file__).resolve().parent))
from vehicle_geometry import VehicleGeometry, VehicleDimensions
from aurora_mechanics import gearbox_layout,mating_helix,gear_pairs

parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True)
parser.add_argument('--renders', action='store_true')
parser.add_argument('--export', action='store_true')
parser.add_argument('--parameters')
args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
OUT = Path(args.output); OUT.mkdir(parents=True, exist_ok=True)
if (OUT/'Aurora-S1.blend').exists():
    raise FileExistsError('Generation requires a fresh candidate directory; the authored master is never overwritten')
parameter_data=json.loads(Path(args.parameters).read_text(encoding='utf-8')) if args.parameters else {}
GEOMETRY=VehicleGeometry(VehicleDimensions(**parameter_data.get('dimensions',parameter_data)))
D=GEOMETRY.dimensions
GEARBOX=gearbox_layout()
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system='METRIC';scene.unit_settings.length_unit='METERS';scene.unit_settings.scale_length=1.0
scene.render.threads_mode='FIXED'; scene.render.threads=2
M = {}; PARTS = []

WHEEL_FRAME=None
def v(p):
    if WHEEL_FRAME:
        old,new=WHEEL_FRAME
        d=GEOMETRY.dimensions
        p=(new[0]+(p[0]-old[0])*d.wheel_width/.258,
           new[1]+(p[1]-old[1])*d.wheel_radius/.33,
           new[2]+(p[2]-old[2])*d.wheel_radius/.33)
    return Vector((p[0],-p[2],p[1]))
def parent_keep(o,p):
    mat=o.matrix_world.copy(); o.parent=p; o.matrix_world=mat
    return o
def group(name,parent=None,pos=(0,0,0),**data):
    o=bpy.data.objects.new(name,None); scene.collection.objects.link(o); o.matrix_world=Matrix.Translation(v(pos))
    if parent: parent_keep(o,parent)
    for k,value in data.items(): o[k]=value
    return o
def material(name,color,metal=0,rough=.4,coat=0,alpha=1,emission=0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,alpha)
    if bpy.app.version<(5,0,0):m.use_nodes=True
    m.use_backface_culling=alpha>=1
    bs=m.node_tree.nodes.get('Principled BSDF')
    for key,value in [('Base Color',(*color,alpha)),('Metallic',metal),('Roughness',rough),('Coat Weight',coat),('Coat Roughness',.18),('Alpha',alpha)]: bs.inputs[key].default_value=value
    if alpha<1:
        m.surface_render_method='DITHERED'
        bs.inputs['Transmission Weight'].default_value=.12
    if emission:
        bs.inputs['Emission Color'].default_value=(*color,1); bs.inputs['Emission Strength'].default_value=emission
    M[name]=m; return m

paint=material('exterior_paint',(.055,.24,.48),.32,.24,.85)
white=material('Warm white livery',(.83,.85,.84),.20,.29,.55)
black=material('Satin graphite trim',(.018,.024,.032),.18,.34)
rubber=material('Tyre rubber',(.014,.017,.022),0,.82)
tread=material('Tyre grooves',(.004,.006,.009),0,.94)
seal=material('EPDM window seals',(.008,.012,.018),0,.72)
glass=material('Smoked laminated glass',(.025,.045,.065),.18,.055,.65,.16)
steel=material('Brushed aluminium',(.43,.47,.52),.88,.28)
chrome=material('Machined metal',(.68,.72,.76),.94,.19)
darkmetal=material('Cast iron',(.085,.10,.12),.72,.5)
red=material('Caliper ceramic red',(.57,.028,.022),.35,.29,.2)
gold=material('Zinc plated fasteners',(.47,.33,.13),.85,.32)
blue=material('Silicone blue',(.018,.065,.19),.05,.65)
orange=material('Harness orange',(.78,.15,.025),0,.83)
cloth=material('Aurora woven seat textile',(.025,.037,.048),0,.95)
leather=material('Soft dashboard polymer',(.018,.027,.035),0,.73)
screen=material('Instrument display',(.012,.032,.040),.05,.28,0,1,.25)
led=material('Warm white LED',(.83,.91,1),.1,.17,0,1,3)
tail=material('Ruby LED guide',(.65,.005,.01),.15,.23,0,1,2)
amber=material('Amber indicator',(.95,.22,.012),.1,.2,0,1,1)

# Small real texture for tactile cabin materials, exported as a normal image.
def fabric_texture(mat):
    image=bpy.data.images.new('Aurora woven micro normal',width=128,height=128)
    data=[]
    for y in range(128):
        for x in range(128):
            wave=sin(x*pi/2)*.07+cos(y*pi/2)*.07
            data.extend((.5+wave,.5-wave,1,1))
    image.pixels.foreach_set(data); image.colorspace_settings.name='Non-Color'; image.pack()
    nodes=mat.node_tree.nodes; tex=nodes.new('ShaderNodeTexImage'); tex.image=image
    normal=nodes.new('ShaderNodeNormalMap'); normal.inputs['Strength'].default_value=.22
    mat.node_tree.links.new(tex.outputs['Color'],normal.inputs['Color']); mat.node_tree.links.new(normal.outputs[0],nodes.get('Principled BSDF').inputs['Normal'])
fabric_texture(cloth)

car=group('Aurora_S1',native_revision=3,authoring='Shared construction surfaces and protected authored master',units='metres')
car['vehicle_geometry']=GEOMETRY.contract()
wheelhouse_centres={tag:(side*(D.track/2-D.wheel_width/2-.015-.13),.60+D.wheel_radius-.33,-D.wheelbase/2)
                   for tag,side in [('rl',1),('rr',-1)]}
car['construction_anchors']={'rear_wheelhouse_centers':wheelhouse_centres,
                            'engine_mount_shift':(0,D.wheel_radius-.33,D.wheelbase/2-1.25),
                            'gearbox_layout':GEARBOX}
shell=group('Shell',car); cabin=group('Cockpit',car); glazing=group('Glass',car)
engine=group('Engine',car,assembly='engine'); gearbox=group('Gearbox',car,assembly='gearing')
drive=group('Driveline',car,assembly='gearing'); frame=group('Chassis',car,assembly='chassis')
susp=group('Suspension',car,assembly='suspension'); brakes=group('Brakes',car,assembly='brakes')
groups={'shell':shell,'cabin':cabin,'glass':glazing,'engine':engine,'gearbox':gearbox,'drive':drive,'frame':frame,'susp':susp,'brakes':brakes}

def finish(o,name,mat,parent,smooth=False,bevel=0,**data):
    o.name=name
    if mat: o.data.materials.append(mat)
    if parent: parent_keep(o,parent)
    if smooth and o.type=='MESH':
        for poly in o.data.polygons: poly.use_smooth=True
    if bevel:
        extents=[max(v.co[i] for v in o.data.vertices)-min(v.co[i] for v in o.data.vertices)for i in range(3)]
        valid=[d for d in extents if d>1e-9]
        width=min(bevel,min(valid)*.18) if valid else 0
        m=o.modifiers.new('Manufactured edge radius','BEVEL'); m.width=width; m.segments=2
        m.use_clamp_overlap=True;m.harden_normals=True;m.limit_method='ANGLE';m.angle_limit=.52
        m=o.modifiers.new('Area weighted normals','WEIGHTED_NORMAL'); m.keep_sharp=True; m.weight=50
    for k,value in data.items(): o[k]=value
    o['source_name']=name; PARTS.append(o)
    if 'qa_role' not in o:o['qa_role']='solid'
    return o
def mesh(name,verts,faces,mat,parent=shell,smooth=True,bevel=0,**data):
    me=bpy.data.meshes.new(name); me.from_pydata([v(p) for p in verts],[],faces); me.update()
    bm=bmesh.new();bm.from_mesh(me)
    if bm.edges and all(edge.is_manifold for edge in bm.edges):
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        if bm.calc_volume(signed=True)<0:bmesh.ops.reverse_faces(bm,faces=list(bm.faces))
        bm.to_mesh(me);me.update()
    bm.free()
    o=bpy.data.objects.new(name,me); scene.collection.objects.link(o)
    return finish(o,name,mat,parent,smooth,bevel,**data)
def at_origin(o,point):
    world=o.matrix_world.copy();offset=world.inverted()@v(point)
    for vert in o.data.vertices:vert.co-=offset
    o.matrix_world=world@Matrix.Translation(offset)
    return o
def box(name,pos,size,mat,parent=shell,bevel=.008,**data):
    vs=[tuple(pos[i]+sign[i]*size[i]/2 for i in range(3)) for sign in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    return at_origin(mesh(name,vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mat,parent,True,bevel,**data),pos)
def cylinder(name,a,b,r,mat,parent=engine,verts=32,**data):
    aa,bb=Vector(a),Vector(b);d=(bb-aa).normalized();u=d.cross(Vector((0,1,0)) if abs(d.y)<.9 else Vector((1,0,0))).normalized();vv=d.cross(u)
    vs=[tuple(end+r*(u*cos(j*2*pi/verts)+vv*sin(j*2*pi/verts))) for end in [aa,bb] for j in range(verts)]
    faces=[tuple(reversed(range(verts))),tuple(range(verts,verts*2))]+[(j,(j+1)%verts,(j+1)%verts+verts,j+verts) for j in range(verts)]
    length=(bb-aa).length
    if length<1e-7 or r<1e-7:raise ValueError('Degenerate cylinder construction: '+name)
    # Thin coins/lenses must not receive a radius larger than their thickness.
    bevel=0 if length<.003 else min(.0015,r*.08,length*.18)
    return at_origin(mesh(name,vs,faces,mat,parent,True,bevel,**data),tuple((aa+bb)/2))
def tube(name,points,r,mat,parent=engine,closed=False,**data):
    curve=bpy.data.curves.new(name,'CURVE'); curve.dimensions='3D'; curve.resolution_u=8
    spline=curve.splines.new('POLY'); spline.points.add(len(points)-1)
    for pt,co in zip(spline.points,points): pt.co=(*v(co),1)
    spline.use_cyclic_u=closed; curve.bevel_depth=r; curve.bevel_resolution=1; curve.resolution_u=1
    curve.use_fill_caps=True
    o=bpy.data.objects.new(name,curve); scene.collection.objects.link(o)
    parent_keep(o,parent)
    for k,value in data.items():o[k]=value
    o['source_name']=name; PARTS.append(o); o.data.materials.append(mat)
    o['qa_role']='closed_tube'
    return o
def torus(name,pos,major,minor,mat,parent=engine,axis='x',**data):
    d=Vector({'x':(1,0,0),'y':(0,1,0),'z':(0,0,1)}[axis]);u=d.cross(Vector((0,1,0)) if axis!='y' else Vector((1,0,0)));vv=d.cross(u);center=Vector(pos)
    vs=[]
    n=max(16,min(64,round(major*210)));m=8
    for i in range(n):
        radial=u*cos(i*2*pi/n)+vv*sin(i*2*pi/n)
        for j in range(m):vs.append(tuple(center+radial*(major+minor*cos(j*2*pi/m))+d*minor*sin(j*2*pi/m)))
    return at_origin(mesh(name,vs,[(i*m+j,((i+1)%n)*m+j,((i+1)%n)*m+(j+1)%m,i*m+(j+1)%m) for i in range(n) for j in range(m)],mat,parent,True,0,**data),pos)
def sphere(name,pos,size,mat,parent=shell):
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=32,v_segments=16,radius=1)
    for vert in bm.verts:vert.co=Vector((vert.co.x*size[0],vert.co.y*size[2],vert.co.z*size[1]))+v(pos)
    me=bpy.data.meshes.new(name);bm.to_mesh(me);bm.free();o=bpy.data.objects.new(name,me);scene.collection.objects.link(o)
    return at_origin(finish(o,name,mat,parent,True),pos)
def text(name,string,pos,size,mat,parent=cabin,normal=(0,0,-1),rotation=0):
    c=bpy.data.curves.new(name,'FONT'); c.body=string; c.size=size; c.align_x='CENTER'; c.align_y='CENTER'; c.extrude=.00008; c.offset=0; c.space_character=1.05; c.resolution_u=3
    o=bpy.data.objects.new(name,c); scene.collection.objects.link(o)
    q=v(normal).to_track_quat('Z','Y').to_euler();q.rotate_axis('Z',rotation)
    o.matrix_world=Matrix.Translation(v(pos))@q.to_matrix().to_4x4()
    o.data.materials.append(mat); parent_keep(o,parent); o['qa_role']='text'; o['qa_allow_intersections']=True; PARTS.append(o); return o
def bolt(name,pos,axis='y',radius=.006,parent=engine):
    d={'x':(radius,0,0),'y':(0,radius,0),'z':(0,0,radius)}[axis]
    return cylinder(name,pos,tuple(pos[i]+d[i] for i in range(3)),radius,gold,parent,6)
def ribbon(name,points,width,mat,parent=cabin,axis=(1,0,0)):
    vs=[]
    for p in points:
        for sign in [-1,1]:vs.append(tuple(p[i]+sign*axis[i]*width/2 for i in range(3)))
    o=mesh(name,vs,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(points)-1)],mat,parent,True,qa_role='fabric_ribbon')
    m=o.modifiers.new('Editable woven strap gauge','SOLIDIFY');m.thickness=.0012;m.offset=0
    return o
def interp(z,values):
    for (a,x),(b,y) in zip(values,values[1:]):
        if a<=z<=b:return x+(y-x)*(z-a)/(b-a)
    return values[0][1] if z<values[0][0] else values[-1][1]

from aurora_body import build_body
build_body(globals(),GEOMETRY)

# Wheel assemblies: fixed brake calipers, steer pivots, separate spinning hubs.
wheel_groups=[]; brake_groups=[]
for side in [-1,1]:
    for front in [True,False]:
        x=side*.7725; z=1.25 if front else -1.25; tag=('f' if front else 'r')+('l' if side>0 else 'r')
        WHEEL_FRAME=((x,.33,z),GEOMETRY.wheel_center(tag))
        steer=group('wheel_'+tag,car,(x,.33,z),native_role='wheel_steer',motion='steering',front=front)
        spin=group('wheel_spin_'+tag,steer,(x,.33,z),native_role='wheel_spin',motion='wheel')
        wheel_groups.append(steer)
        profile=[(-.118,.251),(-.129,.277),(-.126,.304),(-.106,.326),(-.080,.33),(.080,.33),(.106,.326),(.126,.304),(.129,.277),(.118,.251)]
        vs=[]; n=96
        for dx,r in profile:
            for j in range(n):
                a=j*2*pi/n;vs.append((x+dx,.33+r*cos(a),z+r*sin(a)))
        mesh('S1 radial tyre '+tag,vs,[(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j) for i in range(len(profile)-1) for j in range(n)],rubber,spin,qa_role='tyre_shell',qa_open_surface=True)
        for dx in [-.058,.0,.058]:
            torus('Circumferential tread channel',(x+dx,.33,z),.3303,.0026,tread,spin,'x')
        for j in range(56):
            a=j*2*pi/56
            for offset in [-1,1]:
                pts=[]
                for t in range(5):
                    dx=offset*(.015+t*.023);aa=a+offset*t*.014;r=.3306-max(0,abs(dx)-.075)*.12
                    pts.append((x+dx,.33+r*cos(aa),z+r*sin(aa)))
                tube('Directional tread sipe',pts,.0015,tread,spin)
        # Barrel and rim lips; ten sculpted twin spokes with hollow spaces.
        for dx in [-.115,.115]:torus('Machined wheel rim lip',(x+dx,.33,z),.246,.010,chrome,spin,'x')
        torus('Inner wheel barrel',(x,.33,z),.24,.011,darkmetal,spin,'x')
        cylinder('Forged wheel hub',(x-.026,.33,z),(x+.026,.33,z),.073,steel,spin)
        for j in range(10):
            a=2*pi*j/10+.05;vs=[]
            for r,w,dx in [(.064,.021,.105),(.16,.017,.110),(.241,.015,.102)]:
                for sign in [-1,1]:vs.append((x+side*dx,.33+r*cos(a)+sign*w*sin(a),z+r*sin(a)-sign*w*cos(a)))
            sp=mesh('Forged split spoke',vs,[(0,1,3,2),(2,3,5,4)],steel,spin,True)
            mod=sp.modifiers.new('Spoke thickness','SOLIDIFY');mod.thickness=.017
            mod=sp.modifiers.new('Spoke edge radius','BEVEL');mod.width=.004;mod.segments=3
        cylinder('Center cap',(x+side*.12,.33,z),(x+side*.127,.33,z),.042,black,spin)
        for j in range(5):
            a=j*2*pi/5
            bolt('Wheel lug',(x+side*.126,.33+.054*cos(a),z+.054*sin(a)),'x',.008,spin)
        text('Tyre sidewall S1','APEX  /  SPORT S1',(x+side*.131,.33+.287,z),.014,steel,spin,(side,0,0))
        text('Tyre sidewall dimensions','255 / 35 R19',(x+side*.131,.33-.287,z),.013,steel,spin,(side,0,0))
        br=group('Brake corner '+tag,steer,assembly='brakes');brake_groups.append(br)
        # Topologically perforated disc: actual holes, no dark overlay cylinders.
        from aurora_mechanics import perforated_rotor
        rotorx=x+side*.033
        disc_vertices,disc_faces=perforated_rotor()
        disc=mesh('Vented brake disc '+tag,[(rotorx+dx,.33+yy,z+zz)for dx,yy,zz in disc_vertices],
                  disc_faces,steel,br,False,sensor='brakes',qa_role='perforated_solid',componentCategory='brakeCooling')
        # Machined ventilation edge retains an intentionally open cooling channel.
        for rr in [.183,.104]:torus('Ventilated brake rotor edge',(rotorx,.33,z),rr,.0035,steel,br,'x',sensor='brakes')
        caliper=box('Four piston fixed caliper '+tag,(x+side*.04,.35,z-.16),(.11,.17,.09),red,br,.019,sensor='brakes',componentCategory='brakeCooling')
        text('Caliper name','APEX',(x+side*.101,.36,z-.16),.020,white,br,(side,0,0))
        tube('Braided brake hose',[(x-side*.12,.40,z-.15),(x-side*.20,.53,z-.18),(side*.39,.59,z-.12)],.004,black,br)
        for brake_part in list(br.children):
            if any(token in brake_part.name.lower() for token in ['rotor','disc','drilling']):
                parent_keep(brake_part,spin)
                brake_part['assembly']='brakes'

WHEEL_FRAME=None

# Complete underbody, subframes and RWD mechanical package.
for side in (-1,1):
    points=[];count=65
    for i in range(count):
        z=(-D.wheelbase/2-.17)+(D.wheelbase+.02)*i/(count-1)
        outer=GEOMETRY.static_floor_outer(z)
        points.extend([(side*.20,.21,z),(side*outer,.21,z)])
    pan=mesh('Pressed steel side floor pan',points,[(2*i,2*i+2,2*i+3,2*i+1)for i in range(count-1)],darkmetal,frame,False,qa_role='manufactured_sheet')
    mod=pan.modifiers.new('Editable floor gauge','SOLIDIFY');mod.thickness=.025
    rail_points=[];rail_sections=49
    for j in range(rail_sections):
        z=-D.wheelbase/2-.35+(D.wheelbase+.60)*j/(rail_sections-1)
        front_blend=math.exp(-((z-D.wheelbase/2)/.65)**4)
        centre=side*(.49-.19*front_blend)*GEOMETRY.sx
        rail_points +=[(centre+dx,.26+dy,z)for dx,dy in [(-.0375,-.06),(.0375,-.06),(.0375,.06),(-.0375,.06)]]
    rail_faces=[(3,2,1,0),tuple(4*(rail_sections-1)+k for k in range(4))]
    rail_faces +=[(4*j+k,4*j+(k+1)%4,4*(j+1)+(k+1)%4,4*(j+1)+k)for j in range(rail_sections-1)for k in range(4)]
    mesh('Longitudinal chassis rail',rail_points,rail_faces,darkmetal,frame,False,.006)
for z in [-D.wheelbase/2-.18,GEOMETRY.cowl_z-.04,D.wheelbase/2+.20]:box('Crossmember',(0,.245,z),(min(1.30*GEOMETRY.sx,2*GEOMETRY.static_floor_outer(z)),.08,.07),darkmetal,frame,.012)
tunnel_ceiling=GEARBOX['case_center'][1]+GEARBOX['case_height']/2+.03
tunnel_profile=[(-.16,.22),(-.16,tunnel_ceiling-.045),(-.11,tunnel_ceiling-.015),(0,tunnel_ceiling),(.11,tunnel_ceiling-.015),(.16,tunnel_ceiling-.045),(.16,.22)]
tunnel_verts=[(x*GEARBOX['tunnel_width']/.32+GEARBOX['tunnel_center_x'],y,z)
              for z in [-D.wheelbase/2+.235,GEOMETRY.cowl_z-.045]for x,y in tunnel_profile]
tunnel=mesh('Hollow formed transmission tunnel',tunnel_verts,[(i,i+1,i+8,i+7)for i in range(6)],darkmetal,frame,True)
mod=tunnel.modifiers.new('Tunnel sheet gauge','SOLIDIFY');mod.thickness=.008
fuel_z=-D.wheelbase/2-.38
box('Rear fuel cell',(0,.42,fuel_z),(.73,.26,.40),black,frame,.035)
for x in [-.23,.23]:box('Fuel cell strap',(x,.57,fuel_z),(.027,.012,.43),steel,frame,.004)
from aurora_suspension import build_suspension
build_suspension(globals(),GEOMETRY)

# Longitudinal turbo four, aluminium covers, actual service hardware.
box('I4 aluminium cylinder block',(0,.58,1.15),(.35,.31,.64),darkmetal,engine,.028,sensor='oil',cutawayOpacity=.16)
box('Cast oil sump',(0,.37,1.16),(.33,.13,.57),steel,engine,.028,sensor='oil')
for side in [-1,1]:
    for j in range(6):
        z=.90+j*.10
        box('Cylinder block cast reinforcing rib',(side*.180,.57,z),(.025,.25,.015),darkmetal,engine,.004)
        bolt('Cylinder block side bolt',(side*.199,.65,z),'x',.006,engine)
cylinder('Replaceable oil filter',(.20,.43,.94),(.20,.56,.94),.041,black,engine,sensor='oil')
cylinder('Starter motor',(-.22,.41,.75),(-.22,.41,.56),.045,darkmetal,engine)
cylinder('Starter solenoid',(-.22,.47,.72),(-.22,.47,.62),.021,steel,engine)
cylinder('Alternator housing',(.25,.49,1.46),(.25,.49,1.57),.065,steel,engine)
for j in range(10):
    aa=j*2*pi/10
    cylinder('Alternator ventilation slot',(.25+.057*cos(aa),.49+.057*sin(aa),1.47),(.25+.057*cos(aa),.49+.057*sin(aa),1.55),.004,black,engine)
torus('Alternator drive pulley',(.25,.49,1.59),.045,.009,darkmetal,engine,'z',motion='shaft')
for j in range(7):box('Sump cooling fin',(0,.325, .93+j*.075),(.35,.025,.012),steel,engine,.003)
head=box('Cylinder head',(0,.76,1.15),(.38,.10,.69),steel,engine,.014,sensor='coolant',cutawayOpacity=.18)
box('Aurora S1 cam cover',(0,.833,1.15),(.30,.067,.64),paint,engine,.024,sensor='oil',explosion=[0,.28,0])
text('Cam cover lettering','A U R O R A  /  T 1.6',(0,.870,1.15),.030,chrome,engine,(0,1,0),pi/2)
for j in range(4):
    z=.92+j*.155
    coil=box('Coil on plug '+str(j+1),(0,.875,z),(.082,.029,.075),black,engine,.008)
    tube('Coil wiring',[(.04,.885,z),(.10,.88,z),(.13,.85,.87)],.0033,black,engine)
    for side in [-1,1]:bolt('Valve cover captive bolt',(side*.132,.871,z),'y',.0045,engine)
    # Actual cutaway internals behind an opaque casing, visible on working view.
    piston=cylinder('Piston '+str(j+1),(0,.58,z),(0,.64,z),.052,steel,engine,motion='piston',phase=(j%2)*pi,revealAt='working',componentCategory='internals')
    for yy in [.626,.615]:torus('Piston ring',(0,yy,z),.052,.0025,darkmetal,piston,'y')
    cylinder('Connecting rod '+str(j+1),(0,.44,z),(0,.57,z),.011,steel,engine,motion='connectingRod',phase=(j%2)*pi,revealAt='working',componentCategory='internals')
    for side in [-1,1]:
        tube('Exhaust primary runner' if side<0 else 'Intake runner',[(side*.17,.733,z),(side*.26,.72,z),(side*.31,.63,z-.04),(side*.35,.57,1.13)],.022,steel,engine)
    for side in [-1,1]:
        for dz in [-.025,.025]:
            valve=cylinder('Intake exhaust valve',(side*.035,.70,z+dz),(side*.035,.765,z+dz),.004,chrome,engine,motion='valve',phase=j*pi/2,revealAt='working',componentCategory='internals')
            cylinder('Valve head',(side*.035,.696,z+dz),(side*.035,.702,z+dz),.017,steel,valve,revealAt='working',componentCategory='internals')
cylinder('Crankshaft',(0,.44,.80),(0,.44,1.50),.025,chrome,engine,motion='shaft',axis='z',revealAt='working')
for x in [-.09,.09]:cylinder('Overhead camshaft',(x,.78,.81),(x,.78,1.50),.013,steel,engine,motion='shaft',axis='z',ratio=.5,revealAt='working')
box('Intake plenum',(.29,.73,1.20),(.17,.14,.52),steel,engine,.06,componentCategory='induction')
torus('Turbo compressor housing',(-.36,.57,1.11),.080,.033,steel,engine,'z',componentCategory='induction',sensor='coolant')
torus('Turbo turbine volute',(-.36,.57,1.22),.075,.027,darkmetal,engine,'z',componentCategory='induction')
cylinder('Turbo inlet',(-.36,.57,1.04),(-.36,.57,.98),.045,steel,engine)
turbo=group('Turbo compressor wheel',engine,(-.36,.57,1.005),motion='turbo',componentCategory='induction',revealAt='working')
for j in range(10):
    a=j*2*pi/10
    cylinder('Turbo blade',(-.36,.57,1.005),(-.36+.04*cos(a),.57+.04*sin(a),1.008),.002,chrome,turbo)
tube('Intercooler hot pipe',[(-.42,.55,1.11),(-.53,.50,1.28),(-.52,.37,1.75),(-.43,.36,1.88)],.033,steel,engine,componentCategory='induction')
tube('Intercooler cold pipe',[(.43,.36,1.88),(.50,.40,1.58),(.43,.72,1.47),(.30,.74,1.42)],.033,steel,engine,componentCategory='induction')
for side in [-1,1]:
    cylinder('Silicone boost hose',(side*.43,.36,1.83),(side*.43,.36,1.91),.037,blue,engine)
    for z in [1.84,1.90]:torus('Boost hose clamp',(side*.43,.36,z),.038,.003,chrome,engine,'z')
for name,z,y,w,h in [('Intercooler',1.91,.36,.85,.19),('Water radiator',1.78,.59,.76,.36)]:
    box(name+' core',(0,y,z),(w,h,.045),darkmetal,engine,.006,componentCategory='cooling',sensor='coolant')
    for i in range(28):box(name+' aluminium cooling fin',(-w/2+i*w/27,y,z+.027),(.006,h,.018),steel,engine,.001)
    for side in [-1,1]:box(name+' end tank',(side*(w/2+.025),y,z),(.05,h,.065),steel,engine,.015)
fan=group('Radiator electric fan',engine,(0,.59,1.70),motion='fan',componentCategory='cooling')
torus('Fan shroud',(0,.59,1.70),.16,.018,black,engine,'z')
for j in range(7):
    a=j*2*pi/7
    blade=mesh('Cooling fan blade',[(.045*cos(a),.59+.045*sin(a),1.70),(.15*cos(a+.3),.59+.15*sin(a+.3),1.70),(.15*cos(a+.65),.59+.15*sin(a+.65),1.70),(.045*cos(a+.4),.59+.045*sin(a+.4),1.70)],[(0,1,2,3)],black,fan,False,qa_role='manufactured_sheet')
    mod=blade.modifiers.new('Editable fan blade gauge','SOLIDIFY');mod.thickness=.0015
tube('Upper radiator hose',[(.18,.78,1.48),(.32,.79,1.59),(.30,.76,1.77)],.019,seal,engine)
box('12 volt battery',(.48,.57,.88),(.22,.22,.29),black,engine,.014)
for z in [.80,.96]:
    cylinder('Battery terminal',(.48,.69,z),(.48,.71,z),.014,chrome,engine)
    tube('Battery cable',[(.48,.71,z),(.61,.68,z),(.63,.46,1.0)],.006,red if z==.80 else seal,engine)
box('Coolant expansion tank',(-.50,.67,.82),(.14,.16,.16),white,engine,.03)
cylinder('Coolant pressure cap',(-.5,.75,.82),(-.5,.77,.82),.039,black,engine)
box('Brake fluid reservoir',(.52,.74,.66),(.12,.10,.13),white,engine,.015)
for z in [.64,.70]:cylinder('Reservoir cap',(.52,.79,z),(.52,.803,z),.027,black,engine)
for x in [-.30,.30]:
    cylinder('Engine mounting arm',(x,.43,1.13),(x*1.7,.38,1.13),.025,darkmetal,engine)
    cylinder('Engine rubber mount',(x*1.7,.36,1.13),(x*1.7,.41,1.13),.038,seal,engine)
tube('Exhaust downpipe',[(-.36,.50,1.22),(-.41,.30,1.16),(-.32,.24,.77),(-.25,.22,-.9),(-.44,.26,-1.70),(-.52,.30,-1.93)],.033,darkmetal,drive)
cylinder('Rear exhaust silencer',(-.44,.27,-1.43),(-.44,.27,-1.80),.094,steel,drive)
for z in [1.48,1.58]:torus('Accessory pulley',(0,.51,z),.075,.012,darkmetal,engine,'z',motion='shaft')
tube('Accessory serpentine belt',[(0,.58,1.52),(.17,.60,1.52),(.22,.44,1.52),(0,.43,1.52),(-.06,.49,1.52)],.008,seal,engine,True)

# Six-speed cast gearbox with ribs, fasteners, selectors, clutch and geartrain.
gear_y=GEARBOX['shaft_axes'][0][1]
gearcenter=(0,gear_y,.63)
sphere('Clutch bellhousing',gearcenter,(.21,.20,.15),steel,gearbox)
box('Six speed transmission casing',GEARBOX['case_center'],(GEARBOX['case_width'],.22,.58),steel,gearbox,.065,sensor='gearbox',cutawayOpacity=.20,componentCategory='transmission')
for j in range(9):box('Transmission reinforcing rib',(.0525,GEARBOX['case_center'][1],.02+j*.065),(.305,.24,.012),darkmetal,gearbox,.005)
for index,(shaft_x,shaft_y) in enumerate(GEARBOX['shaft_axes']):
    shaft=cylinder('Transmission input shaft' if index==0 else 'Transmission counter shaft',
                   (shaft_x,shaft_y,GEARBOX['input_front_z'] if index==0 else GEARBOX['counter_front_z']),(shaft_x,shaft_y,-.08),GEARBOX['shaft_radius'],chrome,gearbox,motion='shaft' if index==0 else 'gearshaft',ratio=1,coupled_to_input=True,stock_gear_ratios=[l/r for l,r,m in gear_pairs()],
                   qa_role='shaft',gear_shaft_index=index,shaft_radius=GEARBOX['shaft_radius'])
    for z in (-.035,.59):torus('Transmission shaft bearing',(shaft_x,shaft_y,z),.015,.0045,darkmetal,gearbox,'z')
from aurora_mechanics import gear_pairs,involute_gear
for i,(teeth_left,teeth_right,module) in enumerate(gear_pairs()):
    z=.05+i*.08
    for index,((x,shaft_y),teeth,direction,twist) in enumerate(zip(GEARBOX['shaft_axes'],[teeth_left,teeth_right],[1,-1],mating_helix(teeth_left,teeth_right))):
        vs,fs=involute_gear(teeth,module,bore=GEARBOX['bore_radius'],helix=twist)
        phase=0 if direction==1 else pi+pi/teeth
        points=[(x+xx*cos(phase)-yy*sin(phase),shaft_y+xx*sin(phase)+yy*cos(phase),z+zz)for xx,yy,zz in vs]
        gear=mesh('Helical gear wheel',points,fs,steel,gearbox,False,0,motion='gearshaft',direction=direction,
                  ratio=teeth_left/teeth,revealAt='working',componentCategory='transmission',
                  tooth_count=teeth,gear_module=module,pitch_radius=module*teeth/2,gear_shaft_index=index,bore_radius=GEARBOX['bore_radius'],helix_twist=twist,qa_role='bored_solid')
        at_origin(gear,(x,shaft_y,z))
clutch=torus('Clutch pressure plate',(0,gear_y,.65),.15,.018,darkmetal,gearbox,'z',motion='clutch',coupled_to_input=True,revealAt='working',componentCategory='clutch',sensor='clutch')
for i in range(12):
    a=i*2*pi/12
    cylinder('Clutch diaphragm finger',(.045*cos(a),gear_y+.045*sin(a),.66),(.13*cos(a),gear_y+.13*sin(a),.66),.004,steel,clutch,revealAt='working',componentCategory='clutch')
for side in [-1,1]:
    for z in [.05,.24,.44,.61]:bolt('Gearbox casing bolt',(GEARBOX['case_center'][0]+side*(GEARBOX['case_width']/2+.004),.43,z),'x',.006,gearbox)
tube('Selector linkage',[(.07,.51,.42),(.10,.53,.1),(.08,.52,-.04)],.009,steel,gearbox,motion='selector')

# Cabin: bespoke compact cockpit, tactile trim, real sightlines and controls.
carpet_points=[]
for j in range(55):
    z=-D.wheelbase/2-.10+(GEOMETRY.cowl_z+.09+D.wheelbase/2+.10)*j/54
    w=.715*GEOMETRY.sx
    if abs(z+D.wheelbase/2)<D.wheel_radius+.12:w=min(w,D.track/2-D.wheel_width/2-.02)
    carpet_points.extend([(-w,.265,z),(w,.265,z)])
carpet=mesh('Cabin carpet',carpet_points,[(2*j,2*j+2,2*j+3,2*j+1)for j in range(54)],cloth,cabin,True,qa_role='interior_sheet')
modifier=carpet.modifiers.new('Editable carpet gauge','SOLIDIFY');modifier.thickness=.012
box('Rear compartment liner',(0,.55,-D.wheelbase/2-.19),(2*(D.track/2-D.wheel_width/2-.04),.065,.72),cloth,cabin,.012)
for tag in ('rl','rr'):box('Finished rear wheelhouse spring tower',wheelhouse_centres[tag],(.26,.31,.56),cloth,cabin,.035,construction_anchor=tag)
roof_vs=[]
for j in range(25):
    for i in range(29):
        p=GEOMETRY.roof_point(-.94+1.88*i/28,.025+.95*j/24)
        roof_vs.append((p[0],p[1]-.022,p[2]))
headliner=mesh('Roof headliner',roof_vs,[(j*29+i,(j+1)*29+i,(j+1)*29+i+1,j*29+i+1)for j in range(24)for i in range(28)],leather,cabin,True,qa_role='interior_sheet',qa_open_surface=True)
parent_keep(headliner,cabin)
box('Dash lower knee bolster',(0,.72,.48),(1.46,.22,.27),leather,cabin,.08)
dash=box('Aurora dashboard sculpted top',(0,.91,.56),(1.49,.17,.34),leather,cabin,.075)
box('Dashboard aluminium accent',(0,.83,.371),(1.40,.022,.011),steel,cabin,.006)
for x in [-.62,-.14,.14,.62]:
    box('Recessed dash air vent',(x,.855,.361),(.13,.075,.02),black,cabin,.02)
    for j in range(5):box('Air vent adjustable louvre',(x,.834+j*.011,.347),(.103,.003,.008),steel,cabin,.001)
box('Aurora centre display',(0,.873,.336),(.17,.105,.012),screen,cabin,.008)
for string,y,size in [('AURORA',.901,.014),('READY',.870,.019),('25 C   0.0 BAR',.843,.009)]:text('Centre display '+string,string,(0,y,.328),size,white,cabin)
for x in [-.065,0,.065]:
    cylinder('Climate rotary dial',(x,.77,.35),(x,.77,.325),.019,black,cabin)
    tube('Dial index',[(x,.782,.321),(x,.788,.321)],.0013,white,cabin)
for j in range(5):
    x=-.11+j*.055
    box('Console toggle base',(x,.690,.35),(.033,.024,.015),darkmetal,cabin,.004)
    cylinder('Console toggle stem',(x,.690,.333),(x,.700,.317),.003,chrome,cabin)
    cylinder('Toggle status LED',(x,.714,.326),(x,.714,.323),.0025,red if j==0 else led,cabin,12)
text('Switch row labels','FAN   IGN   PUMP   LIGHT   HAZ',(0,.653,.327),.009,white,cabin)

# Gauges face driver, with scale marks, needles and a hood.
box('Instrument cluster hood',(.35,1.015,.495),(.47,.045,.18),leather,cabin,.022)
box('Instrument binnacle',(.35,.935,.438),(.45,.16,.045),black,cabin,.027)
for x,label,maximum in [(.237,'KM/H',240),(.456,'RPM x1000',8)]:
    cylinder('Analogue dial rim',(x,.936,.405),(x,.936,.398),.073,chrome,cabin,64)
    cylinder('Matte gauge dial',(x,.936,.397),(x,.936,.395),.067,black,cabin,64)
    for j in range(41):
        a=(-45+j*270/40)*pi/180
        r1=.055 if j%5==0 else .059
        tube('Gauge engraved graduation',[(x+r1*cos(a),.936+r1*sin(a),.392),(x+.064*cos(a),.936+.064*sin(a),.392)],.0009,red if maximum==8 and j>=37 else white,cabin)
        if j%5==0:
            value=round(j/40*maximum)
            text('Gauge scale',str(value),(x+.046*cos(a),.936+.046*sin(a),.391),.010,white,cabin)
    tube('Gauge orange needle',[(x-.005,.941,.386),(x+.040,.896,.386)],.0018,orange,cabin)
    cylinder('Gauge needle cap',(x,.936,.386),(x,.936,.383),.007,steel,cabin,20)
    text('Gauge unit',label,(x,.913,.390),.0075,white,cabin)
text('Cluster odometer','000124 km',(.35,.894,.390),.012,white,cabin)
steering=group('cockpit_steering',cabin,(.35,.815,.215),native_role='cockpit_steering')
torus('Leather steering rim',(.35,.815,.215),.160,.018,leather,steering,'z')
for a in [pi/6,5*pi/6,3*pi/2]:
    cylinder('Steering brushed spoke',(.35+.037*cos(a),.815+.037*sin(a),.215),(.35+.145*cos(a),.815+.145*sin(a),.215),.016,darkmetal,steering)
cylinder('Steering central hub',(.35,.815,.219),(.35,.815,.195),.045,black,steering)
text('Steering Aurora emblem','A',(.35,.815,.181),.037,chrome,steering)
for side in [-1,1]:
    box('Wheel thumb control',(.35+side*.109,.815,.192),(.025,.036,.012),black,steering,.007)
    for yy in [.807,.825]:cylinder('Thumb button',(.35+side*.109,yy,.184),(.35+side*.109,yy,.18),.005,red,steering,16)
tube('Steering column',[(.35,.815,.24),(.35,.75,.46),(.36,.49,.72)],.025,darkmetal,cabin)
for side in [-1,1]:cylinder('Column stalk',(.35+side*.05,.81,.275),(.35+side*.21,.82,.28),.005,black,cabin)

# Contoured bucket seats with bolsters, perforation rows and six point harness.
for sx in [-.36,.36]:
    seat=group('Aurora bucket seat '+str(sx),cabin)
    for x in [sx-.14,sx+.14]:box('Seat slider rail',(x,.295,-.45),(.027,.035,.66),steel,seat,.008)
    box('Seat cushion shell',(sx,.39,-.47),(.43,.12,.51),black,seat,.06)
    box('Seat cushion textile',(sx,.449,-.48),(.30,.065,.42),cloth,seat,.052)
    for side in [-1,1]:
        o=box('Seat raised thigh bolster',(sx+side*.18,.46,-.46),(.095,.15,.46),leather,seat,.044)
    # Shaped back follows the passenger, lower narrow waist then shoulder wings.
    ys=[(.46,.15,-.70),(.58,.15,-.72),(.79,.18,-.77),(1.02,.245,-.82),(1.10,.21,-.85),(1.12,.12,-.85)]
    vs=[]
    for y,w,z in ys:
        for t in [-1,-.75,0,.75,1]:vs.append((sx+w*t,y,z+.07*(1-t*t)))
    back=mesh('Contoured bucket backrest',vs,[(j*5+k,j*5+k+1,(j+1)*5+k+1,(j+1)*5+k) for j in range(len(ys)-1) for k in range(4)],leather,seat)
    mod=back.modifiers.new('Seat shell thickness','SOLIDIFY');mod.thickness=.012;mod.offset=-1
    insert=[]
    for y,z,w in [(.50,-.635,.115),(.68,-.662,.135),(.86,-.705,.135),(1.01,-.742,.115)]:
        for t in [-1,-.5,0,.5,1]:insert.append((sx+w*t,y,z+.018*(1-t*t)))
    padded=mesh('Tailored backrest textile insert',insert,[(j*5+k,j*5+k+1,(j+1)*5+k+1,(j+1)*5+k) for j in range(3) for k in range(4)],cloth,seat)
    mod=padded.modifiers.new('Seat foam cushion','SOLIDIFY');mod.thickness=.022
    for side in [-1,1]:sphere('Contoured torso side bolster',(sx+side*.18,.80,-.735),(.059,.22,.080),leather,seat)
    box('Integrated head restraint',(sx,1.17,-.84),(.25,.21,.10),leather,seat,.05)
    for side in [-1,1]:
        box('Harness shoulder pass through',(sx+side*.069,1.054,-.738),(.063,.034,.015),black,seat,.012)
        ribbon('Orange shoulder harness',[(sx+side*.075,1.07,-.72),(sx+side*.092,.89,-.655),(sx+side*.065,.65,-.57),(sx+side*.025,.50,-.39)],.040,orange,seat)
        ribbon('Lap belt',[(sx+side*.21,.39,-.43),(sx+side*.15,.49,-.40),(sx+side*.025,.50,-.39)],.045,orange,seat)
        box('Harness adjuster',(sx+side*.079,.80,-.637),(.052,.048,.012),chrome,seat,.004)
        for k in range(5):
            tube('Seat double stitch',[(sx+side*.151,.50+k*.10,-.64),(sx+side*.153,.55+k*.10,-.65)],.0008,steel,seat)
    cylinder('Harness rotary buckle',(sx,.51,-.375),(sx,.51,-.36),.028,darkmetal,seat,24)
    text('Harness release','PULL',(sx,.51,-.352),.009,orange,seat)
for side in [-1,1]:
    door_trim=group('Door interior trim '+str(side),cabin)
    box('Door interior card',(side*.812,.66,-.10),(.048,.49,1.24*GEOMETRY.sz),leather,door_trim,.045)
    box('Door padded armrest',(side*.763,.62,-.19),(.072,.075,.49),cloth,door_trim,.027)
    box('Door pull handle',(side*.749,.75,.01),(.018,.034,.14),chrome,door_trim,.012)
    cylinder('Door speaker mesh',(side*.774,.46,.30),(side*.765,.46,.30),.062,black,door_trim,48)
    for j in range(7):tube('Door speaker grille',[(side*.759,.419+j*.012,.255),(side*.759,.419+j*.012,.345)],.0015,steel,door_trim)
    box('Window switch',(side*.744,.668,-.20),(.013,.015,.035),black,door_trim,.003)
    door_trim.location.x+=side*(GEOMETRY.side_x(-.10*GEOMETRY.sz,.66)-.070-.812)
box('Centre tunnel trim',(0,.46,-.05),(.245,.23,1.25),leather,cabin,.055)
sphere('Leather shifter gaiter',(0,.47,-.09),(.075,.04,.07),leather,cabin)
cylinder('Gearshift lever',(0,.47,-.09),(0,.62,-.085),.009,chrome,cabin)
sphere('Manual gear knob',(0,.625,-.085),(.030,.028,.030),black,cabin)
text('Shift pattern','1 3 5\n2 4 6',(0,.646,-.085),.009,white,cabin,(0,1,0))
tube('Mechanical handbrake',[(.10,.42,-.37),(.10,.49,-.23),(.10,.51,-.10)],.015,black,cabin)
for x in [.22,.34,.48]:
    cylinder('Pedal arm',(x,.30,.44),(x,.42,.52),.007,darkmetal,cabin)
    box('Drilled pedal pad',(x,.32,.435),(.075,.12,.012),steel,cabin,.012)
    for y in [.29,.32,.35]:
        for dx in [-.018,.018]:cylinder('Pedal grip bore',(x+dx,y,.426),(x+dx,y,.423),.005,black,cabin,12)
for x in [-.72,.72]:
    box('Cage foot mounting pad',(x,.275,-D.wheelbase/2+.40),(.09,.024,.10),steel,cabin,.003)
    tube('Main roll hoop',[(x,.30,-D.wheelbase/2+.40),(x,.93,-.91),(x*.86,1.34,-.90),(0,1.37,-.90)],.023,steel,cabin)
    tube('Cage roof longitudinal',[(x*.86,1.34,-.90),(x*.83,1.34,.26),(x,.85,.66),(x,.30,.63)],.023,steel,cabin)
    tube('Rear cage brace',[(x*.86,1.30,-.90),(x*.84,.57,-1.68)],.021,steel,cabin)
tube('Harness crossbar',[(-.68,.97,-.94),(.68,.97,-.94)],.023,steel,cabin)
tube('Rear diagonal brace',[(-.65,.64,-1.62),(.64,1.27,-.91)],.021,steel,cabin)
box('Fire extinguisher cradle',(-.21,.29,-1.02),(.15,.024,.34),steel,cabin,.012)
cylinder('Cabin extinguisher',(-.21,.36,-.87),(-.21,.36,-1.13),.060,red,cabin)
torus('Extinguisher clamp',(-.21,.36,-1.02),.062,.006,steel,cabin,'z')
tube('Rear brake hardline',[(-.34,.25,.82),(-.36,.26,-1.20),(.50,.27,-1.23)],.0028,chrome,frame)
box('Rear view mirror housing',(0,1.303,.16),(.23,.071,.025),black,cabin,.018)
box('Rear view reflective face',(0,1.302,.142),(.208,.052,.004),chrome,cabin,.012)
cylinder('Mirror roof mount',(0,1.34,.18),(0,1.30,.17),.008,black,cabin)

# Keep dial faces ahead of the dashboard surface, and conceal the mechanical
# gearbox below a finished centre tunnel rather than leaving it in the cabin.
for obj in PARTS:
    if obj.name.startswith(('Instrument','Analogue dial','Matte gauge','Gauge ','Cluster odometer')):
        obj.matrix_world=Matrix.Translation(v((0,0,-.065)))@obj.matrix_world
    if obj.name.startswith(('Leather shifter','Gearshift lever','Manual gear knob','Shift pattern','Mechanical handbrake')):
        obj.matrix_world=Matrix.Translation(v((0,.12,0)))@obj.matrix_world

# Workshop upgrade groups: visibly distinct hardware, preserved category metadata.
upgrade=group('Upgrade hardware',car,source_visible=False)
for tier in [1,2]:
    g=group('Induction upgrade tier '+str(tier),upgrade,componentCategory='induction',componentTier=tier,source_visible=False)
    for j in range(tier+1):torus('Compressor upgraded inlet',(-.36,.57,.97-j*.015),.045+j*.006,.004,blue,g,'z')
    g=group('Cooling upgrade tier '+str(tier),upgrade,componentCategory='cooling',componentTier=tier,source_visible=False)
    for x in [-.26,.26]:box('Auxiliary oil cooler',(x,.35,1.68),(.20,.12,.035),steel,g,.005)
    g=group('Damper upgrade tier '+str(tier),upgrade,componentCategory='dampers',componentTier=tier,source_visible=False)
    for side in [-1,1]:
        cylinder('Remote damper reservoir',(side*.49,.66,1.25),(side*.49,.78,1.25),.023,gold,g)
        tube('Reservoir braided line',[(side*.49,.66,1.25),(side*.54,.60,1.30),(side*.63,.51,1.25)],.004,black,g)

# Actual service hardware distinguishes upgraded transmission and brake cooling.
for tier in (1,2):
    g=group('Transmission oil circuit tier '+str(tier),upgrade,componentCategory='transmission',componentTier=tier,source_visible=False)
    box('Transmission external oil pump',(.17,.40,.20),(.09,.10,.15),darkmetal,g,.012)
    for j in range(4+tier*2):box('Transmission cooler fin',(.19,.40,.08+j*.022),(.14,.12,.008),steel,g,.001)
    tube('Transmission cooler feed',[(.11,.44,.34),(.21,.51,.32),(.22,.45,.16)],.006,blue,g)
    g=group('Clutch friction pack tier '+str(tier),upgrade,componentCategory='clutch',componentTier=tier,source_visible=False)
    for i in range(tier+1):torus('Additional clutch friction plate',(0,.42,.60+i*.012),.134,.005,darkmetal,g,'z')
    g=group('Brake duct kit tier '+str(tier),upgrade,componentCategory='brakeCooling',componentTier=tier,source_visible=False)
    for tag in ('fl','fr','rl','rr'):
        cx,cy,cz=GEOMETRY.wheel_center(tag);side=1 if cx>0 else -1
        tube('Dedicated brake air duct',[(cx-side*.19,cy+.03,cz+.18),(cx-side*.16,cy+.04,cz+.08),(cx-side*.115,cy,cz)],.018+tier*.003,black,g)
        box('Brake duct inlet',(cx-side*.19,cy+.03,cz+.20),(.07,.05,.06+tier*.015),black,g,.006)

# Rigid manufactured assemblies move with their shared vehicle anchors; their
# internal bearings, gear bores and fasteners are not nonuniformly stretched.
engine_shift=(0,D.wheel_radius-.33,D.wheelbase/2-1.25)
for assembly in (engine,gearbox):assembly.location+=v(engine_shift)
for component in upgrade.children:
    if component.get('componentCategory') in ('induction','cooling','transmission','clutch'):
        component.location+=v(engine_shift)
# Seat assemblies preserve manufactured dimensions while following cabin width.
for seat in cabin.children:
    if seat.name.startswith('Aurora bucket seat '):
        sx=float(seat.name.split()[-1]);seat.location.x+=sx*(GEOMETRY.sx-1)

# Keep modifiers and curves editable in the authored master. Export evaluates copies.
for o in PARTS:
    if o.type=='MESH':
        o['native_detail']=True
        o['source_cast_shadow']=True
        o['source_visible']=not bool(o.get('revealAt'))
        if 'componentTier' in o: o['source_visible']=False

from aurora_materials import bind_baked_materials,project_material_uvs
texture_directory=Path(__file__).resolve().parents[2]/'art/vehicles/aurora/textures'
uv_scales=bind_baked_materials(M,texture_directory)
project_material_uvs(PARTS,uv_scales)

def descendants(root):return [root]+list(root.children_recursive)
def select_objects(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        if o.name in bpy.data.objects:o.select_set(True)
def glb(path,objects):
    select_objects(objects)
    bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_extras=True,export_normals=True,export_materials='EXPORT',export_cameras=False,export_lights=False)

geometry=[o for o in car.children_recursive if o.type=='MESH']
report={'revision':3,'car':'aurora','objects':len(geometry),'vertices':sum(len(o.data.vertices) for o in geometry),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in geometry),'groups':{k:len(g.children_recursive) for k,g in groups.items()},'named_parts':[o.name for o in geometry]}
(OUT/'aurora-detail-report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Aurora-S1.blend'),compress=False)

if args.export:
    import runpy
    sys.argv=['aurora_export.py','--','--master',str(OUT/'Aurora-S1.blend'),'--output',str(OUT)]
    runpy.run_path(str(Path(__file__).with_name('aurora_export.py')),run_name='__main__')

if args.renders:
    import runpy
    sys.argv=['aurora_review.py','--','--master',str(OUT/'Aurora-S1.blend'),'--output',str(OUT/'review')]
    runpy.run_path(str(Path(__file__).with_name('aurora_review.py')),run_name='__main__')
print('AURORA_DETAIL '+json.dumps({k:v for k,v in report.items() if k!='named_parts'}))
