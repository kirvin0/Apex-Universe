"""Regenerate the APEX Park technical furniture using Blender in background mode."""
from pathlib import Path
from mathutils import Vector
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
    obj=bpy.data.objects.new(words,data)
    bpy.context.collection.objects.link(obj)
    obj.location=pos
    obj.rotation_euler=(math.pi/2,0,0 if side==-1 else math.pi)
    obj.data.materials.append(mat)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True); bpy.context.view_layer.objects.active=obj
    bpy.ops.object.convert(target='MESH')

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
        box("Sector title fascia",(0,side*2.48,8.13),(22.4,.15,1.37),carbon,.06)
        text3d("APEX   /   WOODLAND CROSSING",.99,(0,side*2.562,8.17),side,white)
        for x in (-12.15,12.15):
            box("Scarlet marker",(x,side*2.55,8.14),(1.65,.14,.42),red,.05)
    for a,b in [((-21,9.41),(-14,10.65)),((-14,10.65),(-3,11.87)),((-3,11.87),(8,11.47)),((8,11.47),(21,9.41))]:
        shell("Inverted seam canopy",[(a[0],a[1]-.11),(b[0],b[1]-.11),b,a],5.30,carbon)
    for y in (-1.9,1.9):
        for x in [-16,-12,-8,-4,0,4,8,12,16]:
            box("Shielded underside walking light",(x,y,6.87),(1.6,.15,.035),white)

def marshal():
    box("Precast marshal pad",(0,0,-.12),(5.0,3.55,.61),concrete,.07)
    box("Equipment plinth",(0,.05,.22),(4.5,2.98,.49),carbon,.06)
    box("Rear fire-resistance panel",(0,1.18,1.61),(4.33,.16,2.55),carbon,.04)
    box("Front lower enamel",(0,-1.30,1.07),(4.45,.17,1.23),white,.05)
    for x in (-2.03,-.74,.61,2.03):
        box("Steel mullion",(x,-1.26,2.05),(.12,.19,1.35),carbon,.016)
    for x in (-1.38,-.055,1.31):
        box("Blue-grey sightlight",(x,-1.299,2.13),(1.18,.06,.93),glass,.024)
    for x in (-2.16,2.16):
        box("Side windbreak",(x,0,1.2),(.14,2.70,1.36),white,.038)
        box("Side window",(x,.14,2.06),(.075,1.71,.89),glass,.02)
        beam("Soffit strut",(x,.15,1.64),(x,-1.55,2.78),.13,.14,alloy)
    shell("Folded rain canopy",[(-2.85,2.6),(2.62,2.79),(2.62,3.09),(-2.62,2.88)],3.6,carbon,y=-.17)
    box("Scarlet roof nosing",(0,-2.01,2.8),(5.28,.14,.27),red,.04)
    box("Marshal name plate",(0,-1.402,1.13),(2.32,.06,.40),carbon,.03)
    text3d("MARSHAL",.33,(0,-1.436,1.14),-1,white)
    for k in range(3):
        box("Step",(2.75,.89,.06+k*.19),(.99-k*.20,1.0,.22),concrete)
    for x in (-1.85,1.85):
        box("Safety stripe",(x,-1.405,.83),(.25,.06,.095),gold)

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
    text3d("APEX LIVE",.35,(0,-1.272,6.19),-1,white)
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
        title_parts=[o for o in objects if o.name.startswith("APEX   /")]
        merge_parts("WoodlandCrossingTitle",title_parts)
        objects=[o for o in objects if o not in title_parts]
    return merge_parts(name,objects)

models=[build("WoodlandCrossingV2",landmark),build("MarshalShelterV2",marshal),build("BroadcastTowerV2",broadcast)]
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format='GLB',export_cameras=False,export_lights=False)
models[1].location=(37,0,0)
models[2].location=(45,0,0)
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
for model in models:
    model.data.calc_loop_triangles()
    print(model.name,len(model.data.loop_triangles),"triangles")
