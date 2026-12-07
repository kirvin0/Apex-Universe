"""Low-poly Sierra Alta verge plants, native metre scale, grade-aligned pivot.

blender -b --python tools/godot-assets/sierra_alta_alpine_groundcover.py
Editable per-leaf sections in the blend; one painted opaque surface per GLB plant.
"""
from pathlib import Path
import math
import random
import sys

import bpy

sys.path.insert(0,str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import module, solid

ROOT=Path(__file__).resolve().parents[2]
BLEND=ROOT/"art/tracks/sierra-alta/sierra-alta-alpine-groundcover.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-groundcover.glb"
TAU=math.tau


def blade(name,origin,angle,h,reach,w,colors):
    x,y,z=origin
    f=(math.cos(angle),math.sin(angle))
    r=(-f[1],f[0])
    def p(level,distance,edge):
        return (x+distance*f[0]+edge*r[0],y+level,z+distance*f[1]+edge*r[1])
    points=[p(0,0,-w*.31),p(0,0,w*.31),
            p(h*.61,reach*.24,-w*.50),p(h*.63,reach*.27,w*.50),
            p(h*.71,reach*.17,0),p(h*.96,reach,0)]
    faces=[(0,1,4),(0,4,2),(1,3,4),(2,4,5),(4,3,5)]
    for i,face in enumerate(faces):
        solid(name,points,[face],colors[(i+1)%len(colors)])


def spindle(name,base,end,width,depth,colors):
    x,y,z=base
    ex,ey,ez=end
    dx,dz=ex-x,ez-z
    l=math.hypot(dx,dz)
    rx,rz=(1,0) if l<.001 else (-dz/l,dx/l)
    t=.49
    mx,mz=x+dx*t,z+dz*t
    my=y+(ey-y)*t
    pts=[base,(mx+rx*width,my,mz+rz*width),(mx,my+depth,mz),
         (mx-rx*width,my,mz-rz*width),(mx,my-depth,mz),end]
    faces=[(0,2,1),(0,3,2),(0,4,3),(0,1,4),(5,1,2),(5,2,3),(5,3,4),(5,4,1)]
    for i,face in enumerate(faces):
        solid(name,pts,[face],colors[i%4])


def rosette(name,x,y,z,angle,r,petals,color):
    points=[(x,y+.012,z)]
    for i in range(petals*2):
        a=angle+i*TAU/(petals*2)
        d=r*(1.0 if i%2==0 else .44)
        points.append((x+d*math.cos(a),y+(.026 if i%2==0 else 0),z+d*math.sin(a)))
    # Upward-facing florets with uneven tips, plus sloping heart cap.
    solid(name,points,[(0,(i+1)%(petals*2)+1,i+1) for i in range(petals*2)],color)


def tussock():
    module("AlpineTussock")
    rng=random.Random(30144)
    for i in range(22):
        a=i*2.399963+rng.uniform(-.17,.17)
        d=rng.uniform(.018,.28)
        h=rng.uniform(.25,.68)*(1-.75*d)
        reach=rng.uniform(.27,.71)*(.57+d*1.7)
        colors=[("486152","668773","8b9b79"),("4a655d","648b80","93a897"),
                ("565e41","7b8751","aca574"),("5f7268","8eaa95","b0be9e")][i%4]
        blade("Folded alpine meadow blade",(math.cos(a)*d,0,math.sin(a)*d),
              a,h,reach,rng.uniform(.041,.093),colors)


def juniper():
    module("AlpineJuniper")
    rng=random.Random(45624)
    palettes=[("3c5650","658671","557465","4a6257"),
              ("48645e","779280","567b69","4c695f"),
              ("374d44","628067","486d58","425a4d")]
    for i in range(16):
        a=i*2.399963
        start=rng.uniform(.035,.145)
        reach=rng.uniform(.34,.70)
        h=rng.uniform(.23,.67)*(1.02-.42*reach)
        a+=rng.uniform(-.31,.31)
        reach*=.93+.18*math.cos(a-.52)
        ux,uz=math.cos(a),math.sin(a)
        base=(ux*start,0,uz*start)
        endpoint=(ux*reach,h,uz*reach)
        spindle("Faceted low juniper bough",base,endpoint,rng.uniform(.083,.138),
                rng.uniform(.066,.118),palettes[i%3])
        if i%2==0:
            s=rng.uniform(.44,.67)
            side=(-1 if i%4==0 else 1)
            rx,rz=-uz*side,ux*side
            spur=(base[0]+(endpoint[0]-base[0])*s,h*s,base[2]+(endpoint[2]-base[2])*s)
            tip=(endpoint[0]+rx*.16,h*.89,endpoint[2]+rz*.16)
            spindle("Tapered outer juniper spray",spur,tip,.086,.061,palettes[(i+1)%3])


def flowers(mauve):
    module("AlpineMauveFlowers" if mauve else "AlpineGoldFlowers")
    rng=random.Random(3366 if mauve else 7231)
    leaves=("435846","658063","8a9262") if mauve else ("536447","71825d","99a174")
    petal_colors=("9f748b","be96b0","ccb3c9","ae83ab") if mauve else (
        "dad2b7","f0e2b6","eee7cf","d7b86f")
    for j in range(9):
        a=j*2.399963
        d=rng.uniform(.04,.31)
        x,z=math.cos(a)*d,math.sin(a)*d
        blade("Folded basal lanceolate leaf",(x,0,z),a,rng.uniform(.145,.245),
              rng.uniform(.12,.23),rng.uniform(.079,.135),leaves)
    for i in range(5):
        a=i*2.399963+.22
        d=rng.uniform(.095,.33)
        x,z=math.cos(a)*d,math.sin(a)*d
        y=rng.uniform(.29,.50)
        start=(x*.55,0,z*.55)
        end=(x,y,z)
        spindle("Dark alpine flower stem",start,end,.016,.018,leaves+(leaves[0],))
        petals=5 if mauve else 6
        rosette("Mauve cushion flower" if mauve else "Cream straw flower",
                x,y,z,a,rng.uniform(.075,.104),petals,petal_colors[i%len(petal_colors)])
        # Heart disk sits visibly above the open petals.
        rosette("Warm flower heart",x,y+.015,z,a+.31,.030,3,"cc9f65" if mauve else "ae813f")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Sierra Alta / botanical opaque vertex finishes")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.86
    color=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name="Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],shader.inputs["Base Color"])
    tussock()
    juniper()
    flowers(False)
    flowers(True)
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for collection in bpy.context.scene.collection.children:
        objects=list(collection.objects)
        # Keep each botanical face independent in Blender, but strip orphan
        # input vertices before export to get the lowest-footprint instance.
        import bmesh
        for obj in objects:
            bm=bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context="VERTS")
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
        ob.data.calc_loop_triangles()
        print(collection.name,len(ob.data.loop_triangles),"triangles",flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE")


if __name__=="__main__":
    main()
