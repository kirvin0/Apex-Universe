"""Apply the project's baked textile, polymer and metal finishes in physical units."""
from pathlib import Path
import bpy
from aurora_materials import bind_baked_materials, project_material_uvs


def finish_veloce():
    textures = Path(__file__).resolve().parents[2] / 'art/vehicles/aurora/textures'
    mapping = {}
    for material in bpy.data.materials:
        name = material.name.lower()
        if any(word in name for word in ('fabric', 'suede', 'woven', 'alcantara', 'seat-insert', 'harness')):
            mapping[material.name] = ('seat_fabric', 8, .48)
        elif any(word in name for word in ('leather', 'polymer', 'dashboard-pad')):
            mapping[material.name] = ('dashboard_polymer', 15, .24)
        elif 'casting' in name:
            mapping[material.name] = ('cast_metal', 10, .32)
    scales = bind_baked_materials(bpy.data.materials, textures, mapping)
    project_material_uvs(list(bpy.context.scene.objects), scales)
