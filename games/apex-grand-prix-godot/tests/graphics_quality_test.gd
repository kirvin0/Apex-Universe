extends SceneTree
const RenderProfile=preload("res://scripts/presentation/render_profile.gd")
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
	if root.msaa_3d!=(Viewport.MSAA_4X if RenderProfile.forward() else Viewport.MSAA_8X):
		failures+=1
		push_error("Cinematic AA must match the renderer budget")
	world.apply_quality("cinematic","8")
	checks+=1
	if root.msaa_3d!=Viewport.MSAA_8X or root.use_taa or not is_equal_approx(root.scaling_3d_scale,1.):
		failures+=1
		push_error("Cinematic retains its native explicit 8xAA mode")
	world.free()
	for id in ["apex-park", "drag-strip", "port-aurora", "sierra-alta"]:
		var original_scaling_mode := root.scaling_3d_mode
		var original_scaling_scale := root.scaling_3d_scale
		var original_msaa := root.msaa_3d
		var view = preload("res://scripts/presentation/race_view.gd").new()
		root.add_child(view)
		view.set_process(false)
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
		view.sim = {"track": NativeTrack.new(raw), "player":{"surface":{"lateral":-2.6}}}
		view.app = {"settings": {"quality": "low"}}
		view._build_world({"id": id})
		var expected_banks := 3 if id=="apex-park" else 2 if id=="drag-strip" else 0
		var banks: int = view.spectator_motion.banks.size() if view.spectator_motion else 0
		checks += 1
		if banks!=expected_banks:
			failures += 1
			push_error("Unexpected number of spectator banks at "+id)
		checks += 1
		checks+=1
		var aligned:bool=view.reflection_eyes.size()==view.REFLECTION_CELLS
		for i in view.reflection_eyes.size():
			var w=view.sim.track.at(view.reflection_origin+view.reflection_spacing*i)
			aligned=aligned and view.reflection_eyes[i].is_equal_approx(Vector3(w.x,w.y+1.12,w.z))
		if not aligned:
			failures+=1
			push_error("Bodywork must use the 16 authored sector viewpoints for "+id)
		var wrapping: bool = view._reflection_step(view.reflection_origin) == 0
		if id == "drag-strip":
			wrapping = wrapping and view._reflection_step(0.0)==0 and view._reflection_step(525.0)==15*64
		else:
			wrapping = (wrapping and view._reflection_step(view.reflection_origin+view.sim.track.length)==0
				and view._reflection_step(view.reflection_origin+view.sim.track.length*.5)==8*64 and view._reflection_step(view.reflection_origin-3.0)==16*64-1)
		if not wrapping or view.road_finish.get_shader_parameter("road_grain") == null:
			failures += 1
			push_error("Venue reflections must follow the actual lap or straight and road texture on " + id)
		if id == "sierra-alta":
			checks += 1
			var alpine_sky := view.race_sky.sky_material as ShaderMaterial
			var cloud_mask := alpine_sky.get_shader_parameter("cloud_map") as Texture2D
			var visible_sky := alpine_sky.get_shader_parameter("visible_sky") as Texture2D
			var aligned_sun: Vector3 = alpine_sky.get_shader_parameter("sun_direction")
			if (cloud_mask == null or cloud_mask.resource_path != "res://assets/tracks/sierra-alta-cloud-mask.png"
				or cloud_mask.get_size() != Vector2(1024, 512) or alpine_sky.get_shader_parameter("use_baked")
				or visible_sky != null or not aligned_sun.is_equal_approx(view.sun_light.basis.z.normalized())):
				failures += 1
				push_error("Alpine sky uses the tiled cloud mask, a procedural gradient and the real sun direction")
		elif id == "port-aurora":
			checks += 1
			var port_sky := view.race_sky.sky_material as ShaderMaterial
			var port_visible_sky := port_sky.get_shader_parameter("visible_sky") as Texture2D
			var port_clouds := port_sky.get_shader_parameter("cloud_map") as Texture2D
			var aligned_sun: Vector3 = port_sky.get_shader_parameter("sun_direction")
			if (port_visible_sky != null or port_sky.get_shader_parameter("use_baked")
				or port_clouds == null or port_clouds.resource_path != "res://assets/tracks/apex-park-cloud-noise.png"
				or not aligned_sun.is_equal_approx(view.sun_light.basis.z.normalized())):
				failures += 1
				push_error("Port Aurora uses its procedural maritime sky and real sun direction")
		elif id != "drag-strip":
			checks += 1
			var panorama := (view.race_sky.sky_material as ShaderMaterial).get_shader_parameter("visible_sky") as Texture2D
			if panorama == null or not valid_solar_panorama(panorama, view.sun_light.basis.z):
				failures += 1
				push_error("HDR sky needs mipmaps, a continuous seam and light-aligned sun on %s" % id)
		if id!="drag-strip":
			checks+=1
			var baked:=view.find_child("racing-line-rubber-deposits",true,false) as Node3D
			if baked==null or baked.is_visible_in_tree():
				failures+=1
				push_error("Live tyre marks must replace the visible baked pair on "+id)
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
				var horizon: Node = view.get_node_or_null("ScenicHorizon")
				var is_sierra: bool = id == "sierra-alta"
				var expected_cloud := "res://assets/tracks/sierra-alta-cloud-mask.png" if is_sierra else "res://assets/tracks/apex-park-cloud-noise.png"
				var correct_sky := clouds != null and clouds.resource_path == expected_cloud
				if is_drag:
					correct_sky = correct_sky and not sky.get_shader_parameter("use_baked") and scene_sky == null
				elif id == "port-aurora":
					correct_sky = (correct_sky and not sky.get_shader_parameter("use_baked") and scene_sky == null)
				elif is_sierra:
					correct_sky = (correct_sky and not sky.get_shader_parameter("use_baked")
						and scene_sky == null and clouds.get_size() == Vector2(1024, 512))
				else:
					correct_sky = (correct_sky and sky.get_shader_parameter("use_baked") and scene_sky != null
						and scene_sky.resource_path == "res://assets/tracks/%s-photographic-sky.hdr" % id
						and scene_sky.get_size() == Vector2(3072, 1536))
				if is_drag:
					correct_sky = (correct_sky and horizon == null
						and sky.get_shader_parameter("port_evening") and sky.get_shader_parameter("alpine_atlas") != null
						and view.find_child("SandstoneRange",true,false) != null)
				elif horizon != null:
					var mountains := horizon.find_children("*", "MeshInstance3D", true, false)
					var layers := PackedStringArray()
					for mesh in mountains:
						layers.append(mesh.name)
					layers.sort()
					var expected := PackedStringArray(["FarLandscape", "NearLandscape"])
					if id == "apex-park":
						expected = PackedStringArray(["DistantConiferBelt", "FarMountainMassifs", "ForestFoothills", "NearLandscape"])
					elif id == "port-aurora":
						expected.insert(0,"AcrossEstuaryTown")
					correct_sky = correct_sky and layers == expected
					for backdrop: MeshInstance3D in mountains:
						correct_sky = (correct_sky and backdrop.layers == 1
							and backdrop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							and (is_sierra and backdrop.material_override is ShaderMaterial
								and backdrop.material_override.shader == preload("res://scripts/presentation/sierra_alta_distant_mountain.gdshader")
								or (id == "port-aurora" and backdrop.name == "AcrossEstuaryTown" and backdrop.material_override is ShaderMaterial
									and backdrop.material_override.shader == preload("res://scripts/presentation/port_aurora_skyline.gdshader"))
								or (id == "port-aurora" and backdrop.name != "AcrossEstuaryTown"
									and backdrop.material_override is StandardMaterial3D and backdrop.material_override.vertex_color_use_as_albedo)
								or (id == "apex-park" and backdrop.material_override is ShaderMaterial
									and (backdrop.name == "NearLandscape"
										or backdrop.material_override.shader == preload("res://scripts/presentation/apex_park_distant_terrain.gdshader"))))
							and backdrop.mesh.get_surface_count() == 1
							and not backdrop.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR].is_empty())
				else:
					correct_sky = false
				var road_shader: Shader = {
					"drag-strip": preload("res://scripts/presentation/drag_launch_pad.gdshader"),
					"sierra-alta": preload("res://scripts/presentation/sierra_alta_alpine_pavement.gdshader"),
					"port-aurora": preload("res://scripts/presentation/port_aurora_harbor_pavement.gdshader"),
					"apex-park": preload("res://scripts/presentation/apex_park_pavement.gdshader")
				}[id]
				var imported: bool = quality == "low" and id in ["apex-park","port-aurora"]
				var pavement_ok: bool = view.road_finish.shader == road_shader
				if is_drag:
					pavement_ok = (pavement_ok and view.road_finish.get_shader_parameter("road_grain") != null
						and is_equal_approx(view.road_finish.get_shader_parameter("launch_station"),view.sim.track.drag_start_s))
				else:
					pavement_ok = pavement_ok and view.road_finish.get_shader_parameter("matte_track_finish") == (id in ["port-aurora", "sierra-alta"])
					if id == "apex-park": pavement_ok = pavement_ok and view.road_finish.get_shader_parameter("dry_park_finish")
				valid = (view.road_mesh.get_active_material(0) == (view.road_low_finish if imported else view.road_finish)
					and view.road_finish.get_shader_parameter("use_bump") == detailed and pavement_ok
					and sky_cubemap != null and sky_cubemap.resource_path == "res://assets/reflections/%s.jpg" % id
					and view.sector_atlas != null and view.sector_atlas.get_size() == Vector2(4096, 2048)
					and correct_sky
					and view.race_sky.sky_material.get_shader_parameter("draw_clouds") == (quality != "low" and (is_drag or is_sierra or id == "port-aurora"))
					and view.sun_light.shadow_enabled == (quality != "low") and view.grid_probe.visible == (quality == "cinematic" and not RenderProfile.forward()))
				if is_sierra and quality == "low":
					valid = (valid and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
						and is_equal_approx(root.scaling_3d_scale,.82) and root.msaa_3d == Viewport.MSAA_DISABLED)
			if quality == "cinematic":
				valid = valid and view.sun_light.directional_shadow_split_1 < view.sun_light.directional_shadow_split_2 and view.sun_light.directional_shadow_split_2 < view.sun_light.directional_shadow_split_3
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
		if id == "sierra-alta":
			for sample in 55 * 4: view.frame_budget.tick(1.0/55.0,true)
			checks += 1
			view._apply_sierra_frame_budget("low")
			if view.frame_budget.level == 0 or root.scaling_3d_scale >= .819:
				failures += 1
				push_error("Sierra Alta low preset adapts scenery and render scale during a sustained frame-time drop")
		if id in ["sierra-alta","port-aurora"]:
			var under_load:=root.scaling_3d_scale
			view._apply_race_quality()
			checks+=1
			if not is_equal_approx(root.scaling_3d_scale,under_load):
				failures+=1
				push_error("Restart must not compound track scaling on "+id)
			if RenderProfile.forward() and DisplayServer.get_name()!="headless":
				RenderProfile.surface(root,"high","fsr2")
				view.refresh_viewport_baseline()
				view.app.settings.quality="high"
				view._apply_race_quality()
				checks+=1
				if root.scaling_3d_mode!=Viewport.SCALING_3D_MODE_FSR2 or not is_equal_approx(root.scaling_3d_scale,.75) or root.use_taa or root.msaa_3d!=Viewport.MSAA_DISABLED:
					failures+=1
					push_error("Exclusive FSR 2 surface on "+id)
				RenderProfile.surface(root,"cinematic","8")
				view.refresh_viewport_baseline()
		# A quality change queues both Sky radiance maps for the next draw.
		# Let the renderer consume it while this track still owns its Sky.
		if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
		view.free()
		if id == "sierra-alta":
			checks += 1
			if root.scaling_3d_mode != original_scaling_mode or not is_equal_approx(root.scaling_3d_scale,original_scaling_scale) or root.msaa_3d != original_msaa:
				failures += 1
				push_error("Sierra Alta restores the user's viewport rendering settings when leaving the race")
	print("GRAPHICS_QUALITY_TEST ",checks," checks, ",failures," failures")
	quit(failures)


func valid_solar_panorama(texture: Texture2D, sun: Vector3) -> bool:
	var panorama := texture.get_image()
	if panorama == null or not panorama.has_mipmaps():
		return false
	var w := panorama.get_width()
	var h := panorama.get_height()
	var sun_u := atan2(sun.x, sun.z) / TAU + 0.5
	var sun_v := 0.5 - asin(sun.y) / PI
	var brightness := 0.0
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var pixel := panorama.get_pixel(posmod(int(w * sun_u) + dx, w), int(h * sun_v) + dy)
			brightness = maxf(brightness, pixel.get_luminance())
	if brightness < 2.0:
		return false
	var seam_error := 0.0
	for y in range(8, h / 2, 8):
		var difference := panorama.get_pixel(0, y) - panorama.get_pixel(w - 1, y)
		seam_error += absf(difference.r) + absf(difference.g) + absf(difference.b)
	return seam_error / float(h / 16) < 0.07
