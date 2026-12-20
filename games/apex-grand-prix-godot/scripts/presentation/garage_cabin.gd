extends Node
## One live rig on the existing showroom model. Exiting returns the glass,
## animated pivots, lights and mirror surfaces to the cached car.
const Rig = preload("res://scripts/presentation/cockpit_presentation.gd")
const Hint = preload("res://scripts/presentation/cabin_hint.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const VIEWS = ["За рулём","Вся панель","Консоль","Сиденья"]
var app
var camera: Camera3D
var rig: Rig
var camera_mask: int
var old_near: float
var studio: Environment
var original_environment: Environment
var driver: Transform3D
var hint: Hint
var options: Array[Button]=[]
var pose: Transform3D
var look:=Vector2.ZERO
var car: Dictionary
var parked: Dictionary
var focus: MeshInstance3D
var key_light: OmniLight3D
var fill_light: OmniLight3D

func setup(owner_app,spec: Dictionary) -> void:
	app=owner_app
	car=spec
	var world=app.world
	camera=world.camera
	driver=camera.transform
	camera_mask=camera.cull_mask
	old_near=camera.near
	original_environment=camera.environment
	studio=world.garage_environment.duplicate()
	studio.background_color=Color("c7cfdf")
	studio.background_energy_multiplier=.75
	camera.near=.06
	camera.cull_mask|=Rig.MIRROR_LAYER
	rig=Rig.new()
	world.add_child(rig)
	rig.audio_settings=app.settings
	rig.configure_quality(str(app.settings.quality))
	rig.preview=true
	rig.setup(world.current_model,spec)
	if rig.panel and spec.id in app.profile.data.ownedCars:
		rig.panel.configure(spec,app.career.active_setup(spec.id))
	rig.main_camera=camera
	parked={"driver_panel":rig.panel,"gear":0,"over_rev":false,"handbrake":true,"rpm":0.0,"speed_kmh":0.0,
		"powertrain":spec.get("powertrain",{}).duplicate()}
	parked.powertrain.idle=0
	if spec.id=="volt":
		var thermal=preload("res://scripts/driving/native_thermal.gd")
		var setup: Dictionary=app.career.active_setup(spec.id)
		var tuning=preload("res://scripts/domain/native_tuning.gd")
		parked.powertrain=tuning.drivetrain(tuning.tuned_car(spec,setup.installed),setup)
		parked.electric=thermal.electric_state(spec.batteryKwh)
		parked.thermal=spec.thermal.duplicate()
		if spec.id in app.profile.data.ownedCars:
			var pack=preload("res://scripts/engineering/race_energy.gd").new(spec.id,app.profile.data)
			parked.electric.soc=pack.fraction()
			parked.electric.energyJ=parked.electric.capacityJ*parked.electric.soc
		thermal.electric_demand(parked.electric,parked.powertrain,0.,0.,0.,setup.values,false)
	# A hydraulic rally lever has a return spring, not a parking ratchet.
	if spec.id=="kerbside":parked.handbrake=false
	if spec.id in ["tempest","pinnacle","kerbside","cinder","stratos","apex-gt"] and spec.id in app.profile.data.ownedCars:
		parked.service={"tank":preload("res://scripts/engineering/race_energy.gd").new(spec.id,app.profile.data)}
	# A broad daylight fill through the open driver's side of the showroom.
	# No extra shadow maps or additional lights in the race renderer.
	key_light=_light(Vector3(.54,spec.cockpit.eye.y+.10,-.27),Color("ffede0"),.41)
	fill_light=_light(Vector3(-.45,spec.cockpit.eye.y-.02,-.31),Color("d4e5ff"),.23)
	if spec.id in ["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]:
		if app.settings.quality in ["high","cinematic"] and DisplayServer.get_name() != "headless":
			# One garage-only optical pass. Keep the real paddock outside and
			# the entire instrument panel in focus, including during free look.
			focus = MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(2,2)
			focus.mesh = quad
			focus.layers = 2
			focus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			focus.extra_cull_margin = 8.0
			var optics := ShaderMaterial.new()
			optics.shader = preload("res://scripts/presentation/aurora_focus.gdshader")
			optics.set_shader_parameter("display_gain",preload("res://scripts/presentation/display_transfer.gd").gain(studio))
			optics.render_priority = -100
			focus.material_override = optics
			rig.add_child(focus)
		key_light.position = Vector3(.80,1.29,-.18)
		fill_light.position = Vector3(-.72,1.19,-.45)
		key_light.light_specular = .22
		fill_light.light_specular = .18
		key_light.light_energy = .57
		fill_light.light_energy = .38
	hint=Hint.new()
	app.body.add_child(hint)
	for i in VIEWS.size():
		var button: Button=app._menu_button(VIEWS[i],view.bind(i))
		button.name="CabinView%d"%i
		UI.place(button,app.body,Rect2(842+i*181,110,170,53))
		options.append(button)
	var keys: Button=app._menu_button("Клавиши салона",app._cabin_keys)
	keys.name="CabinKeys"
	UI.place(keys,app.body,Rect2(1570,110,294,53))
	var guide: Label=app._menu_text(app.body,"Зажмите ПКМ для обзора     ·     ЛКМ для нажатия     ·     Колесо для регулировки",Rect2(480,1014,960,39),18,Color("d4dce4"))
	guide.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	guide.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	guide.add_theme_stylebox_override("normal",UI.box(Color("101720c9"),Color("354154"),9))
	guide.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var fade:=guide.create_tween()
	fade.tween_interval(5)
	fade.tween_property(guide,"modulate:a",0,.45)
	view(0)

func _light(p: Vector3,tint: Color,power: float) -> OmniLight3D:
	var light:=OmniLight3D.new()
	light.position=p
	light.light_color=tint
	light.omni_range=1.55
	light.omni_attenuation=.7
	light.light_energy=power
	light.layers=2
	light.light_cull_mask=2
	light.shadow_enabled=false
	rig.add_child(light)
	return light

func view(which: int) -> void:
	var eye:=driver.origin
	var center:=Vector3.ZERO
	for key in ["fan_dial","distribution_dial","temperature_dial","hazard_switch"]:
		if rig.roles.has(key): center+=rig.roles[key].node.global_position
	center*=.25
	# Keep the panorama through the S1 glazing on the dashboard and seat views.
	var showroom: bool = which==0 or car.id in ["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]
	camera.cull_mask=(camera_mask if showroom else 2)|Rig.MIRROR_LAYER
	camera.environment=original_environment if showroom else studio
	if focus:
		focus.visible = which != 0
		focus.material_override.set_shader_parameter("focus_end",1.94 if which==1 else 1.34)
	camera.near=.06 if which==0 else .024
	match which:
		0:
			camera.transform=driver
			camera.fov=70
			if car.id == "aurora":
				camera.rotate_object_local(Vector3.RIGHT, .068)
				camera.fov=76
			elif car.id=="volt":
				camera.fov=71
				camera.rotate_object_local(Vector3.RIGHT,.063)
			elif car.id=="cinder":
				camera.fov=71
				camera.rotate_object_local(Vector3.RIGHT,.064)
			elif car.id=="kerbside":
				camera.fov=65
				camera.look_at_from_position(Vector3(.278,1.32,-.35),Vector3(.191,1.057,.425))
			elif car.id in ["stratos","apex-gt"]:
				camera.fov=71
				camera.rotate_object_local(Vector3.RIGHT,.063)
			elif car.id=="pinnacle":
				camera.fov=75
				camera.rotate_object_local(Vector3.RIGHT,.09)
			elif car.id=="tempest":
				camera.fov=74
				camera.rotate_object_local(Vector3.RIGHT,.056)
			elif car.id=="nord":
				camera.rotate_object_local(Vector3.RIGHT,.070)
				camera.fov=73
			elif car.id=="veloce":
				camera.rotate_object_local(Vector3.RIGHT,.070)
				camera.fov=73
		1:
			camera.fov=63
			var offset:=.078 if car.id=="tempest" else 0.0
			var setback:=.099 if car.id in ["apex-gt","kerbside"] else .185
			if car.id == "aurora":
				camera.look_at_from_position(Vector3(.154,1.24,-.754), Vector3(.042,.881,.45))
				camera.fov=61
			elif car.id=="volt":
				camera.fov=58
				camera.look_at_from_position(Vector3(.000,1.200,-.727),Vector3(0,.970,.31))
			elif car.id=="cinder":
				camera.fov=54
				camera.look_at_from_position(Vector3(.000,1.083,-.738),Vector3(0,.808,.392))
			elif car.id=="kerbside":
				camera.fov=53
				camera.look_at_from_position(Vector3(-.052,1.336,-.70),Vector3(.046,.971,.39))
			elif car.id=="apex-gt":
				camera.fov=58
				camera.look_at_from_position(Vector3(.026,.993,-.71),Vector3(-.052,.604,.365))
			elif car.id=="stratos":
				camera.fov=58
				camera.look_at_from_position(Vector3(0,1.016,-.71),Vector3(0,.605,.352))
			elif car.id=="pinnacle":
				camera.fov=56
				camera.look_at_from_position(Vector3(0,.912,-.713),Vector3(0,.607,.34))
			elif car.id=="tempest":
				camera.fov=57
				camera.look_at_from_position(Vector3(.015,.988,-.76),Vector3(0,.65,.41))
			elif car.id=="nord":
				camera.look_at_from_position(Vector3(0,1.116,-.832),Vector3(0,.817,.310))
				camera.fov=54
			elif car.id=="veloce":
				camera.look_at_from_position(Vector3(0,1.136,-.826),Vector3(0,.801,.411))
				camera.fov=55
			else:
				camera.look_at_from_position(Vector3(offset,eye.y-.066,eye.z-setback),Vector3(0,eye.y-.405,.51))
		2:
			camera.fov=43
			# Stay ahead of the shifter and above the tall centre tunnels.
			var offset: Vector3={
				"nord":Vector3(.051,.132,-.232),
				"tempest":Vector3(.016,.120,-.183),
				"pinnacle":Vector3(.027,.109,-.241),
			}.get(car.id,Vector3(.046,.10,-.372))
			if car.id=="nord":center.x=0.0
			if car.id == "aurora":
				camera.fov=46
				camera.look_at_from_position(Vector3(.064,.983,-.046), Vector3(0,.698,.375))
			elif car.id=="volt":
				camera.fov=47
				camera.look_at_from_position(Vector3(-.171,1.134,-.293),Vector3(0,.765,.172))
			elif car.id=="cinder":
				camera.fov=50
				camera.look_at_from_position(Vector3(-.220,1.097,-.390),Vector3(-.014,.643,.15))
			elif car.id=="kerbside":
				camera.fov=54
				camera.look_at_from_position(Vector3(-.407,1.276,-.423),Vector3(-.058,.984,.194))
			elif car.id=="apex-gt":
				camera.fov=47
				camera.look_at_from_position(Vector3(-.258,.822,-.255),Vector3(.028,.595,.229))
			elif car.id=="stratos":
				camera.fov=51
				camera.look_at_from_position(Vector3(-.242,.848,-.267),Vector3(0,.527,.109))
			elif car.id=="pinnacle":
				camera.fov=49
				camera.look_at_from_position(Vector3(-.234,.894,-.143),Vector3(-.080,.528,.163))
			elif car.id=="tempest":
				camera.fov=49
				camera.look_at_from_position(Vector3(-.058,.946,-.237),Vector3(.0,.563,.315))
			elif car.id=="nord":
				camera.fov=46
				camera.look_at_from_position(Vector3(-.171,.901,-.284),Vector3(0,.612,.158))
			elif car.id=="veloce":
				camera.fov=48
				camera.look_at_from_position(Vector3(-.119,1.016,-.070),Vector3(.013,.707,.403))
			else:
				camera.look_at_from_position(center+offset,center+Vector3.UP*.011)
		3:
			camera.fov=75
			if car.id == "aurora":
				camera.fov=71
				camera.look_at_from_position(Vector3(-.065,1.026,.218),Vector3(.022,.805,-.67))
			elif car.id=="volt":
				camera.fov=67
				camera.look_at_from_position(Vector3(-.075,1.261,.214),Vector3(0,.798,-.61))
			elif car.id=="cinder":
				camera.fov=68
				camera.look_at_from_position(Vector3(-.06,1.146,.288),Vector3(0,.748,-.532))
			elif car.id=="kerbside":
				camera.fov=71
				camera.look_at_from_position(Vector3(-.064,1.19,.347),Vector3(.011,.96,-.49))
			elif car.id in ["stratos","apex-gt"]:
				camera.fov=68
				camera.look_at_from_position(Vector3(-.062,.971,.29),Vector3(0,.644,-.581))
			elif car.id=="pinnacle":
				camera.fov=68
				camera.look_at_from_position(Vector3(-.055,.851,.246),Vector3(0,.561,-.566))
			elif car.id=="tempest":
				camera.fov=66
				camera.look_at_from_position(Vector3(-.06,.974,.255), Vector3(.0,.625,-.57))
			elif car.id=="nord":
				camera.fov=71
				camera.look_at_from_position(Vector3(-.084,1.034,.23),Vector3(0,.762,-.628))
			elif car.id=="veloce":
				camera.fov=72
				camera.look_at_from_position(Vector3(-.065,1.041,.235),Vector3(0,.767,-.631))
			else:
				camera.look_at_from_position(Vector3(0,eye.y,.222),Vector3(0,eye.y-.31,eye.z-.38))
	pose=camera.transform
	look=Vector2.ZERO
	for i in options.size():
		var button:=options[i]
		button.add_theme_stylebox_override("normal",UI.box(app.SURFACE,app.SEAM,10))
		button.add_theme_color_override("font_color",app.PAPER)
		if i==which: app._active_button(button)
	hint.hide()

func _process(delta: float) -> void:
	if not is_instance_valid(rig):return
	var paused:=is_instance_valid(app.popup)
	if paused: hint.hide()
	rig.tick(parked,delta,true,paused)

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(rig) or is_instance_valid(app.popup): return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			look.x-=event.relative.x*.0035
			look.y=clampf(look.y-event.relative.y*.0035,-1.23,1.14)
			camera.transform=pose
			camera.rotate_object_local(Vector3.UP,look.x)
			camera.rotate_object_local(Vector3.RIGHT,look.y)
			hint.hide()
			get_viewport().set_input_as_handled()
		else:
			hint.point(rig,camera,event.position,app.settings)
		return
	var operated:=false
	if event is InputEventMouseButton and event.pressed:
		operated=rig.mouse_action(camera,event)
	elif event is InputEventKey:
		operated=Rig.Keys.dispatch(rig,app.settings,event)
	if operated:
		hint.hide()
		app._menu_sound("click")
		app.notify(rig.status_text)
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_instance_valid(camera):
		camera.cull_mask=camera_mask
		camera.near=old_near
		camera.environment=original_environment
	if is_instance_valid(focus): focus.hide()
	if is_instance_valid(rig):
		rig.shutdown()
		rig.queue_free()
