"""Sierra Alta's sculpted original skyline shells, edited in Blender.

Keep their local/world placement and the exact drivable/collision geometry.
Only the high decorative Mesh_031/032 shells are extracted. Export a separate,
decimated GLB so the original scene remains a reference and an easy fallback.
"""
from pathlib import Path
import math
import bpy
from mathutils import Vector
from mathutils import noise

ROOT=Path(__file__).resolve().parents[2]
ASSETS=ROOT/"games/apex-grand-prix-godot/assets/tracks"
SOURCE=ASSETS/"sierra-alta.glb"
ART=ROOT/"art/tracks/sierra-alta/sierra-alta-sculpted-skyline.blend"
EXPORT=ASSETS/"sierra-alta-sculpted-skyline.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(SOURCE))
keepers=[bpy.data.objects[name] for name in ("Mesh_031","Mesh_032")]
for ob in keepers:
    transform=ob.matrix_world.copy()
    ob.parent=None
    ob.matrix_world=transform
for ob in list(bpy.context.scene.objects):
    if ob not in keepers:
        bpy.data.objects.remove(ob,do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
rock=bpy.data.materials.new("Sierra skyline / runtime stone finish")
rock.diffuse_color=(.21,.26,.29,1)
for index,ob in enumerate(keepers):
    ob.data.materials.clear()
    ob.data.materials.append(rock)
    # Source glTF elevations are converted to +Z by Blender. Work in each
    # shell's world frame and keep its bottom, apron and horizontal bounds.
    matrix=ob.matrix_world.copy()
    inv=matrix.inverted_safe()
    for v in ob.data.vertices:
        x,y,h=matrix @ v.co
        strength=max(0.,min(1.,(h-34.)/138.))
        strength=strength*strength*(3.-2.*strength)
        angle=math.atan2(y,x)
        radial=math.hypot(x,y)
        fold=.0079*x+.0063*y+1.9*math.sin(angle*5.2+index*.8)
        outcrop=(.5+.5*math.sin(fold+radial*.016))**3.0
        breakage=noise.fractal(Vector((x*.011,y*.010,h*.008+index*9.1)),.75,2.1,3)
        gullies=(.5+.5*math.sin(fold*2.7+h*.014))**5
        fade=max(.0,min(1.,radial/380.-.63))
        # Break the toy-cone skyline into broad shelves and differently
        # inclined faces. Fade all displaced vertices above the approach.
        sector=math.sin(angle*7.0+index*2.2)*.5+math.cos(angle*3.1-index)*.5
        shoulder=min(1.,max(0.,(h-68.)/91.))
        compression=(.13+.095*sector)*strength*fade
        h -= compression*max(0.,h-54.)
        h += strength*fade*(26.*breakage+23.*outcrop-24.*gullies-4.9)
        x += strength*fade*shoulder*(18.*math.sin(angle*5.2+index)-11.*math.cos(radial*.013))
        y += strength*fade*shoulder*(15.*math.cos(angle*8.-index)+9.*math.sin(radial*.012))
        v.co=inv @ Vector((x,y,h))
    bpy.context.view_layer.objects.active=ob
    ob.select_set(True)
    decimate=ob.modifiers.new("Retain escarpment silhouettes, cut distant geometry","DECIMATE")
    decimate.ratio=.38 if index==0 else .30
    decimate.use_collapse_triangulate=True
    for polygon in ob.data.polygons: polygon.use_smooth=True
    ob.select_set(False)
for ob in keepers: ob.select_set(True)
bpy.context.view_layer.objects.active=keepers[0]
bpy.context.scene.unit_settings.system="METRIC"
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
for ob in keepers:
    bpy.context.view_layer.objects.active=ob
    for modifier in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    ob.data.calc_loop_triangles()
    print(ob.name,len(ob.data.loop_triangles))
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                          export_animations=False,use_selection=True,export_extras=False)
