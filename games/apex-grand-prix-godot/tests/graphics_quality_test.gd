extends SceneTree
var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world=preload("res://scripts/presentation/garage_world.gd").new()
	root.add_child(world)
	world.apply_quality("high")
	checks+=1
	if root.msaa_3d!=Viewport.MSAA_2X:
		failures+=1
		push_error("High quality keeps detailed shadows with the balanced2xAA budget")
	world.apply_quality("cinematic")
	checks+=1
	if root.msaa_3d!=Viewport.MSAA_8X:
		failures+=1
		push_error("Cinematic retains its explicit8xAA mode")
	world.free()
	for id in ["apex-park", "drag-strip", "port-aurora", "sierra-alta"]:
		var view = preload("res://scripts/presentation/race_view.gd").new()
		root.add_child(view)
		view.set_process(false)
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
		view.sim = {"track": NativeTrack.new(raw)}
		view.app = {"settings": {"quality": "low"}}
		view._build_world({"id": id})
		for quality in ["cinematic", "high", "medium", "low"]:
			view.app.settings.quality = quality
			view._apply_race_quality()
			var detailed: bool = quality in ["high", "cinematic"]
			checks += 1
			var valid: bool = view.road_mesh != null and view.tyre_marks != null and view.grid_probe != null
			if valid:
				var sky := view.race_sky.sky_material as ShaderMaterial
				var scene_sky := sky.get_shader_parameter("visible_sky") as Texture2D
				var sky_cubemap := sky.get_shader_parameter("surroundings") as Texture2D
				var clouds := sky.get_shader_parameter("cloud_map") as Texture2D
				var is_drag: bool = id == "drag-strip"
				var correct_sky: bool = not sky.get_shader_parameter("use_baked") and scene_sky == null and clouds != null
				var horizon: Node = view.get_node_or_null("ScenicHorizon")
				var expected_clouds_path := "res://assets/tracks/apex-park-cloud-noise.png" if is_drag else "res://assets/tracks/%s-scenic-clouds.png" % id
				correct_sky = correct_sky and clouds.resource_path == expected_clouds_path
				if is_drag:
					correct_sky = correct_sky and horizon == null
				elif horizon != null:
					var mountains := horizon.find_children("*", "MeshInstance3D", true, false)
					correct_sky = correct_sky and mountains.size() == (3 if id == "port-aurora" else 2)
					for backdrop: MeshInstance3D in mountains:
						correct_sky = (correct_sky and backdrop.layers == 1
							and backdrop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							and (backdrop.material_override is StandardMaterial3D and backdrop.material_override.vertex_color_use_as_albedo
								or (id == "apex-park" and backdrop.name == "NearLandscape" and backdrop.material_override is ShaderMaterial))
							and backdrop.mesh.get_surface_count() == 1
							and not backdrop.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR].is_empty())
				else:
					correct_sky = false
				valid = (view.road_mesh.get_active_material(0) == (view.road_low_finish if quality == "low" and id!="sierra-alta" else view.road_finish)
					and view.road_finish.get_shader_parameter("use_bump") == detailed
					and (view.road_finish.shader == preload("res://scripts/presentation/sierra_alta_alpine_pavement.gdshader") if id=="sierra-alta" else (view.road_finish.shader == preload("res://scripts/presentation/port_aurora_harbor_pavement.gdshader") if id=="port-aurora" else view.road_finish.get_shader_parameter("dry_park_finish") == (id == "apex-park")))
					and view.road_finish.get_shader_parameter("matte_track_finish") == (id in ["port-aurora", "sierra-alta"])
					and sky_cubemap != null and sky_cubemap.resource_path == "res://assets/reflections/%s.jpg" % id
					and view.sector_atlas != null and view.sector_atlas.get_size() == Vector2(2048, 1024)
					and correct_sky
					and view.race_sky.sky_material.get_shader_parameter("draw_clouds") == (quality != "low" or id != "drag-strip")
					and view.sun_light.shadow_enabled == (quality != "low") and view.grid_probe.visible == (quality == "cinematic"))
			if quality == "low" and id in ["apex-park","port-aurora"]:
				var dry := view.road_low_finish as StandardMaterial3D
				var gltf := view.road_source as StandardMaterial3D
				valid = (valid and dry != null and gltf != null and dry != gltf
					and dry.albedo_texture == gltf.albedo_texture and dry.albedo_color == gltf.albedo_color
					and dry.roughness >= .90 and dry.metallic == 0.0
					and dry.specular_mode == BaseMaterial3D.SPECULAR_DISABLED)
			elif quality == "low" and id == "drag-strip":
				valid = valid and view.road_low_finish == view.road_source
			if not valid:
				failures += 1
				push_error("Race graphics preset %s on %s" % [quality, id])
		view.free()
	print("GRAPHICS_QUALITY_TEST ",checks," checks, ",failures," failures")
	quit(failures)
