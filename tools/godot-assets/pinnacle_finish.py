"""Bake the Pinnacle monocoque's 2-over-2 twill into a portable glTF material."""
import bpy
import numpy as np
from aurora_materials import project_material_uvs
from veloce_materials import finish_veloce


def finish_pinnacle():
    finish_veloce()
    size = 128
    y, x = np.mgrid[:size, :size]
    warp = ((x // 16 - y // 16) % 4) < 2
    across = np.where(warp, x, y)
    along = np.where(warp, y, x)
    tow = np.sin(np.pi * ((across % 16) + .5) / 16)
    filaments = .5 + .5 * np.cos(2 * np.pi * across / 4)
    lift = .5 + .5 * np.sin(2 * np.pi * along / 64)
    value = .024 + .031 * tow * (.65 + .35 * lift) + .006 * filaments
    pixels = np.stack([value * .96, value, value * 1.025, np.ones_like(x)], axis=-1)
    image = bpy.data.images.new('Pinnacle carbon twill', size, size, alpha=False)
    image.pixels.foreach_set(pixels.astype(np.float32).ravel())
    image.pack()
    scales = {}
    for mat in bpy.data.materials:
        if not mat.name.startswith(('satin-carbon', 'carbon-monocoque')):
            continue
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        bsdf = next(node for node in nodes if node.type == 'BSDF_PRINCIPLED')
        tex = nodes.new('ShaderNodeTexImage')
        tex.image = image
        mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
        bsdf.inputs['Metallic'].default_value = .26
        bsdf.inputs['Roughness'].default_value = .37
        bsdf.inputs['Coat Weight'].default_value = .28
        scales[mat.name] = 19
    project_material_uvs(list(bpy.context.scene.objects), scales)
