extends SceneTree
## Real exported Aurora -> production RaceView -> live instruments/mirrors.
const RaceView=preload("res://scripts/presentation/race_view.gd")
const Benchmark=preload("res://tests/vehicle_race_benchmark.gd")
class CabinApp extends Benchmark.BenchmarkApp:
	func paint_color(_id: String) -> Color:return Color("67a8e8")
var failures := 0
var checks := 0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var assets := ""
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):assets=arg.trim_prefix("--assets-dir=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	var retained_scene: PackedScene
	if not assets.is_empty():
		var document:=GLTFDocument.new()
		var state:=GLTFState.new()
		check(document.append_from_file(assets+"/aurora-player.glb",state)==OK,"The actual staged player GLB imports")
		var source: Node3D=document.generate_scene(state)
		retained_scene=PackedScene.new()
		check(retained_scene.pack(source)==OK,"The imported source is a real native scene")
		source.free()
		retained_scene.take_over_path("res://assets/cars/aurora-player.glb")
	root.size=Vector2i(1600,1000)
	root.unfocusable=true
	var app=CabinApp.new()
	app.settings.camera="cockpit"
	app.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	app.career=load("res://scripts/domain/native_career.gd").new(app.catalog,app.catalog.default_profile.duplicate(true))
	root.add_child(app)
	app.canvas=Control.new()
	app.canvas.size=Vector2(1920,1080)
	app.canvas.theme=preload("res://scripts/presentation/ui.gd").theme()
	app.add_child(app.canvas)
	var view=RaceView.new()
	root.add_child(view)
	view.start(app,app.car("aurora"),app.catalog.tracks[0],{"opponents":0,"mode":"practice","laps":100,"seed":42,"camera":"cockpit","skip_countdown":true})
	view.set_process(false)
	var rig=view.get("cockpit_presentation")
	check(is_instance_valid(rig),"Production race binds the actual tagged player cabin")
	if not is_instance_valid(rig):quit(failures);return
	for role in ["pedal_throttle","pedal_brake","pedal_clutch","shifter","handbrake","cluster_screen","mirror_center","mirror_left","mirror_right","window_left","window_right","wiper_left","wiper_right"]:
		check(rig.roles.has(role),"Actual player export retains the working source control: "+role)
	check(rig.roles.cluster_screen.face!=null,"Live display is an isolated actual exported texture surface")
	for entry in rig.mirrors:check(rig.roles[entry.role].face!=null,"Actual mirror retains its correctly mapped face: "+entry.role)
	view.touch_input.throttle=1.0
	for frame in 300:view._process(1.0/60.0)
	check(view.sim.player.speed_kmh>20,"Real race simulation accelerates the actual player car")
	check(absf(float(rig.dashboard.readings.speed)-view.sim.player.speed_kmh)<8,"Dash follows real changing vehicle speed")
	check(rig.dashboard.readings.rpm>1000,"The live source cluster receives engine RPM")
	var baseline: Transform3D=rig.roles.pedal_throttle.base
	check(not rig.roles.pedal_throttle.node.transform.is_equal_approx(baseline),"Exported accelerator mesh actually moves")
	rig.activate("lights_switch")
	rig.activate("lamp_switch")
	rig.activate("wipers_switch")
	rig.activate("window_switch_left")
	for frame in 100:view._update_visuals(1.0/60.0)
	check(rig.roles.window_left.node.position.y<rig.roles.window_left.base.origin.y-.2,"Actual fitted door pane lowers")
	check(rig.headlights.all(func(light):return light.visible),"Actual car headlights turn on")
	var facing: Basis=view.camera.global_basis
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_RIGHT
	press.pressed=true
	view._unhandled_input(press)
	var drag:=InputEventMouseMotion.new()
	drag.relative=Vector2(70,40)
	view._unhandled_input(drag)
	view._update_visuals(.1)
	check(not view.camera.global_basis.is_equal_approx(facing),"Driver can look down at the fitted console and door controls with right-mouse drag")
	press.pressed=false
	view._input(press)
	for frame in 90:view._update_visuals(1.0/60.0)
	check(view.camera.global_basis.is_equal_approx(facing),"Releasing cabin look restores the ordinary driving view")
	view.camera.look_at(rig.roles.hazard_switch.node.global_position)
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=view.camera.unproject_position(rig.roles.hazard_switch.node.global_position)
	view._unhandled_input(click)
	check(rig.switches.hazards,"A real projected click on the exported hazard rocker operates that control")
	view._update_visuals(0.0)
	if DisplayServer.get_name()!="headless":
		for frame in 16:
			view._update_visuals(1.0/60.0)
			await RenderingServer.frame_post_draw
		var image: Image=rig.dashboard_view.get_texture().get_image()
		check(image!=null and image.get_size()==Vector2i(512,256),"Real GPU produces the live instrument texture")
		var bright := 0
		for y in range(16,240,8):
			for x in range(16,496,8):
				var color: Color=image.get_pixel(x,y)
				if color.r+color.g+color.b>.6:bright+=1
		check(bright>15,"Instrument render contains actual readable graphics")
		if not output.is_empty():
			DirAccess.make_dir_recursive_absolute(output)
			image.save_png(output+"/live-instruments.png")
			root.get_texture().get_image().save_png(output+"/native-cockpit.png")
			for mirror in rig.mirrors:mirror.viewport.get_texture().get_image().save_png(output+"/"+mirror.role+".png")
		# Restore the pane before the final whole-cabin capture.
		rig.activate("window_switch_left")
		for frame in 90:
			view._update_visuals(1.0/60.0)
			await process_frame
		view.camera.position=view.wheel_nodes[0].model.global_transform*Vector3(0,1.15,-1.05)
		view.camera.look_at(view.wheel_nodes[0].model.global_transform*Vector3(0,.52,.60))
		view.hud.visible=false
		await RenderingServer.frame_post_draw
		if not output.is_empty():root.get_texture().get_image().save_png(output+"/native-cabin-reference.png")
	view.camera_mode="chase"
	view._update_visuals(.1)
	check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"Real camera change stops every cabin render pass")
	view.camera_mode="cockpit"
	view.sim.state="racing"
	view.pause_panel=Control.new()
	view.overlay.add_child(view.pause_panel)
	view._update_visuals(.1)
	check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"Local pause stops every cabin pass while an online client's simulation remains racing")
	view.pause_panel.queue_free()
	view.pause_panel=null
	view._update_visuals(.1)
	check(rig.dashboard_view.render_target_update_mode==SubViewport.UPDATE_ONCE,"Closing local pause restores the running cockpit instruments")
	print("COCKPIT_IMPORT_TEST ",checks," checks, ",failures," failures")
	quit(failures)
