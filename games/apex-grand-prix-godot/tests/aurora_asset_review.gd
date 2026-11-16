extends SceneTree
const Assets = preload("res://assets/native_assets.gd")
var checks := 0
var failures := 0
func check(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	root.size = Vector2i(1920,1080)
	var directory := "D:/APEX-Art/Aurora-S1/export"
	if OS.get_cmdline_user_args().size(): directory=OS.get_cmdline_user_args()[0]
	var world = load("res://scripts/presentation/garage_world.gd").new()
	root.add_child(world)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	check(doc.append_from_file(directory+"/aurora-player.glb",state)==OK,"Detailed Aurora player GLB must load in Godot")
	if failures:quit(failures);return
	check(FileAccess.get_sha256(directory+"/aurora-player.glb")==FileAccess.get_sha256("res://assets/cars/aurora-player.glb"),"Installed game mesh must match the validated staged model")
	world.show_car("aurora")
	var model: Node3D = world.current_model
	check(model!=null,"The actual game showroom must load its updated Aurora")
	var has_legacy_expansion := false
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var material=mesh.get_active_material(surface)
			if material is BaseMaterial3D and material.grow:has_legacy_expansion=true
	check(not has_legacy_expansion,"Authored conformal livery must keep its explicit offsets instead of the legacy mesh expansion")
	for tag in ["fl","fr","rl","rr"]:
		var wheel=model.find_child("wheel_"+tag,true,false)
		var spin=model.find_child("wheel_spin_"+tag,true,false)
		check(wheel!=null and spin!=null,"Both native wheel pivots must survive: "+tag)
		if wheel:
			var expected:=Vector3(0.7725 if tag.ends_with("l") else -0.7725,0.33,1.25 if tag.begins_with("f") else -1.25)
			check(wheel.global_position.distance_to(expected)<0.0001,"Native wheel alignment: "+tag)
	check(model.find_child("cockpit_steering",true,false)!=null,"Cockpit steering animation anchor must survive")
	var samples: Array = []
	var frame_times: Array = []
	world.camera.position=Vector3(3.9,2.2,5.4)
	world.camera.look_at(Vector3(0,.73,0))
	var output := directory.get_base_dir()+"/review"
	DirAccess.make_dir_recursive_absolute(output)
	var last_frame_usec := Time.get_ticks_usec()
	for frame in range(180):
		await process_frame
		var now := Time.get_ticks_usec()
		if frame>60:
			samples.append(float(Performance.get_monitor(Performance.TIME_PROCESS))*1000)
			frame_times.append((now-last_frame_usec)/1000.0)
		last_frame_usec=now
	await RenderingServer.frame_post_draw
	var exterior := root.get_texture().get_image()
	var low := 1.0
	var high := 0.0
	for y in range(20,exterior.get_height()-20,30):
		for x in range(20,exterior.get_width()-20,30):
			var pixel := exterior.get_pixel(x,y)
			var value := (pixel.r+pixel.g+pixel.b)/3
			low=minf(low,value)
			high=maxf(high,value)
	check(high-low>0.15,"Native exterior capture must visibly contain the lit car, not a wall or blank frame")
	exterior.save_png(output+"/native-exterior.png")
	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	world.camera.position=Vector3(.35,1.15,-.32)
	world.camera.fov=74
	world.camera.look_at(Vector3(.35,1.10,2.2))
	for frame in range(25):await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"/native-cockpit.png")
	var sum := 0.0
	for value in samples:sum+=value
	var frame_sum := 0.0
	for value in frame_times:frame_sum+=value
	frame_times.sort()
	samples.sort()
	var report := {"checks":checks,"failures":failures,"draw_calls":draw_calls,"primitives":primitives,"cpu_mean_ms":sum/maxi(1,samples.size()),"cpu_p95_ms":samples[int(samples.size()*.95)],"gpu_video_memory_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}
	report.mean_fps = 1000.0/(frame_sum/maxi(1,frame_times.size()))
	report.frame_p95_ms = frame_times[int(frame_times.size()*.95)]
	world.show_car("nord")
	var legacy_expansion := false
	for mesh in world.current_model.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var material=mesh.get_active_material(surface)
			if material is BaseMaterial3D and material.grow:legacy_expansion=true
	check(legacy_expansion,"Legacy exported cars must retain their original decal offset behavior")
	report.checks=checks
	report.failures=failures
	var file:=FileAccess.open(output+"/native-report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	print("AURORA_NATIVE_REVIEW ",JSON.stringify(report))
	quit(failures)
