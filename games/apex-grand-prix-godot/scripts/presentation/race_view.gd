extends Node3D
const RenderProfile=preload("res://scripts/presentation/render_profile.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const RivalField = preload("res://scripts/driving/rival_field.gd")
const Simulation = preload("res://scripts/driving/native_race.gd")
const Energy = preload("res://scripts/engineering/race_energy.gd")
const Glazing = preload("res://scripts/presentation/vehicle_glazing.gd")
const Assets = preload("res://assets/native_assets.gd")
const Panels=preload("res://scripts/presentation/panel_reflection.gd")
const ParkArt = preload("res://scripts/presentation/track_visual_polish.gd")
const ScenicHorizon = preload("res://scripts/presentation/race_horizons.gd")
const SierraVenue = preload("res://scripts/presentation/sierra_alta_venue.gd")
const PortVenue = preload("res://scripts/presentation/port_aurora_venue.gd")
const DragVenue = preload("res://scripts/presentation/drag_strip_venue.gd")
const SIERRA_CLOUDS = preload("res://assets/tracks/sierra-alta-cloud-mask.png")
const WheelSpray = preload("res://scripts/presentation/wheel_spray.gd")
const ParkTyreMarks = preload("res://scripts/presentation/apex_park_tyre_marks.gd")
const VehicleGeometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const VehicleRenderBatch = preload("res://scripts/presentation/vehicle_render_batch.gd")
const CockpitPresentation = preload("res://scripts/presentation/cockpit_presentation.gd")
const CameraMotion = preload("res://scripts/presentation/race_camera_motion.gd")
const RaceInstruments = preload("res://scripts/presentation/race_instruments.gd")
const DrivingNotices = preload("res://scripts/presentation/driving_notices.gd")
var driving_notices: DrivingNotices
const TrackMap = preload("res://scripts/presentation/track_map.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const HUD_TOP := RaceInstruments.EDGE.y
const HUD_LEFT := RaceInstruments.EDGE.x
const HUD_RIGHT := RaceInstruments.RIGHT
const HUD_BOTTOM := RaceInstruments.BOTTOM
const GAMEPAD_STICK_DEAD_ZONE := 0.14
var camera_motion=CameraMotion.new()
var terrain_lens
var player_glazing: Array[ShaderMaterial]=[]
var glazing_in_cabin := false
var cockpit_presentation
var cockpit_look := Vector2.ZERO
var cockpit_looking := false
var glance_key := 0
var glance_weight := 0.0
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
var qualifying_lap_message := ""
var standings_panel: Control
var instruments: RaceInstruments
var order_panel: Control
var order_names: Array[Label] = []
var order_positions: Array[Label] = []
var order_bands: Array[ColorRect] = []
var position_label: Label
var field_label: Label
var lap_label: Label
var lap_caption: Label
var time_label: Label
var best_label: Label
var start_panel: Control
var start_lights: Array[Panel] = []
var drag_go_label: Label
var drag_start_message: Label
var drift_goal_panel: Control
var drift_goal_readout: Label
var drift_goal_bar: ProgressBar
var drag_tree_lamps: Array[StandardMaterial3D] = []
var drag_tree_banks: Array = []
var drag_tree_last := Vector3i(-2, 0, 0)
const DRAG_GO_CUE_SECONDS := 1.15
var drag_amber: StyleBoxFlat
var light_on: StyleBoxFlat
var light_off: StyleBoxFlat
var displayed_lights := -1
var center_label: Label
var sensor_label: Label
var sensor_panel: Control
var pause_panel: Control
var orbit=preload("res://scripts/presentation/race_look.gd").new()
var triggers:=preload("res://scripts/presentation/dual_sense.gd").new()
var driving_focus:=true
var active_pad:=-1
# A short R3 release centres the camera. A chord belongs to the radio only.
var radio_pad:=-1
var radio_used:=false
var radio_up_pad:=-1
var reset_hold:=-1.
var camera_mode := "chase":
	set(value):
		if value!=camera_mode:orbit.cancel()
		camera_mode = value
		if is_instance_valid(sensor_panel):
			_update_camera_hud()
var results_shown := false
var session_kind := ""
var event: Dictionary = {}
var controls: Dictionary = {}
var native_audio
var audio_monitor: PanelContainer
var audio_monitor_at := 0.0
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
var _network_coachwork: PackedScene
var player_index := 0
var visual_roster_signature := ""
var minimap: Control
var race_sky: Sky
var sun_light: DirectionalLight3D
var road_mesh: MeshInstance3D
var road_source: Material
var road_low_finish: Material
var road_edge_overlay: ShaderMaterial
var road_finish: ShaderMaterial
var venue_reflection: Texture2D
var sector_atlas: Texture2D
const REFLECTION_GRID := 4
const REFLECTION_CELLS := REFLECTION_GRID * REFLECTION_GRID
const REFLECTION_STEPS := 64
const STRIP_CELL_LENGTH := 34.0 # The rendered straight ends before the synthetic return leg.
var reflection_origin := 0.0
var reflection_spacing := 1.0
var reflection_eyes:=PackedVector3Array()
var car_paints: Array[ShaderMaterial] = []
var grid_probe: ReflectionProbe
var circuit_air: MeshInstance3D
const TRACK_REFLECTION_LAYER := 1 << 18
var park_start_lights: MultiMesh
var tyre_marks: ParkTyreMarks
var spray: WheelSpray
var pulses: Dictionary = {}
var touch_panel: Control
const FrameBudget = preload("res://scripts/presentation/race_frame_budget.gd")
var frame_budget = FrameBudget.new()
var performance_panel: PanelContainer
var performance_label: Label
var performance_frames: Array[float] = []
var performance_update_at := 0.0
var loading_card: ColorRect
var loading_stage: Label
var loading_bar: ProgressBar
var sierra_venue: Node3D
const SpectatorMotion = preload("res://scripts/presentation/spectator_motion.gd")
var spectator_motion: SpectatorMotion
var sierra_viewport_captured := false
var sierra_saved_scaling_mode := Viewport.SCALING_3D_MODE_BILINEAR
var sierra_saved_scaling_scale := 1.0
var sierra_saved_msaa := Viewport.MSAA_2X
var port_viewport_captured := false
var port_saved_scaling_mode := Viewport.SCALING_3D_MODE_BILINEAR
var port_saved_scaling_scale := 1.0
var port_saved_msaa := Viewport.MSAA_2X

func _loading_screen(track_data: Dictionary, car_name: String, drag_distance_m: float) -> void:
	loading_card = ColorRect.new()
	loading_card.color = Color("101d29")
	UI.place(loading_card, app.canvas, Rect2(0,0,1920,1080))
	var path := "res://assets/venues/%s.webp" % track_data.id
	var has_photo := ResourceLoader.exists(path)
	if has_photo:
		preload("res://scripts/presentation/race_photo.gd").loading_background(loading_card,load(path))
	var layout := TrackMap.new()
	UI.place(layout,loading_card,Rect2(1350,69,470,274) if has_photo else Rect2(870,140,820,495))
	layout.configure(track_data,[],null,drag_distance_m)
	var stripe := ColorRect.new()
	stripe.color = RaceInstruments.ACCENT
	UI.place(stripe, loading_card, Rect2(112,695,80,4))
	var track_title := UI.title(track_data.name,78)
	track_title.add_theme_color_override("font_color",UI.WHITE)
	UI.place(track_title, loading_card, Rect2(110,720,1680,105))
	UI.place(UI.label(car_name, 31, Color("cad5df")), loading_card, Rect2(115,832,1600,52))
	loading_stage = UI.label("", 23, Color("d6dee6"))
	UI.place(loading_stage, loading_card, Rect2(115,950,1600,42))
	loading_bar = ProgressBar.new()
	loading_bar.show_percentage = false
	UI.place(loading_bar, loading_card, Rect2(115,1006,1690,8))

func _loading_step(caption: String, percent: float) -> void:
	loading_stage.text = caption
	loading_bar.value = percent
	await RenderingServer.frame_post_draw


func _load_grid(paths: Array[String]) -> Array[Resource]:
	# Keep the PackedScenes alive until all cars have been instantiated.
	var resources: Array[Resource] = []
	var caption := "Загружаем трассу и автомобили"
	if FrameBudget.uses_metal():
		# Creating the track and multiple different car materials concurrently
		# can stall Metal on a cold pipeline cache. Yield between complete scenes.
		for i in paths.size():
			await _loading_step(caption, 10.0 + 45.0 * i / paths.size())
			if ResourceLoader.exists(paths[i]):
				resources.append(load(paths[i]))
		return resources
	var pending: Array[String] = []
	for path in paths:
		if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
			pending.append(path)
	while not pending.is_empty():
		for path in pending.duplicate():
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				resources.append(ResourceLoader.load_threaded_get(path))
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS: pending.erase(path)
		await _loading_step(caption, 10.0 + 45.0 * (1.0 - float(pending.size()) / paths.size()))
	return resources


func start(owner_app,spec: Dictionary,track_data: Dictionary,options: Dictionary) -> void:
	app = owner_app
	var present := bool(options.get("present_loading", false)) and DisplayServer.get_name() != "headless"
	if present:
		set_process(false)
		set_process_unhandled_key_input(false)
		var distance := float(options.get("dragDistanceM",options.get("drag_distance_m",TrackMap.DEFAULT_DRAG_DISTANCE_M)))
		_loading_screen(track_data, spec.name, distance)
		await _loading_step("Подготовка старта", 0)
	network_session = options.get("network_session")
	source_car = spec
	source_track = track_data
	race_options = options.duplicate(true)
	session_kind = str(options.get("session_kind",""))
	event = options.get("event",{})
	camera_mode = str(options.get("camera","chase"))
	var tuned:Dictionary=spec
	if not network_session:
		var setup: Dictionary = app.career.active_setup(spec.id)
		tuned = app.tuning.tuned_car(spec,setup.installed)
		tuned.setup = setup
		tuned.powertrain = app.tuning.drivetrain(tuned,setup)
	if not session_kind.is_empty():
		var regulation: Dictionary = app.catalog.regulations.get(event.get("regulationId","free"),app.catalog.regulations.free)
		options.sessionSeconds = regulation.qualiSeconds
		options.sessionAttempts = regulation.attempts
		options.laps = regulation.attempts
		options.opponents = int(event.get("opponents",app.opponents)) if session_kind=="qualifying" else 0
	if network_session==null and int(options.get("opponents",app.opponents))>0:
		options.pilot_paint = app.paint_index(spec.id)
		options.opponent_specs = RivalField.roster(app.catalog,tuned,track_data,event)
	if not event.is_empty() and session_kind.is_empty() and network_session==null:
		app.profile.transact(func():return app.career.record_event_start(event.id))
	sim = network_session.race if network_session else Simulation.create(tuned,track_data,options)
	session_id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	_new_recorder()
	var resources: Array[Resource] = []
	if present:
		var paths: Array[String] = ["res://assets/tracks/%s.glb" % track_data.id, "res://assets/tracks/%s-instances.glb" % track_data.id]
		for vehicle in sim.cars:
			if vehicle.spec.id=="traccia":continue
			var path := _car_scene(vehicle)
			if not paths.has(path): paths.append(path)
		resources = await _load_grid(paths)
		await _loading_step("Готовим трассу", 57)
	await _build_world(track_data)
	await _build_cars()
	resources.clear()
	if network_session:
		network_session.roster_changed.connect(_roster_changed)
	camera = Camera3D.new()
	camera.current = true
	camera.near = 0.06
	camera.far = 2800
	camera.fov = 64
	add_child(camera)
	circuit_air=preload("res://scripts/roam/air.gd").new()
	camera.add_child(circuit_air)
	circuit_air.configure_circuit(str(app.settings.quality),sun_light)
	if present:
		var banks: Dictionary = NativeAudioModel.field_bank().cars
		var warmed := {}
		for vehicle in sim.cars:
			var id: String = vehicle.spec.id
			if warmed.has(id): continue
			warmed[id] = true
			await _loading_step("Настраиваем звук · " + str(vehicle.spec.name), 91.0+5.0*warmed.size()/sim.cars.size())
			var bank: Dictionary = banks.get(id,{})
			for channel in ["steady","power","coast"]:
				for clip in bank.get(channel,[]): NativeAudioModel.field_loop(clip.file)
	_build_hud()
	apply_settings()
	_audio()
	native_audio.prepare_ambience(sim.track.theme)
	if present:
		app.canvas.move_child(loading_card,-1)
		loading_stage.text = "Готовим камеры и покрытие"
		loading_bar.value = 97
		await _warm_race_views()
		await _loading_step("Стартовая решётка готова",100)
		loading_card.hide()
		loading_card.queue_free()
		loading_card = null
		set_process_unhandled_key_input(true)
	if app.has_method("radio_notice") and app.radio.station and app.settings.radio>0.:
		app.radio_notice()
	sim.lap_completed.connect(_on_lap_completed)
	sim.race_finished.connect(_finished)
	set_process(true)

func _warm_track_views() -> void:
	# Two directions near the grid plus distant track sectors exercise
	# materials outside the initial frustum. Only the camera moves. Wait for
	# an actual draw per view while the loading card covers the viewport.
	var length_m: float = sim.track.length
	var start: float = sim.player.surface.s
	var saved := camera.global_transform
	var saved_fov := camera.fov
	camera.fov = 92
	var stations := [start + 18.0, start + 75.0, start + 165.0]
	if sim.track.id != "drag-strip":
		for index in range(1,6): stations.append(start + length_m * index / 6.0)
	for i in stations.size():
		var p: Dictionary = sim.track.at(stations[i])
		var pos := Vector3(p.x,p.y + 3.2,p.z)
		var heading := Vector3(p.tx,0,p.tz) * (-1.0 if i == 0 else 1.0)
		camera.look_at_from_position(pos, pos + heading)
		loading_bar.value = 97.0 + 1.5 * (i+1) / stations.size()
		await RenderingServer.frame_post_draw
	camera.global_transform = saved
	camera.fov = saved_fov

func _warm_probe_materials() -> void:
	var original: Array[Transform3D] = []
	for node: Node3D in car_nodes: original.append(node.global_transform)
	var forward: Vector3 = original[player_index].basis.z.normalized()
	var across: Vector3 = original[player_index].basis.x.normalized()
	for lens in ["chase","cockpit"]:
		camera_mode = lens
		did_position_camera = false
		_update_visuals(0.0)
		var saved := camera.global_transform
		for outside in [false,true]:
			var center := grid_probe.global_position + Vector3.UP * (grid_probe.size.y if outside else 0.0)
			var origin := center - forward * 16.0
			for i in car_nodes.size():
				var slot := posmod(i-player_index,car_nodes.size())
				car_nodes[i].global_position = origin + across * (slot%3 - 1) * 3.5 + forward * (slot/3 * 6.0)
			camera.global_position = saved.origin + car_nodes[player_index].global_position - original[player_index].origin
			await RenderingServer.frame_post_draw
		camera.global_transform = saved
		for i in car_nodes.size(): car_nodes[i].global_transform = original[i]

func _warm_race_views() -> void:
	# A Metal pipeline can first be needed when the start straight falls
	# out of view, or the car crosses the grid probe. Present these variants
	# behind the loading screen before starting the simulation clock.
	var warm_sectors := FrameBudget.uses_metal() or RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var start_mode := camera_mode
	var lenses := ["chase","hood","tv","cockpit"]
	for lens: String in lenses:
		camera_mode = lens
		did_position_camera = false
		_update_visuals(0.0)
		_update_camera_hud()
		if lens == "chase" and warm_sectors:
			await _warm_track_views()
		if lens == "chase" and tyre_marks:
			if spray: spray.prime(camera)
			await tyre_marks.warm_up(camera)
			if spray: spray.reset_session()
		else:
			await RenderingServer.frame_post_draw
		# Visit both sides of the reflection boundary before the final
		# cockpit pass, so live mirrors always open on the real grid.
		if lens == "hood" and grid_probe and grid_probe.visible and warm_sectors:
			await _warm_probe_materials()
		# The cold budget starts with one mirror per frame. Give each visible
		# mirror a first render before the grid opens, without advancing physics.
		if lens == "cockpit" and is_instance_valid(cockpit_presentation):
			for i in range(1, cockpit_presentation.mirrors.size()):
				_update_visuals(0.0)
				await RenderingServer.frame_post_draw
	camera_mode = start_mode
	did_position_camera = false
	_update_visuals(0.0)
	_update_camera_hud()

var service_owner
var online_charge: Energy
var next_charge_retry_ms:=0

func _attach_online_charge() -> void:
	if not online_charge or not sim.player or not sim.player.is_player: return
	if sim.player.spec.id==online_charge.id:
		sim.player.online_charge=online_charge

func _save_service() -> bool:
	if online_charge:
		if online_charge.used==0.: return true
		if not service_owner.transact(func():return online_charge.store_trip(service_owner.data)):
			app.notify("Не удалось сохранить заряд. Проверь профиль и место на диске.")
			return false
		# Rebase after a successful write so results, rematch and exit cannot
		# bill the same interval twice. A failed write retains the old meter.
		online_charge=Energy.new(online_charge.id,service_owner.data)
		_attach_online_charge()
		return true
	if service_owner==null or network_session or sim==null or sim.player==null or not sim.player.service: return true
	if sim.player.service.save_run(service_owner): return true
	app.notify("Не удалось сохранить расход и износ. Проверь место на диске.")
	return false

func _new_recorder() -> void:
	if not network_session and sim.player and sim.player.is_player:
		var panel = sim.player.enable_driver_panel()
		if panel and is_instance_valid(cockpit_presentation):
			cockpit_presentation.panel = panel
			cockpit_presentation.equipment.last_revision = -1
	if network_session and sim.player and sim.player.is_player and source_car.id=="volt" and app.get("profile")!=null and source_car.id in app.profile.data.ownedCars:
		service_owner=app.profile
		online_charge=Energy.new(source_car.id,service_owner.data)
		_attach_online_charge()
	elif not network_session and app.get("profile")!=null:
		service_owner = app.profile
		if Energy.FLEET.has(source_car.id):
			var trip = Energy.new(source_car.id,service_owner.data)
			trip.plan(source_track,sim.laps,sim.player.powertrain.ecu,not session_kind.is_empty())
			sim.player.begin_service(service_owner.data.get("service",{}),trip)
	telemetry_clock = 0.0
	var setup: Dictionary = app.career.active_setup(source_car.id)
	telemetry = Telemetry.new(source_car.id,source_track.id,setup,{
		"conditions":{"ambient":25,"mode":sim.settings.mode,"transmission":sim.settings.get("transmission","auto")},
		"initialThermal":sim.player.thermal,
		"focus":Telemetry.focus(source_car,setup,app.workshop_section),
	})
	telemetry.begin_recording(sim.player)

func _reflection_step(station: float) -> int:
	var step := roundi((station - reflection_origin) * REFLECTION_STEPS / reflection_spacing)
	if sim.track.mode == "drag":
		return clampi(step, 0, (REFLECTION_CELLS - 1) * REFLECTION_STEPS)
	return posmod(step, REFLECTION_CELLS * REFLECTION_STEPS)

func _build_world(track_data: Dictionary) -> void:
	var renderer := RenderingServer.get_current_rendering_method()
	var is_apex_park := str(track_data.get("id", "")) == "apex-park"
	var hdr_park := is_apex_park and RenderProfile.forward()
	var is_port_aurora := str(track_data.get("id", "")) == "port-aurora"
	var is_drag_strip := str(track_data.get("id", "")) == "drag-strip"
	var environment := WorldEnvironment.new()
	var config := Environment.new()
	config.background_mode = Environment.BG_SKY
	race_sky = Sky.new()
	var atmosphere := ParkArt.sky_material()
	var capture_path := "res://assets/reflections/%s.jpg" % track_data.id
	if ResourceLoader.exists(capture_path):
		venue_reflection = load(capture_path)
		atmosphere.set_shader_parameter("surroundings", venue_reflection)
		atmosphere.set_shader_parameter("captured_horizon", true)
	var sectors_path := "res://assets/reflections/%s-sectors.jpg" % track_data.id
	if ResourceLoader.exists(sectors_path):
		sector_atlas = load(sectors_path)
	# Sample the open lane beyond the lights, never the underside of
	# the start arch or the chequered line directly below the camera.
	reflection_origin = sim.track.drag_start_s + 6.0 if sim.track.mode == "drag" else 12.0
	reflection_spacing = STRIP_CELL_LENGTH if sim.track.mode == "drag" else sim.track.length / REFLECTION_CELLS
	reflection_eyes.clear()
	if sector_atlas:
		# The exact eye positions used by bake_venue_reflections.gd.
		for index in REFLECTION_CELLS:
			var capture=sim.track.at(reflection_origin+reflection_spacing*index)
			reflection_eyes.append(Vector3(capture.x,capture.y+1.12,capture.z))
	if is_apex_park:
		atmosphere.set_shader_parameter("zenith", Color("1a5094"))
		atmosphere.set_shader_parameter("horizon", Color("b4d3e6"))
		atmosphere.set_shader_parameter("cloud_light", Color("fff5df"))
		atmosphere.set_shader_parameter("cloud_shadow", Color("879fbf"))
		atmosphere.set_shader_parameter("cloud_cover", .92)
	elif track_data.id == "sierra-alta":
		atmosphere.set_shader_parameter("cloud_map",SIERRA_CLOUDS)
		atmosphere.set_shader_parameter("zenith",Color("175797"))
		atmosphere.set_shader_parameter("horizon",Color("afcee6"))
		atmosphere.set_shader_parameter("lower",Color("91adbd"))
		atmosphere.set_shader_parameter("cloud_light",Color("fbf8ef"))
		atmosphere.set_shader_parameter("cloud_shadow",Color("647e9c"))
		atmosphere.set_shader_parameter("cloud_cover",.66)
		atmosphere.set_shader_parameter("cloud_scale",Vector2.ONE)
		atmosphere.set_shader_parameter("cloud_offset",Vector2.ZERO)
	elif is_port_aurora:
		atmosphere.set_shader_parameter("zenith", Color("145578"))
		atmosphere.set_shader_parameter("horizon", Color("f7c796"))
		atmosphere.set_shader_parameter("lower", Color("87a5aa"))
		atmosphere.set_shader_parameter("cloud_light", Color("ffdbab"))
		atmosphere.set_shader_parameter("cloud_shadow", Color("81788b"))
		atmosphere.set_shader_parameter("cloud_cover", .75)
		atmosphere.set_shader_parameter("cloud_scale", Vector2(.88, .92))
	elif is_drag_strip:
		atmosphere.set_shader_parameter("alpine_atlas", preload("res://scripts/roam/materials.gd").new().daylight())
		atmosphere.set_shader_parameter("port_evening", true)
		atmosphere.set_shader_parameter("zenith", Color("154893"))
		atmosphere.set_shader_parameter("horizon", Color("f7dabb"))
		atmosphere.set_shader_parameter("lower", Color("a6a394"))
		atmosphere.set_shader_parameter("cloud_light", Color("ffe0b9"))
		atmosphere.set_shader_parameter("cloud_shadow", Color("9ab0bb"))
		atmosphere.set_shader_parameter("cloud_cover", .78)
	ScenicHorizon.apply_sky(atmosphere, track_data.id)
	race_sky.process_mode = Sky.PROCESS_MODE_QUALITY
	race_sky.sky_material = atmosphere
	config.sky = race_sky
	config.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	config.ambient_light_energy = .36
	if is_apex_park:
		config.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		config.ambient_light_color = Color("c8d7e8")
		config.ambient_light_sky_contribution = 0.0
		config.ambient_light_energy = .36
		config.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if track_data.id == "sierra-alta":
		config.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		config.ambient_light_color = Color("b0c9e8")
		config.ambient_light_energy = .38
	config.fog_sky_affect = 0.0
	config.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	config.tonemap_white = 5.8 if renderer == "gl_compatibility" else 5.22
	config.tonemap_exposure = 1.014 if is_apex_park else .991
	config.fog_enabled = true
	config.fog_light_color = Color("a6becf") if not is_apex_park else Color("a7bdd3")
	config.fog_density = 0.00022 if not is_apex_park else 0.00029
	if track_data.id == "sierra-alta":
		config.fog_light_color = Color("afc8d8")
		config.fog_density = .00024
	if is_port_aurora:
		config.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		config.ambient_light_color = Color("bdcfd1")
		config.ambient_light_sky_contribution = 0.0
		config.ambient_light_energy = .38
		config.fog_light_color = Color("d9b393")
		config.fog_density = .00024
	elif is_drag_strip:
		config.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		config.ambient_light_sky_contribution = 0.0
		config.ambient_light_color = Color("acbdda")
		config.ambient_light_energy = .45
		config.fog_light_color = Color("f5c99d")
		config.fog_density = .00032
	# Preserve venue-specific fill colours. The sky's filtered hemisphere
	# now supplies the upward bounce instead of a uniform flat ambient.
	config.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	config.ambient_light_sky_contribution=.32 if is_port_aurora or is_drag_strip else .43
	# Forward+ sums sky and sun in HDR. Keep the sky from filling in the
	# shadow under the car without darkening the whole picture.
	config.ambient_light_energy *= 1.24 if not RenderProfile.forward() else (.83 if hdr_park else 1.00)
	config.fog_aerial_perspective=.164
	if RenderProfile.forward():
		# Fog blends against scene radiance before the film curve. A matching
		# density would veil nearby dark body panels in the linear pass.
		config.fog_density *= .51
		config.fog_light_energy = .84
		if not RenderProfile.matched():
			config.ambient_light_sky_contribution+=.145
			config.ambient_light_energy*=.94
			config.tonemap_white=5.62
			config.fog_aerial_perspective=.225
	config.fog_sun_scatter=.11
	environment.environment = config
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-33,-32,0) if not is_apex_park else ParkArt.SUN_ROTATION
	sun.light_color = Color("fff0d9") if not is_apex_park else Color("ffedcf")
	sun.light_energy = 1.46 if is_apex_park else 1.34
	if is_apex_park:
		sun.light_specular = .68
		sun.shadow_blur = 1.3
		atmosphere.set_shader_parameter("park_day_grade",true)
	if is_port_aurora:
		sun.rotation_degrees = Vector3(-16, -54, 0)
		sun.light_color = Color("ffcf98")
		sun.light_energy = 1.67
		sun.light_specular = .54
	elif track_data.id == "sierra-alta":
		sun.rotation_degrees = Vector3(-33, 56, 0)
		sun.light_color = Color("fff0dc")
		sun.light_energy = 1.40
		sun.light_specular = .46
	elif is_drag_strip:
		sun.rotation_degrees = Vector3(-17, 58, 0)
		sun.light_energy = 1.58
		sun.light_color = Color("ffce93")
		sun.light_specular = .56
	sun.light_angular_distance=.53
	sun.shadow_bias=.027
	sun.shadow_normal_bias=.71
	sun.directional_shadow_fade_start=.76
	if hdr_park:
		sun.light_energy *= 1.58
	else:
		sun.light_energy *= .986 if renderer == "gl_compatibility" else 1.63
	if RenderProfile.forward() and not RenderProfile.matched():
		# Let the grazing lobe reveal aggregate and wheel-polished patches.
		# The low sun at Port Aurora and the strip already hits at a glancing angle.
		var low_sun:bool=is_port_aurora or is_drag_strip
		sun.light_specular *= 1.12 if low_sun else 1.31
		sun.light_energy *= 1.05 if low_sun else 1.14
		if not low_sun:sun.light_color=Color("ffe5bf")
	atmosphere.set_shader_parameter("sun_direction", sun.basis.z.normalized())
	add_child(sun)
	var path := "res://assets/tracks/%s.glb" % track_data.id
	if ResourceLoader.exists(path):
		var circuit := (load(path) as PackedScene).instantiate() as Node3D
		add_child(circuit)
		if is_instance_valid(loading_card): await _loading_step("Устанавливаем объекты трассы", 59)
		Assets.apply_source_visibility(circuit)
		if track_data.id == "drag-strip":
			_bind_drag_tree(circuit)
		var exclude := ParkArt.replaces_instance if is_apex_park else SierraVenue.replaces_instance if track_data.id == "sierra-alta" else Callable()
		Assets.attach_track_instances(circuit,track_data.id,null,{},exclude)
		if is_apex_park:
			if is_instance_valid(loading_card): await _loading_step("Готовим покрытие и трибуны", 62)
			ParkArt.apply(circuit, track_data.id, str(app.settings.get("quality", "medium")), sim.track)
			var lamps := circuit.get_node_or_null("APEXParkVenue/GantryStartLights") as MultiMeshInstance3D
			if lamps:
				park_start_lights = lamps.multimesh
		elif track_data.id == "sierra-alta":
			SierraVenue.attach(circuit, sim.track, str(app.settings.get("quality", "medium")))
			sierra_venue = circuit.get_node_or_null("SierraAltaVenue") as Node3D
		elif track_data.id == "port-aurora":
			PortVenue.attach(circuit, sim.track, str(app.settings.get("quality", "medium")))
		elif track_data.id == "drag-strip":
			DragVenue.attach(circuit, sim.track, str(app.settings.get("quality", "medium")))
		if circuit.has_meta("spectator_motion"):
			spectator_motion = circuit.get_meta("spectator_motion")
		ScenicHorizon.attach(self, circuit, track_data.id)

		road_mesh = circuit.find_child("Mesh", true, false) as MeshInstance3D
		if road_mesh and road_mesh.mesh:
			road_source = road_mesh.mesh.surface_get_material(0)
			road_low_finish = road_source
			if (is_apex_park or is_port_aurora) and road_source is StandardMaterial3D:
				# Keep the inexpensive imported diffuse surface, not the wet-looking
				# highlight it produces in low-angle light on these two circuits.
				var dry_road := road_source.duplicate() as StandardMaterial3D
				dry_road.roughness = .96
				dry_road.metallic = 0.0
				dry_road.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				road_low_finish = dry_road
			road_finish = road_mesh.get_surface_override_material(0) as ShaderMaterial
			if not road_finish:
				if track_data.id == "sierra-alta":
					road_finish = SierraVenue.ALPINE.road_finish(sim.track,str(app.settings.quality),ParkArt)
				elif is_port_aurora:
					road_finish = PortVenue.HarborArt.road_finish(sim.track,str(app.settings.quality),ParkArt)
				else:
					road_finish = ParkArt._pavement(sim.track,str(app.settings.quality),is_apex_park)
			var tint := Color("eceff1") if track_data.id == "sierra-alta" else Color.WHITE
			# Procedural asphalt luminance was authored in the GL display space.
			# Adjust only the aggregate. Edge markings retain their own colour.
			if renderer != "gl_compatibility":
				tint *= Color("606569") if hdr_park else Color("899299")
			road_finish.set_shader_parameter("road_grain", ParkArt.PARK_AGGREGATE)
			road_finish.set_shader_parameter("surface_tint", tint)
			road_finish.set_shader_parameter("matte_track_finish", track_data.id in ["port-aurora", "sierra-alta"])
			_bind_road_edges(circuit)
		var baked_marks := circuit.find_child("racing-line-rubber-deposits",true,false) as Node3D
		if baked_marks: baked_marks.hide()
		tyre_marks = ParkTyreMarks.new(sim.track)
		add_child(tyre_marks)
		# Capture stationary scenery only, so cars never remain in the cubemap.
		for geometry: GeometryInstance3D in circuit.find_children("*", "GeometryInstance3D", true, false):
			if geometry.layers & 1:
				geometry.layers |= TRACK_REFLECTION_LAYER
		grid_probe = ReflectionProbe.new()
		grid_probe.name = "GridReflection"
		grid_probe.cull_mask = TRACK_REFLECTION_LAYER
		grid_probe.size = Vector3(112, 32, 112)
		var grid: Dictionary = sim.track.at(0)
		grid_probe.position = Vector3(grid.x, grid.y + 3.0, grid.z)
		grid_probe.intensity = .83
		grid_probe.box_projection = true
		grid_probe.origin_offset=Vector3(0,-1.57,0)
		grid_probe.visible = app.settings.quality == "cinematic" and RenderProfile.native_probe()
		add_child(grid_probe)
	spray = WheelSpray.new(sim.track, sun)
	add_child(spray)
	_apply_race_quality()

func _bind_road_edges(circuit: Node3D) -> void:
	var right := circuit.find_child("Mesh_002", true, false) as MeshInstance3D
	var left := circuit.find_child("Mesh_003", true, false) as MeshInstance3D
	if not right or not left or not right.mesh: return
	var paint := right.mesh.surface_get_material(0) as BaseMaterial3D
	if not paint or not paint.albedo_texture: return
	road_finish.set_shader_parameter("edge_paint", paint.albedo_texture)
	road_finish.set_shader_parameter("paint_edges", true)
	# Low uses the original imported road material. Its paint pass shares the
	# same road mesh and LOD, and renders before live tyre marks.
	road_edge_overlay = ShaderMaterial.new()
	road_edge_overlay.shader = preload("res://scripts/presentation/road_edge_overlay.gdshader")
	road_edge_overlay.set_shader_parameter("edge_paint", paint.albedo_texture)
	road_edge_overlay.set_shader_parameter("half_width", sim.track.half_width)
	road_edge_overlay.render_priority = -1
	right.hide()
	left.hide()

func _bind_drag_tree(circuit: Node3D) -> void:
	drag_tree_banks = preload("res://scripts/presentation/drag_timing_tree.gd").build(circuit,sim.track)
	drag_tree_last = Vector3i(-2,0,0)
	_set_drag_tree(-1,false)

func _set_drag_tree(phase: int, false_start: bool) -> void:
	if drag_tree_banks.is_empty(): return
	# Use staged positions, including reversed grid order on network clients.
	# Hold the assigned bank after launch even if the driver crosses the stripe.
	var flags := 0
	var occupied := 0
	if phase >= 0 and phase <= 3:
		for car in sim.cars:
			var lane := int(car.surface.lateral>0.)
			occupied |= 1<<lane
			if (false_start if car==sim.player else car.false_start):
				flags |= 1<<lane
	if drag_tree_lamps.is_empty() or phase in [0,1,2,3]:
		drag_tree_lamps = drag_tree_banks[int(sim.player.surface.lateral>0.)].lights
	var state := Vector3i(phase,flags,occupied)
	if state == drag_tree_last: return
	drag_tree_last = state
	for lane in 2:
		var bank: Dictionary = drag_tree_banks[lane]
		bank.stage.emission_energy_multiplier = 1.65 if occupied & (1<<lane) else 0.
		for i in 5:
			var lamp: StandardMaterial3D = bank.lights[i]
			var lit := (phase>=0 and phase<=3 and i<phase) or (phase==4 and i==3) or (i==4 and (flags & (1<<lane))!=0)
			lamp.albedo_color = lamp.emission if lit else Color("242830")
			lamp.emission_energy_multiplier = 2.7 if lit else 0.

func _apply_race_quality() -> void:
	var quality := str(app.settings.quality)
	var detailed := quality in ["high", "cinematic"]
	var is_sierra: bool = sim.track.id == "sierra-alta"
	var is_port: bool = sim.track.id == "port-aurora"
	race_sky.radiance_size = Sky.RADIANCE_SIZE_256 if quality == "cinematic" else (Sky.RADIANCE_SIZE_128 if detailed else Sky.RADIANCE_SIZE_64)
	var atmosphere := race_sky.sky_material as ShaderMaterial
	atmosphere.set_shader_parameter("draw_clouds", quality != "low" and atmosphere.get_shader_parameter("use_baked") != true)
	if is_sierra or is_port or sim.track.id == "apex-park":
		# On dense circuits, trim distant shadows as soon as
		# sustained frame time crosses the 60 FPS budget.
		frame_budget.configure_thresholds([0.0170,0.0195,0.0240],[0.0167,0.0182,0.0215])
	else:
		frame_budget.restore_default_thresholds()
	frame_budget.set_fps_limit(int(app.settings.get("fps",60)))
	if not bool(app.settings.get("adaptive",true)): frame_budget.reset()
	_apply_shadow_budget(quality)
	if is_sierra:
		_apply_sierra_frame_budget(quality)
		_restore_port_viewport()
	elif is_port:
		_restore_sierra_viewport()
		_apply_port_frame_budget(quality)
	else:
		_restore_sierra_viewport()
		_restore_port_viewport()
	sun_light.directional_shadow_blend_splits = true
	RenderProfile.daylight(sun_light,RenderProfile.tier("shadow-tier",quality))
	var env: Environment = get_world_3d().environment
	RenderProfile.environment(env,quality,false)
	if is_instance_valid(cockpit_presentation): cockpit_presentation.set_mirror_sky(env)
	if road_finish:
		road_finish.set_shader_parameter("use_bump", detailed)
		if RenderProfile.forward() and sector_atlas:
			var reflect_road:bool=detailed and not RenderProfile.matched() and RenderProfile.option("reflection") not in ["off","engine"]
			road_finish.set_shader_parameter("reflect_binder",reflect_road)
			road_finish.set_shader_parameter("road_survey",Vector3(reflection_origin,reflection_spacing,1. if sim.track.mode=="drag" else 0.))
			road_finish.set_shader_parameter("road_environment",sector_atlas)
			preload("res://scripts/presentation/circuit_irradiance.gd").bind([road_finish],sim.track.id)
		var imported_road: bool = quality == "low" and sim.track.id not in ["sierra-alta", "drag-strip"]
		road_mesh.set_surface_override_material(0, road_low_finish if imported_road else road_finish)
		road_mesh.material_overlay = road_edge_overlay if imported_road else null
	for paint in car_paints:
		paint.set_shader_parameter("detailed", detailed)
	if is_instance_valid(circuit_air):circuit_air.configure_circuit(quality,sun_light)
	if player_index>=0 and player_index<wheel_nodes.size() and sim.track.mode!="roam":
		Panels.configure(wheel_nodes[player_index],quality,get_world_3d().environment)
	if grid_probe:
		grid_probe.visible = quality == "cinematic" and RenderProfile.native_probe()
	if tyre_marks:
		tyre_marks.configure(RenderProfile.tier("marks",quality))
	if spray:
		spray.configure(RenderProfile.tier("particles",quality))

func _apply_shadow_budget(quality: String) -> void:
	quality=RenderProfile.tier("shadow-tier",quality)
	if not is_instance_valid(sun_light): return
	sun_light.shadow_enabled=quality!="low"
	var pinned:=not RenderProfile.option("shadow-tier").is_empty()
	sun_light.directional_shadow_max_distance=frame_budget.distance(quality,pinned)
	sun_light.directional_shadow_mode=frame_budget.shadow_mode(quality,pinned)
	# In four-split mode the old .28 first boundary went beyond the
	# second cascade. Keep split planes ordered even across tier changes.
	sun_light.directional_shadow_split_1 = .079 if sun_light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS else .28
	sun_light.directional_shadow_split_2 = .225
	sun_light.directional_shadow_split_3 = .52

# A specified scale is the user's ceiling, including supersampling. Adaptive
# scaling must never *raise* a deliberately low manual scale (50 or 67%).
static func target_scale(base:float,quality:String,adaptive_level:int)->float:
	var scale:=base
	if RenderProfile.option("scale").is_empty():
		if quality=="medium":scale=minf(scale,.92)
		elif quality=="low":scale=minf(scale,.82)
	var multiplier:float=[1.,.92,.84,.76][clampi(adaptive_level,0,3)]
	return maxf(minf(.68,base),scale*multiplier)

func _apply_sierra_frame_budget(quality: String) -> void:
	if is_instance_valid(sierra_venue): SierraVenue.apply_frame_budget(sierra_venue,quality,frame_budget.level if bool(app.settings.get("adaptive",true)) else 0)
	# Temporal reconstruction owns its history and scale. Never replace
	# FSR2 with a bilinear stretch behind the selected profile.
	var viewport := get_viewport()
	if not viewport or RenderProfile.temporal(viewport): return
	if not sierra_viewport_captured:
		sierra_saved_scaling_mode=viewport.scaling_3d_mode
		sierra_saved_scaling_scale=viewport.scaling_3d_scale
		sierra_saved_msaa=viewport.msaa_3d
		sierra_viewport_captured=true
	var adaptive_level: int = frame_budget.viewport_level(bool(app.settings.get("adaptive",true)))
	var scale:=target_scale(sierra_saved_scaling_scale,quality,adaptive_level) if not RenderProfile.pinned("scale") else sierra_saved_scaling_scale
	viewport.scaling_3d_mode=sierra_saved_scaling_mode if is_equal_approx(scale,sierra_saved_scaling_scale) else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=scale
	var manual_aa:=RenderProfile.pinned("aa") or (RenderProfile.forward() and str(app.settings.get("forward_aa","auto")) in ["2","4","8"])
	viewport.msaa_3d=Viewport.MSAA_DISABLED if not manual_aa and (quality=="low" or adaptive_level>=2) else sierra_saved_msaa

func _restore_sierra_viewport() -> void:
	if not sierra_viewport_captured: return
	var viewport := get_viewport()
	if viewport:
		viewport.scaling_3d_mode=sierra_saved_scaling_mode
		viewport.scaling_3d_scale=sierra_saved_scaling_scale
		viewport.msaa_3d=sierra_saved_msaa
	sierra_viewport_captured=false

func _apply_port_frame_budget(quality: String) -> void:
	var viewport := get_viewport()
	if not viewport or RenderProfile.temporal(viewport): return
	if not port_viewport_captured:
		port_saved_scaling_mode=viewport.scaling_3d_mode
		port_saved_scaling_scale=viewport.scaling_3d_scale
		port_saved_msaa=viewport.msaa_3d
		port_viewport_captured=true
	var adaptive_level: int = frame_budget.viewport_level(bool(app.settings.get("adaptive",true)))
	var scale:=target_scale(port_saved_scaling_scale,quality,adaptive_level) if not RenderProfile.pinned("scale") else port_saved_scaling_scale
	viewport.scaling_3d_mode=port_saved_scaling_mode if is_equal_approx(scale,port_saved_scaling_scale) else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=scale
	var manual_aa:=RenderProfile.pinned("aa") or (RenderProfile.forward() and str(app.settings.get("forward_aa","auto")) in ["2","4","8"])
	viewport.msaa_3d=Viewport.MSAA_DISABLED if not manual_aa and (quality=="low" or adaptive_level>=2) else port_saved_msaa

func _restore_port_viewport() -> void:
	if not port_viewport_captured: return
	var viewport := get_viewport()
	if viewport:
		viewport.scaling_3d_mode=port_saved_scaling_mode
		viewport.scaling_3d_scale=port_saved_scaling_scale
		viewport.msaa_3d=port_saved_msaa
	port_viewport_captured=false

func _exit_tree() -> void:
	triggers.close()
	orbit.cancel()
	frame_budget.restore_pacing()
	if is_instance_valid(app): _save_service()
	if online_charge and sim and sim.player and sim.player.online_charge==online_charge:
		sim.player.online_charge=null
	_restore_sierra_viewport()
	_restore_port_viewport()

func _build_cars() -> void:
	# Keep geometry resident for late joins, even if the room started with stock cars.
	if not _network_coachwork and app.get("online_session") and app.online_session.link:
		_network_coachwork=load(preload("res://traccia/form.gd").ASSET)
	if sim is NativeRace and not sim.contacts_sampled.is_connected(_sample_contacts):
		sim.contacts_sampled.connect(_sample_contacts)
	if is_instance_valid(cockpit_presentation):
		if is_instance_valid(driving_notices):driving_notices.hint.hide()
		cockpit_presentation.shutdown()
		remove_child(cockpit_presentation)
		cockpit_presentation.queue_free()
		cockpit_presentation=null
	for node in car_nodes:
		if is_instance_valid(node):
			node.queue_free()
	car_nodes.clear()
	car_paints.clear()
	wheel_nodes.clear()
	player_index = 0
	player_glazing.clear()
	glazing_in_cabin=false
	visual_roster_signature = _roster_signature()
	for index in sim.cars.size():
		if is_instance_valid(loading_card):
			if sim.track.mode=="roam":
				await _loading_step("Готовим машину",83.)
			else:
				await _loading_step("Машины на стартовой решётке   %d / %d" % [index+1,sim.cars.size()], 65.0+25.0*index/sim.cars.size())
		_append_car(sim.cars[index],index)

static func _car_scene(vehicle)->String:
	# A human in the next lane uses the same shell, glass, wheels and
	# detail packages as in their garage. Only the local cockpit gets
	# interactive displays, dashboard audio and mirror cameras.
	var variant:="player" if vehicle.is_player or vehicle.online_driver else "race"
	return "res://assets/cars/%s-%s.glb"%[vehicle.spec.id,variant]

const Livery=preload("res://scripts/presentation/livery.gd")

func _update_paint(vehicle,binding:Dictionary,index:int):
	if binding.has("traccia"):return
	if binding.get("display_style",-1)!=vehicle.style_index:
		binding.display_style=vehicle.style_index
		Livery.apply(binding.shell_paints,vehicle.spec,vehicle.style_index,binding.get("film_state",{}))
	if binding.get("display_paint",-1)==index:return
	vehicle.paint_index=index
	binding.display_paint=index
	for paint:ShaderMaterial in binding.shell_paints:
		paint.set_shader_parameter("paint_color",app.paint_color(vehicle.spec.id,index))
		if paint.next_pass:paint.next_pass.set_shader_parameter("paint_color",app.paint_color(vehicle.spec.id,index))

func _append_car(vehicle,index:int) -> void:
	var id: String = str(vehicle.spec.id)
	if vehicle.is_player:
		player_index = index
	if id=="traccia":
		var base=Node3D.new()
		add_child(base)
		var rig=preload("res://traccia/rig.gd").new().build(base,vehicle,self)
		if vehicle.is_player:player_glazing=rig.valley_glass
		for pane:ShaderMaterial in rig.valley_glass:
			pane.set_shader_parameter("venue_reflection",sector_atlas if sector_atlas else venue_reflection)
			if sector_atlas:pane.set_shader_parameter("sector_eyes",reflection_eyes)
		if sector_atlas:
			rig.reflection_finishes=rig.valley_glass
			rig.reflection_step=-1
		car_nodes.append(base)
		wheel_nodes.append(rig)
		return
	var detailed:bool=vehicle.is_player or vehicle.online_driver
	var path := _car_scene(vehicle)
	if not ResourceLoader.exists(path):
		path = "res://assets/cars/%s.glb" % id
	var root := Node3D.new()
	add_child(root)
	var visual := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(visual)
	var contact_finish: ShaderMaterial
	# Blackstone receivers already use the four sprung tyre contacts.
	# Keep the plane for rivals and circuits without that field.
	if (not vehicle.ghost or vehicle.online_driver) and not (sim.track.mode=="roam" and vehicle.is_player):
		contact_finish = Assets.contact_material()
		var footprint := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(float(vehicle.spec.body.W) * 1.14, float(vehicle.spec.body.L) * 1.06)
		footprint.mesh = plane
		footprint.position.y = .004
		footprint.material_override = contact_finish
		footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(footprint)
	Assets.apply_source_visibility(visual)
	var coach=preload("res://scripts/presentation/coachwork.gd")
	var paint_quality:String=app.settings.get("quality","medium")
	coach.fit(visual,id,false,detailed,paint_quality)
	var reflection_texture := sector_atlas if sector_atlas else venue_reflection
	var mirrors := Glazing.mirror_finish(reflection_texture, false)
	var glass := Glazing.apply(visual, false, reflection_texture, mirrors)
	if vehicle.is_player:
		player_glazing=glass
		var cabin=CockpitPresentation.new()
		add_child(cabin)
		cabin.configure_quality(app.settings.get("quality","medium"))
		# The GT and S1 have an extra import root. On rough ground the
		# panes, control frame and sweep must roll with the sprung shell.
		var shell_frame:Node3D=VehicleGeometry._contract_node(visual) if sim.track.mode=="roam" else null
		if cabin.setup(shell_frame if shell_frame else visual,vehicle.spec):
			cockpit_presentation=cabin
			cabin.audio_settings=app.settings
			if network_session or not vehicle.driver_panel:
				cabin.panel.locked=true
			else:
				cabin.panel=vehicle.driver_panel
			# Moving panes have their own clipping uniforms and must also
			# receive the current sector after the side glass is lowered.
			for window in cabin.window_surfaces:
				glass.append(window.material)
			cabin.main_camera=camera
		else:
			remove_child(cabin)
			cabin.free()
	var paints := {}
	var tail_lights := {}
	var panel:MeshInstance3D
	var panel_finish:ShaderMaterial
	var rest_mesh:Mesh
	var dent_mesh:Mesh
	var reverse_lights:={}
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var original := mesh.get_active_material(surface) as StandardMaterial3D
			if original and original.resource_name in ["lamp_tailEmitter","Ruby LED guide","S1 brake filament"]:
				if not tail_lights.has(original):
					var tail := original.duplicate() as StandardMaterial3D
					tail.emission_enabled = true
					tail.emission = Color("ff1e0e")
					if original.resource_name == "S1 brake filament":
						tail.albedo_color = Color("ff7558")
						tail.emission = Color("ff6443")
					tail.emission_energy_multiplier = .42
					tail_lights[original] = tail
				mesh.set_surface_override_material(surface,tail_lights[original])
			elif original and original.resource_name=="lamp_reverseLens":
				if not reverse_lights.has(original):
					var white:=original.duplicate() as StandardMaterial3D
					white.emission_enabled=true
					white.emission=Color("f1f8ff")
					white.emission_energy_multiplier=0.
					reverse_lights[original]=white
				mesh.set_surface_override_material(surface,reverse_lights[original])
			elif original and original.resource_name == "exterior_paint":
				var original_mesh:Mesh=mesh.mesh
				var formed:bool=coach.mount(mesh,id,not detailed or (id in ["pinnacle","stratos","apex-gt"] and paint_quality=="low"))
				var key=mesh if formed else original
				if not paints.has(key):
					var color: Color = original.albedo_color
					if vehicle.is_player:color=app.paint_color(id)
					elif vehicle.online_driver or vehicle.paint_index>0:color=app.paint_color(id,vehicle.paint_index)
					var finish := Assets.car_paint(original, color, reflection_texture, false, app.settings.quality in ["high","cinematic"], id)
					car_paints.append(finish)
					paints[key] = finish
					if formed:
						panel=mesh
						panel_finish=finish
						# Keep the original LOD chain and shadow geometry until the
						# first dent. No mesh decoding or loads during a contact.
						rest_mesh=original_mesh
						dent_mesh=mesh.mesh
						mesh.mesh=rest_mesh
						finish.set_shader_parameter("sheet",false)
				mesh.set_surface_override_material(surface, paints[key])
	var binding: Dictionary=VehicleGeometry.bind(visual,vehicle.spec)
	if vehicle.is_player and is_instance_valid(cockpit_presentation):
		cockpit_presentation.fit_wipers(id,binding.model,glass)
	Assets.finish_wheels(visual, id, true)
	var trim=preload("res://scripts/presentation/shell_trim.gd")
	trim.install(binding.model,id,false)
	if vehicle.is_player:trim.tyres(binding)
	if contact_finish:
		binding.contact_finish=contact_finish
		var geometry: Dictionary = binding.geometry
		contact_finish.set_shader_parameter("axles",Vector4(geometry.track * .5,
			geometry.get("rear_track",geometry.track) * .5,geometry.axles_z[0],geometry.axles_z[1]))
	if sim.track.mode == "roam":
		binding.landscape_finishes = paints.values() + [mirrors] + glass
		if vehicle.online_driver and not vehicle.is_player:binding.valley_glass=glass
	binding.shell_paints = paints.values()
	if vehicle.is_player:vehicle.style_index=Livery.read(app.settings,id)
	binding.display_style=vehicle.style_index
	binding.film_state=preload("res://scripts/presentation/factory_film.gd").bind(visual,id) if detailed else {}
	Livery.apply(binding.shell_paints,vehicle.spec,vehicle.style_index,binding.film_state)
	binding.press_panel=panel
	binding.press_material=panel_finish
	binding.rest_mesh=rest_mesh
	binding.dent_mesh=dent_mesh
	binding.display_paint=vehicle.paint_index
	if network_session:binding.seat_key=_seat_key(vehicle)
	binding.tail_lights = tail_lights.values()
	binding.braking = false
	binding.reversing=false
	binding.reverse_lights=reverse_lights.values()
	if id=="aurora" and binding.reverse_lights.is_empty():binding.reverse_lights.append(trim.reverse_insert(binding.model))
	binding.wear=preload("res://scripts/presentation/contact_finish.gd").new()
	if sector_atlas:
		var finishes := glass.duplicate()
		finishes.append(mirrors)
		finishes.append_array(paints.values())
		for finish:ShaderMaterial in finishes:
			finish.set_shader_parameter("sector_eyes",reflection_eyes)
		preload("res://scripts/presentation/circuit_irradiance.gd").bind(binding.shell_paints,sim.track.id)
		binding.reflection_finishes = finishes
		binding.reflection_step = -1
	# Repacking an arriving driver's suspension into a skeleton can block
	# steering for hundreds of milliseconds. Use the same solved parts in
	# their authored hierarchy for a live arrival. Batch the initial grid
	# while the loading screen still owns the frame.
	var arriving:bool=vehicle.online_driver and not vehicle.is_player and not is_instance_valid(loading_card)
	binding.render_batch={} if arriving or "--no-rig-batching" in OS.get_cmdline_user_args() else VehicleRenderBatch.create(binding)
	if vehicle.is_player and is_instance_valid(cockpit_presentation):
		cockpit_presentation.isolate_player_from_mirrors()
	VehicleRenderBatch.prepare_race(binding,vehicle.is_player and id in ["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"] and is_instance_valid(cockpit_presentation))
	wheel_nodes.append(binding)
	if vehicle.is_player and sim.track.mode!="roam":
		Panels.configure(binding,app.settings.quality,get_world_3d().environment)
	car_nodes.append(root)

func _seat_key(vehicle)->String:
	return "%d/%s/%d/%d"%[vehicle.nid,vehicle.spec.id,int(vehicle.is_player),int(vehicle.online_driver)]

func _roster_signature() -> String:
	var entries: Array = []
	for vehicle in sim.cars:entries.append([_seat_key(vehicle),vehicle.paint_index,vehicle.style_index])
	return JSON.stringify(entries)

func _sync_grid_models() -> void:
	# A late join must not unload the cockpit, mirror viewports and all
	# eight cars under the driver's camera. Preserve rigs by seat, not index.
	if player_index>=wheel_nodes.size() or sim.player==null or not sim.player.is_player or wheel_nodes[player_index].get("seat_key")!=_seat_key(sim.player):
		_build_cars()
		return
	var rigs:Dictionary={}
	for i in car_nodes.size():
		rigs[wheel_nodes[i].seat_key]=[car_nodes[i],wheel_nodes[i]]
	car_nodes.clear()
	wheel_nodes.clear()
	for i in sim.cars.size():
		var vehicle=sim.cars[i]
		var key:=_seat_key(vehicle)
		if vehicle.is_player:player_index=i
		if rigs.has(key):
			if vehicle.online_driver and not vehicle.is_player:
				_update_paint(vehicle,rigs[key][1],vehicle.paint_index)
			car_nodes.append(rigs[key][0])
			wheel_nodes.append(rigs[key][1])
			rigs.erase(key)
		else:_append_car(vehicle,i)
	for rig in rigs.values():
		for paint in rig[1].shell_paints:car_paints.erase(paint)
		rig[0].hide()
		rig[0].queue_free()
	visual_roster_signature=_roster_signature()

func _roster_changed(_roster: Dictionary) -> void:
	_attach_online_charge()
	if _roster_signature()!=visual_roster_signature:
		_sync_grid_models()
		if is_instance_valid(minimap):
			minimap.configure(source_track,sim.cars,sim.player,sim.drag_distance_m)
		if is_instance_valid(hud):
			_update_camera_hud()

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
	driving_notices = DrivingNotices.new()
	hud.add_child(driving_notices)
	standings_panel = RaceInstruments.floating(hud,Rect2(HUD_LEFT,HUD_TOP,301,78))
	standings_panel.name = "PositionAndLap"
	var place_caption := UI.label("ПОЗИЦИЯ",16)
	UI.place(place_caption,standings_panel,Rect2(2,1,135,22))
	position_label = _angled_label("",40,RaceInstruments.LIGHT,825)
	UI.place(position_label,standings_panel,Rect2(0,19,64,55))
	field_label = _angled_label("",24,RaceInstruments.COOL,620)
	UI.place(field_label,standings_panel,Rect2(39,32,84,35))
	_hud_slash(standings_panel,Vector2(113,37),48.0)
	lap_caption = UI.label("",16)
	UI.place(lap_caption,standings_panel,Rect2(142,1,125,22))
	lap_label = _angled_label("",33,RaceInstruments.LIGHT,735)
	UI.place(lap_label,standings_panel,Rect2(138,25,149,44))
	for caption in [place_caption,lap_caption]:
		caption.add_theme_font_override("font",UI.font(695))
	for label in [place_caption,lap_caption,field_label]:
		RaceInstruments.ink(label,RaceInstruments.COOL)
	for label in [position_label,lap_label]:RaceInstruments.ink(label)
	order_panel = RaceInstruments.floating(hud,Rect2(HUD_LEFT,119,230,92))
	order_panel.name = "RaceOrder"
	order_names.clear()
	order_positions.clear()
	order_bands.clear()
	for index in 3:
		var top := index*31
		var band := ColorRect.new()
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(band,order_panel,Rect2(1,top+6,3,18))
		order_bands.append(band)
		var rank := _angled_label("",18,UI.ON_PRIMARY,780)
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.place(rank,order_panel,Rect2(6,top+3,36,26))
		RaceInstruments.ink(rank)
		order_positions.append(rank)
		var driver := UI.label("",18)
		driver.add_theme_font_override("font",UI.font(650))
		driver.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		driver.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.place(driver,order_panel,Rect2(50,top,168,30))
		RaceInstruments.ink(driver)
		order_names.append(driver)
	timing_panel = RaceInstruments.floating(hud,Rect2(HUD_RIGHT-287,HUD_TOP,287,80))
	var timing_caption := UI.label("ВРЕМЯ ЗАЕЗДА" if sim.settings.mode == "drag" else "ВРЕМЯ КРУГА",16)
	timing_caption.add_theme_font_override("font",UI.font(690))
	timing_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	RaceInstruments.ink(timing_caption,RaceInstruments.COOL)
	UI.place(timing_caption,timing_panel,Rect2(0,1,284,22))
	time_label = _angled_label("0:00.000",36,UI.TEXT,740)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	RaceInstruments.ink(time_label)
	UI.place(time_label,timing_panel,Rect2(0,21,284,48))
	best_label = UI.label("",17,UI.WHITE)
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_shadow(best_label)
	UI.place(best_label,timing_panel,Rect2(0,72,284,26))
	minimap = TrackMap.new()
	minimap.name = "CircuitMap"
	UI.place(minimap,hud,Rect2(0,0,320,186))
	minimap.configure(source_track,sim.cars,sim.player,sim.drag_distance_m)
	instruments = RaceInstruments.new()
	instruments.name = "Tachometer"
	UI.place(instruments,hud,Rect2(Vector2(1920,HUD_BOTTOM)-RaceInstruments.SIZE,RaceInstruments.SIZE))
	start_panel = _hud_plate(Rect2(828,190,264,78),Color("131d27d0"),23)
	start_lights.clear()
	light_on = UI.box(Color("ff3936"),Color("ffbdb2"),18)
	drag_amber = UI.box(Color("ffad39"),Color("ffe2a2"),18)
	light_off = UI.box(Color("424952"),Color("717d87"),18)
	for index in 5:
		var lamp := Panel.new()
		lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(lamp,start_panel,Rect2(0,22,34,34))
		start_lights.append(lamp)
	drag_go_label = _angled_label("СТАРТ", 34, Color("91f5a8"), 750)
	drag_go_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_go_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	drag_go_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(drag_go_label, start_panel, Rect2(Vector2.ZERO, start_panel.size))
	drag_start_message = _angled_label("",17,UI.WHITE,730)
	drag_start_message.name = "DragStartMessage"
	drag_start_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_start_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	drag_start_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(drag_start_message,start_panel,Rect2(0,49,start_panel.size.x,24))
	displayed_lights = -2
	center_label = _angled_label("",23,UI.WHITE,650)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_shadow(center_label)
	UI.place(center_label,hud,Rect2(695,191,530,66))
	drift_goal_panel = null
	if session_kind.is_empty() and sim.player.is_player and float(event.get("driftTargetSeconds",0.0)) > 0.0:
		drift_goal_panel = RaceInstruments.floating(hud,Rect2(HUD_LEFT,965,345,82))
		var goal_caption := UI.label("ВРЕМЯ В ЗАНОСЕ",15)
		RaceInstruments.ink(goal_caption)
		UI.place(goal_caption,drift_goal_panel,Rect2(0,4,284,25))
		drift_goal_readout = _angled_label("",24,RaceInstruments.ACCENT,690)
		drift_goal_readout.name = "DriftGoalReadout"
		RaceInstruments.ink(drift_goal_readout,RaceInstruments.GUIDE)
		UI.place(drift_goal_readout,drift_goal_panel,Rect2(0,28,300,30))
		drift_goal_bar = ProgressBar.new()
		drift_goal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drift_goal_bar.show_percentage = false
		drift_goal_bar.max_value = float(event.driftTargetSeconds)
		drift_goal_bar.step = 0.0
		drift_goal_bar.add_theme_stylebox_override("background",UI.rail(RaceInstruments.RIM))
		drift_goal_bar.add_theme_stylebox_override("fill",UI.rail(RaceInstruments.GUIDE))
		UI.place(drift_goal_bar,drift_goal_panel,Rect2(0,65,283,5))
	sensor_panel = RaceInstruments.floating(hud,Rect2(HUD_LEFT,874,480,98))
	sensor_panel.visible = not session_kind.is_empty()
	sensor_label = UI.label("",16,UI.TEXT)
	RaceInstruments.ink(sensor_label)
	UI.place(sensor_label,sensor_panel,Rect2(0,6,472,85))
	pause_button = UI.button("Пауза",_pause)
	RaceInstruments.action(pause_button)
	UI.place(pause_button,hud,Rect2(48,HUD_TOP,90,42))
	finish_button = null
	if not session_kind.is_empty():
		finish_button = UI.button("Завершить сессию",sim.finish_session)
		RaceInstruments.action(finish_button)
		UI.place(finish_button,hud,Rect2(1614,320,281,44))
	_update_camera_hud()
	_update_hud()

func _hud_plate(rect: Rect2, color: Color, shear: float) -> Control:
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(panel,hud,rect)
	RaceInstruments.surface(panel,color,shear)
	return panel

func _angled_label(value: String, font_size: int, color: Color, weight: int) -> Label:
	var label := UI.label(value,font_size,color)
	label.add_theme_font_override("font",RaceInstruments.italic(weight))
	return label

func _hud_shadow(label: Label) -> void:
	RaceInstruments.ink(label)

func _hud_slash(parent: Control,center: Vector2,length: float) -> void:
	var slash := ColorRect.new()
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slash.color = RaceInstruments.GUIDE
	UI.place(slash,parent,Rect2(center-Vector2(0,length*0.5),Vector2(2,length)))
	slash.pivot_offset = Vector2(1,length*0.5)
	slash.rotation = PI/7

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
			RaceInstruments.action(button)
			button.add_theme_font_size_override("font_size",34 if info[2]=="steer" else 23)
			button.button_down.connect(_touch.bind(info[2],info[3]))
			button.button_up.connect(_touch.bind(info[2],0.0))
			UI.place(button,touch_panel,info[1])

func _touch(key: String,value: float) -> void:
	touch_input[key] = value

func _audio() -> void:
	native_audio = preload("res://scripts/audio/native_audio.gd").new()
	add_child(native_audio)
	native_audio.configure(source_car,app.settings)
	if sim.player and sim.player.network_stock:sim.player_contact.connect(native_audio.contact_event)

func _update_audio_monitor() -> void:
	if not is_instance_valid(audio_monitor) or not audio_monitor.visible: return
	if visual_time<audio_monitor_at: return
	audio_monitor_at=visual_time+.22
	audio_monitor.get_node("Readings").text = native_audio.diagnostics(sim.player)

func _toggle_audio_monitor() -> void:
	if is_instance_valid(audio_monitor):
		audio_monitor.visible=not audio_monitor.visible
		return
	audio_monitor=PanelContainer.new()
	audio_monitor.mouse_filter=Control.MOUSE_FILTER_IGNORE
	audio_monitor.position=Vector2(24.0,205.0)
	audio_monitor.z_index=15
	var readings := Label.new()
	readings.name="Readings"
	readings.add_theme_font_size_override("font_size",14)
	audio_monitor.add_child(readings)
	add_child(audio_monitor)

# Opt-in CPU spans for the renderer comparison. The simulation includes
# fixed contacts and spray. These are nested timings, never frame totals.
# Optional lens only for a controlled three-mirror inspection.
var inspection_fov:=clampf(float(RenderProfile.option("cabin-fov","0")),0.,130.)
var road_lamps:=preload("res://scripts/presentation/road_optics.gd").new()
const CircuitWind=preload("res://scripts/presentation/apex_park_wind.gd")
var _wind_eye:=Vector3.ZERO
var _wind_clock:=-1.
var _wind_previous:=true

func _wind_materials()->Array:
	return CircuitWind.materials()

func _wind_motion(cut:bool)->void:
	var viewport:=get_viewport()
	var temporal:=viewport and RenderProfile.temporal(viewport) and RenderProfile.enabled("airtime",true)
	if not temporal and not _wind_previous:return
	var eye:=camera.get_camera_transform().origin
	var clock:float=spray.air.time
	var dt:=0.
	# A stationary camera has no way to distinguish the two vertex
	# evaluations. Use current deformation for both rather than delaying
	# the visible pose. Reject teleports and time discontinuities.
	if temporal and _wind_previous and not cut and _wind_clock>=0. and eye.distance_squared_to(_wind_eye)>.000004:
		if clock>_wind_clock and clock-_wind_clock<.135:dt=clock-_wind_clock
	var packed:=Vector4(_wind_eye.x,_wind_eye.y,_wind_eye.z,dt)
	for m in _wind_materials():
		if m:m.set_shader_parameter("breeze_previous",packed)
	_wind_eye=eye
	_wind_clock=clock
	_wind_previous=temporal

var render_timing := RenderProfile.enabled("timing",false)
var render_spans := PackedInt64Array([0,0,0,0,0,0,0,0])
# CPU submission intervals in microseconds, only when --render-timing=on.
# Pose transport, suspension, coatings, batch transforms, deposited rubber.
var car_spans := PackedInt64Array([0,0,0,0,0])
func _process(delta: float) -> void:
	if sim == null:
		return
	if network_session and network_session.net and network_session.net.ready_request>0:
		network_session.net.ready_to_drive()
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
	# The offline pause menu owns the input. Preserve the last frame unless
	# a settings change requests a new camera pose; networking still ticks.
	if sim.state == "paused" and not network_session and is_instance_valid(pause_panel):
		if not did_position_camera:
			_update_visuals(0.0)
			_update_hud()
		return
	visual_time += minf(delta,0.1)
	if is_instance_valid(performance_panel) and performance_panel.visible:
		_update_performance_panel(delta)
	var quality := str(app.settings.quality)
	var is_sierra: bool = sim.track.id == "sierra-alta"
	var is_port: bool = sim.track.id == "port-aurora"
	var adaptive: bool = bool(app.settings.get("adaptive",true)) and (quality!="low" or is_sierra or is_port)
	if sim.state == "racing": frame_budget.observe_swap(delta)
	if frame_budget.tick(delta,adaptive):
		_apply_shadow_budget(quality)
		if is_sierra: _apply_sierra_frame_budget(quality)
		elif is_port: _apply_port_frame_budget(quality)
	var pad:=_primary_gamepad()
	if reset_hold>=0.:
		if pad<0 or not Input.is_joy_button_pressed(pad,JOY_BUTTON_B) or is_instance_valid(pause_panel):reset_hold=-1.
		else:
			reset_hold+=delta
			if reset_hold>=.65:
				pulses.reset=true
				reset_hold=-1.
	controls = _driving_input(pad)
	controls.merge(pulses,true)
	pulses.clear()
	if not sim.player.is_player:
		controls = {}
	if is_instance_valid(pause_panel):
		controls = {"throttle":0.0,"brake":1.0,"steer":0.0,"handbrake":false,"reverse":false}
	var sim_start := 0
	if render_timing:
		render_spans.fill(0)
		car_spans.fill(0)
		if spray:
			spray.profile=true
			spray.tick_us.fill(0)
		sim_start=Time.get_ticks_usec()
	if network_session:
		network_session.step(delta,controls)
	else:
		sim.step(delta,controls)
	if driving_focus and sim.player and sim.player.is_player and sim.state in ["racing","countdown"] and not results_shown and not is_instance_valid(pause_panel) and not is_instance_valid(app.get("popup")) and not is_instance_valid(loading_card):
		triggers.update(pad,sim.player,app.settings)
	else:
		triggers.close()
	if sim.player and sim.player.notice_seconds>0. and sim.player.control_notice!="" and not results_shown and not is_instance_valid(pause_panel):
		if app.settings.get("notices",true) and app.has_method("notify"):
			app.notify(sim.player.control_notice)
		sim.player.control_notice=""
	if render_timing:render_spans[0]=Time.get_ticks_usec()-sim_start
	if not results_shown and not network_session and sim.state=="racing" and _depleted() and sim.player.speed<.8:
		_pause()
	# The finish signal is synchronous and may already have replaced the race HUD.
	if results_shown:
		return
	if sim.player==null or sim.cars.is_empty() or (network_session and sim.state=="idle"):
		if network_session: _return_online_lobby()
		return
	var elapsed: float = sim.race_clock-telemetry_clock
	if elapsed>0 and not session_kind.is_empty():
		telemetry.update(elapsed,sim.player)
	telemetry_clock = sim.race_clock
	var present_start := Time.get_ticks_usec() if render_timing else 0
	_update_visuals(delta)
	if render_timing:render_spans[1]=Time.get_ticks_usec()-present_start
	_update_hud()
	if native_audio:
		native_audio.air_sample=spray.air._channel(sim.player.pos,spray.air.ambient(sim.player.pos)) if spray else Vector3.ZERO
		native_audio.set_paused(sim.state=="paused" or is_instance_valid(pause_panel))
		native_audio.apply_camera(camera_mode)
		native_audio.update_vehicle(sim.player,sim.cars,delta,{
			"position":camera.global_position,"right":camera.global_basis.x,"forward":-camera.global_basis.z,
			"lights":sim.lights,"state":sim.state,"player_finished":not sim.is_engineering_session() and sim.player.is_player and sim.player.finished,
			"window":maxf(cockpit_presentation.switches.window_left,cockpit_presentation.switches.window_right) if is_instance_valid(cockpit_presentation) else 0.0})
		_update_audio_monitor()
	if sim.state=="finished" and not results_shown:
		_finished(sim.results())

func _primary_gamepad() -> int:
	var pads := Input.get_connected_joypads()
	if active_pad>=0 and (active_pad in pads or pads.is_empty()):return active_pad
	return pads[0] if not pads.is_empty() else -1

func _driving_input(gamepad: int) -> Dictionary:
	# The existing native tyre model uses positive steering for driver-right.
	var steer := float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var gas := maxf(float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)),float(touch_input.get("throttle",0.0)))
	var brake := maxf(float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)),float(touch_input.get("brake",0.0)))
	var handbrake := Input.is_physical_key_pressed(KEY_SPACE)
	if gamepad >= 0:
		var stick := Input.get_joy_axis(gamepad,JOY_AXIS_LEFT_X)
		if is_zero_approx(steer) and absf(stick) > GAMEPAD_STICK_DEAD_ZONE:
			steer = signf(stick)*remap(absf(stick),GAMEPAD_STICK_DEAD_ZONE,1.0,0.0,1.0)
		var throttle_axis:=Input.get_joy_axis(gamepad,JOY_AXIS_TRIGGER_RIGHT)
		var brake_axis:=Input.get_joy_axis(gamepad,JOY_AXIS_TRIGGER_LEFT)
		if throttle_axis>.035:gas=maxf(gas,minf(1.,throttle_axis))
		if brake_axis>.035:brake=maxf(brake,minf(1.,brake_axis))
		handbrake = handbrake or Input.is_joy_button_pressed(gamepad,JOY_BUTTON_X)
	return {"throttle":gas,"brake":brake,"steer":clampf(steer+float(touch_input.get("steer",0.0)),-1.0,1.0),"handbrake":handbrake or bool(touch_input.get("handbrake",false)),"reverse":sim.player.reverse}

func _queue_gamepad_shift(button: InputEventJoypadButton, gamepad: int) -> bool:
	if not button.pressed or gamepad < 0 or button.device != gamepad or sim == null or sim.player == null or not sim.player.is_player:
		return false
	if results_shown or is_instance_valid(loading_card) or is_instance_valid(pause_panel) or is_instance_valid(app.popup):
		return false
	if button.button_index == JOY_BUTTON_LEFT_STICK:
		pulses.ignition=true
	elif button.button_index == JOY_BUTTON_DPAD_DOWN:
		pulses.neutral=true
	elif button.button_index == JOY_BUTTON_X:
		pulses.lever_press=true
	elif button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		pulses.shift_up = true
	elif button.button_index == JOY_BUTTON_LEFT_SHOULDER:
		pulses.shift_down = true
	else:
		return false
	return true

func _update_car_finishes(wheels: Dictionary, vehicle) -> void:
	if not wheels.has("shell_paints"):
		return
	var body: Transform3D = wheels.model.global_transform
	var up := body.basis.y.normalized()
	var plane := Vector4(up.x,up.y,up.z,-up.dot(body.origin))
	for paint: ShaderMaterial in wheels.shell_paints:
		paint.set_shader_parameter("ground_plane",plane)
		if paint.next_pass:paint.next_pass.set_shader_parameter("ground_plane",plane)
	if wheels.has("contact_finish"):
		var weight:=Vector4.ZERO
		for i in 4:
			weight[i]=smoothstep(.007,.161,float(vehicle.wheel_load_ratio[i])*float(vehicle.contact[i/2]))
		wheels.contact_finish.set_shader_parameter("support",weight)
	if wheels.has("wear"):
		wheels.wear.draw(wheels)
		if vehicle.reverse!=wheels.reversing:
			wheels.reversing=vehicle.reverse
			for lamp in wheels.reverse_lights:
				lamp.emission_energy_multiplier=2.15 if vehicle.reverse else 0.
	var braking: bool = vehicle.brake_pressure > .06
	if braking != wheels.braking:
		wheels.braking = braking
		for tail: StandardMaterial3D in wheels.tail_lights:
			tail.emission_energy_multiplier = 2.73 if braking else .42

func _sample_contacts(dt:float) -> void:
	if not sim.player or is_instance_valid(pause_panel):return
	for i in mini(sim.cars.size(),wheel_nodes.size()):
		var pair=wheel_nodes[i].get("samples")
		if not pair or not pair.capture(sim.cars[i],dt):continue
		if i==player_index:
			camera_motion.impact(pair.b.shock,pair.b.twist)
		if wheel_nodes[i].has("wear"):
			var local:=i==player_index
			wheel_nodes[i].wear.collect(sim.cars[i],pair,dt,native_audio if local else null,spray,local,sim.cars[i].pos.distance_squared_to(sim.player.pos)<3025.)
	if not spray:return
	if not spray.steps and not spray.overlay and "--moterrain-fx-debug" in OS.get_cmdline_user_args():
		spray.debug_view(self,true)
	spray.fixed_tick(dt,sim.cars,wheel_nodes,sim.player,frame_budget.level)

func _update_visuals(delta: float) -> void:
	var cabin_view := camera_mode=="cockpit" or camera_mode=="hood"
	if glazing_in_cabin!=cabin_view:
		glazing_in_cabin=cabin_view
		Glazing.set_cabin(player_glazing,cabin_view)
	if player_index < wheel_nodes.size():
		VehicleRenderBatch.set_cockpit(wheel_nodes[player_index],camera_mode == "cockpit")
	var moving: bool = delta > 0.0 and sim.state != "paused" and not is_instance_valid(pause_panel)
	var laying: bool = moving and sim.state == "racing"
	if spectator_motion and moving and camera:
		spectator_motion.advance(delta,sim.cars,camera.global_position,app.settings.get("reduced_motion",false))
	if spray and moving:
		if not spray.air.terrain:CircuitWind.sample_air(spray.air)
		spray.present(sim.player,cabin_view,sim.accumulator)
	var phase:=0.0
	if sim is NativeRace and sim.state in ["racing","paused"] and (camera_mode=="chase" or wheel_nodes[player_index].get("samples") and wheel_nodes[player_index].samples.step>=0):
		phase=clampf(sim.accumulator,0.,NativeRace.FIXED_STEP)
	for index in sim.cars.size():
		var vehicle = sim.cars[index]
		var node: Node3D = car_nodes[index]
		var wheels: Dictionary = wheel_nodes[index]
		if wheels.has("reflection_finishes"):
			# Update only after meaningful travel; the last sector blends back into the grid.
			var step := _reflection_step(vehicle.surface.s)
			if step != wheels.reflection_step:
				wheels.reflection_step = step
				for finish: ShaderMaterial in wheels.reflection_finishes:
					finish.set_shader_parameter("sector_position", float(step) / REFLECTION_STEPS)
					if finish.next_pass:finish.next_pass.set_shader_parameter("sector_position",float(step)/REFLECTION_STEPS)
		var stage:=Time.get_ticks_usec() if render_timing else 0
		VehicleGeometry.ground_carrier(node,wheels,vehicle,sim.track,phase)
		if render_timing:
			car_spans[0]+=Time.get_ticks_usec()-stage
			stage=Time.get_ticks_usec()
		if index==player_index and wheels.get("placement_changed",false):
			camera_motion=CameraMotion.new()
			did_position_camera=false
		# Wheel contact and body motion stay continuous. Only small suspension
		# linkages on distant rivals can reuse their last rendered pose.
		var far_rival: bool = index != player_index and vehicle.pos.distance_squared_to(sim.player.pos) > 24.0 * 24.0
		var solve_links: bool = not far_rival or (Engine.get_process_frames() + index) % 3 == 0 or delta == 0.0 or bool(wheels.get("placement_changed", false))
		if wheels.has("traccia"):
			wheels.traccia.update(self,vehicle,delta if moving else 0.)
			if laying and tyre_marks:tyre_marks.deposit(vehicle,wheels,sim.player.pos,delta)
			continue
		VehicleGeometry.apply(wheels,vehicle,0.0 if sim.state=="paused"or is_instance_valid(pause_panel)else delta,sim.track,solve_links)
		if render_timing:
			car_spans[1]+=Time.get_ticks_usec()-stage
			stage=Time.get_ticks_usec()
		_update_car_finishes(wheels, vehicle)
		if render_timing:
			car_spans[2]+=Time.get_ticks_usec()-stage
			stage=Time.get_ticks_usec()
		if solve_links:
			VehicleRenderBatch.apply(wheels.get("render_batch",{}),true)
		if render_timing:
			car_spans[3]+=Time.get_ticks_usec()-stage
			stage=Time.get_ticks_usec()
		if laying:
			if tyre_marks: tyre_marks.deposit(vehicle, wheels, sim.player.pos, delta)
			# Emission is owned by the fixed step for all camera modes.
		if render_timing:car_spans[4]+=Time.get_ticks_usec()-stage
	if laying and tyre_marks:
		tyre_marks.update_meshes(delta)
	if sim.cars.size()>1 and app:
		road_lamps.advance(wheel_nodes,sim.cars,player_index,str(app.settings.quality),delta if moving else 0.)
	var player = sim.player
	var transform: Transform3D = car_nodes[player_index].global_transform
	transform = wheel_nodes[player_index].model.global_transform
	var eye: Dictionary = source_car.get("cockpit",{}).get("eye",{"x":0.35,"y":1.15,"z":-0.32})
	var local_eye:=Vector3(eye.x,eye.y,eye.z)if camera_mode!="hood"else Vector3(0,1.05,float(source_car.body.L)*.27)
	if camera_mode=="cockpit" and source_car.id=="apex-gt":local_eye=wheel_nodes[player_index].model.get_meta(&"gtr_eye",local_eye)
	if camera_mode=="cockpit" and source_car.id=="stratos":local_eye=wheel_nodes[player_index].model.get_meta(&"stratos_eye",local_eye)
	if camera_mode=="cockpit" and source_car.id=="pinnacle":local_eye=wheel_nodes[player_index].model.get_meta(&"pinnacle_eye",local_eye)
	if camera_mode=="cockpit" and source_car.id=="volt":local_eye=preload("res://scripts/presentation/volt_trim.gd").EYE
	const RallyCabin=preload("res://scripts/presentation/kerbside_trim.gd")
	if source_car.id=="kerbside":
		local_eye=RallyCabin.BONNET if camera_mode=="hood" else RallyCabin.EYE
	var visual_delta:=0.0 if sim.state=="paused"or is_instance_valid(pause_panel)else delta
	var motion=wheel_nodes[player_index].get("motion")
	camera_motion.motion=motion
	camera_motion.head_room=CameraMotion.TRAVEL.get(source_car.id,CameraMotion.TRAVEL.aurora)
	if app:camera_motion.settings=app.settings
	var dims:=get_viewport().get_visible_rect().size
	camera_motion.aspect=dims.x/maxf(1.,dims.y)
	var velocity:Vector3=motion.velocity if motion else Vector3(player.vx,0,player.vz)
	var frame: Dictionary=camera_motion.sample(camera_mode,car_nodes[player_index].global_transform,transform,local_eye,velocity,velocity.length() if motion else player.speed_kmh/3.6,visual_delta,not did_position_camera,float(source_car.body.L))
	if source_car.id=="kerbside":RallyCabin.frame_camera(frame,camera_mode,transform,camera_motion.anchor)
	var device:=_primary_gamepad()
	var looking:=Vector2.ZERO
	var can_look:=visual_delta>0. and device>=0 and driving_focus and not (is_instance_valid(app) and is_instance_valid(app.get("popup")))
	if can_look:looking=orbit.stick(device)
	if camera_mode=="chase":
		orbit.orbit(frame,camera_motion.anchor,visual_delta,looking,can_look and device!=radio_up_pad and Input.is_joy_button_pressed(device,JOY_BUTTON_DPAD_UP),player.speed_kmh/3.6)
	if terrain_lens:terrain_lens.adjust(frame,camera_mode,player,visual_delta,not did_position_camera)
	elif camera_mode=="chase" and sim is NativeRace and motion:camera_motion.circuit(frame,sim.track,player,visual_delta)
	var target: Vector3=frame.target
	camera_position=frame.position
	if camera_mode=="tv" and not terrain_lens:
		var point: Dictionary=sim.track.at(player.surface.s+35)
		camera_position=Vector3(point.x+point.rx*22,point.y+8,point.z+point.rz*22)
		target=car_nodes[player_index].global_position+Vector3.UP
	var cut:=not did_position_camera or camera.position.distance_squared_to(camera_position)>18.*18.
	if cut:
		RenderProfile.cut(get_viewport())
	did_position_camera=true
	# Outside the car the lens can start farther forward, giving distant
	# track markings and guard rails more depth precision in Compatibility.
	var near_plane := .06 if cabin_view else .32
	# Keep the driver's headrest out of the side view in the short roadster.
	if camera_mode=="cockpit" and source_car.get("id","") in ["apex-gt","stratos"]: near_plane=.055
	if not is_equal_approx(camera.near, near_plane): camera.near = near_plane
	camera.position = camera_position
	camera.fov=inspection_fov if camera_mode=="cockpit" and inspection_fov>=50. else frame.fov
	camera.look_at(target,frame.up)
	if camera_mode=="cockpit" and wheel_nodes[player_index].has("traccia"):
		var rig=wheel_nodes[player_index].traccia
		var tilt=.331 if rig.inspection else .092
		camera.near=.023
		camera.fov=59. if rig.inspection else 61.
		camera.global_position=transform*(rig.model.EYE if rig.inspection else local_eye)
		camera.look_at(camera.global_position+transform.basis*Vector3(0,-sin(tilt),cos(tilt)),transform.basis.y)
	if camera_mode=="cockpit":
		cockpit_look=orbit.cabin_view(visual_delta,looking,player.speed_kmh/3.6,cockpit_looking)
		camera.rotate_object_local(Vector3.UP,cockpit_look.x)
		camera.rotate_object_local(Vector3.RIGHT,cockpit_look.y)
		if (glance_key or glance_weight>0) and is_instance_valid(cockpit_presentation):
			glance_weight=lerpf(glance_weight,1.0 if glance_key else 0.0,1.0-exp(-15*visual_delta))
			if glance_weight<.001:glance_weight=0
			cockpit_presentation.focus_controls(camera,frame.up,glance_weight)
	else:
		glance_key=0
		glance_weight=0
		cockpit_look=Vector2.ZERO
		cockpit_looking=false
	if spray:_wind_motion(cut)
	for figure in wheel_nodes[player_index].driver:
		figure.visible = camera_mode!="cockpit"
	var shell = wheel_nodes[player_index].shell
	if is_instance_valid(shell):
		shell.visible = true
	if is_instance_valid(cockpit_presentation):
		var cockpit_start := Time.get_ticks_usec() if render_timing else 0
		cockpit_presentation.main_camera=camera
		cockpit_presentation.tick(player,delta,camera_mode=="cockpit",sim.state=="paused" or is_instance_valid(pause_panel))
		if render_timing:render_spans[2]=Time.get_ticks_usec()-cockpit_start
	elif camera_mode=="cockpit" and wheel_nodes[player_index].has("traccia"):
		# Make the visibility decision after the current eye pose, including glances.
		var glass=wheel_nodes[player_index].traccia.mirrors
		if glass:glass.draw_frame(camera,delta,app.settings.quality,sim.state=="paused" or is_instance_valid(pause_panel))

static func sensor_text(vehicle) -> String:
	var thermal: Dictionary=vehicle.thermal
	if bool(vehicle.powertrain.get("electric",false)):
		var electric: Dictionary=vehicle.electric
		return "МОТОР  %.0f°C   ЭЛЕКТРОНИКА  %.0f°C\nБАТАРЕЯ  %.0f°C   ЗАРЯД  %d%%\nКПП  %.0f°C   ТОРМОЗА  %.0f°C   МОЩНОСТЬ  %.0f%%"%[thermal.motor,thermal.inverter,electric.get("packC",25.0),Energy.charge_percent(Energy.charge_fraction(vehicle)),thermal.gearbox,thermal.brakes,thermal.powerFactor*100]
	return "ОХЛАЖДЕНИЕ  %.0f°C   МАСЛО  %.0f°C\nКПП  %.0f°C   ТОРМОЗА  %.0f°C\nШИНЫ  %.0f / %.0f°C   МОЩНОСТЬ  %.0f%%"%[thermal.coolant,thermal.oil,thermal.gearbox,thermal.brakes,vehicle.tyre_temp[0],vehicle.tyre_temp[1],thermal.powerFactor*100]

static func tyre_sensor_text(sample: Dictionary) -> String:
	var wheels := PackedStringArray()
	for suffix in Telemetry.WHEEL_SUFFIXES:
		var tread = sample.get("temp"+suffix)
		var pressure = sample.get("pressure"+suffix)
		wheels.append("%s / %s" % ["%.0f°" % tread if Telemetry._finite(tread) else "—","%.1f" % pressure if Telemetry._finite(pressure) else "—"])
	return "ПРОТЕКТОР °C  /  ДАВЛЕНИЕ psi\nПЕРЕД   Л  %s     П  %s\nЗАД        Л  %s     П  %s" % Array(wheels)

func _update_start_signal() -> void:
	var drag: bool = sim.settings.mode == "drag"
	var phase := -1
	if not results_shown and sim.state == "countdown":
		phase = int(sim.lights)
	elif not results_shown and drag and sim.state == "racing" and sim.lights_out and sim.race_clock - sim.drag_go_at < DRAG_GO_CUE_SECONDS:
		phase = 4
	start_panel.visible = phase >= 0 and (drag or camera_mode != "cockpit") and not is_instance_valid(pause_panel)
	var staging := drag and phase in [0,1,2,3]
	var penalty: int = sim.player.drag_penalty_ms if staging else 0
	drag_start_message.visible = staging
	if staging:
		var cue := ("ФАЛЬСТАРТ  +%s с" % UI.penalty_seconds(penalty)) if penalty > 0 else "ЖДИ ЗЕЛЁНОГО"
		if drag_start_message.text != cue:
			drag_start_message.text = cue
			drag_start_message.add_theme_color_override("font_color",Color("ffb29f") if penalty > 0 else UI.WHITE)
	if drag and not drag_tree_lamps.is_empty():
		_set_drag_tree(phase, phase in [0, 1, 2, 3] and sim.player.false_start)
	if phase == displayed_lights:
		return
	displayed_lights = phase
	var go := drag and phase == 4
	drag_go_label.visible = go
	var lamps := 3 if drag else 5
	for index in start_lights.size():
		var lamp := start_lights[index]
		lamp.visible = not go and index < lamps
		lamp.position.y = 11 if drag else 22
		lamp.position.x = (start_panel.size.x-(lamps*46-12))*0.5+index*46
		lamp.add_theme_stylebox_override("panel",(drag_amber if drag else light_on) if index < phase else light_off)

func _update_drift_goal() -> void:
	if not is_instance_valid(drift_goal_panel):
		return
	drift_goal_panel.visible = not results_shown and not is_instance_valid(pause_panel)
	if not drift_goal_panel.visible:
		return
	var required := drift_goal_bar.max_value
	var achieved: float = sim.session_stats.drift_seconds
	drift_goal_bar.value = minf(achieved,required)
	var text := "ЦЕЛЬ ВЫПОЛНЕНА" if achieved >= required else UI.drift_progress(achieved,required)
	if drift_goal_readout.text != text:
		drift_goal_readout.text = text

func _on_lap_completed(car_index: int, lap_ms: float, valid: bool) -> void:
	if car_index != 0 or session_kind != "qualifying": return
	qualifying_lap_message = ("КРУГ ЗАСЧИТАН  ·  " + UI.format_time(lap_ms)) if valid else "КРУГ НЕ ЗАСЧИТАН  ·  пройди все сектора и не срезай"

func _update_timing() -> void:
	var player = sim.player
	var drag:bool=sim.settings.mode=="drag"
	var shown_time := float(sim.lap_clock) if sim.race_clock > 0 else 0.0
	time_label.text = UI.format_time(shown_time) if shown_time > 0 else "0:00.000"
	var best_time: float = player.drag_time_ms if drag else player.best_lap
	best_label.text = ("Финиш  " if drag else "Лучший  ")+UI.format_time(best_time) if best_time > 0 else ""

func _update_hud() -> void:
	_update_drift_goal()
	var player = sim.player
	if park_start_lights:
		var lamp_count := 2*clampi(int(sim.lights), 0, 5) if sim.state == "countdown" else 0
		if park_start_lights.visible_instance_count != lamp_count:
			park_start_lights.visible_instance_count = lamp_count
	if instruments.visible:
		instruments.show_readings(player)
	var drag: bool = sim.settings.mode == "drag"
	position_label.text = str(player.position)
	field_label.position.x = 62. if player.position >= 10 else 39.
	field_label.text = "/ %d" % sim.cars.size()
	lap_caption.text = "ДРАГ" if drag else "КРУГ"
	lap_label.text = "%.0f м" % sim.drag_distance_m if drag else "%d / %d" % [mini(player.lap,sim.laps),sim.laps]
	if timing_panel.visible:
		_update_timing()
	if order_panel.visible:
		_update_order()
	_update_start_signal()
	center_label.text = ""
	driving_notices.visible = not is_instance_valid(pause_panel) and not results_shown
	driving_notices.observe(player,app.settings.get("notices",true),_depleted(),sim.clock,not start_panel.visible)
	if network_session and network_session.net:
		var waiting:bool=sim.state=="countdown" and network_session.net.waiting_count>0
		center_label.visible=waiting or camera_mode!="cockpit"
		if waiting:
			start_panel.hide()
			center_label.text="Ждём загрузку других пилотов…" if not is_instance_valid(pause_panel) else ""
	if sensor_panel.visible:
		if session_kind == "practice" and app.workshop_section == "chassis":
			var samples: Array = telemetry.record.samples
			var sample: Dictionary = samples[-1] if not samples.is_empty() else {}
			if sample.is_empty(): Telemetry.write_tyre_sample(sample,player)
			sensor_label.text = tyre_sensor_text(sample)
		elif session_kind == "qualifying":
			var attempts := maxi(1,int(sim.settings.get("sessionAttempts",sim.settings.get("session_attempts",3))))
			var status := "КРУГ АННУЛИРОВАН  ·  вернись на трассу" if player.lap_invalid else qualifying_lap_message
			if status.is_empty(): status = "ПРОЙДИ ВСЕ СЕКТОРА, НЕ СРЕЗАЯ"
			var best := UI.format_time(player.valid_best) if player.valid_best>0.0 else "—"
			sensor_label.text = "КВАЛИФИКАЦИЯ  ·  ПОПЫТКА %d/%d\n%s\nЛУЧШИЙ КРУГ  %s" % [mini(player.laps_done+1,attempts),attempts,status,best]
		else:
			sensor_label.text = sensor_text(player)

func _update_order() -> void:
	var first := clampi(sim.player.position-1,1,maxi(1,sim.cars.size()-2))
	var shown := 0
	for car in sim.cars:
		var index: int = car.position-first
		if index < 0 or index >= order_names.size():
			continue
		shown |= 1 << index
		var focused: bool = car == sim.player
		order_bands[index].color = RaceInstruments.GUIDE if focused else Color.TRANSPARENT
		order_positions[index].text = str(car.position)
		order_positions[index].modulate = Color("a6dbff") if focused else Color("dde5ec")
		order_names[index].modulate = order_positions[index].modulate
		order_names[index].text = "Ты" if car.is_player else car.driver_name
	for index in order_names.size():
		var present := (shown & (1 << index)) != 0
		order_bands[index].visible = present
		order_positions[index].visible = present
		order_names[index].visible = present

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_IN:
		driving_focus=true
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		driving_focus=false
		_cancel_radio_input()
		triggers.close()
		orbit.release()
		reset_hold=-1.
		glance_key=0
		cockpit_looking=false

func _input(event_input: InputEvent) -> void:
	if event_input is InputEventKey and event_input.pressed and not event_input.echo and event_input.physical_keycode==KEY_F7 and spray and "--moterrain-fx-debug" in OS.get_cmdline_user_args():
		spray.debug_view(self,not spray.diagnostics)
		return
	if event_input is InputEventMouseButton and not event_input.pressed and event_input.button_index==orbit.drag:
		orbit.release()
	if event_input is InputEventJoypadMotion and absf(event_input.axis_value)>.22:active_pad=event_input.device
	if event_input is InputEventJoypadButton:
		if not event_input.pressed:
			if event_input.button_index==JOY_BUTTON_DPAD_UP and event_input.device==radio_up_pad:
				radio_up_pad=-1
			if event_input.button_index==JOY_BUTTON_RIGHT_STICK and event_input.device==radio_pad:
				radio_pad=-1
				if not radio_used and not results_shown and not is_instance_valid(pause_panel) and not is_instance_valid(app.get("popup")):
					orbit.recenter()
				radio_used=false
		if event_input.pressed:active_pad=event_input.device
		elif event_input.button_index==JOY_BUTTON_B and event_input.device==active_pad:reset_hold=-1.
	if event_input is InputEventKey and not event_input.pressed and CockpitPresentation.Keys.physical(event_input)==glance_key:
		glance_key=0
	# A GUI button may consume the release before _unhandled_input sees it.
	if event_input is InputEventMouseButton and event_input.button_index==MOUSE_BUTTON_RIGHT and not event_input.pressed:
		cockpit_looking=false
	elif event_input is InputEventMouseMotion and not (event_input.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		cockpit_looking=false

func _cabin_feedback() -> void:
	if cockpit_presentation.ignition_requested:
		cockpit_presentation.ignition_requested=false
		pulses.ignition=true
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(driving_notices):driving_notices.hint.hide()
	app._menu_sound("latch")
	app.notify(cockpit_presentation.status_text)
	get_viewport().set_input_as_handled()

func _unhandled_input(event_input: InputEvent) -> void:
	if results_shown or is_instance_valid(loading_card) or not sim or not is_instance_valid(app) or is_instance_valid(app.get("popup")):return
	if camera_mode=="chase" and not is_instance_valid(pause_panel) and orbit.mouse(event_input,get_window().has_focus() and not get_window().unfocusable):
		get_viewport().set_input_as_handled()
		return
	if event_input is InputEventJoypadButton and event_input.pressed:
		if event_input.button_index==JOY_BUTTON_START or (event_input.button_index==JOY_BUTTON_B and is_instance_valid(pause_panel)):
			app._menu_sound("back" if is_instance_valid(pause_panel) else "open")
			if is_instance_valid(pause_panel):_resume()
			else:_pause()
			get_viewport().set_input_as_handled()
			return
		if event_input.button_index==JOY_BUTTON_Y:
			_cycle_camera()
			get_viewport().set_input_as_handled()
			return
		if not is_instance_valid(pause_panel):
			if event_input.button_index==JOY_BUTTON_RIGHT_STICK:
				radio_pad=event_input.device
				radio_used=false
				get_viewport().set_input_as_handled()
				return
			if radio_pad>=0 and event_input.device==radio_pad and event_input.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP]:
				radio_used=true
				if event_input.button_index==JOY_BUTTON_DPAD_UP: radio_up_pad=event_input.device
				if event_input.button_index==JOY_BUTTON_DPAD_LEFT: app.radio.select((app.radio.station+3)%4)
				elif event_input.button_index==JOY_BUTTON_DPAD_RIGHT: app.radio.next_station()
				elif not app.radio.air:
					if app.radio.station: app.radio.next_track()
					else: app.radio.select(1)
				app.radio_notice(true,true)
				get_viewport().set_input_as_handled()
				return
			if sim.player and sim.player.is_player:
				var role:=""
				match event_input.button_index:
					JOY_BUTTON_DPAD_LEFT:role="lights_switch"
					JOY_BUTTON_DPAD_RIGHT:role="wipers_switch"
					JOY_BUTTON_A:role="horn_switch"
					JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK:role="hazard_switch"
				if role!="" and player_index<wheel_nodes.size() and wheel_nodes[player_index].has("traccia"):
					if wheel_nodes[player_index].traccia.action(self,role,0):
						get_viewport().set_input_as_handled()
						return
				if role!="" and is_instance_valid(cockpit_presentation) and cockpit_presentation.activate(role):
					_cabin_feedback()
					return
			if event_input.button_index==JOY_BUTTON_B and sim.player.is_player and sim.allows_manual_recovery():
				reset_hold=0.
				get_viewport().set_input_as_handled()
				return
	if event_input is InputEventJoypadButton and _queue_gamepad_shift(event_input,_primary_gamepad()):
		get_viewport().set_input_as_handled()
		return
	if camera_mode!="cockpit" or is_instance_valid(pause_panel):return
	var has_traccia=player_index<wheel_nodes.size() and wheel_nodes[player_index].has("traccia")
	if not has_traccia and not is_instance_valid(cockpit_presentation):return
	if event_input is InputEventMouseButton and event_input.button_index==MOUSE_BUTTON_RIGHT:
		cockpit_looking=event_input.pressed
		get_viewport().set_input_as_handled()
		return
	if event_input is InputEventMouseMotion and cockpit_looking:
		orbit.cabin_mouse(event_input.relative)
		cockpit_look=orbit.angle
		get_viewport().set_input_as_handled()
		return
	if has_traccia:
		if wheel_nodes[player_index].traccia.click(self,event_input):get_viewport().set_input_as_handled()
		return
	if event_input is InputEventMouseMotion and is_instance_valid(driving_notices):
		driving_notices.instrument(cockpit_presentation.hint(camera,event_input.position,app.settings))
	if event_input is InputEventMouseButton and event_input.pressed:
		if cockpit_presentation.mouse_action(camera,event_input): _cabin_feedback()

func _toggle_performance_panel() -> void:
	if is_instance_valid(performance_panel):
		performance_panel.visible=not performance_panel.visible
		performance_frames.clear()
		performance_update_at=0.0
		return
	performance_panel=PanelContainer.new()
	performance_panel.name="PerformanceMonitor"
	performance_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	performance_panel.position=Vector2(22.0,126.0)
	performance_panel.z_index=14
	performance_label=Label.new()
	performance_label.add_theme_font_size_override("font_size",14)
	performance_label.add_theme_color_override("font_color",Color("eff5e4"))
	performance_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	performance_label.text="FPS: …  (F9)"
	performance_panel.add_child(performance_label)
	add_child(performance_panel)

func _update_performance_panel(delta: float) -> void:
	if not is_finite(delta) or delta<=0.0: return
	performance_frames.append(delta)
	if performance_frames.size()>180: performance_frames.pop_front()
	if visual_time<performance_update_at: return
	performance_update_at=visual_time+.45
	var span:float=performance_frames.reduce(func(total,v):return total+v,0.0)
	var label: String="FPS: %.0f   |   %.1f ms" % [performance_frames.size()/maxf(span,.000001),1000.0*span/performance_frames.size()]
	if performance_frames.size()>=60:
		var ordered:=performance_frames.duplicate()
		ordered.sort()
		var count:=maxi(1,ceili(ordered.size()*.01))
		var tail:float=ordered.slice(-count).reduce(func(total,v):return total+v,0.0)
		label+="   |   1%% low: %.0f" % (count/maxf(tail,.000001))
	if frame_budget.level>0 and is_instance_valid(sun_light) and sun_light.shadow_enabled:
		label+="   |   Тени: %d м" % sun_light.directional_shadow_max_distance
	performance_label.text=label+"   (F9)"

func _unhandled_key_input(event_input: InputEvent) -> void:
	if not event_input is InputEventKey or (is_instance_valid(app) and is_instance_valid(app.get("popup"))):return
	if event_input is InputEventKey and event_input.pressed and not event_input.echo and event_input.physical_keycode==KEY_F9 and not results_shown:
		_toggle_performance_panel()
		get_viewport().set_input_as_handled()
		return
	if event_input is InputEventKey and event_input.pressed and not event_input.echo and event_input.physical_keycode==KEY_F8 and is_instance_valid(native_audio):
		_toggle_audio_monitor()
		get_viewport().set_input_as_handled()
		return
	if not event_input.is_pressed() or event_input.is_echo():
		return
	var key:=CockpitPresentation.Keys.physical(event_input)
	if key!=KEY_R and sim and sim.player and sim.player.is_player and not results_shown and not is_instance_valid(pause_panel) and not is_instance_valid(loading_card):
		var bound:=CockpitPresentation.Keys.bindings(app.settings)
		if key and key in [bound.radio_station,bound.radio_next] and not (event_input.ctrl_pressed or event_input.alt_pressed or event_input.meta_pressed):
			if key==bound.radio_station: app.radio.next_station()
			elif not app.radio.air:
				if app.radio.station: app.radio.next_track()
				else: app.radio.select(1)
			app.radio_notice(true)
			get_viewport().set_input_as_handled()
			return
		if key and player_index<wheel_nodes.size() and wheel_nodes[player_index].has("traccia") and not (event_input.ctrl_pressed or event_input.alt_pressed or event_input.meta_pressed):
			if wheel_nodes[player_index].traccia.key(self,key,bound):
				get_viewport().set_input_as_handled()
				return
		if key==KEY_SPACE:pulses.lever_press=true
		elif key and key==bound.ignition_switch and not (event_input.ctrl_pressed or event_input.alt_pressed or event_input.meta_pressed):
			pulses.ignition=true
			get_viewport().set_input_as_handled()
			return
		elif key==KEY_N and key not in bound.values() and not (event_input.ctrl_pressed or event_input.alt_pressed or event_input.meta_pressed):
			pulses.neutral=true
			get_viewport().set_input_as_handled()
			return
	match key:
		KEY_ESCAPE:
			app._menu_sound("back" if is_instance_valid(pause_panel) else "open")
			if is_instance_valid(pause_panel): _resume()
			else: _pause()
		KEY_C:
			if not results_shown:_cycle_camera()
		KEY_R:
			if sim.player.is_player and not results_shown and not is_instance_valid(pause_panel) and sim.allows_manual_recovery():
				pulses.reset=true
		KEY_SHIFT:
			if sim.player.is_player and not is_instance_valid(pause_panel): pulses.shift_up = true
		KEY_CTRL:
			if sim.player.is_player and not is_instance_valid(pause_panel): pulses.shift_down = true
		_:
			if not results_shown and not is_instance_valid(pause_panel) and is_instance_valid(cockpit_presentation):
				var code := CockpitPresentation.Keys.physical(event_input)
				if code and camera_mode=="cockpit" and not (event_input.ctrl_pressed or event_input.alt_pressed or event_input.meta_pressed) and code==CockpitPresentation.Keys.bindings(app.settings).panel_view:
					glance_key=code
					get_viewport().set_input_as_handled()
				elif CockpitPresentation.Keys.dispatch(cockpit_presentation,app.settings,event_input): _cabin_feedback()

func _cycle_camera():
	orbit.cancel()
	cockpit_looking=false
	cockpit_look=Vector2.ZERO
	glance_key=0
	var modes:=["chase","cockpit","hood","tv"]
	camera_mode=modes[(modes.find(camera_mode)+1)%modes.size()]
	did_position_camera=false
	app.settings.camera=camera_mode
	if native_audio:native_audio.apply_settings({"camera":camera_mode})
	app._save_settings()
	_update_camera_hud()

func _depleted() -> bool:
	var player = sim.player
	return player!=null and player.service and player.service.tank and player.service.tank.left<=player.service.tank.EMPTY

func _cancel_radio_input() -> void:
	radio_pad=-1
	radio_up_pad=-1
	radio_used=false

func _hide_radio() -> void:
	_cancel_radio_input()
	if not is_instance_valid(hud): return
	var dial := hud.get_node_or_null("RadioDial")
	if dial:
		dial.hide()
		dial.set_process(false)

func _pause() -> void:
	_hide_radio()
	triggers.close()
	orbit.release()
	reset_hold=-1.
	if results_shown or is_instance_valid(pause_panel) or is_instance_valid(loading_card):
		return
	if network_session:
		network_session.net.pause()
	else:
		sim.pause()
	pause_panel = Control.new()
	if is_instance_valid(driving_notices):
		driving_notices.hint.hide()
		driving_notices.hide()
	glance_key=0
	cockpit_looking = false
	overlay.add_child(pause_panel)
	var dim := ColorRect.new()
	dim.color = Color("071018b0")
	UI.place(dim,pause_panel,Rect2(0,0,1920,1080))
	var panel := Control.new()
	UI.place(panel,pause_panel,Rect2(330,216,1260,648))
	UI.plate(panel,Rect2(0,0,1260,648),UI.PANEL,UI.SHEET,20)
	UI.reveal(panel,app.settings.reduced_motion,Vector2(0,14))
	UI.place(UI.title("Пауза",58),panel,Rect2(54,36,480,80))
	UI.rule(panel,Rect2(555,57,1,537),UI.LINE)
	var column := UI.column(panel,12)
	column.position = Vector2(56,145)
	var status: String
	if session_kind=="qualifying":
		status="Квалификация    /    Попытка %d из %d"%[mini(sim.player.laps_done+1,sim.laps),sim.laps]
	elif session_kind=="practice":
		status="Практика    /    Пройдено кругов  %d"%sim.player.laps_done
	else:
		var distance:="Драг  ·  %.0f м"%sim.drag_distance_m if sim.settings.mode=="drag" else "Круг  %d / %d"%[mini(sim.player.lap,sim.laps),sim.laps]
		status="Место  %d / %d     ·     "%[sim.player.position,sim.cars.size()]+distance
	UI.place(UI.label(status,19,UI.SECONDARY),panel,Rect2(58,103,470,34))
	var dry := _depleted()
	var resume := _pause_action(column,"Пополнить запас и повторить" if dry else "Продолжить",_restart if dry else _resume,true)
	resume.custom_minimum_size = Vector2(446,57)
	if not dry: _pause_action(column,"Перезапустить",_restart)
	_pause_action(column,"Настройки",_settings)
	if not session_kind.is_empty():
		_pause_action(column,"Завершить сессию",func():
			_resume()
			sim.finish_session())
	_pause_action(column,"Управление",app._controls)
	_pause_action(column,"Выйти в меню",_confirm_leave)
	var actions := column.get_children()
	for i in actions.size():
		var button := actions[i] as Button
		var previous := button.get_path_to(actions[posmod(i-1,actions.size())])
		var next := button.get_path_to(actions[(i+1)%actions.size()])
		button.focus_previous = previous
		button.focus_next = next
		button.focus_neighbor_top = previous
		button.focus_neighbor_bottom = next
		button.focus_neighbor_left = NodePath(".")
		button.focus_neighbor_right = NodePath(".")
	resume.grab_focus()
	_update_drift_goal()
	var route := TrackMap.new()
	UI.place(route,panel,Rect2(622,162,560,314))
	route.configure(source_track,sim.cars,sim.player,sim.drag_distance_m)
	UI.place(_angled_label(source_track.name,27,UI.TEXT,630),panel,Rect2(621,480,575,51))
	UI.place(UI.label(source_car.name,19,UI.SECONDARY),panel,Rect2(621,540,575,40))
	var trip = Energy.meter(sim.player)
	if trip:
		var stock: String = ("Заряд   " if trip.electric else "В баке   ")+trip.display()
		var avg := "Ø  %.1f %s/100 км"%[trip.average,trip.unit] if trip.distance>=.1 else "Ø  —"
		var actual := "%.1f %s/100 км"%[trip.instant,trip.unit] if sim.player.speed_kmh>=10 else "%.1f кВт"%trip.flow if trip.electric else "%.1f л/ч"%trip.flow
		UI.place(UI.label(stock+"     ·     "+avg,22,UI.PRIMARY),panel,Rect2(622,53,602,43))
		UI.place(UI.label("Сейчас   "+actual+"     ·     За заезд   %.2f %s"%[trip.used,trip.unit],18,UI.SECONDARY),panel,Rect2(622,102,602,30))
	var hint := "C — камера" if camera_mode != "cockpit" else "ПКМ — осмотреть салон   ·   ЛКМ — переключатель"
	if camera_mode!="cockpit" and sim.allows_manual_recovery():
		hint+="   ·   R — вернуть машину"
	var look_key: int=CockpitPresentation.Keys.bindings(app.settings).panel_view
	if camera_mode=="cockpit" and look_key:
		hint=CockpitPresentation.Keys.legend(look_key)+" — взгляд на панель   ·   ПКМ — обзор   ·   ЛКМ — нажать"
	var guide:=UI.label(hint,17,UI.SECONDARY)
	# Set the width before autowrap measures the first line.
	UI.place(guide,panel,Rect2(57,558,470,64))
	guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	guide.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	guide.size=Vector2(470,64)
	if not network_session:
		if native_audio:
			native_audio.set_paused(true)
		# Freeze mirrors and other cockpit targets once before sleeping the rig.
		_update_visuals(0.0)
		_update_hud()

func _pause_action(parent: Control, caption: String, callback: Callable, primary: bool = false) -> Button:
	var action := UI.button(caption,callback,primary)
	if primary:
		UI.slanted(action,true)
	else:
		var icons:={"Перезапустить":"refresh","Настройки":"settings","Управление":"controls","Выйти в меню":"home","Завершить сессию":"races"}
		UI.row_action(action,icons.get(caption,""),false,56)
	parent.add_child(action)
	return action

func _resume() -> void:
	if is_instance_valid(driving_notices):driving_notices.show()
	if is_instance_valid(pause_panel):
		pause_panel.hide()
		pause_panel.queue_free()
		pause_panel = null
	if network_session:
		network_session.net.resume()
	else:
		sim.resume()
	_update_drift_goal()

func _settings() -> void:
	var content := VBoxContainer.new()
	load("res://scripts/presentation/settings_screen.gd").build_controls(app,content,1310)
	app.dialog("Настройки заезда",content,Vector2(1420,875))
	content.find_child("DriveTab_controls",true,false).grab_focus()

# Only a new user preference supersedes the last captured baseline.
# Restarting a race must not compound track-specific scaling.
func refresh_viewport_baseline() -> void:
	sierra_viewport_captured=false
	port_viewport_captured=false

func apply_settings() -> void:
	if not app:
		return
	frame_budget.configure_pacing(app.settings)
	if is_instance_valid(cockpit_presentation):cockpit_presentation.configure_quality(app.settings.get("quality","medium"))
	if sun_light:
		_apply_race_quality()
	camera_mode = str(app.settings.camera)
	did_position_camera = false
	if sim and sim.player and sim.player.is_player and network_session==null:
		sim.player.manual = not sim.player.powertrain.electric and (sim.settings.mode=="drag" or app.settings.transmission=="manual")
		sim.settings.transmission = "manual" if sim.player.manual else "auto"
	if hud:
		var factor := clampf(float(app.settings.hud_scale),.8,1.3)
		for panel in [start_panel,pause_button]:
			panel.scale = Vector2.ONE*factor
		start_panel.position.x = (1920-start_panel.size.x*factor)*0.5
		center_label.add_theme_font_size_override("font_size",roundi(22*factor))
		_update_order()
		_build_touch()
		_update_camera_hud()
	if native_audio:
		native_audio.apply_settings(app.settings)

func _update_camera_hud() -> void:
	if not is_instance_valid(sensor_panel): return
	var cabin := camera_mode == "cockpit"
	var touch := DisplayServer.is_touchscreen_available() or bool(app.settings.get("touch",false))
	standings_panel.visible = cabin or app.settings.hud != "minimal"
	order_panel.visible = not cabin and app.settings.hud == "full" and sim.cars.size() > 1
	instruments.visible = not cabin
	minimap.visible = bool(app.settings.get("map",true)) and app.settings.hud != "minimal"
	var show_times: bool = not cabin and app.settings.hud == "full"
	# Update before the first visible frame, including a paused lens change.
	if show_times and not timing_panel.visible:_update_timing()
	timing_panel.visible = show_times
	sensor_panel.visible = not cabin and not session_kind.is_empty()
	pause_button.visible = touch
	if is_instance_valid(finish_button): finish_button.visible = not cabin
	center_label.visible = not cabin
	_update_start_signal()

	var requested := clampf(float(app.settings.hud_scale),.8,1.3)
	var factor := minf(1.,requested) if cabin else requested
	standings_panel.scale = Vector2.ONE*factor
	instruments.arrange(cabin,touch,requested)
	_layout_order(factor)
	var reserved := 0.0
	if is_instance_valid(drift_goal_panel):
		drift_goal_panel.scale = Vector2.ONE*factor
		drift_goal_panel.position.y = (665.0 if touch else HUD_BOTTOM) - drift_goal_panel.size.y*factor
		reserved = drift_goal_panel.size.y*factor+12.
	if sensor_panel.visible:
		sensor_panel.position.y = pause_button.position.y + pause_button.size.y*factor + 12 if touch else HUD_BOTTOM-sensor_panel.size.y*factor
		reserved = sensor_panel.size.y*factor+12.
	var clock_space := (timing_panel.size.y+40.)*factor if timing_panel.visible else 0.
	minimap.navigation(app.settings)
	RaceInstruments.place_map(minimap,cabin,touch,factor,clock_space,reserved,app.settings.get("map_corner","auto"))
	var bottom := 630. if touch else HUD_BOTTOM
	for block in [minimap,sensor_panel,drift_goal_panel]:
		if is_instance_valid(block) and block.visible and block.position.x<620. and block.position.y>360.:
			bottom = minf(bottom,block.position.y-16.)
	driving_notices.arrange(app.settings,bottom,cabin)
	if not cabin:driving_notices.hint.hide()
	var radio := hud.get_node_or_null("RadioDial")
	if radio:radio.place_for_camera(cabin,touch)
	if is_instance_valid(finish_button):
		finish_button.position = Vector2(HUD_RIGHT-finish_button.size.x,HUD_TOP+clock_space)
		if minimap.visible and minimap.position.y<HUD_TOP+clock_space+1.:
			finish_button.position.y += minimap.size.y*minimap.scale.y+10.

func _layout_order(factor: float) -> void:
	order_panel.scale = Vector2.ONE*factor
	timing_panel.scale = Vector2.ONE*factor
	timing_panel.position.x = HUD_RIGHT-timing_panel.size.x*factor
	sensor_panel.scale = Vector2.ONE*factor
	order_panel.position.y = standings_panel.position.y+standings_panel.size.y*factor+6
	order_panel.size.y = 31*mini(3,sim.cars.size())
	pause_button.position = Vector2(48,HUD_TOP)
	if standings_panel.visible:
		var previous := order_panel if order_panel.visible else standings_panel
		pause_button.position.y = previous.position.y+previous.size.y*factor+12

func _reset_visual_motion() -> void:
	if spectator_motion: spectator_motion.reset()
	camera_motion=CameraMotion.new()
	did_position_camera=false
	for wheels:Dictionary in wheel_nodes:VehicleGeometry.reset_visual_pose(wheels)
	if tyre_marks:
		tyre_marks.reset_session()
	if spray:
		spray.reset_session()

func _restart(replenished := false) -> void:
	if network_session:
		if network_session.role=="host":
			if not _save_service():return
			_resume()
			network_session.start()
		else:
			app.notify("Новый старт даёт ведущий комнаты")
		return
	if not _save_service(): return
	if not replenished and _depleted():
		var Station = preload("res://scripts/presentation/fuel_station.gd")
		Station.open(app,Station.prepare(app,session_kind),_restart.bind(true))
		return
	_resume()
	sim.restart()
	_reset_visual_motion()
	session_id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	_new_recorder()
	if native_audio:
		native_audio.configure(source_car,app.settings)
	results_shown = false
	_update_start_signal()
	_update_drift_goal()

func _confirm_leave() -> void:
	if network_session and network_session.last_participant():
		leave("home")
		return
	if not is_instance_valid(pause_panel):
		_pause()
	var text := UI.label("Расход и износ сохранятся, результат заезда — нет." if sim.player.service else "Текущий заезд не будет засчитан.",22,UI.SECONDARY)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",24)
	content.add_child(text)
	content.add_child(UI.button("Выйти в меню",leave.bind("home"),true))
	app.dialog("Выйти из заезда?",content)

func _finished(rows: Array) -> void:
	_hide_radio()
	triggers.close()
	orbit.cancel()
	reset_hold=-1.
	if is_instance_valid(performance_panel): performance_panel.hide()
	performance_frames.clear()
	if results_shown:
		return
	results_shown = true
	_save_service()
	_update_start_signal()
	set_process(network_session!=null)
	if native_audio:
		native_audio.finish_race()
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
	# Idle is polled every frame. Back off on an I/O failure and keep the
	# unsaved meter alive until the profile can be written again.
	if Time.get_ticks_msec()<next_charge_retry_ms:return
	if not _save_service():
		next_charge_retry_ms=Time.get_ticks_msec()+5000
		return
	set_process(false)
	app.race_view = null
	queue_free()
	app.show_screen("home")
	app.call_deferred("_online")

func leave(destination: String) -> void:
	if network_session:app.request_room_exit(_leave_race.bind(destination))
	else:_leave_race(destination)

func _leave_race(destination:String) -> void:
	if not _save_service(): return
	set_process(false)
	if network_session:network_session.leave()
	app.race_view = null
	queue_free()
	app.show_screen(destination)
