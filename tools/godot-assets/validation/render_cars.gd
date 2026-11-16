extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(1)
		return
	var directory := args[0]
	var output := args[1]
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(directory.get_base_dir().path_join("manifest.json")))
	var eyes := {}
	for entry in manifest.cars:
		eyes[entry.id] = entry.eye
	DirAccess.make_dir_recursive_absolute(output)
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("17191c")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("aebbd0")
	environment.environment.ambient_light_energy = 0.8
	world.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -38, 0)
	key.light_energy = 2.1
	key.shadow_enabled = true
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 145, 0)
	fill.light_energy = 0.65
	fill.light_color = Color("b9d5ff")
	world.add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(30, 30)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("23262b")
	floor_material.roughness = 0.6
	floor_mesh.material_override = floor_material
	floor_mesh.position.y = -0.025
	world.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.current = true
	camera.near = 0.035
	world.add_child(camera)
	for id in ["aurora", "veloce", "nord", "tempest", "pinnacle", "kerbside", "cinder", "volt", "stratos", "apex-gt"]:
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(directory.path_join(id + "-player.glb"), state) != OK:
			quit(2)
			return
		var model := document.generate_scene(state)
		world.add_child(model)
		for node in model.find_children("*", "Node3D", true, false):
			var extras: Dictionary = node.get_meta("extras", {})
			node.visible = extras.get("source_visible", true)
		camera.fov = 37
		camera.position = Vector3(4.3, 2.35, 5.7)
		camera.look_at(Vector3(0, 0.65, 0))
		for frame in range(6):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(id + ".png"))
		var eye: Dictionary = eyes[id]
		for node in model.find_children("*", "Node3D", true, false):
			var name_value:=String(node.name).to_lower()
			if "driver" in name_value and not "wind" in name_value and not "mirror" in name_value and not "door" in name_value:
				node.visible=false
		camera.fov = 75
		camera.position = Vector3(eye.x, eye.y, eye.z)
		camera.look_at(camera.position + Vector3(0, -0.03, 2))
		for frame in range(4):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(id + "-cockpit.png"))
		world.remove_child(model)
		model.free()
	print("APEX_CAR_PREVIEWS 20 native images rendered")
	quit(0)
