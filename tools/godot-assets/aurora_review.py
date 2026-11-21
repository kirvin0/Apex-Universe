"""Render inspection views of the actual editable Aurora master without saving it.

Run in Blender: --background --factory-startup --disable-autoexec
--python-exit-code 1 --python aurora_review.py -- --master source.blend --output review
Host Python can inspect --help and the parser/specifications without Blender.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys


def shot_specs():
    def shot(name, position, target, lens=52, projection="PERSP", hide_groups=(), floor=True):
        return {"name": name, "position": position, "target": target, "lens": lens,
                "projection": projection, "hide_groups": list(hide_groups), "floor": floor}
    return [
        shot("front", (5, 2.5, 6.7), (0, .74, .1)),
        shot("rear", (5, 2.35, -6.4), (0, .74, -.1)),
        shot("cockpit", (.35, 1.155, -.32), (.20, .88, .58), 20, floor=False),
        shot("cabin-reference", (0,1.15,-1.05),(0,.52,.60),17.5,floor=False),
        shot("cabin", (-1.30, 1.65, 1.1), (0, .70, -.38), 30,
             hide_groups=("Shell", "Glass"), floor=False),
        shot("engine", (2.0, 1.8, 2.9), (0, .59, 1.14), 68,
             hide_groups=("Shell", "Glass", "Cockpit"), floor=False),
        shot("underbody", (3.8, -2.2, -4.9), (0, .33, 0), 52,
             hide_groups=("Shell", "Glass", "Cockpit"), floor=False),
        shot("wheel", (2.7, 1.1, 2.8), (.78, .34, 1.25), 85),
        shot("front-ortho", (0, .75, 7), (0, .75, 0), projection="ORTHO"),
        shot("rear-ortho", (0, .75, -7), (0, .75, 0), projection="ORTHO"),
        shot("side", (7, .75, 0), (0, .75, 0), projection="ORTHO"),
        shot("top", (0, 7, 0), (0, 0, 0), projection="ORTHO"),
        shot("door-join", (3.4, 1.00, 1.15), (.99, .65, .63), 80, floor=False),
        shot("roof-join", (1.8, 2.35, -.10), (.63, 1.35, .05), 90, floor=False),
    ]


def select_shots(value):
    names = [shot["name"] for shot in shot_specs()]
    if value == "all":
        return names
    selected = list(dict.fromkeys(part.strip() for part in value.split(",")))
    if not selected or any(name not in names for name in selected):
        raise ValueError("Unknown/empty shot; choose all or comma-separated names: " + ", ".join(names))
    return selected


def _positive(value):
    number = int(value)
    if number <= 0:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return number


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--master", required=True)
    parser.add_argument("--root", default="Aurora_S1", help="Asset root object in the master")
    parser.add_argument("--output", required=True)
    parser.add_argument("--samples", type=_positive, default=24)
    parser.add_argument("--size", type=_positive, default=1400, help="image width; height is 0.625 times width")
    parser.add_argument("--shot", default="all", help="all, one name, or comma-separated names")
    parser.add_argument("--lighting", choices=("studio", "neutral"), default="studio")
    parser.add_argument("--renderer", choices=("cycles", "eevee"), default="cycles")
    args = parser.parse_args(argv)
    try:
        args.shots = select_shots(args.shot)
    except ValueError as error:
        parser.error(str(error))
    return args


def renderer_engine(renderer, version):
    return "CYCLES" if renderer == "cycles" else "BLENDER_EEVEE" if tuple(version) >= (5, 0, 0) else "BLENDER_EEVEE_NEXT"


def fit_ortho_scale(camera_points, unit_frame, padding=1.12):
    """Fit against Blender's actual scale-1 frame, including its sensor/aspect fit."""
    half_width = max(abs(point[0]) for point in unit_frame)
    half_height = max(abs(point[1]) for point in unit_frame)
    if half_width <= 0 or half_height <= 0:
        raise ValueError("Camera frame has zero area")
    return max(max(abs(point[0]) for point in camera_points) / half_width,
               max(abs(point[1]) for point in camera_points) / half_height) * padding


def floor_spec(world_points):
    top = min(point[2] for point in world_points) - .001
    return {"dimensions": (2000, 2000, .02), "top_z": top, "center_z": top - .01}


def lighting_specs(mode):
    def light(name, position, energy, size, target=(0, .7, 0), color=(1, 1, 1), shape="DISK", size_y=None, roll=0):
        return {"name": name, "position": position, "energy": energy, "size": size,
                "target": target, "color": color, "shape": shape, "size_y": size_y or size, "roll": roll}
    if mode == "neutral":
        return [
            light("Left reflection strip", (4, 3.0, 0), 1100, 4.8, shape="RECTANGLE", size_y=.24),
            light("Right reflection strip", (-4, 2.7, 0), 900, 4.8, shape="RECTANGLE", size_y=.24),
            light("Overhead reflection strip", (0, 4.5, 0), 1000, 4.8, shape="RECTANGLE", size_y=.35, roll=90),
            light("Neutral front fill", (-1, 2.7, 4.5), 300, 3),
        ]
    return [
        light("Large warm key", (3, 5, 3), 1300, 5, color=(1, .94, .86)),
        light("Soft blue fill", (-4, 3, 1), 1100, 4, color=(.76, .86, 1)),
        light("Rear contour", (1, 4, -4), 1700, 4),
        light("Front reflection", (-1, 2.8, 4.5), 350, 3, target=(0, .8, 0)),
    ]


def inspection_fill_specs(mode):
    if mode != "neutral":
        return {}
    return {
        "rear-ortho": {"name":"Rear inspection fill","position":(1,2.2,-4.8),"target":(0,.75,-1.8),
                       "energy":600,"size":3.5,"size_y":3.5,"shape":"DISK","color":(1,1,1),"roll":0},
        "cabin": {"name":"Cutaway cabin inspection fill","position":(.5,2.2,.8),"target":(0,.65,-.25),
                  "energy":120,"size":1.5,"size_y":1.5,"shape":"DISK","color":(1,1,1),"roll":0},
    }


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _write_manifest(path, record):
    staged = path.with_suffix(".json.tmp")
    staged.write_text(json.dumps(record, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    staged.replace(path)


def render_review(args):
    import bpy
    from bpy_extras.object_utils import world_to_camera_view
    from mathutils import Quaternion, Vector

    master, out = Path(args.master).resolve(), Path(args.output).resolve()
    if not master.is_file():
        raise FileNotFoundError(master)
    before = sha256(master)
    out.mkdir(parents=True, exist_ok=True)
    manifest_path = out / "review-manifest.json"
    manifest = {"schema_version": 1, "master": str(master), "master_sha256": before,
                "requested_shots": args.shots, "renderer": args.renderer, "lighting": args.lighting,
                "status": "running", "views": [], "errors": []}
    _write_manifest(manifest_path, manifest)

    def v(point):
        # Camera specs retain the existing game-coordinate convention: X right, Y up, Z front.
        return Vector((point[0], -point[2], point[1]))

    try:
        bpy.ops.wm.open_mainfile(filepath=str(master), load_ui=False)
        scene = bpy.context.scene
        root = bpy.data.objects.get(args.root)
        if root is None:
            raise ValueError("Missing asset root " + args.root)
        asset = [root] + list(root.children_recursive)
        asset_set = set(asset)
        base_hidden = {ob: ob.hide_render for ob in scene.objects}
        for ob in scene.objects:
            if ob.type == "LIGHT" or (ob.type in ("MESH", "CURVE", "FONT", "SURFACE") and ob not in asset_set):
                ob.hide_render = True
        engine = renderer_engine(args.renderer, bpy.app.version)
        try:
            scene.render.engine = engine
        except TypeError:
            if args.renderer != "eevee":
                raise
            engine = "BLENDER_EEVEE_NEXT" if engine == "BLENDER_EEVEE" else "BLENDER_EEVEE"
            scene.render.engine = engine
        scene.render.threads_mode, scene.render.threads = "FIXED", 2
        if args.renderer == "cycles":
            scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = args.samples, True, 5
            scene.cycles.device = "CPU"
        else:
            scene.eevee.taa_render_samples = args.samples
        render = scene.render
        render.resolution_x, render.resolution_y = args.size, max(1, round(args.size * .625))
        render.resolution_percentage = 100
        if hasattr(render.image_settings, "media_type"):
            render.image_settings.media_type = "IMAGE"
        render.image_settings.file_format = "PNG"
        render.film_transparent = False
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.exposure, scene.view_settings.gamma = 0, 1
        world = bpy.data.worlds.new("__AuroraReviewWorld")
        world.use_nodes = True
        scene.world = world
        background = next(node for node in world.node_tree.nodes if node.type == "BACKGROUND")
        world_color = (.18, .18, .18, 1) if args.lighting == "neutral" else (.16, .20, .27, 1)
        background.inputs[0].default_value, background.inputs[1].default_value = world_color, .45

        floor_material = bpy.data.materials.new("__AuroraReviewFloor")
        floor_material.use_nodes = True
        floor_color = (.065, .065, .065, 1) if args.lighting == "neutral" else (.055, .065, .08, 1)
        floor_material.diffuse_color = floor_color
        bsdf = next(node for node in floor_material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value, bsdf.inputs["Roughness"].default_value = floor_color, .43
        bsdf.inputs["Metallic"].default_value = 0 if args.lighting == "neutral" else .1
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -.022))
        floor = bpy.context.object
        floor.name, floor.dimensions = "__AuroraReviewFloor", (2000, 2000, .02)
        floor.data.materials.append(floor_material)

        def area(spec):
            data = bpy.data.lights.new("__AuroraReview_" + spec["name"], "AREA")
            data.energy, data.shape, data.size, data.color = spec["energy"], spec["shape"], spec["size"], spec["color"]
            if spec["shape"] == "RECTANGLE":
                data.size_y = spec["size_y"]
            ob = bpy.data.objects.new(data.name, data)
            scene.collection.objects.link(ob)
            ob.location = v(spec["position"])
            rotation = (v(spec["target"]) - ob.location).to_track_quat("-Z", "Y")
            ob.rotation_mode = "QUATERNION"
            ob.rotation_quaternion = rotation @ Quaternion((0, 0, 1), math.radians(spec["roll"]))
            return ob

        lights = lighting_specs(args.lighting)
        for spec in lights:
            area(spec)
        bounce_spec = {"name": "Cabin bounce", "position": (.2, 1.30, -.2), "energy": 8,
                       "size": .8, "size_y": .8, "shape": "DISK", "color": (1, 1, 1),
                       "target": (0, .85, .5), "roll": 0}
        bounce = area(bounce_spec)
        fill_specs = inspection_fill_specs(args.lighting)
        inspection_fills = {name:area(spec) for name,spec in fill_specs.items()}
        camera_data = bpy.data.cameras.new("__AuroraReviewCamera")
        camera = bpy.data.objects.new(camera_data.name, camera_data)
        scene.collection.objects.link(camera)
        scene.camera = camera
        camera_data.clip_start, camera_data.clip_end = .02, 100
        manifest.update({"blender_version": bpy.app.version_string, "blender_build_hash": bpy.app.build_hash.decode(),
                         "engine": engine, "lighting_rig": {"lights": lights, "cockpit_only_bounce": bounce_spec,
                                                             "per_view_inspection_fills":fill_specs,
                                                             "world_color": world_color, "world_strength": .45},
                         "settings": {"width": render.resolution_x, "height": render.resolution_y, "samples": args.samples,
                                      "device": scene.cycles.device if args.renderer == "cycles" else "GPU",
                                      "threads": 2, "view_transform": scene.view_settings.view_transform,
                                      "look": scene.view_settings.look, "exposure": scene.view_settings.exposure,
                                      "gamma": scene.view_settings.gamma, "denoising": args.renderer == "cycles"}})

        def source_hidden(ob):
            while ob:
                if ob.get("source_visible", True) is False or ob.get("revealAt"):
                    return True
                ob = ob.parent
            return False

        def visible_bounds():
            bpy.context.view_layer.update()
            depsgraph = bpy.context.evaluated_depsgraph_get()
            points, names = [], []
            for ob in asset:
                if ob.type != "MESH" or ob.hide_render:
                    continue
                evaluated = ob.evaluated_get(depsgraph)
                points.extend(evaluated.matrix_world @ Vector(corner) for corner in evaluated.bound_box)
                names.append(ob.name)
            if not points:
                raise ValueError("Review view contains no visible asset mesh")
            return points, names

        specs = {shot["name"]: shot for shot in shot_specs()}
        for name in args.shots:
            shot = specs[name]
            if args.root == "car-veloce" and name == "cabin-reference":
                shot = dict(shot, position=(0, 1.11, -.63), target=(0, .78, .57), lens=23)
            for ob in asset:
                pilot = False
                if name in ("cabin-reference", "cockpit"):
                    node = ob
                    while node and not pilot:
                        pilot = node.get("native_role") == "driver_figure"
                        node = node.parent
                ob.hide_render = base_hidden.get(ob, False) or source_hidden(ob) or pilot
            missing = []
            for group_name in shot["hide_groups"]:
                group = bpy.data.objects.get(group_name)
                if group is None:
                    missing.append(group_name)
                    continue
                for ob in [group] + list(group.children_recursive):
                    ob.hide_render = True
            floor.hide_render = not shot["floor"]
            bounce.hide_render = name not in ("cockpit","cabin-reference")
            for view_name,lamp in inspection_fills.items():
                lamp.hide_render = view_name != name
            camera.location = v(shot["position"])
            camera.rotation_euler = (v(shot["target"]) - camera.location).to_track_quat("-Z", "Y").to_euler()
            camera_data.type, camera_data.lens = shot["projection"], shot["lens"]
            points, names = visible_bounds()
            floor_settings = floor_spec(points)
            floor.dimensions, floor.location.z = floor_settings["dimensions"], floor_settings["center_z"]
            inverse = camera.matrix_world.inverted()
            camera_points = [inverse @ point for point in points]
            if shot["projection"] == "ORTHO":
                camera_data.ortho_scale = 1
                camera_data.ortho_scale = fit_ortho_scale(camera_points, camera_data.view_frame(scene=scene))
            bpy.context.view_layer.update()
            ndc = [world_to_camera_view(scene, camera, point) for point in points]
            def extrema(values):
                return {"min": [min(point[i] for point in values) for i in range(3)],
                        "max": [max(point[i] for point in values) for i in range(3)]}
            destination = out / (name + ".png")
            render.filepath = str(destination)
            bpy.ops.render.render(write_still=True)
            if not destination.is_file() or destination.stat().st_size == 0:
                raise RuntimeError("Renderer produced no PNG for " + name)
            cutaway = bool(shot["hide_groups"])
            manifest["views"].append({"name": name, "file": str(destination), "bytes": destination.stat().st_size,
                "file_sha256": sha256(destination), "floor_visible": shot["floor"],
                "floor": dict(floor_settings, visible=shot["floor"], color=floor_color, roughness=.43,
                              metallic=0 if args.lighting == "neutral" else .1),
                "lighting": {"mode": args.lighting, "active_lights": [light["name"] for light in lights]
                             + ([bounce_spec["name"]] if name in ("cockpit","cabin-reference") else [])
                             + ([fill_specs[name]["name"]] if name in fill_specs else [])},
                "cutaway": {"enabled": cutaway, "hidden_groups": shot["hide_groups"], "missing_groups": missing,
                            "label": "CUTAWAY: " + ", ".join(shot["hide_groups"]) + " hidden" if cutaway else "Complete exterior/body visibility"},
                "camera": {"position_game": shot["position"], "target_game": shot["target"],
                           "position_blender": list(camera.location), "target_blender": list(v(shot["target"])),
                           "rotation_euler": list(camera.rotation_euler), "projection": camera_data.type,
                           "lens_mm": camera_data.lens, "sensor_width_mm": camera_data.sensor_width,
                           "ortho_scale": camera_data.ortho_scale if camera_data.type == "ORTHO" else None,
                           "clip_start": camera_data.clip_start, "clip_end": camera_data.clip_end},
                "visible_mesh_objects": len(names), "view_bounds": {"world_blender": extrema(points),
                    "camera_space": extrema(camera_points), "normalized_camera": extrema(ndc)}})
            _write_manifest(manifest_path, manifest)
            print("AURORA_SHOT " + name, flush=True)
        manifest["status"] = "complete"
    except BaseException as error:
        manifest["status"] = "fail"
        manifest["errors"].append(f"{type(error).__name__}: {error}")
        raise
    finally:
        after = sha256(master)
        manifest["master_sha256_after"], manifest["master_unchanged"] = after, after == before
        if after != before:
            manifest["status"] = "fail"
            manifest["errors"].append("Master changed on disk during review; no source file was saved by this script")
        _write_manifest(manifest_path, manifest)
    if not manifest["master_unchanged"]:
        raise RuntimeError("Master changed on disk during review")
    return manifest


def main(argv=None):
    if argv is None:
        argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    args = parse_args(argv)
    report = render_review(args)
    print(json.dumps({"ok": report["status"] == "complete", "manifest": str(Path(args.output).resolve() / "review-manifest.json"),
                      "views": len(report["views"]), "master_unchanged": report["master_unchanged"]}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
