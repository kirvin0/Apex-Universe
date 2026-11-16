"""Aurora S1 native art master. Blender 4.5, metres, helpers use game XYZ.

Run: blender --background --threads 2 --python aurora_remodel.py -- --output DIR
The .blend is editable; every part is named and grouped by real assembly.
"""
import bpy, bmesh, math, json, sys, argparse
from pathlib import Path
from mathutils import Vector, Matrix
from math import sin, cos, pi, sqrt

parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True)
parser.add_argument('--renders', action='store_true')
parser.add_argument('--export', action='store_true')
args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
OUT = Path(args.output); OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system='METRIC';scene.unit_settings.length_unit='METERS';scene.unit_settings.scale_length=1.0
scene.render.threads_mode='FIXED'; scene.render.threads=2
M = {}; PARTS = []

def v(p): return Vector((p[0],-p[2],p[1]))
def parent_keep(o,p):
    mat=o.matrix_world.copy(); o.parent=p; o.matrix_world=mat
    return o
def group(name,parent=None,pos=(0,0,0),**data):
    o=bpy.data.objects.new(name,None); scene.collection.objects.link(o); o.matrix_world=Matrix.Translation(v(pos))
    if parent: parent_keep(o,parent)
    for k,value in data.items(): o[k]=value
    return o
def material(name,color,metal=0,rough=.4,coat=0,alpha=1,emission=0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,alpha); m.use_nodes=True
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

car=group('Aurora_S1',native_revision=2,authoring='Blender detailed rebuild',units='metres')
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
        m=o.modifiers.new('Manufactured edge radius','BEVEL'); m.width=bevel; m.segments=3
        m=o.modifiers.new('Area weighted normals','WEIGHTED_NORMAL'); m.keep_sharp=True; m.weight=50
    for k,value in data.items(): o[k]=value
    o['source_name']=name; PARTS.append(o)
    return o
def mesh(name,verts,faces,mat,parent=shell,smooth=True,bevel=0,**data):
    me=bpy.data.meshes.new(name); me.from_pydata([v(p) for p in verts],[],faces); me.update()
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
    return at_origin(mesh(name,vs,faces,mat,parent,True,min(.002,r*.1),**data),tuple((aa+bb)/2))
def tube(name,points,r,mat,parent=engine,closed=False,**data):
    curve=bpy.data.curves.new(name,'CURVE'); curve.dimensions='3D'; curve.resolution_u=8
    spline=curve.splines.new('POLY'); spline.points.add(len(points)-1)
    for pt,co in zip(spline.points,points): pt.co=(*v(co),1)
    spline.use_cyclic_u=closed; curve.bevel_depth=r; curve.bevel_resolution=2; curve.resolution_u=8
    o=bpy.data.objects.new(name,curve); scene.collection.objects.link(o)
    parent_keep(o,parent)
    for k,value in data.items():o[k]=value
    o['source_name']=name; PARTS.append(o); o.data.materials.append(mat)
    return o
def torus(name,pos,major,minor,mat,parent=engine,axis='x',**data):
    d=Vector({'x':(1,0,0),'y':(0,1,0),'z':(0,0,1)}[axis]);u=d.cross(Vector((0,1,0)) if axis!='y' else Vector((1,0,0)));vv=d.cross(u);center=Vector(pos)
    vs=[]
    for i in range(64):
        radial=u*cos(i*2*pi/64)+vv*sin(i*2*pi/64)
        for j in range(10):vs.append(tuple(center+radial*(major+minor*cos(j*2*pi/10))+d*minor*sin(j*2*pi/10)))
    return at_origin(mesh(name,vs,[(i*10+j,((i+1)%64)*10+j,((i+1)%64)*10+(j+1)%10,i*10+(j+1)%10) for i in range(64) for j in range(10)],mat,parent,True,0,**data),pos)
def sphere(name,pos,size,mat,parent=shell):
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=32,v_segments=16,radius=1)
    for vert in bm.verts:vert.co=Vector((vert.co.x*size[0],vert.co.y*size[2],vert.co.z*size[1]))+v(pos)
    me=bpy.data.meshes.new(name);bm.to_mesh(me);bm.free();o=bpy.data.objects.new(name,me);scene.collection.objects.link(o)
    return at_origin(finish(o,name,mat,parent,True),pos)
def text(name,string,pos,size,mat,parent=cabin,normal=(0,0,-1),rotation=0):
    c=bpy.data.curves.new(name,'FONT'); c.body=string; c.size=size; c.align_x='CENTER'; c.align_y='CENTER'; c.extrude=.00012; c.offset=size*.018; c.resolution_u=3
    o=bpy.data.objects.new(name,c); scene.collection.objects.link(o)
    q=v(normal).to_track_quat('Z','Y').to_euler();q.rotate_axis('Z',rotation)
    o.matrix_world=Matrix.Translation(v(pos))@q.to_matrix().to_4x4()
    o.data.materials.append(mat); parent_keep(o,parent); PARTS.append(o); return o
def bolt(name,pos,axis='y',radius=.006,parent=engine):
    d={'x':(radius,0,0),'y':(0,radius,0),'z':(0,0,radius)}[axis]
    return cylinder(name,pos,tuple(pos[i]+d[i] for i in range(3)),radius,gold,parent,6)
def ribbon(name,points,width,mat,parent=cabin,axis=(1,0,0)):
    vs=[]
    for p in points:
        for sign in [-1,1]:vs.append(tuple(p[i]+sign*axis[i]*width/2 for i in range(3)))
    return mesh(name,vs,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(points)-1)],mat,parent,True)
def interp(z,values):
    for (a,x),(b,y) in zip(values,values[1:]):
        if a<=z<=b:return x+(y-x)*(z-a)/(b-a)
    return values[0][1] if z<values[0][0] else values[-1][1]

WIDTH=[(-2.0575,.70),(-1.94,.82),(-1.65,.883),(-1.25,.895),(-.6,.875),(.35,.87),(1.25,.885),(1.75,.84),(2.0575,.71)]
SHOULDER=[(-2.0575,.78),(-1.75,.86),(-1.1,.93),(.5,.94),(1.3,.91),(1.8,.86),(2.0575,.77)]
def side_x(z,y):
    lower=.24
    for wz in [-1.25,1.25]:
        if abs(z-wz)<.375:lower=max(lower,.33+sqrt(.375**2-(z-wz)**2))
    t=max(0,min(1,(y-lower)/(interp(z,SHOULDER)-lower)))
    return interp(z,WIDTH)-.025*(1-t)**2+.018*sin(t*pi)
# Continuous formed side skins with open wheel arches. 3-D shoulders, not boxes.
for side in [-1,1]:
    verts=[]; count=165; rows=7
    for j in range(count):
        z=-2.0575+4.115*j/(count-1); upper=interp(z,SHOULDER)
        lower=.24
        for wz in [-1.25,1.25]:
            if abs(z-wz)<.375: lower=max(lower,.33+sqrt(.375**2-(z-wz)**2))
        for k in range(rows):
            t=k/(rows-1); y=lower+(upper-lower)*t
            x=interp(z,WIDTH)-.025*(1-t)**2+.018*sin(t*pi)
            verts.append((side*x,y,z))
    faces=[(j*rows+k,(j+1)*rows+k,(j+1)*rows+k+1,j*rows+k+1) for j in range(count-1) for k in range(rows-1)]
    if side>0:faces=[tuple(reversed(f)) for f in faces]
    mesh('Formed quarter and door skin '+str(side),verts,faces,paint)
    # Rolled arch lip plus dark inner liner, double visible edges.
    for wz in [-1.25,1.25]:
        pts=[(side*(interp(wz+.38*cos(t),WIDTH)+.007),.33+.38*sin(t),wz+.38*cos(t)) for t in [i*pi/80 for i in range(81)]]
        tube('Rolled wheel arch lip',pts,.011,paint,shell)
        liner=[(x-side*.032,y-.012,z) for x,y,z in pts]
        tube('Wheelhouse liner edge',liner,.017,seal,shell)
    box('Sill aero extension',(side*.88,.235,0),(.075,.09,1.73),black,bevel=.015)
    # Door aperture, exactly on the formed sheet at each height.
    outline=[(.67,.925),(.66,.79),(.60,.31),(-.80,.30),(-.94,.46),(-.97,.92)]
    tube('Door shut line',[(side*(interp(z,WIDTH)+.019),y,z) for z,y in outline],.0022,seal,shell)
    box('Flush door handle',(side*.901,.855,-.67),(.014,.029,.13),black,bevel=.012)
    box('Handle metal inset',(side*.910,.856,-.675),(.006,.008,.081),chrome,bevel=.003)
    # White side livery follows side curvature; no coplanar source decals.
    zs=[-.88+i*1.76/80 for i in range(81)]; vs=[]
    for z in zs:
        for y in [.57,.70]:vs.append((side*(side_x(z,y)+.0012),y,z))
    faces=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(80)]
    mesh('White touring stripe',vs,faces if side>0 else [tuple(reversed(f)) for f in faces],white)
    vs=[]
    for j in range(17):
        z=-.255+.29*j/16
        for k in range(17):
            y=.45+.40*k/16;vs.append((side*(side_x(z,y)+.0018),y,z))
    faces=[(j*17+k,j*17+k+1,(j+1)*17+k+1,(j+1)*17+k) for j in range(16) for k in range(16)]
    mesh('Conformal race number livery',vs,faces if side>0 else [tuple(reversed(f)) for f in faces],black)
    text('Door race number','1',(side*.895,.646,-.11),.29,white,shell,(side,0,0))
    text('Door race plate header','GRAND PRIX',(side*.895,.817,-.11),.026,white,shell,(side,0,0))

def top_panel(name,zmin,zmax,widthvalues,yvalues,mat):
    vs=[]; nx=30; nz=28
    for j in range(nz):
        z=zmin+(zmax-zmin)*j/(nz-1); w=interp(z,widthvalues)
        for i in range(nx):
            t=-1+2*i/(nx-1); vs.append((w*t,interp(z,yvalues)+.032*(1-t*t),z))
    o=mesh(name,vs,[(j*nx+i,(j+1)*nx+i,(j+1)*nx+i+1,j*nx+i+1) for j in range(nz-1) for i in range(nx-1)],mat)
    m=o.modifiers.new('Panel gauge','SOLIDIFY');m.thickness=.004
    return o
hood_width=[(.77,.825),(1.35,.85),(1.98,.73)]
hood_y=[(.77,.947),(1.35,.914),(1.98,.80)]
hood=top_panel('Bonnet opening panel',.77,1.98,hood_width,hood_y,paint)
for side in [-1,1]:
    vs=[]
    for j in range(64):
        z=.77+1.21*j/63
        vs.extend([(side*(interp(z,hood_width)+.004),interp(z,hood_y)-.002,z),(side*interp(z,WIDTH),interp(z,SHOULDER),z)])
    mesh('Formed front fender shoulder',vs,[(2*j,2*j+1,2*j+3,2*j+2) for j in range(63)],paint)
roof=top_panel('Crowned roof skin',-1.04,.34,[(-1.04,.65),(-.3,.677),(.34,.655)],[(-1.04,1.409),(-.4,1.452),(.34,1.424)],paint)
top_panel('Rear hatch lower skin',-2.01,-1.59,[(-2.01,.76),(-1.59,.81)],[(-2.01,.84),(-1.59,.98)],paint)
for side in [-1,1]:
    vs=[]
    for j in range(48):
        z=-2.01+.42*j/47
        vs.extend([(side*interp(z,[(-2.01,.76),(-1.59,.81)]),interp(z,[(-2.01,.84),(-1.59,.98)]),z),(side*interp(z,WIDTH),interp(z,SHOULDER),z)])
    mesh('Rear hatch shoulder closure',vs,[(2*j,2*j+1,2*j+3,2*j+2) for j in range(47)],paint)
vs=[]
for i in range(49):
    u=-1+2*i/48
    vs.extend([(.76*u,.84+.032*(1-u*u),-2.01),(.70*u,.78,-2.0575)])
mesh('Rear hatch closing edge',vs,[(2*i,2*i+2,2*i+3,2*i+1) for i in range(48)],paint)
box('Rear hatch inner closing lip',(0,.79,-2.045),(1.43,.10,.055),black,shell,.012)
for x in [-.26,.26]:
    for zmin,zmax,yp in [(.80,1.96,[(.80,.956),(1.35,.947),(1.96,.828)]),(-1.02,.32,[(-1.02,1.44),(-.4,1.48),(.32,1.457)])]:
        vs=[]
        for j in range(40):
            z=zmin+(zmax-zmin)*j/39
            for dx in [-.06,.06]:
                xx=x+dx
                if zmin>0:
                    yy=interp(z,hood_y)+.032*(1-(xx/interp(z,hood_width))**2)+.0012
                else:
                    yy=interp(z,[(-1.04,1.409),(-.4,1.452),(.34,1.424)])+.032*(1-(xx/interp(z,[(-1.04,.65),(-.3,.677),(.34,.655)]))**2)+.0012
                vs.append((xx,yy,z))
        mesh('Roof bonnet white stripe',vs,[(2*i,2*i+2,2*i+3,2*i+1) for i in range(39)],white)
for side in [-1,1]:
    a=[(side*.80,.946,.76),(side*.655,1.424,.34),(side*.66,1.414,-1.04),(side*.806,.96,-1.62)]
    tube('Painted roof side rail',a,.035,paint,shell)
    tube('A pillar inner seal',[a[0],a[1]],.019,seal,cabin)
    # Front and fixed rear glazing inset between pillars.
    for label,quad in [('Door side glass',[(.785,.970,.65),(.652,1.383,.31),(.662,1.410,-.59),(.824,.962,-.73)]),('Rear quarter glass',[(.822,.966,-.79),(.663,1.402,-.66),(.667,1.379,-1.02),(.794,.988,-1.51)])]:
        pts=[(side*x,y,z) for x,y,z in quad]
        o=mesh(label,pts,[(0,1,2,3)],glass,glazing,False)
        tube('Bonded window perimeter',pts,.011,seal,shell,True)
    tube('B pillar',[(side*.835,.947,-.76),(side*.665,1.417,-.62)],.027,black,shell)
    mesh('Formed C pillar',[(side*.806,.96,-1.62),(side*.66,1.414,-1.04),(side*.65,1.409,-1.13),(side*.77,.95,-1.72)],[(0,1,2,3)],paint,shell,True)
    # Door mirror has shaped housing, neck and real reflective face.
    cylinder('Mirror stalk',(side*.80,1.0,.54),(side*.966,1.025,.49),.017,black,shell)
    sphere('Mirror sculpted housing',(side*1.00,1.04,.49),(.105,.055,.078),paint)
    mirror=box('Mirror glass',(side*1.008,1.044,.400),(.16,.072,.006),chrome,glazing,.018)

def windscreen(name,zbottom,ztop,ybottom,ytop,wbottom,wtop):
    vs=[]; nx=32; ny=18
    for j in range(ny):
        t=j/(ny-1)
        for i in range(nx):
            u=-1+2*i/(nx-1)
            vs.append(((wbottom+(wtop-wbottom)*t)*u,ybottom+(ytop-ybottom)*t+.012*(1-u*u),zbottom+(ztop-zbottom)*t+.027*(1-u*u)*sin(t*pi)))
    return mesh(name,vs,[(j*nx+i,j*nx+i+1,(j+1)*nx+i+1,(j+1)*nx+i) for j in range(ny-1) for i in range(nx-1)],glass,glazing)
windscreen('Curved laminated windscreen',.744,.345,.963,1.412,.768,.633)
windscreen('Rear hatch glazing',-1.58,-1.05,.982,1.395,.77,.627)
for z,y,w in [(.744,.963,.768),(.345,1.412,.633),(-1.58,.982,.77),(-1.05,1.395,.627)]:
    tube('Windscreen bonded transverse seal',[(-w,y,z),(0,y+.012,z),(w,y,z)],.008,seal,shell)
for x in [-.32,.30]:
    tube('Wiper arm',[(x,.977,.748),(x+.10,1.01,.58),(x+.13,1.08,.47)],.005,black,shell)
    tube('Wiper blade',[(x-.11,1.073,.47),(x+.28,1.073,.47)],.008,seal,shell)
tube('Bonnet rear shut line',[(-.79,.947,.767),(0,.979,.767),(.79,.947,.767)],.0023,seal,shell)
for x in [-.63,.63]:
    box('Hood latch plate',(x,.938,.91),(.037,.005,.052),darkmetal,bevel=.006)
    torus('Hood latch ring',(x,.946,.91),.011,.002,steel,shell,'y')

# Bumpers use layered openings, recessed grilles and optical components.
for z,front in [(2.025,True),(-2.025,False)]:
    sign=1 if front else -1
    box('Front upper fascia' if front else 'Rear upper fascia',(0,.746,z),(1.49,.12,.11),paint,bevel=.045)
    box('Bumper lower blade',(0,.253,z+sign*.012),(1.61,.065,.19),black,bevel=.025)
    for side in [-1,1]:
        box('Sculpted bumper cheek',(side*.70,.458,z),( .23,.37,.14),paint,bevel=.07)
    if front:
        box('Recessed bumper grille',(0,.423,z-sign*.055),(1.20,.19,.03),tread,bevel=.025)
    else:
        box('Formed closed rear bumper',(0,.51,z),(1.43,.36,.13),paint,bevel=.055)
        box('Rear bumper impact strip',(0,.32,z-.03),(1.49,.08,.12),black,bevel=.024)
    if front:
        box('Front bumper structural crossbar',(0,.605,z), (1.37,.105,.12),paint,bevel=.035)
    for x in ([i*.047 for i in range(-12,13)] if front else []):
        tube('Grille vertical vane',[(x,.34,z-sign*.024),(x,.51 if front else .60,z-sign*.024)],.0035,black,shell)
    for y in ([.36,.41,.46,.51] if front else []):
        tube('Grille cross bar',[(-.59,y,z-sign*.02),(.59,y,z-sign*.02)],.003,steel if front else black,shell)
    text('APEX registration','APEX',(0,.48,z+sign*(.044 if front else .093)),.065,white,shell,(0,0,sign))
    box('Registration backing',(0,.48,z+sign*(.033 if front else .084)),(.34,.105,.012),black,bevel=.005)
    if front:
        for side in [-1,1]:
            box('Headlamp smoked housing',(side*.54,.775,2.055),(.36,.13,.045),black,bevel=.032)
            for i in range(3):
                x=side*(.43+i*.09)
                cylinder('Projector reflector',(x,.773,2.067),(x,.773,2.078),.035,chrome,shell,32)
                cylinder('Projector optical lens',(x,.773,2.079),(x,.773,2.084),.023,led,shell,32)
            box('Headlight light guide',(side*.54,.726,2.082),(.31,.009,.01),led,bevel=.004)
            box('Turn signal',(side*.728,.782,2.079),(.014,.07,.009),amber,bevel=.004)
            box('Clear polycarbonate cover',(side*.54,.775,2.089),(.36,.13,.006),glass,glazing,.026)
    else:
        for side in [-1,1]:
            box('Tail lamp optical housing',(side*.535,.814,-2.09),(.42,.11,.04),black,bevel=.022)
            for y in [.796,.836]: box('Rear LED ribbon',(side*.535,y,-2.114),(.37,.013,.009),tail,bevel=.006)
            box('Rear clear lens',(side*.535,.815,-2.12),(.42,.11,.005),glass,glazing,.022)
        for x in [-.52,-.26,0,.26,.52]:box('Diffuser vertical strake',(x,.22,-1.96),(.014,.12,.31),black,bevel=.004)
        for x in [-.58,-.46]:
            cylinder('Exhaust polished tip',(x,.30,-1.85),(x,.30,-2.135),.043,chrome,shell)
            cylinder('Exhaust dark bore',(x,.30,-2.137),(x,.30,-2.14),.034,tread,shell)
    for x in [-.49,.49]: bolt('Bumper attachment',(x,.64,z+sign*.06),'z',.004,shell)
for side in [-1,1]:
    mesh('Wing upright',[(side*.64,1.0,-1.68),(side*.64,1.41,-1.67),(side*.64,1.44,-1.91),(side*.64,1.02,-1.86)],[(0,1,2,3)],black,shell,False)
wing=box('Rear wing aerofoil',(0,1.447,-1.80),(1.80,.056,.29),black,bevel=.022)
for side in [-1,1]:box('Wing endplate',(side*.91,1.455,-1.80),(.014,.12,.33),black,bevel=.008)
text('Hatch Aurora badge','A U R O R A',(.47,.718,-2.096),.025,chrome,shell,(0,0,-1))

# Wheel assemblies: fixed brake calipers, steer pivots, separate spinning hubs.
wheel_groups=[]; brake_groups=[]
for side in [-1,1]:
    for front in [True,False]:
        x=side*.7725; z=1.25 if front else -1.25; tag=('f' if front else 'r')+('l' if side>0 else 'r')
        steer=group('wheel_'+tag,car,(x,.33,z),native_role='wheel_steer',motion='steering',front=front)
        spin=group('wheel_spin_'+tag,steer,(x,.33,z),native_role='wheel_spin',motion='wheel')
        wheel_groups.append(steer)
        profile=[(-.118,.251),(-.129,.277),(-.126,.304),(-.106,.326),(-.080,.33),(.080,.33),(.106,.326),(.126,.304),(.129,.277),(.118,.251)]
        vs=[]; n=96
        for dx,r in profile:
            for j in range(n):
                a=j*2*pi/n;vs.append((x+dx,.33+r*cos(a),z+r*sin(a)))
        mesh('S1 radial tyre '+tag,vs,[(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j) for i in range(len(profile)-1) for j in range(n)],rubber,spin)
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
        # Annular rotor and actual vanes, drilling expressed as inset dark bores.
        rotorx=x+side*.033
        for rr in [.183,.104]:torus('Ventilated brake rotor edge',(rotorx,.33,z),rr,.008,steel,br,'x',sensor='brakes')
        vs=[]
        for dx,rr in [(-.009,.102),(-.009,.183),(.009,.183),(.009,.102)]:
            for j in range(96):
                a=j*2*pi/96;vs.append((rotorx+dx,.33+rr*cos(a),z+rr*sin(a)))
        mesh('Vented brake disc '+tag,vs,[(i*96+j,i*96+(j+1)%96,(i+1)*96+(j+1)%96,(i+1)*96+j) for i in range(3) for j in range(96)],steel,br,True,sensor='brakes')
        for j in range(32):
            a=j*2*pi/32
            for rr in [.133,.163]:
                a2=a+rr
                cylinder('Rotor drilling recess',(rotorx+side*.0095,.33+rr*cos(a2),z+rr*sin(a2)),(rotorx+side*.010,.33+rr*cos(a2),z+rr*sin(a2)),.0036,tread,br,10)
        caliper=box('Four piston fixed caliper '+tag,(x+side*.04,.35,z-.16),(.11,.17,.09),red,br,.019,sensor='brakes',componentCategory='brakeCooling')
        text('Caliper name','APEX',(x+side*.101,.36,z-.16),.020,white,br,(side,0,0))
        tube('Braided brake hose',[(x-side*.12,.40,z-.15),(x-side*.20,.53,z-.18),(side*.39,.59,z-.12)],.004,black,br)
        for brake_part in list(br.children):
            if any(token in brake_part.name.lower() for token in ['rotor','disc','drilling']):
                parent_keep(brake_part,spin)
                brake_part['assembly']='brakes'

# Complete underbody, subframes and RWD mechanical package.
for side in [-1,1]:box('Pressed steel side floor pan',(side*.47,.21,-.28),(.55,.025,2.28),darkmetal,frame,.012)
for side in [-1,1]:
    box('Longitudinal chassis rail',(side*.49,.26,.08),(.075,.12,3.45),darkmetal,frame,.014)
    for z in [-1.43,.72,1.45]:box('Crossmember',(0,.245,z),(1.30,.08,.07),darkmetal,frame,.012)
tunnel_profile=[(-.16,.22),(-.16,.44),(-.11,.51),(0,.54),(.11,.51),(.16,.44),(.16,.22)]
tunnel_verts=[(x,y,z) for z in [-1.015,.715] for x,y in tunnel_profile]
tunnel=mesh('Hollow formed transmission tunnel',tunnel_verts,[(i,i+1,i+8,i+7) for i in range(6)],darkmetal,frame,True)
mod=tunnel.modifiers.new('Tunnel sheet gauge','SOLIDIFY');mod.thickness=.008
box('Rear fuel cell',(0,.42,-1.63),(.73,.26,.40),black,frame,.035)
for x in [-.23,.23]:box('Fuel cell strap',(x,.57,-1.63),(.027,.012,.43),steel,frame,.004)
for side in [-1,1]:
    # Front MacPherson struts with fixed upper towers and lower wishbone.
    z=1.25
    top=(side*.59,.90,z-.015);low=(side*.68,.34,z)
    cylinder('Front damper body',low,(side*.635,.66,z-.008),.035,darkmetal,susp,sensor='damperF')
    cylinder('Front damper polished shaft',(side*.635,.62,z-.008),top,.014,chrome,susp)
    pts=[]
    for j in range(220):
        t=j/219;a=t*2*pi*7
        pts.append((side*.63+.067*cos(a),.49+t*.32,z+.067*sin(a)))
    tube('Front coil spring',pts,.0085,red,susp)
    torus('Front spring lower seat',(side*.63,.48,z),.074,.009,darkmetal,susp,'y')
    torus('Front spring upper seat',(side*.63,.817,z),.074,.010,darkmetal,susp,'y')
    cylinder('Upper spring rubber isolator',(side*.63,.819,z),(side*.61,.852,z),.041,seal,susp)
    cylinder('Upper strut mount',(side*.59,.865,z),(side*.59,.895,z),.08,steel,susp)
    for xx in [-.04,.04]:bolt('Strut tower stud',(side*.59+xx,.9,z),'y',.006,susp)
    for attachz in [z-.20,z+.16]:cylinder('Lower front control arm',(side*.27,.24,attachz),(side*.69,.28,z),.023,darkmetal,susp)
    cylinder('Steering tie rod',(side*.24,.35,z-.12),(side*.69,.36,z-.10),.009,steel,susp)
    cylinder('Front anti roll drop link',(side*.62,.30,z+.10),(side*.62,.51,z+.10),.008,chrome,susp)
    # Driven rear: guided carrier + independent dampers/springs and links.
    z=-1.25
    for attachz in [-.65,-.86]:cylinder('Rear trailing link',(side*.49,.27,attachz),(side*.67,.31,z),.024,darkmetal,susp)
    cylinder('Rear shock body',(side*.68,.31,z-.12),(side*.60,.65,z-.16),.026,darkmetal,susp,sensor='damperR')
    cylinder('Rear shock piston',(side*.60,.60,z-.16),(side*.57,.83,z-.17),.012,chrome,susp)
    pts=[(side*.54+.07*cos(j*2*pi*7/180),.31+.32*j/180,z+.07*sin(j*2*pi*7/180)) for j in range(181)]
    tube('Rear coil spring',pts,.009,red,susp)
    torus('Rear spring lower perch',(side*.54,.31,z),.078,.012,darkmetal,susp,'y')
    torus('Rear spring upper perch',(side*.54,.64,z),.078,.010,darkmetal,susp,'y')
    cylinder('Rear halfshaft',(side*.13,.34,z),(side*.70,.34,z),.018,chrome,drive)
    for xx in [.19,.64]:
        for i in range(5):torus('CV boot convolution',(side*(xx+i*.01),.34,z),.026+i*.001,.005,seal,drive,'x')
cylinder('Steering rack',(-.36,.35,1.13),(.36,.35,1.13),.021,steel,susp,motion='rack')
tube('Front anti roll bar',[(-.63,.27,1.34),(-.55,.25,1.50),(.55,.25,1.50),(.63,.27,1.34)],.012,red,susp)
tube('Rear De Dion carrier',[(-.70,.28,-1.25),(-.5,.29,-1.42),(0,.28,-1.48),(.5,.29,-1.42),(.70,.28,-1.25)],.033,darkmetal,susp)
cylinder('Rear lateral locating rod',(-.60,.27,-1.37),(.57,.34,-1.43),.014,steel,susp)
diff=sphere('Rear differential casing',(0,.34,-1.25),(.16,.14,.18),darkmetal,drive)
for z in [-1.34,-1.29,-1.24,-1.19]:box('Differential cooling rib',(0,.35,z),(.29,.25,.01),steel,drive,.003)
cylinder('Propeller shaft',(0,.30,.47),(0,.30,-1.10),.034,darkmetal,drive,motion='shaft',axis='z')
for z in [.35,-1.05]:
    torus('Universal coupling',(0,.30,z),.049,.010,steel,drive,'z')
    for x in [-.045,.045]:bolt('Driveline flange bolt',(x,.30,z),'z',.005,drive)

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
    blade=mesh('Cooling fan blade',[(.045*cos(a),.59+.045*sin(a),1.70),(.15*cos(a+.3),.59+.15*sin(a+.3),1.70),(.15*cos(a+.65),.59+.15*sin(a+.65),1.70),(.045*cos(a+.4),.59+.045*sin(a+.4),1.70)],[(0,1,2,3)],black,fan,False)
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
gearcenter=(0,.42,.63)
sphere('Clutch bellhousing',gearcenter,(.21,.20,.15),steel,gearbox)
box('Six speed transmission casing',(0,.40,.26),(.22,.22,.58),steel,gearbox,.065,sensor='gearbox',cutawayOpacity=.20,componentCategory='transmission')
for j in range(9):box('Transmission reinforcing rib',(0,.40,.02+j*.065),(.235,.24,.012),darkmetal,gearbox,.005)
cylinder('Transmission input shaft',(0,.42,.69),(0,.42,-.06),.018,chrome,gearbox,motion='gearshaft')
for i,r in enumerate([.077,.070,.062,.055,.049,.043]):
    z=.05+i*.08
    for x in [-.035,.07]:
        rr=r if x<0 else .115-r
        gear=torus('Helical gear wheel',(x,.42,z),rr,.009,steel,gearbox,'z',motion='gearshaft',direction=-1 if x>0 else 1,revealAt='working',componentCategory='transmission')
        for j in range(18):
            a=j*2*pi/18
            cylinder('Gear tooth',(x+rr*cos(a),.42+rr*sin(a),z-.01),(x+rr*cos(a+.04),.42+rr*sin(a+.04),z+.01),.004,steel,gear,verts=12,revealAt='working',componentCategory='transmission')
clutch=torus('Clutch pressure plate',(0,.42,.65),.15,.018,darkmetal,gearbox,'z',motion='clutch',revealAt='working',componentCategory='clutch',sensor='clutch')
for i in range(12):
    a=i*2*pi/12
    cylinder('Clutch diaphragm finger',(.045*cos(a),.42+.045*sin(a),.66),(.13*cos(a),.42+.13*sin(a),.66),.004,steel,clutch,revealAt='working',componentCategory='clutch')
for side in [-1,1]:
    for z in [.05,.24,.44,.61]:bolt('Gearbox casing bolt',(side*.116,.43,z),'x',.006,gearbox)
tube('Selector linkage',[(.07,.51,.42),(.10,.53,.1),(.08,.52,-.04)],.009,steel,gearbox,motion='selector')

# Cabin: bespoke compact cockpit, tactile trim, real sightlines and controls.
box('Cabin carpet',(0,.252,-.25),(1.43,.026,2.20),cloth,cabin,.04)
box('Rear compartment liner',(0,.55,-1.44),(1.42,.065,.72),cloth,cabin,.05)
for side in [-1,1]:box('Finished rear wheelhouse spring tower',(side*.57,.60,-1.25),(.40,.31,.56),cloth,cabin,.13)
headliner=top_panel('Roof headliner',-1.0,.30,[(-1,.614),(-.4,.64),(.30,.62)],[(-1,1.381),(-.4,1.414),(.3,1.389)],leather)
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
    mod=back.modifiers.new('Seat shell thickness','SOLIDIFY');mod.thickness=.035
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
    box('Door interior card',(side*.812,.66,-.10),(.048,.49,1.24),leather,cabin,.045)
    box('Door padded armrest',(side*.763,.62,-.19),(.072,.075,.49),cloth,cabin,.027)
    box('Door pull handle',(side*.749,.75,.01),(.018,.034,.14),chrome,cabin,.012)
    cylinder('Door speaker mesh',(side*.774,.46,.30),(side*.765,.46,.30),.062,black,cabin,48)
    for j in range(7):tube('Door speaker grille',[(side*.759,.419+j*.012,.255),(side*.759,.419+j*.012,.345)],.0015,steel,cabin)
    box('Window switch',(side*.744,.668,-.20),(.013,.015,.035),black,cabin,.003)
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
    tube('Main roll hoop',[(x,.30,-.91),(x,.93,-.91),(x*.86,1.34,-.90),(0,1.37,-.90)],.023,steel,cabin)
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

# Apply all curve/solidify/bevel modifiers to game geometry, retain full named master.
def apply_meshes():
    bpy.context.view_layer.update()
    depsgraph=bpy.context.evaluated_depsgraph_get()
    for obj in list(PARTS):
        if obj.name not in bpy.data.objects:continue
        old=obj
        me=bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph),preserve_all_data_layers=True,depsgraph=depsgraph)
        if obj.type!='MESH':
            new=bpy.data.objects.new(obj.name+'_mesh',me);scene.collection.objects.link(new);new.matrix_world=obj.matrix_world.copy();parent_keep(new,obj.parent)
            for key in obj.keys():new[key]=obj[key]
            for child in list(obj.children):parent_keep(child,new)
            name=obj.name;bpy.data.objects.remove(obj,do_unlink=True);new.name=name;PARTS[PARTS.index(old)]=new
        else:
            obj.modifiers.clear();obj.data=me
apply_meshes()
for o in PARTS:
    if o.type=='MESH':
        if cloth in list(o.data.materials):
            uv=o.data.uv_layers.new(name='Aurora textile UV')
            for poly in o.data.polygons:
                axis=max(range(3),key=lambda i:abs(poly.normal[i]));axes=[i for i in range(3) if i!=axis]
                for loop in poly.loop_indices:
                    co=o.data.vertices[o.data.loops[loop].vertex_index].co
                    uv.data[loop].uv=(co[axes[0]]*8,co[axes[1]]*8)
        o['native_detail']=True
        o['source_cast_shadow']=True
        o['source_visible']=not bool(o.get('revealAt'))
        if 'componentTier' in o: o['source_visible']=False

def descendants(root):return [root]+list(root.children_recursive)
def select_objects(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        if o.name in bpy.data.objects:o.select_set(True)
def glb(path,objects):
    select_objects(objects)
    bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_extras=True,export_normals=True,export_materials='EXPORT',export_cameras=False,export_lights=False)

geometry=[o for o in car.children_recursive if o.type=='MESH']
report={'revision':2,'car':'aurora','objects':len(geometry),'vertices':sum(len(o.data.vertices) for o in geometry),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in geometry),'groups':{k:len(g.children_recursive) for k,g in groups.items()},'named_parts':[o.name for o in geometry]}
(OUT/'aurora-detail-report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Aurora-S1.blend'))

if args.export:
    import runpy
    sys.argv=['aurora_export.py','--','--master',str(OUT/'Aurora-S1.blend'),'--output',str(OUT)]
    runpy.run_path(str(Path(__file__).with_name('aurora_export.py')),run_name='__main__')

if args.renders:
    import runpy
    sys.argv=['aurora_review.py','--','--master',str(OUT/'Aurora-S1.blend'),'--output',str(OUT/'review')]
    runpy.run_path(str(Path(__file__).with_name('aurora_review.py')),run_name='__main__')
print('AURORA_DETAIL '+json.dumps({k:v for k,v in report.items() if k!='named_parts'}))
