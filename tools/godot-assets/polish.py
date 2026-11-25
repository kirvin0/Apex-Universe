"""Bounded offline hard-surface refinement. Run Blender in background with --threads 2.

Only watertight hard components are welded/bevelled. Open body skins, glazing,
decals, cloth and existing curved surfaces retain their authored topology/normals.
Original glTF hierarchy, pivots, metre units, textures and extras are preserved.
"""
import argparse
import json
import math
import sys
from pathlib import Path

import bpy
import bmesh

parser = argparse.ArgumentParser()
parser.add_argument("source")
parser.add_argument("destination")
parser.add_argument("--master", type=Path)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode = 'FIXED'
bpy.context.scene.render.threads = 2
loaded_master = args.master and args.master.is_file()
if loaded_master:
    bpy.ops.wm.open_mainfile(filepath=str(args.master.resolve()), load_ui=False)
else:
    bpy.ops.import_scene.gltf(filepath=str(Path(args.source).resolve()))
refined = []
seen = set()
for obj in list(bpy.context.scene.objects):
    if loaded_master or obj.type != 'MESH' or obj.data in seen:
        continue
    seen.add(obj.data)
    mesh = obj.data
    if len(mesh.polygons) > 1600 or len(mesh.polygons) < 4:
        continue
    # Surface refinements must not round a window edge, a print, a seat or an
    # already detailed wheel tread. Those retain original custom normals.
    name = obj.name.lower()
    if any(token in name for token in ('glass', 'window', 'livery', 'stripe', 'decal', 'seat', 'tyre', 'tire', 'steering-rim', 'windscreen', 'mirror-surface', 'gasket', 'gear', 'brake-disc', 'friction-disc', 'spring', 'bearing', 'bolt', 'washer', 'piston', 'cylinder', 'ring', 'flute')):
        continue
    if any(material and material.diffuse_color[3] < .99 for material in mesh.materials):
        continue
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.000001)
    if not bm.edges or not all(edge.is_manifold for edge in bm.edges):
        bm.free()
        continue
    hard_edges = [edge for edge in bm.edges if edge.calc_face_angle(0) > math.radians(35)]
    if len(hard_edges) < 3:
        bm.free()
        continue
    minimum = min(obj.dimensions)
    if minimum < .008:
        bm.free()
        continue
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    modifier = obj.modifiers.new('Native edge highlights', 'BEVEL')
    modifier.width = min(.0025, minimum * .055)
    modifier.segments = 2
    modifier.limit_method = 'ANGLE'
    modifier.angle_limit = math.radians(35)
    modifier.use_clamp_overlap = True
    modifier.harden_normals = True
    normals = obj.modifiers.new('Native weighted surface normals', 'WEIGHTED_NORMAL')
    normals.keep_sharp = True
    normals.weight = 50
    obj['native_geometry_refinement'] = '2-segment angle bevel and weighted normals'
    refined.append(obj.name)

for material in bpy.data.materials:
    if not material.use_nodes:
        continue
    shader = next((node for node in material.node_tree.nodes if node.type == 'BSDF_PRINCIPLED'), None)
    if not shader:
        # A direct color socket is the canonical glTF unlit path in Blender.
        # Bypass its imported Emission/Light Path wrapper so both RGB and image
        # alpha remain connected to the exporter-supported color socket.
        image = next((node for node in material.node_tree.nodes if node.type == 'TEX_IMAGE'), None)
        output = next((node for node in material.node_tree.nodes if node.type == 'OUTPUT_MATERIAL'), None)
        if image and output:
            target = output.inputs['Surface']
            outer = target.links[0].from_node if target.links else None
            if outer and outer.type == 'MIX_SHADER':
                factor = outer.inputs[0]
                factor_node = factor.links[0].from_node if factor.links else None
                # Preserve the original alpha/opacity branch on printed decals.
                if not factor_node or factor_node.type != 'LIGHT_PATH':
                    target = outer.inputs[2]
            material.node_tree.links.new(image.outputs['Color'], target)
        continue
    if material.name.startswith('exterior_paint'):
        shader.inputs['Roughness'].default_value = .27
        shader.inputs['Metallic'].default_value = .30
        shader.inputs['Coat Weight'].default_value = .46
        shader.inputs['Coat Roughness'].default_value = .16
        material['native_role'] = 'exterior_paint'

destination = Path(args.destination).resolve()
if destination.name in {'veloce.glb', 'nord.glb', 'tempest.glb', 'pinnacle.glb', 'volt.glb', 'kerbside.glb', 'cinder.glb', 'stratos.glb', 'apex-gt.glb'} and not loaded_master:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    if destination.stem == 'nord':
        from nord_finish import finish_nord
        finish_nord()
    elif destination.stem == "pinnacle":
        from pinnacle_finish import finish_pinnacle
        finish_pinnacle()
    else:
        from veloce_materials import finish_veloce
        finish_veloce()
    if destination.stem in {'kerbside', 'cinder', 'stratos', 'apex-gt'}:
        from fleet_finish import finish_instruments
        finish_instruments(destination.stem)
    if args.master:
        args.master.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.file.pack_all()
        bpy.ops.wm.save_as_mainfile(filepath=str(args.master.resolve()), compress=True)
if destination.parent.parent.name == "assemblies" and destination.parent.name in {"kerbside","cinder","stratos","apex-gt"}:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from fleet_finish import finish_hardware
    finish_hardware(destination.stem.split("-tier")[0])
destination.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(destination), export_format='GLB', export_yup=True,
    export_apply=True, export_extras=True, export_normals=True, export_tangents=True,
    export_materials='EXPORT', export_cameras=False, export_lights=False,
    export_animations=False, export_texcoords=True, export_keep_originals=False)
report = {'file': destination.name, 'bevelled_components': len(refined), 'components': refined,
    'max_bevel_metres': .0025, 'bevel_segments': 2, 'threads': 2}

if Path(args.destination).parent.name == 'cars':
    # AI race model: retain the exact refined exterior, group identical finishes
    # below independent steering/spin/aero anchors, and omit the cockpit pass.
    # The full file above retains every named interior and exterior component.
    depsgraph = bpy.context.evaluated_depsgraph_get()
    groups = {}
    protected = {'Shell', 'Glass', 'Cockpit', 'cockpit_steering', 'active_wing', 'wheel_fl', 'wheel_fr', 'wheel_rl', 'wheel_rr', 'wheel_spin_fl', 'wheel_spin_fr', 'wheel_spin_rl', 'wheel_spin_rr'}
    # Keep the pilot independently hideable for eye cameras, as in the source.
    has_driver_anchor = any(obj.get('native_role') == 'driver_figure' for obj in bpy.context.scene.objects)
    for obj in bpy.context.scene.objects:
        if obj.get('native_cockpit_role') or obj.get('omit_ai_internals') or obj.get('native_role') == 'driver_figure':
            protected.add(obj.name)
        if not has_driver_anchor and obj.type == 'EMPTY' and 'driver' in obj.name.lower() and not any(word in obj.name.lower() for word in ('wind', 'mirror', 'door')):
            protected.add(obj.name)
            obj['native_role'] = 'driver_figure'
    omitted = []
    for obj in list(bpy.context.scene.objects):
        # Live screens and mirror faces must keep their own local coordinate
        # frame, UVs and material surface; cockpit cameras sample this mesh.
        if obj.type != 'MESH' or obj.get('native_display_surface') or obj.get('native_motion'):
            continue
        anchor = obj.parent
        while anchor and anchor.name not in protected:
            anchor = anchor.parent
        if anchor is None:
            anchor = obj.parent
        evaluated = obj.evaluated_get(depsgraph)
        mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
        obj.modifiers.clear()
        obj.data = mesh
        key = (anchor, tuple(material.name if material else '' for material in mesh.materials))
        groups.setdefault(key, []).append(obj)
    for (anchor, materials), objects in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for obj in objects:
            obj.select_set(True)
        first = objects[0]
        bpy.context.view_layer.objects.active = first
        parts = [obj.get('source_name', obj.name) for obj in objects]
        if len(objects) > 1:
            bpy.ops.object.join()
        transform = first.matrix_world.copy()
        first.parent = anchor
        first.matrix_world = transform
        first.name = 'batch_' + (anchor.name if anchor else 'root') + '_' + str(len(parts)) + '_' + str(len(materials))
        first['source_parts'] = parts
        first['native_batch'] = True
    # Empty source markers are removed unless they define an animation anchor.
    for obj in list(bpy.context.scene.objects):
        if obj.type == 'EMPTY' and not obj.children and obj.name not in protected and obj.name.startswith(('Part', 'Mesh')):
            bpy.data.objects.remove(obj, do_unlink=True)
    player_path = destination.with_name(destination.stem + '-player.glb')
    bpy.ops.export_scene.gltf(filepath=str(player_path), export_format='GLB', export_yup=True,
        export_apply=True, export_extras=True, export_normals=True, export_tangents=True,
        export_materials='EXPORT', export_cameras=False, export_lights=False,
        export_animations=False, export_texcoords=True, export_keep_originals=False)
    report['player_file'] = player_path.name
    report['player_batches'] = len(groups)
    for obj in list(bpy.context.scene.objects):
        ancestor = obj
        omit = False
        while ancestor:
            if ancestor.name == 'Cockpit' or ancestor.get('omit_ai_internals') or ancestor.get('source_visible', True) is False:
                omit = True
                break
            ancestor = ancestor.parent
        if omit:
            omitted.append(obj)
    # Collect first: removing the Cockpit parent immediately would orphan its
    # descendants and make later ancestry checks miss those interior meshes.
    for obj in reversed(omitted):
        if obj.name in bpy.data.objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    race_path = destination.with_name(destination.stem + '-race.glb')
    bpy.ops.export_scene.gltf(filepath=str(race_path), export_format='GLB', export_yup=True,
        export_apply=True, export_extras=True, export_normals=True, export_tangents=True,
        export_materials='EXPORT', export_cameras=False, export_lights=False,
        export_animations=False, export_texcoords=True, export_keep_originals=False)
    report['race_file'] = race_path.name
    report['race_batches'] = len(groups)
Path(str(destination) + '.polish.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
print('APEX_POLISH ' + json.dumps({k: v for k, v in report.items() if k != 'components'}))
