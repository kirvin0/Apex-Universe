extends SceneTree
## Real player scenes, profile bindings, key capture and ray picking. Run with
## a GPU as well to check for switches hidden behind trim from the driver eye.
const Keys=preload("res://scripts/presentation/cabin_bindings.gd")
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
var checks:=0
var failures:=0
var app
var witness:=StandardMaterial3D.new()

func check(ok: bool,reason: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(reason)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		# A covered test window can suppress drawing on macOS and Windows.
		RenderingServer.render_loop_enabled=false
		process_frame.connect(func(): RenderingServer.force_draw(false,1.0/60))
	call_deferred("run")

func key(code: Key,logical: Key=KEY_NONE) -> InputEventKey:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=logical if logical else code
	event.pressed=true
	return event

func send(code: Key) -> void:
	var event:=key(code)
	root.push_input(event)
	event.pressed=false
	root.push_input(event)

func test_editor() -> void:
	var panel=app.garage_cabin
	panel.view(2)
	app.world.camera.force_update_transform()
	var cursor:=InputEventMouseButton.new()
	cursor.button_index=MOUSE_BUTTON_LEFT
	cursor.pressed=true
	cursor.position=app.world.camera.unproject_position(panel.rig.roles.hazard_switch.node.global_position)
	root.push_input(cursor,true)
	check(panel.rig.switches.hazards,"Mouse reaches cabin through the actual garage menu")
	cursor.pressed=false
	root.push_input(cursor,true)
	app._cabin_keys()
	cursor.pressed=true
	root.push_input(cursor,true)
	check(panel.rig.switches.hazards,"Mouse does not pass through the key editor")
	cursor.pressed=false
	root.push_input(cursor,true)
	var editor=app.cabin_keys_editor
	editor.buttons.lights_switch.pressed.emit()
	send(KEY_W)
	check(editor.recording=="lights_switch","Cannot bind driving controls")
	send(KEY_J)
	check(editor.recording=="lights_switch","No duplicate bindings")
	send(KEY_ESCAPE)
	check(editor.recording=="" and is_instance_valid(app.popup),"Cancel only ends key capture")
	editor.buttons.lights_switch.pressed.emit()
	send(KEY_M)
	editor.buttons["fan_dial-"].pressed.emit()
	send(KEY_BACKSPACE)
	var stored=JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(Keys.bindings(stored).lights_switch==KEY_M,"Captured physical key saved to disk")
	check(Keys.bindings(stored)["fan_dial-"]==0,"Explicitly cleared key survives JSON")
	check(Keys.bindings({"cabin_keys":{"lights_switch":"bad"}})==Keys.defaults(),"Corrupt setting uses defaults")
	check(Keys.bindings({"cabin_keys":{"lights_switch":KEY_A}})==Keys.defaults(),"Invalid gameplay key rejected at load")
	var migrated=Keys.bindings({"cabin_keys":{"lights_switch":KEY_7}})
	check(migrated.lights_switch==KEY_7 and migrated.abs_switch==0 and migrated.pit_switch==KEY_9,"Older assignment survives new default buttons")
	app._close_dialog()
	send(KEY_H)
	check(not app.garage_cabin.rig.switches.lights,"Unbound old key does nothing")
	send(KEY_M)
	check(app.garage_cabin.rig.switches.lights,"New physical key works in garage")
	app._cabin_keys()
	send(KEY_M)
	check(app.garage_cabin.rig.switches.lights,"Modal prevents activation")
	app.cabin_keys_editor._reset()
	app._close_dialog()
	check(Keys.bindings(app.settings)==Keys.defaults(),"Reset restores every function")

func visible_control(node: Node3D,camera: Camera3D,pixel: Vector2) -> bool:
	var original:={}
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		original[mesh]=mesh.material_override
		mesh.material_override=witness
	for i in 2: await RenderingServer.frame_post_draw
	var image:=camera.get_viewport().get_texture().get_image()
	pixel*=Vector2(image.get_size())/camera.get_viewport().get_visible_rect().size
	var pixels:=0
	for y in range(int(pixel.y)-12,int(pixel.y)+13):
		for x in range(int(pixel.x)-12,int(pixel.x)+13):
			var color:=image.get_pixel(x,y)
			if color.r>.5 and color.b>.4 and color.g<.4: pixels+=1
	for mesh in original:mesh.material_override=original[mesh]
	return pixels>=3

func test_car(spec: Dictionary) -> void:
	var panel=app.garage_cabin
	var rig: Rig=panel.rig
	var camera: Camera3D=app.world.camera
	var model: Node3D=app.world.current_model
	var id: String=spec.id
	if id=="aurora":
		for interior in [1,2,3]:
			panel.view(interior)
			check(camera.cull_mask & 1 and camera.environment == panel.original_environment,"S1 inspection windows retain showroom")
		panel.view(0)
	check(not rig.headlight_materials.is_empty() and not rig.hazard_materials.is_empty(),id+" exterior light meshes")
	check(rig.window_surfaces.size()==2,id+" actual door glass")
	for role in Keys.CONTROLS:
		if not rig.roles.has(role):
			check(false,id+" missing "+role)
			continue
		var node: Node3D=rig.roles[role].node
		panel.view(0)
		camera.look_at(node.global_position)
		camera.force_update_transform()
		var pixel:=camera.unproject_position(node.global_position)
		check(rig.pick(camera,pixel)==role,id+" driver picks "+role)
		if role=="ignition_switch":
			var click:=InputEventMouseButton.new()
			click.pressed=true
			click.button_index=MOUSE_BUTTON_LEFT
			click.position=pixel
			check(rig.mouse_action(camera,click) and rig.preview_start>0.,id+" key clicks")
			for j in 9:rig.tick(panel.parked,.09,true)
			check(rig.preview_on and rig.powered and rig.equipment.last_key==1,id+" key reaches RUN")
			check(rig.mouse_action(camera,click) and not rig.preview_on,id+" second click stops")
			rig.tick(panel.parked,.09,true)
			check(not rig.powered and rig.equipment.last_key==0,id+" key returns to OFF")
		if DisplayServer.get_name()!="headless" and role!="horn_switch":
			check(await visible_control(node,camera,pixel),id+" visible control face "+role)
		panel.view(1)
		camera.force_update_transform()
		pixel=camera.unproject_position(node.global_position)
		if root.get_visible_rect().has_point(pixel):
			check(rig.pick(camera,pixel)==role,id+" overview picks "+role)
	check(rig.equipment.wheel_targets.size()==4,id+" wheel pod buttons")
	for target in rig.equipment.wheel_targets:
		var wheel: Node3D=target[1]
		var base:=wheel.transform
		for angle in [-.58,.85]:
			wheel.transform=base.rotated_local(Vector3.BACK,angle)
			var p:=wheel.to_global(target[2].get_center())
			panel.view(0)
			camera.look_at(p)
			camera.force_update_transform()
			check(rig.pick(camera,camera.unproject_position(p))==target[0],id+" thumb key follows wheel")
		wheel.transform=base
	var tips:={}
	for blade in ["wiper_left","wiper_right"]:
		if not rig.roles.has(blade): continue
		var pivot: Node3D=rig.roles[blade].node
		var far:=Vector3.ZERO
		for mesh: MeshInstance3D in pivot.find_children("*","MeshInstance3D",true,false):
			for point in mesh.mesh.get_faces():
				var p:=pivot.to_local(mesh.to_global(point))
				if p.length_squared()>far.length_squared(): far=p
		tips[blade]=[far,pivot.to_global(far)]
	var button:=key(KEY_H,KEY_Q)
	check(Keys.dispatch(rig,{},button) and rig.switches.lights,id+" physical key with different layout")
	button.echo=true
	check(not Keys.dispatch(rig,{},button) and rig.switches.lights,id+" key repeat ignored")
	var start=rig.panel.values.duplicate()
	for code in [KEY_L,KEY_V,KEY_J,KEY_B,KEY_2,KEY_4,KEY_6,KEY_K,KEY_7,KEY_8,KEY_9]:
		check(Keys.dispatch(rig,{},key(code)),id+" key dispatch "+Keys.legend(code))
	Keys.dispatch(rig,{},key(KEY_U))
	for i in 6:rig.tick(panel.parked,.08,true)
	check(rig.switches.wipers==1 and absf(rig.roles.wiper_left.value)>.05,id+" moving wiper")
	for blade in tips:
		var tip: Vector3=rig.roles[blade].node.to_global(tips[blade][0])
		var base_tip: Vector3=tips[blade][1]
		check(tip.y>base_tip.y+.07 and tip.z<base_tip.z-.06,id+" "+blade+" sweeps up the glass")
	check(rig.headlights[0].visible and rig.cabin_light.visible,id+" actual lights")
	check(rig.dashboard.modulate.r<.6 and rig.switches.hazards,id+" dimming and hazards")
	check(rig.panel.values.brakeBias>start.brakeBias and rig.panel.values.tc>start.tc,id+" physical dials set balance and TC")
	check(rig.panel.abs_mode==1 and rig.panel.map_mode==1 and rig.panel.limited,id+" wheel buttons adjust three systems")
	check(rig.panel.values[rig.panel.profile[0]]>=start[rig.panel.profile[0]],id+" model-specific increase")
	check(rig.panel.adjust("base_switch") and rig.panel.values==start and not rig.panel.limited,id+" reset preview")
	check(is_instance_valid(rig.horn) and rig.horn.stream.get_length()>.3,id+" horn sample")
	check(rig.roles.window_left.value>.75 and rig.roles.window_right.value==0,id+" independent window travel")
	for pane in rig.window_surfaces:
		check(pane.material.get_shader_parameter("moving_window")==(pane.role=="window_left"),id+" clip only the lowered pane")
	check(is_equal_approx(rig.headlight_materials[0].emission_energy_multiplier,3.),id+" switched headlamp emitter")
	rig.activate("window_switch_left")
	rig.activate("lights_switch")
	rig.activate("lamp_switch")
	var saw_on:=false
	var saw_off:=false
	for frame in 64:
		rig.tick(panel.parked,.1,true)
		var pulse:float=rig.hazard_materials[0].emission_energy_multiplier
		saw_on=saw_on or is_equal_approx(pulse,2.8)
		saw_off=saw_off or is_equal_approx(pulse,.02)
	check(saw_on and saw_off,id+" indicators keep flashing while the headlamps are off")
	check(not rig.headlights[0].visible and not rig.cabin_light.visible and is_equal_approx(rig.headlight_materials[0].emission_energy_multiplier,.05),id+" exterior and cabin lamps switch off")
	for pane in rig.window_surfaces:
		check(not pane.material.get_shader_parameter("moving_window") and pane.material.get_shader_parameter("track_offset")==Vector3.ZERO,id+" fully raised window returns to its unclipped rest position")

	panel.view(2)
	camera.force_update_transform()
	var event:=InputEventMouseButton.new()
	event.position=camera.unproject_position(rig.roles.fan_dial.node.global_position)
	event.button_index=MOUSE_BUTTON_WHEEL_DOWN
	event.pressed=true
	check(rig.mouse_action(camera,event) and rig.panel.values.brakeBias==start.brakeBias-1,id+" wheel reduces front brake force")
	for step in 30:rig.mouse_action(camera,event)
	check(rig.panel.fraction("fan_dial")==0,id+" dial stops at homologated minimum")
	event.button_index=MOUSE_BUTTON_LEFT
	check(rig.mouse_action(camera,event) and rig.panel.fraction("fan_dial")>0,id+" click advances brake balance")
	if id=="aurora":
		check(absf(rig.roles.temperature_spindle.value)>1 and is_zero_approx(rig.roles.temperature_dial.value),"Only needle moves, fixed scale")
		check(absf(rig.roles.lights_lever.value)>.3,"Fixed nut and moving toggle")
		check(rig.roles.hazard_cap.node.transform==rig.roles.hazard_cap.base,"Momentary cap returns after press")
	var angle=rig.roles.temperature_dial.value
	rig.tick(panel.parked,.04,true,true)
	check(rig.roles.temperature_dial.value==angle,"No dial animation while paused")
	app._set_garage_angle("body")
	check(not model.find_child("CabinEquipment",true,false) and not model.find_child("HornContact",true,false),id+" clean showroom model")
	check(camera.cull_mask==3 and is_equal_approx(camera.near,.07),id+" garage lens restored")

func run() -> void:
	root.unfocusable=true
	root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.settings_path="user://tests/cabin-settings.json"
	app.profile.path="user://tests/cabin-profile.json"
	app.settings.cabin_keys=Keys.defaults()
	app.viewed_index=0
	app.show_screen("garage")
	app._set_garage_angle("cockpit")
	test_editor()
	app._set_garage_angle("body")
	witness.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	witness.albedo_color=Color.MAGENTA
	for i in app.catalog.cars.size():
		app.viewed_index=i
		app.show_screen("garage")
		app._set_garage_angle("cockpit")
		app.canvas.hide()
		await test_car(app.catalog.cars[i])
		app.canvas.show()
		await process_frame
	app.queue_free()
	await create_timer(.2).timeout
	for i in 4:await process_frame
	print("CABIN_CONTROLS_TEST ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
