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
	var clear_grid_position: Vector3=view.sim.player.pos
	var clear_grid_yaw: float=view.sim.player.yaw
	var rig=view.get("cockpit_presentation")
	check(is_instance_valid(rig),"Production race binds the actual tagged player cabin")
	if not is_instance_valid(rig):quit(failures);return
	for role in ["pedal_throttle","pedal_brake","pedal_clutch","shifter","handbrake","cluster_screen","mirror_center","mirror_left","mirror_right","window_left","window_right","wiper_left","wiper_right"]:
		check(rig.roles.has(role),"Actual player export retains the working source control: "+role)
	check(rig.roles.cluster_screen.face!=null,"Live display is an isolated actual exported texture surface")
	for entry in rig.mirrors:check(rig.roles[entry.role].face!=null,"Actual mirror retains its correctly mapped face: "+entry.role)
	var binding: Dictionary=view.wheel_nodes[view.player_index]
	check(not binding.tail_lights.is_empty() and not binding.shell_paints.is_empty(),"Race binds separate paint and brake materials")
	view.sim.player.brake_pressure=.85
	view._update_visuals(0.0)
	check(binding.tail_lights.all(func(lamp):return is_equal_approx(lamp.emission_energy_multiplier,2.73)),"Brake emitters brighten under pressure")
	view.sim.player.brake_pressure=0.0
	view._update_visuals(0.0)
	check(binding.tail_lights.all(func(lamp):return is_equal_approx(lamp.emission_energy_multiplier,.42)),"Brake emitters return to running intensity")
	for pane in rig.window_surfaces:
		check(pane.material.get_shader_parameter("sector_position")==binding.shell_paints[0].get_shader_parameter("sector_position"),"Moving windows stay in the same sector as the body")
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
	app.settings.cabin_keys=rig.Keys.defaults()
	app.settings.cabin_keys.hazard_switch=KEY_M
	var shortcut:=InputEventKey.new()
	shortcut.pressed=true
	shortcut.keycode=KEY_J
	shortcut.physical_keycode=KEY_J
	view._unhandled_key_input(shortcut)
	check(rig.switches.hazards,"Default key is disabled after rebinding")
	shortcut.keycode=KEY_Q
	shortcut.physical_keycode=KEY_M
	view._unhandled_key_input(shortcut)
	check(not rig.switches.hazards,"Driver uses remapped physical key during a race")
	view.pause_panel=Control.new()
	view._unhandled_key_input(shortcut)
	check(not rig.switches.hazards,"Pause suppresses the cabin binding")
	view.pause_panel.free()
	view.pause_panel=null
	view._unhandled_key_input(shortcut)
	check(rig.switches.hazards,"Binding works again after resume")
	var panel=view.sim.player.driver_panel
	check(panel!=null and rig.panel==panel,"The rendered cockpit controls this race vehicle")
	shortcut.physical_keycode=KEY_G
	view._unhandled_key_input(shortcut)
	for i in 30:view._update_visuals(1.0/60)
	check(view.glance_weight>.95,"Hold to see the wheel and console")
	var press_key:=InputEventMouseButton.new()
	press_key.pressed=true
	press_key.button_index=MOUSE_BUTTON_LEFT
	press_key.position=view.camera.unproject_position(rig.roles.pit_switch.node.global_position)
	view._unhandled_input(press_key)
	check(panel.limited,"Projected PIT button on wheel engages live torque limiter")
	shortcut.pressed=false
	view._input(shortcut)
	for i in 50:view._update_visuals(1.0/60)
	check(view.glance_weight==0 and rig.pit_badge.visible,"Release restores sightline, limiter visible on cluster")
	shortcut.pressed=true
	app.settings.cabin_keys["fan_dial+"]=KEY_X
	var bias:float=panel.values.brakeBias
	shortcut.physical_keycode=KEY_X
	view._unhandled_key_input(shortcut)
	view.sim.player.step(.016,{"brake":.5})
	check(is_equal_approx(view.sim.player.tyre_context.brakeBias,(bias+1)*.01),"Remapped dial changes actual axle forces")
	shortcut.physical_keycode=KEY_0
	view._unhandled_key_input(shortcut)
	check(not panel.limited and panel.values==panel.base,"Wheel reset restores original setup")
	view._update_visuals(0.0)
	if DisplayServer.get_name()!="headless":
		# Straight throttle on the curved circuit can put the car into the pit
		# wall. Review exterior mirrors on the clear starting grid, not through
		# an occluding track barrier after those driving assertions.
		view.sim.player.pos=clear_grid_position
		view.sim.player.yaw=clear_grid_yaw
		view._update_visuals(0.0)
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
		view._update_visuals(0.0)
		for mirror in rig.mirrors:
			var mirror_face: MeshInstance3D=rig.roles[mirror.role].face
			var mirror_center: Vector3=mirror_face.global_transform*mirror_face.mesh.get_aabb().get_center()
			view.camera.look_at(mirror_center)
			view.camera.force_update_transform()
			for frame in 16:
				rig.tick(view.sim.player,1.0/60.0,true)
				await process_frame
				await RenderingServer.frame_post_draw
			check(view.camera.unproject_position(mirror_center).distance_to(Vector2(960,540))<2.0,"Mirror review actually aims the driver camera at the physical glass: "+mirror.role)
			var original_material: Material=mirror_face.material_override
			var witness:=StandardMaterial3D.new();witness.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;witness.albedo_color=Color.MAGENTA
			mirror_face.material_override=witness
			for frame in 3:await RenderingServer.frame_post_draw
			var witness_image:=root.get_texture().get_image()
			var witness_pixel:=witness_image.get_pixel(witness_image.get_width()/2,witness_image.get_height()/2)
			check(witness_pixel.r>.5 and witness_pixel.b>.4 and witness_pixel.g<.4,"Physical mirror face is actually visible from the driver through glazing: "+mirror.role)
			mirror_face.material_override=original_material
			for frame in 3:await RenderingServer.frame_post_draw
			var reflection: Image=mirror.viewport.get_texture().get_image()
			var brightest:=0.0
			for y in range(0,reflection.get_height(),4):
				for x in range(0,reflection.get_width(),4):
					var pixel:=reflection.get_pixel(x,y);brightest=maxf(brightest,pixel.r+pixel.g+pixel.b)
			check(brightest>.05,"Looking at "+mirror.role+" renders an actual scene instead of an uninitialised black texture")
			if not output.is_empty():
				reflection.save_png(output+"/view-"+mirror.role+".png")
				root.get_texture().get_image().save_png(output+"/aim-"+mirror.role+".png")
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
	view.native_audio.stop_all()
	view.queue_free()
	app.queue_free()
	await process_frame
	await process_frame
	print("COCKPIT_IMPORT_TEST ",checks," checks, ",failures," failures")
	quit(failures)
