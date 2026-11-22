extends SceneTree
## Serial studio captures of the exact in-game player models.
## Render with --rendering-method forward_plus to capture the studio reflections.
## Pass car IDs after -- to update a subset, or --studio-dir=<absolute path> for full-size copies.

const Showroom = preload("res://scripts/presentation/garage_world.gd")
const THUMBNAIL_SIZE := Vector2i(770, 406)
const STUDIO_SIZE := Vector2i(1680, 1050)
const CAMERA_OFFSET := Vector3(4.8, 2.25, 6.2)
const FLOOR_SHADER := """
shader_type spatial;

varying vec2 floor_point;

void vertex() {
	floor_point = VERTEX.xz;
}

void fragment() {
	vec2 along_camera = vec2(
		dot(floor_point, vec2(0.791, -0.612)),
		dot(floor_point, vec2(0.612, 0.791))
	);
	vec2 pool_position = (along_camera - vec2(0.0, 1.9)) / vec2(5.4, 6.0);
	float pool = exp(-dot(pool_position, pool_position));
	float bounce = smoothstep(-8.0, 2.0, along_camera.y);
	ALBEDO = mix(vec3(0.025, 0.033, 0.043), vec3(0.27, 0.28, 0.30), pool);
	EMISSION = vec3(0.012, 0.015, 0.019) + vec3(0.12, 0.13, 0.15) * pool * bounce;
	ROUGHNESS = 0.66;
	SPECULAR = 0.25;
}
"""

func _initialize() -> void:
	call_deferred("render")

func render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Studio capture requires a graphics renderer.")
		quit(ERR_UNAVAILABLE)
		return

	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	if not catalog is Dictionary or catalog.get("cars", []).is_empty():
		push_error("Cannot read the car catalog.")
		quit(ERR_FILE_CORRUPT)
		return

	var ids: Array = catalog.cars.map(func(entry): return entry.id)
	var requested := PackedStringArray()
	var studio_directory := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--studio-dir="):
			studio_directory = argument.trim_prefix("--studio-dir=")
			if not studio_directory.is_absolute_path():
				push_error("--studio-dir requires an absolute output directory.")
				quit(ERR_INVALID_PARAMETER)
				return
		elif argument in ids:
			requested.append(argument)
		else:
			push_error("Unknown catalog car: " + argument)
			quit(ERR_INVALID_PARAMETER)
			return
	if not requested.is_empty():
		ids = ids.filter(func(id): return id in requested)

	var captures_full_size := not studio_directory.is_empty()
	if captures_full_size:
		var directory_status := DirAccess.make_dir_recursive_absolute(studio_directory)
		if directory_status != OK:
			push_error("Cannot create the studio output directory.")
			quit(directory_status)
			return

	root.size = THUMBNAIL_SIZE
	root.unfocusable = true
	Engine.max_fps = 60
	var viewport := SubViewport.new()
	viewport.size = STUDIO_SIZE if captures_full_size else THUMBNAIL_SIZE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Showroom.new()
	viewport.add_child(world)
	_prepare_studio(world)

	var reports: Array = []
	for id in ids:
		world.show_car(id)
		if not is_instance_valid(world.current_model):
			push_error("Cannot load the in-game model for " + id)
			quit(ERR_CANT_OPEN)
			return
		_frame_car(world, id)
		for frame in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var capture := viewport.get_texture().get_image()
		var thumbnail := capture
		if captures_full_size:
			var studio_status := capture.save_png(studio_directory.path_join(id + ".png"))
			if studio_status != OK:
				push_error("Cannot save full-size studio capture for " + id)
				quit(studio_status)
				return
			var crop_height := roundi(float(capture.get_width()) * THUMBNAIL_SIZE.y / THUMBNAIL_SIZE.x)
			var top := floori((capture.get_height() - crop_height) * 0.5)
			thumbnail = capture.get_region(Rect2i(0, top, capture.get_width(), crop_height))
			thumbnail.resize(THUMBNAIL_SIZE.x, THUMBNAIL_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var status := thumbnail.save_png("res://assets/thumbnails/%s.png" % id)
		if status != OK:
			push_error("Cannot save catalog thumbnail for " + id)
			quit(status)
			return
		reports.append({
			"car": id,
			"width": thumbnail.get_width(),
			"height": thumbnail.get_height(),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		})
	print("NATIVE_THUMBNAILS ", JSON.stringify(reports))
	viewport.free()
	await RenderingServer.frame_post_draw
	quit()

func _prepare_studio(world: Showroom) -> void:
	world.reflection_enabled = false
	var floor_shader := Shader.new()
	floor_shader.code = FLOOR_SHADER
	var floor_material := ShaderMaterial.new()
	floor_material.shader = floor_shader
	for node in world.garage_root.get_children():
		if node is MeshInstance3D:
			match node.name:
				&"ShowroomFloor":
					(node.mesh as PlaneMesh).size = Vector2(150.0, 150.0)
					node.material_override = floor_material
				&"ShowroomContactOcclusion":
					pass
				_:
					# Layer 3 softboxes illuminate the reflection probe and stay outside the camera mask.
					node.visible = node.get_layer_mask_value(3)

	world.garage_environment.background_color = Color("171e27")
	world.garage_environment.ambient_light_color = Color("d9e2ed")
	world.garage_environment.tonemap_exposure = 1.08
	world.key_light.position = Vector3(4.0, 6.0, 0.8)
	world.key_light.light_color = Color("faf2e8")
	world.key_light.light_energy = 4.0
	world.key_light.look_at(Vector3(0, 0.6, 0))

	var front_fill := OmniLight3D.new()
	front_fill.position = Vector3(5.6, 3.4, 4.8)
	front_fill.light_color = Color("eff3fa")
	front_fill.light_energy = 1.8
	front_fill.light_specular = 0.22
	front_fill.omni_range = 15.0
	world.garage_root.add_child(front_fill)

func _frame_car(world: Showroom, id: String) -> void:
	var manifest_bounds: Dictionary = world.car_manifest.get(id, {}).get("bounds", {})
	var bounds := AABB(Vector3(-1.1, 0.0, -2.4), Vector3(2.2, 1.6, 4.8))
	if manifest_bounds.has("min") and manifest_bounds.has("max"):
		var low: Array = manifest_bounds.min
		var high: Array = manifest_bounds.max
		var minimum := Vector3(low[0], low[1], low[2])
		var maximum := Vector3(high[0], high[1], high[2])
		bounds = AABB(minimum, maximum - minimum)

	var camera := world.camera
	var center := bounds.get_center()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.position = center + CAMERA_OFFSET
	camera.look_at(center)
	var half_width := 0.0
	var half_height := 0.0
	for corner in 8:
		var offset := bounds.get_endpoint(corner) - center
		half_width = maxf(half_width, absf(offset.dot(camera.basis.x)))
		half_height = maxf(half_height, absf(offset.dot(camera.basis.y)))

	var catalog_aspect := float(THUMBNAIL_SIZE.x) / THUMBNAIL_SIZE.y
	camera.size = maxf(2.0 * half_width / 0.91, 2.0 * half_height * catalog_aspect / 0.85)
