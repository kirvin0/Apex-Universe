"""Bake authored periodic material relief onto UV tiles using Blender Cycles CPU.

blender --background --threads 2 --python pbr_baking.py -- --output DIR --resolution 256

These are real selected-high-to-active-low NORMAL and AO bakes of three material
relief patches, not a high-to-low bake of the whole vehicle. ORM packs baked AO
with explicitly authored constant roughness/metallic. No external dependencies,
downloads, GPU use, or changes to the current vehicle scene are required.

The scratch scene and all high/low source meshes, UVs, packed images and bake
settings are retained in material-tiles-source.blend. The current .blend file,
scene objects, active selection, materials and render settings are preserved.

Reviewed reference: blender-agent-skills b1b21dfb73bc40b874ebf2aa12645931bfed3523,
blender-texture-baking/SKILL.md and bake_maps.py (MIT). This implementation uses
the documented Blender API directly and does not import upstream helpers.
"""
from array import array
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys


RECIPES = {
    "seat_fabric": {"material": "Aurora woven seat textile", "tile_size_m": 0.04,
                    "amplitude_m": 0.00012, "base_height_m": 0.0004,
                    "roughness": 0.92, "metallic": 0.0, "cage_extrusion": 0.0015},
    "dashboard_polymer": {"material": "Soft dashboard polymer", "tile_size_m": 0.03,
                          "amplitude_m": 0.000025, "base_height_m": 0.0002,
                          "roughness": 0.73, "metallic": 0.0, "cage_extrusion": 0.0008},
    "cast_metal": {"material": "Cast iron", "tile_size_m": 0.05,
                   "amplitude_m": 0.00006, "base_height_m": 0.0003,
                   "roughness": 0.5, "metallic": 0.72, "cage_extrusion": 0.0012},
}
TAU = 2 * math.pi


def surface_height(kind, u, v):
    recipe = RECIPES[kind]
    if kind == "seat_fabric":
        a, b = math.cos(TAU*8*u), math.cos(TAU*8*v)
        signal = (a+b)*0.5 + a*b*0.25
    elif kind == "dashboard_polymer":
        signal = (math.cos(TAU*(7*u+5*v)) + 0.7*math.sin(TAU*(11*u-4*v))
                  + 0.4*math.cos(TAU*(3*u+13*v))) / 2.1
    else:
        signal = (math.sin(TAU*(5*u+3*v))*math.sin(TAU*(4*u-7*v))
                  + 0.45*math.cos(TAU*(11*u+8*v))
                  + 0.25*math.sin(TAU*(13*u-3*v))) / 1.7
    return recipe["base_height_m"] + recipe["amplitude_m"] * signal


def surface_normal(kind, u, v):
    epsilon, size = 1e-5, RECIPES[kind]["tile_size_m"]
    du = (surface_height(kind, u+epsilon, v)-surface_height(kind, u-epsilon, v))/(2*epsilon*size)
    dv = (surface_height(kind, u, v+epsilon)-surface_height(kind, u, v-epsilon))/(2*epsilon*size)
    length = math.sqrt(du*du+dv*dv+1)
    return (-du/length, -dv/length, 1/length)


def _pixels_valid(pixels):
    return bool(pixels) and len(pixels) % 4 == 0 and all(math.isfinite(x) and 0 <= x <= 1 for x in pixels)


def calibrate_identity_normal(pixels):
    if not _pixels_valid(pixels):
        return {"ok": False, "reason": "invalid pixels"}
    error = max(abs(pixels[i+c] - value) for i in range(0, len(pixels), 4)
                for c, value in enumerate((0.5, 0.5, 1.0)))
    return {"ok": error <= 0.01, "max_encoded_error": error,
            "expected_rgb": [0.5, 0.5, 1.0], "tolerance": 0.01}


def normal_metrics(pixels):
    if not _pixels_valid(pixels):
        return {"ok": False, "reason": "nonfinite/out-of-range/empty pixels"}
    max_error, min_z = 0, 1
    for i in range(0, len(pixels), 4):
        x, y, z = (pixels[i+c]*2-1 for c in range(3))
        max_error = max(max_error, abs(math.sqrt(x*x+y*y+z*z)-1))
        min_z = min(min_z, z)
    return {"ok": max_error <= 0.035 and min_z > 0,
            "max_decoded_unit_length_error": max_error, "min_decoded_z": min_z,
            "encoding": "OpenGL tangent +X +Y +Z; RGB = normal * 0.5 + 0.5"}


def pack_orm_pixels(ao_pixels, roughness, metallic):
    if not _pixels_valid(ao_pixels) or not all(math.isfinite(v) and 0 <= v <= 1 for v in (roughness, metallic)):
        raise ValueError("ORM inputs must be finite linear values in [0, 1]")
    result = []
    for i in range(0, len(ao_pixels), 4):
        result.extend((ao_pixels[i], roughness, metallic, 1))
    return result


def _percentile(values, fraction):
    return sorted(values)[min(len(values)-1, int((len(values)-1)*fraction))] if values else 0


def seam_metrics(pixels, width, height):
    """Compare wrap jumps to ordinary texel jumps (edge texel centres differ).

    Requiring identical first/last texels would alter a valid sampled periodic
    signal. This checks actual REPEAT sampling joins without painting edges.
    """
    if len(pixels) != width*height*4 or width < 2 or height < 2 or not _pixels_valid(pixels):
        return {"ok": False, "reason": "invalid dimensions/pixels"}

    def difference(a, b):
        return max(abs(pixels[a*4+c]-pixels[b*4+c]) for c in range(3))

    wrap = ([difference(y*width, y*width+width-1) for y in range(height)]
            + [difference(x, (height-1)*width+x) for x in range(width)])
    interior = []
    for y in range(height):
        for x in range(width):
            if x:
                interior.append(difference(y*width+x-1, y*width+x))
            if y:
                interior.append(difference((y-1)*width+x, y*width+x))
    ordinary, join = _percentile(interior, 0.99), _percentile(wrap, 0.95)
    threshold = max(0.025, ordinary * 1.5 + 0.01)
    return {"ok": join <= threshold, "wrap_p95": join,
            "interior_p99": ordinary, "threshold": threshold,
            "method": "REPEAT edge-centre jump compared with interior adjacent texel jumps"}


def _read_pixels(image):
    pixels = array("f", [0.0]) * (image.size[0]*image.size[1]*4)
    image.pixels.foreach_get(pixels)
    return pixels


def _source_pair(bpy, scene, name, recipe, offset, flat=False):
    # 128x128 cells, with a 96-cell periodic core and 16-cell overscan each side.
    # Integer core spacing preserves the exact mesh phase at both tile edges.
    segments, core, padding, size = 128, 96, 16, recipe["tile_size_m"]
    vertices, faces = [], []
    for y in range(segments+1):
        v = (y-padding)/core
        for x in range(segments+1):
            u = (x-padding)/core
            height = recipe["base_height_m"] if flat else surface_height(name, u, v)
            vertices.append((offset+u*size, v*size, height))
    for y in range(segments):
        for x in range(segments):
            a = y*(segments+1)+x
            faces.extend(((a, a+1, a+segments+2), (a, a+segments+2, a+segments+1)))
    high_mesh = bpy.data.meshes.new(name+"_high_relief_mesh")
    high_mesh.from_pydata(vertices, [], faces)
    high_mesh.update()
    for polygon in high_mesh.polygons:
        polygon.use_smooth = True
    high = bpy.data.objects.new(name+"_high_relief", high_mesh)
    scene.collection.objects.link(high)
    high["bake_role"], high["periodic_core_cells"], high["overscan_cells"] = "high", core, padding
    low_mesh = bpy.data.meshes.new(name+"_low_uv_mesh")
    low_mesh.from_pydata([(offset, 0, 0), (offset+size, 0, 0),
                         (offset+size, size, 0), (offset, size, 0)], [], [(0, 1, 2), (0, 2, 3)])
    low_mesh.update()
    uv = low_mesh.uv_layers.new(name="UVMap")
    coordinates = ((0, 0), (1, 0), (1, 1), (0, 1))
    for loop in low_mesh.loops:
        uv.data[loop.index].uv = coordinates[loop.vertex_index]
    low = bpy.data.objects.new(name+"_low_uv", low_mesh)
    scene.collection.objects.link(low)
    low["bake_role"] = "low"
    material = bpy.data.materials.new(name+"_bake_target")
    material.use_nodes = True
    material.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = recipe["roughness"]
    material.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value = recipe["metallic"]
    low.data.materials.append(material)
    high.data.materials.append(material)
    return high, low, {"high_vertices": len(vertices), "high_triangles": len(faces),
                       "low_vertices": 4, "low_triangles": 2, "uv": "UVMap 0..1 nonoverlapping",
                       "grid_cells": [128, 128], "periodic_core_cells": [96, 96], "overscan_cells": 16}


def _target_image(bpy, low, name, resolution, color):
    image = bpy.data.images.new(name, width=resolution, height=resolution,
                                alpha=False, float_buffer=False, is_data=True)
    image.colorspace_settings.name = "Non-Color"
    image.generated_color = color
    tree = low.data.materials[0].node_tree
    node = tree.nodes.new("ShaderNodeTexImage")
    node.name, node.image = "Bake target "+name, image
    node.extension = "REPEAT"
    for existing in tree.nodes:
        existing.select = False
    node.select = True
    tree.nodes.active = node
    return image


def _save_image(bpy, image, path):
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()
    image.pack()
    # Inspect the actual encoded PNG after reloading as linear data. This catches
    # color transforms that inspecting the in-memory bake alone would miss.
    reloaded = bpy.data.images.load(str(path), check_existing=False)
    reloaded.colorspace_settings.name = "Non-Color"
    pixels = _read_pixels(reloaded)
    bpy.data.images.remove(reloaded)
    return pixels, {"file": str(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                    "color_space": "Non-Color", "linear_data": True,
                    "width": image.size[0], "height": image.size[1]}


def _bake(bpy, scene, high, low, kind, image, extrusion):
    for obj in scene.objects:
        obj.select_set(False)
        obj.hide_render = obj not in (high, low)
    high.hide_render = low.hide_render = False
    high.select_set(True)
    low.select_set(True)
    scene.view_layers[0].objects.active = low
    bake = scene.render.bake
    bake.use_selected_to_active = True
    bake.cage_extrusion, bake.max_ray_distance = extrusion, extrusion*2
    bake.use_cage, bake.use_clear = False, True
    bake.margin, bake.margin_type = 4, "EXTEND"
    bake.normal_space = "TANGENT"
    bake.normal_r, bake.normal_g, bake.normal_b = "POS_X", "POS_Y", "POS_Z"
    bake.target = "IMAGE_TEXTURES"
    if bpy.ops.object.bake(type=kind) != {"FINISHED"}:
        raise RuntimeError("Cycles "+kind+" bake did not finish")


def _direction_check(kind, pixels, width, height):
    angles = []
    for y in range(8, height-8, max(1, height//16)):
        for x in range(8, width-8, max(1, width//16)):
            start = (y*width+x)*4
            actual = tuple(pixels[start+c]*2-1 for c in range(3))
            length = math.sqrt(sum(v*v for v in actual))
            expected = surface_normal(kind, (x+0.5)/width, (y+0.5)/height)
            cosine = sum(actual[c]*expected[c] for c in range(3))/length if length else -1
            angles.append(math.degrees(math.acos(max(-1, min(1, cosine)))))
    p95 = _percentile(angles, 0.95)
    return {"ok": p95 < 8, "angular_error_p95_degrees": p95, "samples": len(angles),
            "method": "baked +Y OpenGL normal versus independently sampled authored height slope"}


def bake_material_tiles(output_dir, resolution=256):
    import bpy
    if resolution not in (256, 512):
        raise ValueError("Production material tiles must be 256 or 512 pixels")
    output = Path(output_dir).resolve()
    output.mkdir(parents=True, exist_ok=True)
    original_scene = bpy.context.scene
    original_file = bpy.data.filepath
    original_objects = {obj.as_pointer() for obj in original_scene.objects}
    original_window = bpy.context.window
    scene = bpy.data.scenes.new("Aurora_periodic_material_bakes")
    scene.render.engine = "CYCLES"
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.cycles.device, scene.cycles.samples = "CPU", 32
    scene.cycles.use_denoising = False
    scene.render.resolution_x = scene.render.resolution_y = resolution
    report = {"schema_version": 1, "ok": False, "resolution": resolution,
              "blender_version": bpy.app.version_string, "device": "CPU", "threads": 2,
              "samples": 32, "method": "Cycles selected-high-to-active-low NORMAL and AO",
              "scope": "three authored periodic material relief patches; not a full vehicle bake",
              "materials": {}, "source_blend": str(output/"material-tiles-source.blend")}
    try:
        if original_window:
            original_window.scene = scene
        with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
            # A genuinely flat high-to-low bake establishes the transfer encoding.
            calibration_recipe = dict(RECIPES["seat_fabric"])
            high, low, provenance = _source_pair(bpy, scene, "identity_calibration", calibration_recipe, 1, flat=True)
            identity = _target_image(bpy, low, "identity_normal", 32, (0.5, 0.5, 1, 1))
            _bake(bpy, scene, high, low, "NORMAL", identity, calibration_recipe["cage_extrusion"])
            identity_pixels, identity_file = _save_image(bpy, identity, output/"identity-normal-calibration.png")
            report["identity_normal_calibration"] = calibrate_identity_normal(identity_pixels)
            report["identity_normal_calibration"].update(image=identity_file, provenance=provenance)
            if not report["identity_normal_calibration"]["ok"]:
                raise RuntimeError("Encoded identity normal calibration failed")
            for index, (kind, recipe) in enumerate(RECIPES.items()):
                high, low, provenance = _source_pair(bpy, scene, kind, recipe, index*0.2)
                normal = _target_image(bpy, low, kind+"_normal", resolution, (0.5, 0.5, 1, 1))
                _bake(bpy, scene, high, low, "NORMAL", normal, recipe["cage_extrusion"])
                normal_pixels, normal_file = _save_image(bpy, normal, output/(kind+"-normal.png"))
                ao = _target_image(bpy, low, kind+"_ao", resolution, (1, 1, 1, 1))
                _bake(bpy, scene, high, low, "AO", ao, recipe["cage_extrusion"])
                ao_pixels, ao_file = _save_image(bpy, ao, output/(kind+"-ao.png"))
                orm = _target_image(bpy, low, kind+"_orm", resolution,
                                    (1, recipe["roughness"], recipe["metallic"], 1))
                orm.pixels.foreach_set(pack_orm_pixels(ao_pixels, recipe["roughness"], recipe["metallic"]))
                orm_pixels, orm_file = _save_image(bpy, orm, output/(kind+"-orm.png"))
                checks = {"normal_vectors": normal_metrics(normal_pixels),
                          "normal_direction": _direction_check(kind, normal_pixels, resolution, resolution),
                          "normal_repeat_seams": seam_metrics(normal_pixels, resolution, resolution),
                          "orm_repeat_seams": seam_metrics(orm_pixels, resolution, resolution),
                          "ao_finite": {"ok": _pixels_valid(ao_pixels),
                                        "min": min(ao_pixels[0::4]), "max": max(ao_pixels[0::4])}}
                report["materials"][kind] = {"material": recipe["material"], "recipe": recipe,
                                               "provenance": provenance,
                                               "normal": normal_file, "ao": ao_file, "orm": orm_file,
                                               "orm_channels": {"R": "geometry-baked AO", "G": "authored constant roughness",
                                                                "B": "authored constant metallic"},
                                               "checks": checks,
                                               "ok": all(check["ok"] for check in checks.values())}
                print("APEX_MATERIAL_BAKE "+kind+" "+str(report["materials"][kind]["ok"]), flush=True)
            for obj in scene.objects:
                obj.hide_render = False
                obj.select_set(False)
            scene["bake_provenance"] = json.dumps({"method": report["method"], "scope": report["scope"],
                                                   "resolution": resolution, "samples": 32})
            bpy.data.libraries.write(report["source_blend"], {scene}, fake_user=True, compress=True)
            report["source_sha256"] = hashlib.sha256(Path(report["source_blend"]).read_bytes()).hexdigest()
            report["ok"] = all(value["ok"] for value in report["materials"].values())
    finally:
        if original_window:
            original_window.scene = original_scene
        report["original_scene_preserved"] = ({obj.as_pointer() for obj in original_scene.objects} == original_objects
                                                and bpy.data.filepath == original_file and bpy.context.scene == original_scene)
        report["ok"] = report["ok"] and report["original_scene_preserved"]
        (output/"material-bake-report.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--resolution", type=int, default=256, choices=(256, 512))
    args = parser.parse_args(argv if argv is not None else sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    report = bake_material_tiles(args.output, args.resolution)
    print("APEX_MATERIAL_REPORT "+json.dumps(report, separators=(",", ":")), flush=True)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
