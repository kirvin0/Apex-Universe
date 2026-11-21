extends Node3D
const UI = preload("res://scripts/presentation/ui.gd")
const Simulation = preload("res://scripts/driving/native_race.gd")
const Assets = preload("res://assets/native_assets.gd")
const ParkArt = preload("res://scripts/presentation/track_visual_polish.gd")
const ParkTyreMarks = preload("res://scripts/presentation/apex_park_tyre_marks.gd")
const VehicleGeometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const VehicleRenderBatch = preload("res://scripts/presentation/vehicle_render_batch.gd")
const CockpitPresentation = preload("res://scripts/presentation/cockpit_presentation.gd")
const CameraMotion = preload("res://scripts/presentation/race_camera_motion.gd")
var camera_motion=CameraMotion.new()
var cockpit_presentation
var cockpit_look := Vector2.ZERO
var cockpit_looking := false
var app
var sim
var car_nodes: Array = []
var wheel_nodes: Array = []
var camera: Camera3D
var overlay: Control
var hud: Control
var timing_panel: Control
var pause_button: Button
var finish_button: Button
var standings_panel: Control
var instruments: Control
var rpm_strip: Array[ColorRect] = []
var lit_segments := -1
var speed_label: Label
var gear_label: Label
var position_label: Label
var lap_label: Label
var time_label: Label
var center_label: Label
var sensor_label: Label
var pause_panel: Control
var camera_mode := "chase"
var results_shown := false
var session_kind := ""
var event: Dictionary = {}
var controls: Dictionary = {}
var native_audio
var race_options: Dictionary
var source_car: Dictionary
var source_track: Dictionary
var touch_input := {"throttle":0.0,"brake":0.0,"steer":0.0,"handbrake":false}
var audio_path := ""
var camera_position := Vector3.ZERO
var visual_time := 0.0
var did_position_camera := false
var telemetry
var session_id := ""
var telemetry_clock := 0.0
var network_session
var player_index := 0
var visual_roster_signature := ""
var minimap: Control
var sun_light: DirectionalLight3D
var park_start_lights: MultiMesh
var tyre_marks: ParkTyreMarks
var pulses: Dictionary = {}
var touch_panel: Control
var frame_ewma := 0.0167
var adaptive_time := 0.0
var reduced_load := false

func start(owner_app,spec: Dictionary,track_data: Dictionary,options: Dictionary) -> void:
	app = owner_app
	network_session = options.get("network_session")
	source_car = spec
	source_track = track_data
	race_options = options.duplicate(true)
	session_kind = str(options.get("session_kind",""))
	event = options.get("event",{})
	camera_mode = str(options.get("camera","chase"))
	var setup: Dictionary = app.career.active_setup(spec.id)
	var tuned: Dictionary = app.tuning.tuned_car(spec,setup.installed)
	tuned.setup = setup
	tuned.powertrain = app.tuning.drivetrain(tuned,setup)
	options.opponent_specs = opponent_roster(app,event)
	if not session_kind.is_empty():
		var regulation: Dictionary = app.catalog.regulations.get(event.get("regulationId","free"),app.catalog.regulations.free)
		options.sessionSeconds = regulation.qualiSeconds
		options.sessionAttempts = regulation.attempts
		options.laps = regulation.attempts
		options.opponents = int(event.get("opponents",app.opponents)) if session_kind=="qualifying" else 0
	if not event.is_empty() and session_kind.is_empty() and network_session==null:
		app.profile.transact(func():return app.career.record_event_start(event.id))
	sim = network_session.race if network_session else Simulation.create(tuned,track_data,options)
	session_id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	_new_recorder()
	_build_world(track_data)
	_build_cars()
	if network_session:
		network_session.roster_changed.connect(_roster_changed)
	camera = Camera3D.new()
	camera.current = true
	camera.near = 0.06
	camera.far = 2800
	camera.fov = 64
	add_child(camera)
	_build_hud()
	apply_settings()
	_audio()
	sim.race_finished.connect(_finished)
	set_process(true)

static func opponent_roster(owner_app,race_event: Dictionary) -> Array:
	if race_event.has("rivalCar"):
		return [owner_app.car(str(race_event.rivalCar))]
	if race_event.has("monocupCar"):
		return [owner_app.car(str(race_event.monocupCar))]
	if race_event.get("allowedClasses",[]).is_empty():
		return owner_app.catalog.cars
	return owner_app.catalog.cars.filter(func(spec):return owner_app.tuning.classification(spec,owner_app.tuning.factory_setup(spec)).classId in race_event.allowedClasses)

func _new_recorder() -> void:
	telemetry_clock = 0.0
	telemetry = load("res://scripts/engineering/native_telemetry.gd").new(source_car.id,source_track.id,app.career.active_setup(source_car.id),{"conditions":{"ambient":25,"mode":sim.settings.mode,"transmission":sim.settings.get("transmission","auto")},"initialThermal":sim.player.thermal,"focus":app.workshop_section})
	telemetry.begin_recording(sim.player)

func _build_world(track_data: Dictionary) -> void:
	var is_apex_park := str(track_data.get("id", "")) == "apex-park"
	var environment := WorldEnvironment.new()
	var config := Environment.new()
	config.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("2c6aa7")
	sky_material.sky_horizon_color = Color("bdd5e4")
	sky_material.ground_horizon_color = Color("b0bec7")
	sky_material.ground_bottom_color = Color("55634c")
	sky.sky_material = ParkArt.sky_material() if is_apex_park else sky_material
	config.sky = sky
	config.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	config.ambient_light_energy = 0.65
	if is_apex_park:
		config.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		config.ambient_light_color = Color("dce7ef")
		config.ambient_light_sky_contribution = 0.0
		config.ambient_light_energy = .51
		config.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		config.fog_sky_affect = 0.0
	config.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	config.tonemap_exposure = 1.1 if not is_apex_park else .90
	config.fog_enabled = true
	config.fog_light_color = Color("a6becf") if not is_apex_park else Color("adc5d2")
	config.fog_density = 0.00022 if not is_apex_park else 0.00023
	environment.environment = config
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-43,-32,0) if not is_apex_park else ParkArt.SUN_ROTATION
	sun.light_color = Color("fff0d9") if not is_apex_park else Color("ffe4c0")
	sun.light_energy = 1.45 if not is_apex_park else 1.15
	sun.shadow_enabled = app.settings.quality not in ["low","medium"]
	sun.directional_shadow_max_distance = 170 if not is_apex_park else 128
	if is_apex_park and app.settings.quality != "cinematic":
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = .28
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.35
	add_child(sun)
	var path := "res://assets/tracks/%s.glb" % track_data.id
	if ResourceLoader.exists(path):
		var circuit := (load(path) as PackedScene).instantiate() as Node3D
		add_child(circuit)
		Assets.apply_source_visibility(circuit)
		var exclude := ParkArt.replaces_instance if is_apex_park else Callable()
		Assets.attach_track_instances(circuit,track_data.id,null,{},exclude)
		if is_apex_park:
			ParkArt.apply(circuit, track_data.id, str(app.settings.get("quality", "medium")), sim.track)
			tyre_marks = ParkTyreMarks.new(sim.track)
			add_child(tyre_marks)
			var lamps := circuit.get_node_or_null("APEXParkVenue/GantryStartLights") as MultiMeshInstance3D
			if lamps:
				park_start_lights = lamps.multimesh

func _build_cars() -> void:
	if is_instance_valid(cockpit_presentation):
		cockpit_presentation.shutdown()
		remove_child(cockpit_presentation)
		cockpit_presentation.queue_free()
		cockpit_presentation=null
	for node in car_nodes:
		if is_instance_valid(node):
			node.queue_free()
	car_nodes.clear()
	wheel_nodes.clear()
	player_index = 0
	visual_roster_signature = _roster_signature()
	for index in sim.cars.size():
		var vehicle = sim.cars[index]
		var id: String = str(vehicle.spec.id)
		if vehicle.is_player:
			player_index = index
		var path := "res://assets/cars/%s%s.glb" % [id,"-player" if vehicle.is_player else "-race"]
		if not ResourceLoader.exists(path):
			path = "res://assets/cars/%s.glb" % id
		var root := Node3D.new()
		add_child(root)
		var visual := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(visual)
		Assets.apply_source_visibility(visual)
		if vehicle.is_player:
			var cabin=CockpitPresentation.new()
			add_child(cabin)
			cabin.configure_quality(app.settings.get("quality","medium"))
			if cabin.setup(visual,vehicle.spec):
				cockpit_presentation=cabin
				cabin.main_camera=camera
			else:
				remove_child(cabin)
				cabin.free()
		if vehicle.is_player:
			for mesh in visual.find_children("*","MeshInstance3D",true,false):
				for surface in mesh.mesh.get_surface_count() if mesh.mesh else 0:
					var material = mesh.get_active_material(surface)
					if material is StandardMaterial3D and material.resource_name=="exterior_paint":
						var paint_material = material.duplicate()
						paint_material.albedo_color = app.paint_color(id)
						mesh.set_surface_override_material(surface,paint_material)
		var binding: Dictionary=VehicleGeometry.bind(visual,vehicle.spec)
		binding.render_batch={} if "--no-rig-batching" in OS.get_cmdline_user_args() else VehicleRenderBatch.create(binding)
		wheel_nodes.append(binding)
		car_nodes.append(root)

func _roster_signature() -> String:
	var entries: Array = []
	for vehicle in sim.cars:
		entries.append([vehicle.nid,vehicle.spec.id])
	return JSON.stringify(entries)

func _roster_changed(_roster: Dictionary) -> void:
	if _roster_signature()!=visual_roster_signature:
		_build_cars()

func _build_hud() -> void:
	if is_instance_valid(overlay):
		overlay.get_parent().remove_child(overlay)
		overlay.queue_free()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.canvas.add_child(overlay)
	overlay.size = Vector2(1920,1080)
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(hud)
	standings_panel = _hud_plate(Rect2(48,40,330,100))
	UI.rule(standings_panel,Rect2(0,0,6,100),UI.GOLD)
	UI.place(UI.label("ПОЗИЦИЯ",14,UI.MUTED),standings_panel,Rect2(23,9,120,27))
	position_label = UI.label("",38)
	UI.place(position_label,standings_panel,Rect2(20,33,135,56))
	UI.rule(standings_panel,Rect2(165,18,1,64))
	lap_label = UI.label("",23)
	UI.place(lap_label,standings_panel,Rect2(185,12,143,75))
	timing_panel = _hud_plate(Rect2(1588,40,282,100))
	UI.place(UI.label("ВРЕМЯ ЗАЕЗДА",14,UI.MUTED),timing_panel,Rect2(17,8,246,27))
	time_label = UI.label("0:00.000",39)
	UI.place(time_label,timing_panel,Rect2(15,32,256,57))
	var map := preload("res://scripts/presentation/track_map.gd").new()
	minimap = map
	map.scale = Vector2(0.82,0.82)
	UI.place(map,hud,Rect2(1656,228,260,185))
	map.configure(source_track,sim.cars)
	instruments = _hud_plate(Rect2(1470,868,400,144))
	UI.rule(instruments,Rect2(255,25,1,75))
	speed_label = UI.label("000",66)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(speed_label,instruments,Rect2(8,6,156,100))
	UI.place(UI.label("км/ч",21,UI.MUTED),instruments,Rect2(174,45,78,48))
	UI.place(UI.label("ПЕРЕДАЧА",14,UI.MUTED),instruments,Rect2(276,11,113,28))
	gear_label = UI.label("N",46,UI.GOLD)
	UI.place(gear_label,instruments,Rect2(274,34,106,66))
	rpm_strip.clear()
	lit_segments = -1
	for index in 16:
		var segment := ColorRect.new()
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(segment,instruments,Rect2(17+index*23,115,19,8))
		rpm_strip.append(segment)
	center_label = UI.label("",80,UI.GOLD)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(center_label,hud,Rect2(600,300,720,160))
	sensor_label = UI.label("",19)
	UI.place(sensor_label,hud,Rect2(48,892,1010,124))
	pause_button = UI.button("Пауза",_pause)
	UI.place(pause_button,hud,Rect2(48,156,147,56))
	if not session_kind.is_empty():
		finish_button = UI.button("Завершить сессию",sim.finish_session)
		UI.place(finish_button,hud,Rect2(1560,152,310,56))
	center_label.add_theme_color_override("font_outline_color",Color("171914"))
	center_label.add_theme_constant_override("outline_size",7)
	sensor_label.add_theme_color_override("font_outline_color",Color("171914"))
	sensor_label.add_theme_constant_override("outline_size",5)
	_build_touch()

func _hud_plate(rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(Color("101415de"),Color("82898466"),3))
	UI.place(panel,hud,rect)
	return panel

func _build_touch() -> void:
	if is_instance_valid(touch_panel):
		touch_panel.get_parent().remove_child(touch_panel)
		touch_panel.queue_free()
	touch_input = {"throttle":0.0,"brake":0.0,"steer":0.0,"handbrake":false}
	touch_panel = Control.new()
	touch_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(touch_panel)
	if DisplayServer.is_touchscreen_available() or bool(app.settings.get("touch",false)):
		var buttons: Array = [["ГАЗ",Rect2(1715,670,145,160),"throttle",1.0],["ТОРМОЗ",Rect2(1535,835,180,140),"brake",1.0]]
		if app.settings.get("touch_style","buttons")=="wheel":
			var wheel = preload("res://scripts/presentation/touch_wheel.gd").new()
			wheel.steered.connect(func(value: float):_touch("steer",value))
			UI.place(wheel,touch_panel,Rect2(50,700,280,280))
		else:
			buttons.append_array([["←",Rect2(50,720,140,140),"steer",-1.0],["→",Rect2(210,720,140,140),"steer",1.0]])
		for info in buttons:
			var button := UI.button(info[0],func():pass)
			button.button_down.connect(_touch.bind(info[2],info[3]))
			button.button_up.connect(_touch.bind(info[2],0.0))
			UI.place(button,touch_panel,info[1])

func _touch(key: String,value: float) -> void:
	touch_input[key] = value

func _audio() -> void:
	native_audio = preload("res://scripts/audio/native_audio.gd").new()
	add_child(native_audio)
	native_audio.configure(source_car,app.settings)

func _process(delta: float) -> void:
	if sim == null:
		return
	if network_session and (sim.state=="idle" or sim.player==null or sim.cars.is_empty()):
		_return_online_lobby()
		return
	if results_shown:
		if network_session:
			network_session.step(delta,{"throttle":0.0,"brake":1.0,"steer":0.0})
			if sim.state in ["countdown","racing"]:
				_restart_online_view()
			elif sim.state=="idle":
				_return_online_lobby()
		return
	visual_time += minf(delta,0.1)
	frame_ewma = lerpf(frame_ewma,minf(delta,0.1),0.02)
	adaptive_time += delta
	if adaptive_time>3.0:
		reduced_load = bool(app.settings.get("adaptive",true)) and frame_ewma>0.028
		sun_light.shadow_enabled = not reduced_load and app.settings.quality in ["high","cinematic"]
		adaptive_time = 0.0
	# The existing native tyre model uses positive steering for driver-right.
	var steer := float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var gas := maxf(float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)),float(touch_input.throttle))
	var brake := maxf(float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)),float(touch_input.brake))
	if Input.get_connected_joypads().size()>0:
		steer = Input.get_joy_axis(0,JOY_AXIS_LEFT_X)
		gas = maxf(gas,maxf(0,Input.get_joy_axis(0,JOY_AXIS_TRIGGER_RIGHT)))
		brake = maxf(brake,maxf(0,Input.get_joy_axis(0,JOY_AXIS_TRIGGER_LEFT)))
	controls = {"throttle":gas,"brake":brake,"steer":steer+float(touch_input.steer),"handbrake":Input.is_physical_key_pressed(KEY_SPACE),"reverse":brake>0.5 and sim.player.speed_kmh<2}
	controls.merge(pulses,true)
	pulses.clear()
	if not sim.player.is_player:
		controls = {}
	if is_instance_valid(pause_panel):
		controls = {"throttle":0.0,"brake":1.0,"steer":0.0,"handbrake":false,"reverse":false}
	if network_session:
		network_session.step(delta,controls)
	else:
		sim.step(delta,controls)
	if sim.player==null or sim.cars.is_empty() or (network_session and sim.state=="idle"):
		if network_session: _return_online_lobby()
		return
	var elapsed: float = sim.race_clock-telemetry_clock
	if elapsed>0 and not session_kind.is_empty():
		telemetry.update(elapsed,sim.player)
	telemetry_clock = sim.race_clock
	_update_visuals(delta)
	_update_hud()
	if native_audio:
		native_audio.set_paused(sim.state=="paused")
		native_audio.update_vehicle(sim.player,sim.cars,delta)
	if sim.state=="finished" and not results_shown:
		_finished(sim.results())

func _update_visuals(delta: float) -> void:
	var lay_rubber: bool = tyre_marks != null and delta > 0.0 and sim.state == "racing" and not is_instance_valid(pause_panel)
	for index in sim.cars.size():
		var vehicle = sim.cars[index]
		var node: Node3D = car_nodes[index]
		var wheels: Dictionary = wheel_nodes[index]
		VehicleGeometry.ground_carrier(node,wheels,vehicle,sim.track)
		if index==player_index and wheels.get("placement_changed",false):
			camera_motion=CameraMotion.new()
			did_position_camera=false
		VehicleGeometry.apply(wheels,vehicle,0.0 if sim.state=="paused"or is_instance_valid(pause_panel)else delta,sim.track)
		VehicleRenderBatch.apply(wheels.get("render_batch",{}),true)
		if lay_rubber:
			tyre_marks.deposit(vehicle, wheels, sim.player.pos)
	if lay_rubber:
		tyre_marks.update_meshes(delta)
	var player = sim.player
	var transform: Transform3D = car_nodes[player_index].global_transform
	transform = wheel_nodes[player_index].model.global_transform
	var eye: Dictionary = source_car.get("cockpit",{}).get("eye",{"x":0.35,"y":1.15,"z":-0.32})
	var local_eye:=Vector3(eye.x,eye.y,eye.z)if camera_mode!="hood"else Vector3(0,1.05,float(source_car.body.L)*.27)
	var visual_delta:=0.0 if sim.state=="paused"or is_instance_valid(pause_panel)else delta
	var frame: Dictionary=camera_motion.sample(camera_mode,car_nodes[player_index].global_transform,transform,local_eye,Vector3(player.vx,0,player.vz),player.speed_kmh/3.6,visual_delta,not did_position_camera,float(source_car.body.L))
	var target: Vector3=frame.target
	camera_position=frame.position
	if camera_mode=="tv":
		var point: Dictionary=sim.track.at(player.surface.s+35)
		camera_position=Vector3(point.x+point.rx*22,point.y+8,point.z+point.rz*22)
		target=car_nodes[player_index].global_position+Vector3.UP
	did_position_camera=true
	camera.position = camera_position
	camera.fov=frame.fov
	camera.look_at(target,frame.up)
	if camera_mode=="cockpit":
		if not cockpit_looking:
			cockpit_look=cockpit_look.lerp(Vector2.ZERO,1-exp(-9*minf(delta,.1)))
			if cockpit_look.length()<.00001:cockpit_look=Vector2.ZERO
		camera.rotate_object_local(Vector3.UP,cockpit_look.x)
		camera.rotate_object_local(Vector3.RIGHT,cockpit_look.y)
	else:
		cockpit_look=Vector2.ZERO
		cockpit_looking=false
	for figure in wheel_nodes[player_index].driver:
		figure.visible = camera_mode!="cockpit"
	var shell = wheel_nodes[player_index].shell
	if is_instance_valid(shell):
		shell.visible = true
	if is_instance_valid(cockpit_presentation):
		cockpit_presentation.main_camera=camera
		cockpit_presentation.tick(player,delta,camera_mode=="cockpit",sim.state!="racing" or is_instance_valid(pause_panel))

static func sensor_text(vehicle) -> String:
	var thermal: Dictionary=vehicle.thermal
	if bool(vehicle.powertrain.get("electric",false)):
		var electric: Dictionary=vehicle.electric
		return "МОТОР  %.0f°C   ЭЛЕКТРОНИКА  %.0f°C\nБАТАРЕЯ  %.0f°C   ЗАРЯД  %.0f%%\nКПП  %.0f°C   ТОРМОЗА  %.0f°C   МОЩНОСТЬ  %.0f%%"%[thermal.motor,thermal.inverter,electric.get("packC",25.0),100*electric.get("soc",0.0),thermal.gearbox,thermal.brakes,thermal.powerFactor*100]
	return "ОХЛАЖДЕНИЕ  %.0f°C   МАСЛО  %.0f°C\nКПП  %.0f°C   ТОРМОЗА  %.0f°C\nШИНЫ  %.0f / %.0f°C   МОЩНОСТЬ  %.0f%%"%[thermal.coolant,thermal.oil,thermal.gearbox,thermal.brakes,vehicle.tyre_temp[0],vehicle.tyre_temp[1],thermal.powerFactor*100]

func _update_hud() -> void:
	var player = sim.player
	if park_start_lights:
		var lamp_count := 2*clampi(int(sim.lights), 0, 5) if sim.state == "countdown" else 0
		if park_start_lights.visible_instance_count != lamp_count:
			park_start_lights.visible_instance_count = lamp_count
	speed_label.text = "%03d" % roundi(player.speed_kmh)
	var lit := ceili(clampf(player.rpm,0.0,1.0)*rpm_strip.size())
	if lit != lit_segments:
		lit_segments = lit
		for index in rpm_strip.size():
			var lit_color := Color("ff7055") if index>=13 else UI.GOLD if index>=9 else UI.WHITE
			rpm_strip[index].color = lit_color if index<lit else Color("475052")
	gear_label.text = "R" if player.forward_speed < -0.3 else "N" if player.gear<=0 else str(player.gear)
	position_label.text = "%d / %d" % [player.position,sim.cars.size()]
	lap_label.text = "ДРАГ\n402 М" if sim.settings.mode=="drag" else "КРУГ\n%d / %d" % [mini(player.lap,sim.laps),sim.laps]
	time_label.text = UI.format_time(sim.race_clock*1000) if sim.race_clock>0 else "0:00.000"
	center_label.text = str(5-sim.lights) if sim.state=="countdown" else "ВНЕ ТРАССЫ" if player.off_track and app.settings.get("notices",true) else ""
	if not session_kind.is_empty():
		sensor_label.text=sensor_text(player)
	else:
		if camera_mode!="cockpit":sensor_label.text="C — камера   R — вернуть машину   Esc — пауза"
		else:
			var hints:="C — камера   H — фары"
			if is_instance_valid(cockpit_presentation) and cockpit_presentation.roles.has("wipers_switch"):hints+="   V — дворники"
			if is_instance_valid(cockpit_presentation) and cockpit_presentation.roles.has("lamp_switch"):hints+="   L — свет в салоне"
			sensor_label.text=hints+"\nПКМ — осмотреть салон"+("; ЛКМ — нажать переключатель"if is_instance_valid(cockpit_presentation)and cockpit_presentation.roles.has("hazard_switch")else"")

func _input(event_input: InputEvent) -> void:
	# A GUI button may consume the release before _unhandled_input sees it.
	if event_input is InputEventMouseButton and event_input.button_index==MOUSE_BUTTON_RIGHT and not event_input.pressed:
		cockpit_looking=false
	elif event_input is InputEventMouseMotion and not (event_input.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		cockpit_looking=false

func _unhandled_input(event_input: InputEvent) -> void:
	if camera_mode!="cockpit" or not is_instance_valid(cockpit_presentation) or is_instance_valid(pause_panel):return
	if event_input is InputEventMouseButton and event_input.button_index==MOUSE_BUTTON_RIGHT:
		cockpit_looking=event_input.pressed
		get_viewport().set_input_as_handled()
		return
	if event_input is InputEventMouseMotion and cockpit_looking:
		cockpit_look.x=clampf(cockpit_look.x-event_input.relative.x*.003,-1.4,1.4)
		cockpit_look.y=clampf(cockpit_look.y-event_input.relative.y*.003,-.95,.6)
		get_viewport().set_input_as_handled()
		return
	if event_input is InputEventMouseButton and event_input.pressed and event_input.button_index==MOUSE_BUTTON_LEFT:
		if cockpit_presentation.interact(camera,event_input.position):
			app.notify(cockpit_presentation.status_text)
			get_viewport().set_input_as_handled()

func _unhandled_key_input(event_input: InputEvent) -> void:
	if not event_input.is_pressed() or event_input.is_echo():
		return
	match event_input.keycode:
		KEY_ESCAPE:
			if is_instance_valid(pause_panel): _resume()
			else: _pause()
		KEY_C:
			var modes := ["chase","cockpit","hood","tv"]
			camera_mode = modes[(modes.find(camera_mode)+1)%modes.size()]
			did_position_camera = false
			app.settings.camera = camera_mode
			if native_audio: native_audio.apply_settings({"camera":camera_mode})
			app._save_settings()
		KEY_R:
			if sim.player.is_player and not is_instance_valid(pause_panel):
				pulses.reset=true
		KEY_SHIFT:
			if sim.player.is_player and not is_instance_valid(pause_panel): pulses.shift_up = true
		KEY_CTRL:
			if sim.player.is_player and not is_instance_valid(pause_panel): pulses.shift_down = true
		KEY_H,KEY_V,KEY_L,KEY_J:
			if is_instance_valid(cockpit_presentation) and not is_instance_valid(pause_panel):
				var role: String={KEY_H:"lights_switch",KEY_V:"wipers_switch",KEY_L:"lamp_switch",KEY_J:"hazard_switch"}[event_input.keycode]
				if cockpit_presentation.activate(role):app.notify(cockpit_presentation.status_text)

func _pause() -> void:
	if results_shown or is_instance_valid(pause_panel):
		return
	if network_session:
		network_session.net.pause()
	else:
		sim.pause()
	pause_panel = Control.new()
	cockpit_looking=false
	overlay.add_child(pause_panel)
	var dim := ColorRect.new()
	dim.color = Color("0c1013bf")
	UI.place(dim,pause_panel,Rect2(0,0,1920,1080))
	var panel := PanelContainer.new()
	UI.place(panel,pause_panel,Rect2(150,0,634,0))
	var pause_style := UI.box(Color("171b1df5"),UI.LINE,4)
	pause_style.content_margin_left = 32
	pause_style.content_margin_right = 32
	pause_style.content_margin_top = 28
	pause_style.content_margin_bottom = 28
	pause_style.border_width_top = 4
	pause_style.border_color = UI.GOLD
	panel.add_theme_stylebox_override("panel",pause_style)
	var column := UI.column(panel,13)
	column.add_child(UI.label("Пауза",52))
	column.add_child(UI.label(source_track.name+" · "+source_car.name,24,UI.MUTED))
	column.add_child(UI.button("Продолжить",_resume,true))
	column.add_child(UI.button("Перезапустить",_restart))
	column.add_child(UI.button("Настройки",_settings))
	if not session_kind.is_empty():
		column.add_child(UI.button("Завершить сессию",func():_resume();sim.finish_session()))
	column.add_child(UI.button("Управление",app._controls))
	column.add_child(UI.button("Выйти в меню",_confirm_leave))
	panel.size.y = panel.get_combined_minimum_size().y
	panel.position.y = (1080-panel.size.y)*0.5

func _resume() -> void:
	if is_instance_valid(pause_panel):
		pause_panel.queue_free()
		pause_panel = null
	if network_session:
		network_session.net.resume()
	else:
		sim.resume()

func _settings() -> void:
	var content := VBoxContainer.new()
	load("res://scripts/presentation/settings_screen.gd").build_controls(app,content,820)
	app.dialog("Настройки заезда",content)

func apply_settings() -> void:
	if not app:
		return
	if is_instance_valid(cockpit_presentation):cockpit_presentation.configure_quality(app.settings.get("quality","medium"))
	if sun_light:
		sun_light.shadow_enabled = app.settings.quality in ["high","cinematic"]
	if minimap:
		minimap.visible = bool(app.settings.get("map",true)) and app.settings.hud!="minimal"
	if standings_panel:
		standings_panel.visible = app.settings.hud!="minimal"
	if timing_panel:
		timing_panel.visible = app.settings.hud=="full"
	camera_mode = str(app.settings.camera)
	did_position_camera = false
	if sim and sim.player and sim.player.is_player:
		sim.player.manual = not sim.player.powertrain.electric and (sim.settings.mode=="drag" or app.settings.transmission=="manual")
		sim.settings.transmission = "manual" if sim.player.manual else "auto"
	if hud:
		var factor := clampf(float(app.settings.hud_scale),0.5,2.0)
		for panel in [standings_panel,timing_panel,instruments]:
			panel.scale = Vector2.ONE*factor
		timing_panel.position.x = 1870-timing_panel.size.x*factor
		instruments.position = Vector2(1870,1012)-instruments.size*factor
		if DisplayServer.is_touchscreen_available() or bool(app.settings.get("touch",false)):
			instruments.position.y = 655-instruments.size.y*factor
		pause_button.position.y = 56+standings_panel.size.y*factor if standings_panel.visible else 40
		var timing_bottom := 56+timing_panel.size.y*factor if timing_panel.visible else 40.0
		if is_instance_valid(finish_button):
			finish_button.position.y = timing_bottom
			timing_bottom += 72
		if minimap:
			minimap.position.y = timing_bottom
		for control in hud.get_children():
			if control is Label:
				if not control.has_meta("font_size"): control.set_meta("font_size",control.get_theme_font_size("font_size"))
				control.add_theme_font_size_override("font_size",roundi(control.get_meta("font_size")*float(app.settings.hud_scale)))
		_build_touch()
	if native_audio:
		native_audio.apply_settings(app.settings)

func _reset_visual_motion() -> void:
	camera_motion=CameraMotion.new()
	did_position_camera=false
	for wheels:Dictionary in wheel_nodes:VehicleGeometry.reset_visual_pose(wheels)
	if tyre_marks:
		tyre_marks.reset_session()

func _restart() -> void:
	if network_session:
		if network_session.role=="host":
			_resume()
			network_session.start()
		else:
			app.notify("Новый старт даёт ведущий комнаты")
		return
	_resume()
	sim.restart()
	_reset_visual_motion()
	session_id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	_new_recorder()
	results_shown = false

func _confirm_leave() -> void:
	if not is_instance_valid(pause_panel):
		_pause()
	var text := UI.label("Текущий заезд не будет засчитан.",26,UI.MUTED)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",24)
	content.add_child(text)
	content.add_child(UI.button("Выйти в меню",leave.bind("home"),true))
	app.dialog("Выйти из заезда?",content)

func _finished(rows: Array) -> void:
	if results_shown:
		return
	results_shown = true
	set_process(network_session!=null)
	if native_audio:
		native_audio.stop_all()
	var Results = load("res://scripts/presentation/results_screen.gd")
	if Results:
		Results.build(self,rows)

func _restart_online_view() -> void:
	_reset_visual_motion()
	results_shown = false
	pause_panel = null
	session_id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	telemetry_clock = 0.0
	_build_hud()
	apply_settings()
	if native_audio:
		native_audio.configure(source_car,app.settings)

func _return_online_lobby() -> void:
	set_process(false)
	app.race_view = null
	queue_free()
	app.show_screen("home")
	app.call_deferred("_online")

func leave(destination: String) -> void:
	set_process(false)
	if network_session:
		if network_session.role=="host":
			network_session.net.menu()
		else:
			network_session.leave()
	app.race_view = null
	queue_free()
	app.show_screen(destination)
