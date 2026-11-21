extends SceneTree

const Showroom = preload("res://scripts/presentation/garage_world.gd")
const Assets = preload("res://assets/native_assets.gd")
const Rig = preload("res://scripts/presentation/cockpit_presentation.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		push_error("Pass the player GLB path and an output directory using a graphics renderer")
		quit(2)
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(args[0], state) != OK:
		quit(1)
		return
	var model := document.generate_scene(state) as Node3D
	var stage := Showroom.new()
	root.add_child(stage)
	stage.set_process(false)
	stage.vehicle_root.add_child(model)
	Assets.apply_source_visibility(model)
	for surface: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		surface.layers = 2
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(entry): return entry.id == "veloce")[0]
	var rig := Rig.new()
	stage.add_child(rig)
	rig.main_camera = stage.camera
	var live := rig.setup(model, spec)
	root.size = Vector2i(1280, 900)
	root.unfocusable = true
	DirAccess.make_dir_recursive_absolute(args[1])
	for shot in [
		["exterior",Vector3(3.32,1.54,4.55),Vector3(0,.61,0),37.0],
		["rear",Vector3(-3.6,1.48,-4.70),Vector3(0,.64,0),37.0],
		["interior",Vector3(0,1.095,-.70),Vector3(0,.765,.52),64.0],
		["driver",Vector3(spec.cockpit.eye.x,spec.cockpit.eye.y,spec.cockpit.eye.z),Vector3(.34,.98,2.20),78.0]]:
		var inside: bool = shot[0] in ["interior","driver"]
		for node in model.find_children("*","Node3D",true,false):
			if Rig.data(node,"native_role","") == "driver_figure": node.visible = not inside
		stage.camera.position = shot[1]
		stage.camera.look_at(shot[2])
		stage.camera.fov = shot[3]
		stage.camera.near = .035
		if live:
			rig.tick({"forward_speed":0.0,"gear":1,"rpm":0.0,"thermal":{"coolant":82,"oil":87}},.1,inside,false)
		for frame in 6: await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(args[1]+"/"+str(shot[0])+".png") != OK:
			quit(1)
			return
	rig.shutdown()
	quit()
