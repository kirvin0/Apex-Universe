"""Bind reviewed, actually baked PBR tiles to the existing vehicle materials."""
from pathlib import Path
import bpy


def bind_baked_materials(materials, texture_directory, mapping=None):
    directory=Path(texture_directory)
    if mapping is None:
        mapping={'Aurora woven seat textile':('seat_fabric',8,.65),
             'Soft dashboard polymer':('dashboard_polymer',18,.28),
             'Cast iron':('cast_metal',10,.32)}
    scales={}
    for name,(tile,scale,strength) in mapping.items():
        normal_file=directory/(tile+'-normal.png')
        orm_file=directory/(tile+'-orm.png')
        if not normal_file.is_file() or not orm_file.is_file():
            raise FileNotFoundError('Required baked material tiles missing: '+str(normal_file))
        material=materials[name]
        nodes=material.node_tree.nodes;links=material.node_tree.links
        bs=nodes.get('Principled BSDF')
        for socket in ('Normal','Roughness','Metallic'):
            for link in list(bs.inputs[socket].links):links.remove(link)
        normal=nodes.new('ShaderNodeTexImage');normal.name='Baked high-to-low normal';normal.label=tile
        normal.image=bpy.data.images.load(str(normal_file),check_existing=True)
        normal.image.colorspace_settings.name='Non-Color';normal.image.pack();normal.image.filepath='//textures/'+normal_file.name;normal.extension='REPEAT'
        n=nodes.new('ShaderNodeNormalMap');n.inputs['Strength'].default_value=strength
        links.new(normal.outputs['Color'],n.inputs['Color']);links.new(n.outputs[0],bs.inputs['Normal'])
        orm=nodes.new('ShaderNodeTexImage');orm.name='Baked AO and authored roughness metalness'
        orm.image=bpy.data.images.load(str(orm_file),check_existing=True)
        orm.image.colorspace_settings.name='Non-Color';orm.image.pack();orm.image.filepath='//textures/'+orm_file.name;orm.extension='REPEAT'
        split=nodes.new('ShaderNodeSeparateColor');split.mode='RGB'
        links.new(orm.outputs['Color'],split.inputs[0])
        links.new(split.outputs['Green'],bs.inputs['Roughness'])
        links.new(split.outputs['Blue'],bs.inputs['Metallic'])
        group=bpy.data.node_groups.get('glTF Material Output')
        if not group:
            group=bpy.data.node_groups.new('glTF Material Output','ShaderNodeTree')
            group.interface.new_socket(name='Occlusion',in_out='INPUT',socket_type='NodeSocketFloat')
        ao=nodes.new('ShaderNodeGroup');ao.node_tree=group
        links.new(split.outputs['Red'],ao.inputs['Occlusion'])
        material['bake_source']='materials/material-tiles-source.blend'
        material['texture_metres_per_repeat']=1/scale
        scales[name]=scale
    return scales


def project_material_uvs(objects, scales):
    for obj in objects:
        if obj.type!='MESH':continue
        if not any(m and m.name in scales for m in obj.data.materials):continue
        uv=obj.data.uv_layers.get('UVMap') or obj.data.uv_layers.new(name='UVMap')
        for poly in obj.data.polygons:
            material=obj.data.materials[poly.material_index] if obj.data.materials else None
            scale=scales.get(material.name if material else '',1)
            axis=max(range(3),key=lambda i:abs(poly.normal[i]));axes=[i for i in range(3)if i!=axis]
            for loop in poly.loop_indices:
                co=obj.data.vertices[obj.data.loops[loop].vertex_index].co
                uv.data[loop].uv=(co[axes[0]]*scale,co[axes[1]]*scale)
