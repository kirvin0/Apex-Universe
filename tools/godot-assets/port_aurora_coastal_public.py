"""Port Aurora public waterfront: edited as discrete shapes in Blender.

blender -b --python tools/godot-assets/port_aurora_coastal_public.py
Each baked module is a single opaque vertex-painted surface. Origin is grade;
the public frontage is -Z. Distant variants retain the same canopy envelope.
"""
import math
from pathlib import Path
import random
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import beam, box, module, solid
from port_aurora_harbor_buildings import signboard

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/port-aurora"
TRACK = ROOT / "games/apex-grand-prix-godot/assets/tracks"
CREAM, TEAL, INK = "d1c6a9", "2e6569", "273b40"
CONCRETE, RUST, ZINC = "a39b85", "a35b3d", "a1b4ad"
BARK = "71685a"


def tube(name, points, radii, sides, pigment):
    vertices = []
    for i, (p, r) in enumerate(zip(points, radii)):
        forward = (Vector(points[min(i+1, len(points)-1)]) -
                   Vector(points[max(0, i-1)])).normalized()
        across = forward.cross(Vector((0, 0, 1))).normalized()
        other = forward.cross(across).normalized()
        for k in range(sides):
            a = math.tau*k/sides
            vertices.append(tuple(Vector(p) + r*(across*math.cos(a)+other*math.sin(a))))
    ends = len(vertices)-sides
    faces = [tuple(reversed(range(sides))), tuple(range(ends, ends+sides))]
    for j in range(len(points)-1):
        for k in range(sides):
            other = (k+1)%sides
            faces.append((j*sides+k, j*sides+other, (j+1)*sides+other, (j+1)*sides+k))
    return solid(name, vertices, faces, pigment)


def crown(center, radii, seed, far, palette, italic):
    """Clustered shoots with a dense core and a broken, wind-swept outline."""
    rng = random.Random(seed)
    verts, faces, shades = [], [], []
    count = 14 if far else 46
    for i in range(count):
        a = i * 2.39996
        rise = (i+.5)*2/count - 1
        radius = math.sqrt(1-rise*rise)
        direction = Vector((radius*math.cos(a), rise, radius*math.sin(a)))
        extent = rng.uniform(.56,.85)
        p = Vector(center) + direction * Vector(radii) * extent
        p.x += rise*italic*.45
        size = rng.uniform(.28,.49) * (1.36 if far else 1.)
        width = size*radii[0]
        depth = size*radii[2]
        n = len(verts)
        verts.extend([p+Vector((-.06,-size*.84,0)),p+Vector((.12,size*.97,.02))])
        for k in range(5):
            phi = a + k*math.tau/5
            verts.append(p+Vector((width*math.cos(phi),rng.uniform(-.14,.11),depth*math.sin(phi))))
        for k in range(5):
            j, l = n+2+k, n+2+(k+1)%5
            faces.extend(((n,j,l),(n+1,l,j)))
            shades.extend((rise*.28+.24,rise*.28+.58))
        if far:
            continue
        # Small folded sprays on the shell break up the polyhedral silhouette.
        for k in range(5):
            phi = a + k*math.tau/5
            q = verts[n+2+k]
            tip = q+Vector((.19*math.cos(phi)+italic*.22,rng.uniform(-.11,.22),.19*math.sin(phi)))
            across = Vector((-.081*math.sin(phi),.045,.081*math.cos(phi)))
            j = len(verts)
            verts.extend((q,tip, (q+tip)*.5+across, (q+tip)*.5-across+Vector((0,.046,0))))
            faces.extend(((j,j+2,j+1),(j,j+1,j+3)))
            shades.extend((.68+.21*rise,.55+.23*rise))
    obj = solid("Windward foliage", verts, faces, palette[0])
    colors = [Vector(kit.rgb(t)[:3]) for t in palette]
    attr = obj.data.color_attributes.active_color
    for poly, value in zip(obj.data.polygons, shades):
        t = min(1.,max(0.,value+rng.uniform(-.16,.16))) * 2
        tint = colors[0].lerp(colors[1],t) if t<1 else colors[1].lerp(colors[2],t-1)
        for k in poly.loop_indices:
            attr.data[k].color = (*tint,1.)


def coastal_tree(name, variant, far=False):
    module(name)
    box("Weathered precast planter",(0,.215,0),(2.65,.43,2.4),CONCRETE,.12)
    box("Recessed gravel bed",(0,.431,0),(2.46,.045,2.21),"6b6458",.07)
    side = -1 if variant else 1
    trunk = [(0,.45,0),(.13*side,1.42,.04),(.43*side,2.42,.10),(.82*side,3.54,.20)]
    tube("Wind swept main stem",trunk,(.21,.17,.126,.058),5 if far else 7,BARK)
    branches = [(-.73,2.94,-.44),(-.49,3.77,.57),(.54,4.24,-.58),
                (1.11,3.55,.61),(1.71,4.16,.19),(1.04,4.80,.32)]
    tones = ("243b2b","557341","96ab57") if variant else ("223e38","456f56","95ad77")
    for i,(x,y,z) in enumerate(branches):
        joint = trunk[1+(i>1)]
        tip = (x*side,y,z)
        halfway = ((joint[0]+tip[0])*.49, (joint[1]+tip[1])*.5+.09, (joint[2]+tip[2])*.5)
        tube("Lateral fork",(joint,halfway,tip),(.084,.056,.022),4 if far else 5,BARK)
        crown(tip, (1.14 if variant else 1.18, .99 if variant else .80, 1.06 if variant else 1.11),
              397+i*31+variant,far,tones,.29*side)


def ferry_shelter():
    module("HarborFerryShelter")
    box("Raised promenade foundation",(0,.16,0),(16.4,.32,5.25),CONCRETE,.09)
    box("Back wash wall",(0,1.26,1.95),(14.6,1.88,.32),CONCRETE,.09)
    box("Top seal",(0,2.23,1.94),(14.9,.13,.53),CREAM,.05)
    for x in (-7.15,-3.56,0,3.56,7.15):
        for z,y in ((-1.82,3.66),(1.95,3.20)):
            beam("Painted steel post",(x,.3,z),(x,y,z),.16,.20,TEAL)
            box("Plinth boot",(x,.43,z),(.30,.23,.31),INK,.024)
        beam("Asymmetric roof joist",(x,3.66,-2.61),(x,3.22,2.53),.16,.16,TEAL)
    for z in (-2.32,-1.62,-.91,-.20,.51,1.22,1.93):
        y=3.47-.087*z
        box("Overlapping zinc roof sheet",(0,y,z),(16.02,.08,.74),ZINC)
        box("Standing seam",(0,y+.045,z-.33),(16.02,.045,.036),TEAL)
    box("Deep teal wayfinding fascia",(0,3.52,-2.64),(16.22,.55,.18),TEAL,.04)
    signboard("PORT AURORA / QUAI 02",0,3.52,-2.76,8.0,.48,TEAL)
    for x in (-5.35,-1.80,1.8,5.35):
        box("Timber waiting bench",(x,.73,.85),(2.4,.14,.53),"94805e",.04)
        for dx in (-.87,.87):
            box("Bench steel leg",(x+dx,.51,.85),(.12,.31,.36),INK,.025)
        box("Pier number panel",(x,1.57,1.75),(1.40,.63,.1),TEAL,.03)


def entry_gate():
    module("HarborCustomsPortico")
    box("Segmented foundation",(0,.15,0),(15.1,.30,4.17),CONCRETE,.08)
    for x in (-6.22,-2.07,2.07,6.22):
        for z in (-1.30,1.21):
            box("Marine steel square column",(x,1.87,z),(.24,3.28,.27),TEAL,.04)
            box("Battered concrete pier base",(x,.46,z),(.53,.57,.53),CONCRETE,.05)
            beam("Paired diagonal knee brace",(x,2.54,z),(x+.64,3.28,z),.105,.105,ZINC)
        beam("Roof cross member",(x,3.50,-2.05),(x,3.50,2.02),.23,.33,TEAL)
    for x in range(-7,8):
        box("Insulated roof cassette",(x,3.71,0),(.97,.24,4.01),ZINC,.03)
    box("Orange marine fascia",(0,3.56,-2.09),(14.45,.42,.18),RUST,.034)
    signboard("PORT AURORA / ACCUEIL",0,3.55,-2.23,7.89,.45,INK)
    for x in (-4.2,0,4.2):
        box("Low welcome light",(x,3.34,-1.53),(.71,.11,.21),CREAM)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Port Aurora / maritime street finishes")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.79
    color=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name="Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],shader.inputs["Base Color"])
    font=Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font=bpy.data.fonts.load(str(font)) if font.exists() else bpy.data.fonts.get("Bfont")
    entry_gate()
    ferry_shelter()
    for kind, variant in (("Tamarisk",0),("HolmOak",1)):
        coastal_tree("Harbor"+kind,variant)
        coastal_tree("Harbor"+kind+"LOD",variant,True)
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART/"port-aurora-harbor-coastal-public.blend"),compress=True)
    for collection in bpy.context.scene.collection.children:
        objects=list(collection.objects)
        for obj in objects:
            bm=bmesh.new()
            bm.from_mesh(obj.data)
            loose=[v for v in bm.verts if not v.link_faces]
            if loose:
                bmesh.ops.delete(bm,geom=loose,context="VERTS")
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            bm.to_mesh(obj.data)
            bm.free()
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=collection.name
        bpy.context.scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        print(collection.name,len(ob.data.loop_triangles),"triangles",flush=True)
    bpy.ops.export_scene.gltf(filepath=str(TRACK/"port-aurora-harbor-coastal-public.glb"),
                              export_format="GLB",export_yup=True,export_vertex_color="ACTIVE")


if __name__=="__main__":
    main()
