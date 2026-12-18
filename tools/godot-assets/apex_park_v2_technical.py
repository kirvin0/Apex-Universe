"""Regenerate the APEX Park technical furniture using Blender in background mode."""
from pathlib import Path
from mathutils import Vector
from random import Random
import bpy
import math

bpy.context.preferences.filepaths.save_version = 0

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/apex-park/apex-park-v2-technical.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-v2-technical.glb"

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for material in list(bpy.data.materials):
    bpy.data.materials.remove(material)
def material(name, color, metallic=.0, rough=.62):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*color,1)
    m.use_nodes=True
    p=next(n for n in m.node_tree.nodes if n.type=="BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value=(*color,1)
    p.inputs["Metallic"].default_value=metallic
    p.inputs["Roughness"].default_value=rough
    return m

carbon=material("Graphite powdercoat",(.037,.050,.060),.25)
alloy=material("Satin profile steel",(.49,.54,.56),.62,.45)
concrete=material("Concrete formwork",(.33,.344,.324))
red=material("APEX scarlet",(.48,.025,.032),.12,.42)
white=material("Ivory signage and canopy",(.88,.9,.88),.12)
glass=material("Polarized glazing",(.075,.20,.23),.47,.19)
gold=material("Safety paint",(.9,.59,.08),.04)
orange=material("Marshal safety orange",(.9,.12,.019),.04,.68)
rubber=material("Reused circuit tires",(.045,.047,.045),.0,.85)

def mesh(name,verts,faces,mat):
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces); data.update()
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj

def box(name,co,size,mat,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=co)
    obj=bpy.context.object
    obj.name=name
    obj.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.data.materials.append(mat)
    if bevel:
        m=obj.modifiers.new("Rolled edge","BEVEL")
        m.width=bevel; m.segments=1
        bpy.ops.object.modifier_apply(modifier=m.name)
    return obj

def beam(name,a,b,w,d,mat):
    delta=Vector(b)-Vector(a)
    obj=box(name,(Vector(a)+Vector(b))*.5,(w,d,delta.length),mat)
    obj.rotation_mode='QUATERNION'
    obj.rotation_quaternion=delta.to_track_quat('Z','Y')
    return obj

def shell(name,section,depth,mat,y=0):
    vertices=[(x,y+side*depth/2,z) for side in (-1,1) for x,z in section]
    count=len(section)
    faces=[tuple(range(count)),tuple(range(count*2-1,count-1,-1))]
    faces.extend((i,i+count,(i+1)%count+count,(i+1)%count) for i in range(count))
    return mesh(name,vertices,faces,mat)

def text3d(words,scale,pos,side,mat):
    data=bpy.data.curves.new(words,'FONT')
    data.body=words
    data.size=scale
    data.align_x='CENTER'
    data.align_y='CENTER'
    data.resolution_u=3
    data.shear=.19
    obj=bpy.data.objects.new(words,data)
    bpy.context.collection.objects.link(obj)
    obj.location=pos
    obj.rotation_euler=(math.pi/2,0,0 if side==-1 else math.pi)
    obj.data.materials.append(mat)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True); bpy.context.view_layer.objects.active=obj
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object

def landmark():
    # 42 m span, traffic envelope is clear from station height to 6.83 m.
    for sign in (-1,1):
        x=sign*19.1
        box("Scarred cast foundation",(x,0,1.10),(3.3,5.6,6.6),concrete,.12)
        for side in (-1,1):
            box("Guarded pier slot",(x,side*2.83,1.34),(1.24,.06,.36),gold)
            beam("Splayed bridge foot",(sign*20.85,side*2.39,3.8),(sign*17.65,side*1.65,8.5),.44,.55,carbon)
        box("Landing floor",(sign*19.8,0,6.98),(3.7,5.9,.26),carbon,.08)
        box("Stair approach foundation",(sign*24.5,.20,-1.34),(2.65,2.52,6.42),concrete,.09)
        for i in range(10):
            box("Access stairs",(sign*(24.4-i*.38),.2,2.0+i*.48),(.46,2.1,.22),carbon)
        for y in (-.91,1.31):
            beam("Access parapet",(sign*24.65,y,3.15),(sign*20.65,y,7.99),.10,.10,alloy)
    box("Folded deck plate",(0,0,7.05),(42.0,4.75,.44),carbon,.10)
    for side in (-1,1):
        y=side*2.4
        # The polygonal canopy rises towards the right/left crest, giving a
        # recognisable asymmetric profile instead of a flat billboard.
        shape=[(-21,9.40),(-14,10.64),(-3,11.86),(8,11.46),(21,9.40)]
        for a,b in zip(shape,shape[1:]):
            beam("Main tapered roof chord",(a[0],y,a[1]),(b[0],y,b[1]),.34,.40,white)
        for i in range(-18,19,3):
            apex_x=i+1.5
            l,r=next((a,b) for a,b in zip(shape,shape[1:]) if a[0]<=apex_x<=b[0])
            peak=l[1]+(r[1]-l[1])*(apex_x-l[0])/(r[0]-l[0])-.14
            beam("Scarlet folded truss",(i,y,7.34),(i+1.5,y,peak),.195,.19,red)
            beam("Glazing steel mullion",(i+1.5,y,peak),(i+3,y,7.36),.12,.13,carbon)
        box("Balustrade profile",(0,y,8.28),(42,.19,.12),alloy)
        box("Powder-coated fascia cassette",(0,side*2.52,8.35),(26.5,.20,1.88),carbon,.075)
        box("Lower formed drip flange",(0,side*2.603,7.43),(26.38,.075,.09),alloy,.022)
        box("Upper cap seam",(0,side*2.625,9.24),(26.20,.04,.058),alloy)
        orientation = -1 if side==1 else 1
        for offset in (-5.9,5.5):
            livery("Canted APEX bridge livery",orientation*offset,side*2.646,8.38,1.24,1.60)
        text3d("MOTERRAIN",1.39,(0,side*2.666,8.61),side,white).name="Bridge Letter Crest"
        text3d("WOODLAND CROSSING",.49,(0,side*2.666,7.86),side,white).name="Bridge Letter Location"
        rng=Random(1701+side)
        for i in range(24):
            x=rng.choice((-1,1))*rng.uniform(7.5,12.85)
            width=rng.uniform(.09,.43)
            z=rng.uniform(7.47,7.72)
            box("Aluminium edge scuff",(x,side*2.643,z),(width,.012,.018+(i%3)*.008),alloy)
        for x in (-12.68,-7.10,-5.30,5.30,7.10,12.68):
            for z in (7.53,9.16):
                box("Pressed fixing",(x,side*2.639,z),(.078,.021,.078),alloy,.018)
    for a,b in [((-21,9.41),(-14,10.65)),((-14,10.65),(-3,11.87)),((-3,11.87),(8,11.47)),((8,11.47),(21,9.41))]:
        shell("Inverted seam canopy",[(a[0],a[1]-.11),(b[0],b[1]-.11),b,a],5.30,carbon)
    for y in (-1.9,1.9):
        for x in [-16,-12,-8,-4,0,4,8,12,16]:
            box("Shielded underside walking light",(x,y,6.87),(1.6,.15,.035),white)

def ellipse(name,co,size,mat,segments=12,rings=6):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,radius=1,location=co)
    obj=bpy.context.object
    obj.name=name
    obj.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.data.materials.append(mat)
    return obj

def cylinder(name,co,radius,height,mat,segments=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments,radius=radius,depth=height,location=co)
    obj=bpy.context.object; obj.name=name
    obj.data.materials.append(mat)
    return obj

def marshal_figure(x,y,z):
    for dx in (-.16,.16):
        beam("Trousers",(x+dx,y,z+.13),(x+dx*.84,y+.01,z+.92),.20,.24,carbon)
        box("Marshal boot",(x+dx,y-.08,z+.13),(.23,.36,.19),carbon,.026)
    shell("High-visibility tabard",[(x-.31,z+.84),(x+.31,z+.84),(x+.29,z+1.49),(x+.17,z+1.60),(x-.17,z+1.60),(x-.30,z+1.51)],.38,orange,y=y)
    for dz in (1.0,1.30):
        box("Reflective safety band",(x,y-.195,z+dz),(.59,.024,.083),white)
    for dx in (-.37,.37):
        beam("Raised sleeve",(x+dx*.78,y,z+1.49),(x+dx,y-.1,z+1.08),.19,.18,orange)
        ellipse("Protective glove",(x+dx,y-.115,z+1.02),(.17,.18,.18),carbon,8,4)
    ellipse("Marshal helmet",(x,y,z+1.75),(.39,.39,.39),carbon,10,5)
    box("Amber helmet stripe",(x,y-.14,z+1.90),(.11,.12,.028),orange)
    box("Helmet visor",(x,y-.184,z+1.73),(.32,.048,.11),glass,.02)

def livery(name,x,y,z,width,height,mat=red):
    lean=.38*height
    shell(name,[(x-width*.5,z-height*.5),(x+width*.5,z-height*.5),(x+width*.5+lean,z+height*.5),(x-width*.5+lean,z+height*.5)],.029,mat,y=y)

def marshal():
    box("Precast marshal foundation",(0,0,.24),(5.15,3.55,1.40),concrete,.092)
    box("Grated marshal viewing deck",(0,0,1.04),(5.18,3.54,.23),alloy,.045)
    box("Graphite back wall",(0,1.48,2.50),(4.43,.13,2.58),carbon,.04)
    box("Upper rear blue-grey window",(0,1.39,3.01),(3.86,.049,.46),glass,.027)
    box("Charcoal timing board",(0,-1.69,1.70),(4.91,.11,1.15),carbon,.035)
    livery("Timing station accent",.60,-1.752,1.70,.57,1.05)
    text3d("MOTERRAIN",.20,(1.72,-1.757,1.76),-1,white)
    for x in (-2.32,2.32):
        for y in (-1.51,1.39):
            beam("Structural galvanized column",(x,y,1.15),(x*.95,y,4.23),.16,.16,alloy)
        box("Side kick plate",(x,0,1.42),(.14,3.13,.53),carbon,.018)
        beam("Side rail",(x,-1.53,2.12),(x,1.41,2.12),.10,.10,alloy)
    beam("Safety toprail",(-2.44,-1.67,2.29),(2.44,-1.67,2.29),.105,.105,alloy)
    shell("Cantilever marshal canopy",[(-2.81,3.77),(2.69,3.89),(2.62,4.30),(-2.72,4.24)],3.94,carbon,y=-.14)
    box("Canopy front fairing",(0,-2.14,4.02),(5.39,.14,.41),carbon,.034)
    livery("Canopy livery", -1.98,-2.221,4.02,.58,.36)
    text3d("MOTERRAIN",.22,(0,-2.221,4.0),-1,white)
    for x in (-1.67,1.72):
        box("Soffit utility box",(x,-1.50,3.75),(.60,.28,.12),alloy,.024)
    marshal_figure(.77,-.42,1.15)
    for k in range(5):
        box("Open grating step",(2.69+(4-k)*.19,1.0,.13+k*.20),(.29,.98,.15),alloy)
    beam("Step handrail",(3.65,1.49,1.01),(2.59,1.49,1.91),.09,.09,alloy)

def tyres():
    # Closed decorative array of old tires, not the functional course barrier.
    box("Concealed gravel footing",(0,0,-.17),(6.9,1.70,.37),concrete)
    for i in range(8):
        x=(i-3.5)*.84
        for layer in range(3):
            loc=(x+(layer%2)*.10,.12+(layer%2)*.055,.245+.34*layer)
            finish=red if i in (0,1,6,7) else rubber
            cylinder("Tire sidewall",loc,.437,.315,finish,12)
            cylinder("Central dark tire recess",(loc[0],loc[1],loc[2]+.16),.241,.013,carbon,12)
    box("Bound jersey fascia",(0,-.53,.61),(5.03,.22,1.04),carbon,.038)
    livery("Red left jersey graphic",-1.92,-.656,.61,.49,.98)
    livery("Red right jersey graphic",1.20,-.656,.61,.49,.98)
    text3d("MOTERRAIN",.31,(-.13,-.667,.62),-1,white)
    for x in (-2.19,2.19):
        box("Stack binding strap",(x,0,1.11),(.094,1.18,.023),alloy)
        box("Binding front clasp",(x,-.655,.89),(.094,.021,.18),alloy)

def camera_jersey():
    box("Camera foundation",(0,0,.18),(4.74,2.90,1.15),concrete,.085)
    box("Raked front jersey",(0,-1.12,.84),(4.82,.34,1.58),carbon,.060)
    livery("Broadcast paint", -1.48,-1.304,.84,.62,1.23)
    text3d("MOTERRAIN LIVE",.28,(.46,-1.323,.83),-1,white)
    box("Camera deck",(0,0,1.58),(4.70,2.65,.21),alloy,.041)
    for x in (-2.09,2.09):
        beam("Operator rail",(x,-.91,2.43),(x,1.15,2.43),.085,.085,alloy)
        for y in (-.91,1.15):
            beam("Rail post",(x,y,1.64),(x,y,2.43),.075,.075,alloy)
    for x,y in [(-.59,-.34),(.57,-.37),(0,1.01)]:
        beam("Lattice tripod",(x,y,1.68),(0,.14,3.61),.086,.12,carbon)
        box("Tripod rubber shoe",(x,y,1.69),(.18,.22,.11),rubber,.019)
    box("Shouldered APEX camera body",(0,-.11,3.70),(.68,.94,.46),carbon,.07)
    box("Monitor hood",(.29,.25,3.80),(.24,.24,.25),carbon,.04)
    box("Lens barrel",(0,-.54,3.69),(.54,.44,.42),carbon,.042)
    box("Telephoto glass",(0,-.773,3.69),(.36,.028,.29),glass,.02)
    box("Camera shoulder stripe",(-.35,-.10,3.71),(.045,.65,.082),white)
    box("Broadcast gear locker",(1.27,.49,1.99),(.57,.48,.60),carbon,.031)

def broadcast():
    box("Anchor and inspection plate",(0,0,-.18),(3.40,2.64,.55),concrete,.08)
    for x in (-1.06,1.06):
        for y in (-.75,.75):
            beam("Galvanized splayed upright",(x,y,0),(x*.59,y*.74,5.9),.145,.145,alloy)
            beam("Lattice gusset",(x,y,1.55),(-x*.72,y*.76,4.72),.10,.10,carbon)
    box("Operator deck",(0,0,5.88),(2.8,2.48,.20),carbon,.05)
    for x in (-1.33,1.33):
        beam("Deck guardrail",(x,-1.10,6.84),(x,1.10,6.84),.085,.085,alloy)
        for y in (-1.08,.04,1.08):
            beam("Deck post",(x,y,5.97),(x,y,6.84),.076,.076,alloy)
    box("Scarlet service fairing",(0,-1.20,6.19),(2.72,.13,.48),red,.035)
    text3d("MOTERRAIN LIVE",.22,(0,-1.272,6.19),-1,white)
    box("Camera yoke",(0,-.36,6.27),(.40,.38,.73),carbon)
    box("Broadcast camera body",(0,-.58,6.66),(.69,1.05,.46),white,.065)
    box("Matte lens hood",(0,-1.22,6.68),(.68,.31,.50),carbon,.044)
    box("Camera optical glass",(0,-1.382,6.68),(.43,.025,.31),glass,.04)
    for x in (-.46,.01):
        beam("Service ladder upright",(x,.84,.30),(x,.84,5.89),.06,.06,alloy)
    for i in range(14):
        box("Ladder rungs",(-.225,.845,.35+i*.38),(.53,.07,.07),alloy)

def merge_parts(name,objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects: obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.object.join()
    obj=bpy.context.object
    bpy.context.scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR',center='MEDIAN')
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    obj.name=name
    obj.data.name=name
    return obj

def build(name, fn):
    prior=set(bpy.data.objects)
    fn()
    objects=sorted(set(bpy.data.objects)-prior,key=lambda obj: obj.name)
    if name=="WoodlandCrossingV2":
        title_parts=[o for o in objects if o.name.startswith("Bridge Letter")]
        merge_parts("WoodlandCrossingTitle",title_parts)
        objects=[o for o in objects if o not in title_parts]
    return merge_parts(name,objects)

models=[build("WoodlandCrossingV2",landmark),build("MarshalShelterV2",marshal),build("BroadcastTowerV2",broadcast),build("TracksideTyreBank",tyres),build("CameraJerseyStation",camera_jersey)]
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format='GLB',export_cameras=False,export_lights=False)
models[1].location=(37,0,0)
models[2].location=(45,0,0)
models[3].location=(52,0,0)
models[4].location=(60,0,0)
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
for model in models:
    model.data.calc_loop_triangles()
    print(model.name,len(model.data.loop_triangles),"triangles")
