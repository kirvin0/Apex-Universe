extends Node3D
## Review the actual player asset and production rig; never reads/writes a profile.
## Keys1/2/3: rest / full left+jounce / full right+rebound. C: body cutaway.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
var world
var binding: Dictionary
var label: Label
var cutaway := true
var current_pose := 0
const POSES=[
	{"name":"REST","steer":0.0,"body_drop":0.0},
	{"name":"LEFT / JOUNCE LIMIT","steer":-49.0,"body_drop":0.2},
	{"name":"RIGHT / REBOUND LIMIT","steer":49.0,"body_drop":-0.2}]

func _ready() -> void:
	get_window().size=Vector2i(1280,800)
	get_window().unfocusable=true
	world=preload("res://scripts/presentation/garage_world.gd").new()
	add_child(world)
	world.show_car("aurora")
	world.set_process(false)
	world.apply_quality("high")
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars.filter(func(car):return car.id=="aurora")[0]
	binding=Geometry.bind(world.current_model,spec)
	world.camera.position=Vector3(2.7,1.55,3.4)
	world.camera.look_at(Vector3(0,.4,.85))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	label=Label.new()
	label.position=Vector2(24,20)
	label.add_theme_font_size_override("font_size",20)
	canvas.add_child(label)
	set_cutaway()
	set_pose(0)
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): output=arg.trim_prefix("--capture=")
	if not output.is_empty(): capture_poses(output)

func set_cutaway() -> void:
	for name in ["Shell","Glass","Cockpit","Engine","Gearbox","Upgrade hardware"]:
		var group=world.current_model.find_child(name,true,false)
		if group: group.visible=not cutaway and name!="Upgrade hardware"

func set_pose(index: int) -> void:
	current_pose=index
	var pose: Dictionary=POSES[index]
	Geometry.apply(binding,{"steer":deg_to_rad(pose.steer),"body_drop":pose.body_drop,"forward_speed":0.0,"pitch":0.0,"roll":0.0},0.0)
	var travel: float=binding.corners.fl.travel
	label.text="AURORA / NATIVE RIG REVIEW\n%s / front travel %+.1f mm\n1: rest   2: left + compression   3: right + extension   C: body\nExisting driving forces; geometric pose review"%[pose.name,travel*1000.0]

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_1: set_pose(0)
		KEY_2: set_pose(1)
		KEY_3: set_pose(2)
		KEY_C:
			cutaway=not cutaway
			set_cutaway()

func capture_poses(output: String) -> void:
	DirAccess.make_dir_recursive_absolute(output)
	var reports: Array=[]
	for index in POSES.size():
		set_pose(index)
		for frame in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := output+"/pose-%d.png"%index
		var result := get_viewport().get_texture().get_image().save_png(path)
		var residual: float=binding.max_constraint_residual
		if result!=OK or residual>.0005:
			push_error("Native pose capture or rigid-link closure failed")
			get_tree().quit(1)
			return
		reports.append({"pose":POSES[index].name,"file":path,"front_travel_m":binding.corners.fl.travel,"max_rigid_endpoint_residual_m":residual})
	print("VEHICLE_POSE_REVIEW ",JSON.stringify(reports))
	get_tree().quit(0)
