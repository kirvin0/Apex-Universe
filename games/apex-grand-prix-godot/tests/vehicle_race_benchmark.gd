extends SceneTree
## Render the production race at 1080p or --display-size without reading player saves.
## Use --mixed --msaa=2 --vsync --fps=60 --adaptive for a full grid with normal settings.
## --native-fullscreen uses the actual window. --cockpit keeps the same
## camera for the measured run. Verify OS Game Mode separately in the log.
const RaceView = preload("res://scripts/presentation/race_view.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const FrameBudget = preload("res://scripts/presentation/race_frame_budget.gd")

class BenchmarkApp extends Node:
	var catalog: Dictionary
	var career
	var tuning = preload("res://scripts/domain/native_tuning.gd")
	var canvas: Control
	var opponents := 7
	var workshop_section := "overview"
	var settings := {"quality":"high","fps":0,"camera":"chase","hud":"full","hud_scale":1.0,"master":0.0,"engine":0.8,"rivals":0.8,"gearbox":0.7,"tyres":0.6,"impact":0.8,"ambient":0.5,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false,"adaptive":false,"map":true,"notices":true,"vsync":false,"audio_quality":"auto","audio_output":"speakers","audio_range":"full","audio_preset":"standard"}
	var popup: Control
	func paint_index(_id: String) -> int: return 0
	func paint_color(_id: String, _index: int = -1) -> Color: return Color("e8e7e2")
	func car(id: String) -> Dictionary:
		for entry in catalog.cars:
			if entry.id==id: return entry
		return catalog.cars[0]
	# Match the race HUD's logo draw even in an isolated benchmark app.
	func _picture(parent: Control, path: String, rect: Rect2) -> void:
		var image := TextureRect.new()
		image.texture = load(path)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(image,parent,rect)
	func _save_settings() -> void: pass
	func _controls() -> void: pass
	func notify(_text: String) -> void: pass

func _initialize() -> void:
	call_deferred("run")

func percentile(values: Array, fraction: float) -> float:
	if values.is_empty(): return 0.0
	var ordered := values.duplicate()
	ordered.sort()
	return float(ordered[clampi(int(ceil(fraction*ordered.size()))-1,0,ordered.size()-1)])

func run() -> void:
	var output := "user://vehicle-race-benchmark.json"
	var duration := 12.0
	var warmup := 3.0
	var quality := "high"
	var track_id := "apex-park"
	var car_id := "aurora"
	var msaa_samples := 4
	var mixed := OS.get_cmdline_user_args().has("--mixed")
	var vsync := OS.get_cmdline_user_args().has("--vsync")
	var fullscreen := OS.get_cmdline_user_args().has("--native-fullscreen")
	var cockpit := OS.get_cmdline_user_args().has("--cockpit")
	var hard := OS.get_cmdline_user_args().has("--hard")
	var fps_limit := 0
	var baseline_cache := ""
	var cache_records: Array=[]
	var retained_overrides: Array=[]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		if arg.begins_with("--seconds="): duration=maxf(3.0,float(arg.trim_prefix("--seconds=")))
		if arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
		if arg.begins_with("--track="): track_id=arg.trim_prefix("--track=")
		if arg.begins_with("--car="): car_id=arg.trim_prefix("--car=")
		if arg.begins_with("--msaa="): msaa_samples=int(arg.trim_prefix("--msaa="))
		if arg.begins_with("--fps="): fps_limit=maxi(0,int(arg.trim_prefix("--fps=")))
		if arg.begins_with("--baseline-cache="): baseline_cache=arg.trim_prefix("--baseline-cache=")
	if msaa_samples not in [0,2,4,8]:
		push_error("Benchmark MSAA must be 0, 2, 4 or 8 samples")
		quit(2)
		return
	if DisplayServer.get_name()=="headless":
		push_error("A render benchmark requires a GPU display driver; --headless only measures the dummy renderer")
		quit(2)
		return
	# A process-local A/B override uses verified prior imported resources. It
	# never replaces installed files or changes the production asset loader.
	if not baseline_cache.is_empty():
		var provenance=JSON.parse_string(FileAccess.get_file_as_string(baseline_cache+"/provenance.json"))
		if not provenance is Array or provenance.size()!=2:
			push_error("Baseline cache needs two verified provenance entries")
			quit(2)
			return
		for record in provenance:
			var source_path: String=baseline_cache+"/"+str(record.id)+".scn"
			if str(record.id) not in ["aurora-player","aurora-race"] or FileAccess.get_sha256(source_path)!=str(record.cache_sha256):
				push_error("Baseline PackedScene identity check failed")
				quit(2)
				return
			var packed=ResourceLoader.load(source_path) as PackedScene
			if packed==null:
				push_error("Cannot load baseline PackedScene")
				quit(2)
				return
			var target_path: String="res://assets/cars/"+str(record.id)+".glb"
			packed.take_over_path(target_path)
			if ResourceLoader.load(target_path)!=packed:
				push_error("Baseline resource override did not take effect")
				quit(2)
				return
			retained_overrides.append(packed)
			cache_records.append({"id":record.id,"cache_sha256":record.cache_sha256,"source_sha256":record.source_sha256})
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	FrameBudget.apply_frame_limit(fps_limit)
	var viewport: Viewport = root
	if fullscreen:
		root.mode = Window.MODE_FULLSCREEN
		# Allow the macOS fullscreen transition to complete before warmup.
		for frame in 10: await process_frame
	else:
		# A fully offscreen/minimized Windows window may suppress drawing while
		# process_frame keeps ticking. A tiny unfocusable window keeps the real
		# display driver active while the race renders in its SubViewport.
		root.mode=Window.MODE_WINDOWED
		root.borderless=true
		root.unfocusable=true
		root.always_on_top=true
		root.size=Vector2i(32,32)
		root.position=DisplayServer.screen_get_position(0)+Vector2i(DisplayServer.screen_get_size(0).x-48,48)
		var offscreen := SubViewport.new()
		offscreen.name="ProductionRaceBenchmark"
		offscreen.size=Vector2i(1920,1080)
		if OS.get_cmdline_user_args().has("--display-size"):
			offscreen.size = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
			offscreen.size_2d_override = Vector2i(1920,1080)
			offscreen.size_2d_override_stretch = true
		offscreen.own_world_3d=true
		offscreen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		viewport = offscreen
	viewport.msaa_3d=Viewport.MSAA_DISABLED if msaa_samples==0 else Viewport.MSAA_2X if msaa_samples==2 else Viewport.MSAA_8X if msaa_samples==8 else Viewport.MSAA_4X
	if not fullscreen: root.add_child(viewport)
	var app := BenchmarkApp.new()
	app.settings.quality = quality
	if cockpit: app.settings.camera = "cockpit"
	app.settings.vsync = vsync
	app.settings.fps = fps_limit
	app.settings.adaptive = OS.get_cmdline_user_args().has("--adaptive")
	if mixed and AudioServer.get_driver_name()=="Dummy": app.settings.master = .75
	app.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=app.car(car_id)
	if spec.id != car_id or (car_id != "aurora" and not baseline_cache.is_empty()):
		push_error("Unknown benchmark car or incompatible baseline cache")
		quit(2)
		return
	var track_data: Dictionary={}
	for entry in app.catalog.tracks:
		if entry.id==track_id: track_data=entry
	if track_data.is_empty():
		push_error("Unknown benchmark track: "+track_id)
		quit(2)
		return
	# The original single-model run is useful for comparing two mesh revisions.
	if not mixed: app.catalog.cars=[spec]
	app.career=load("res://scripts/domain/native_career.gd").new(app.catalog,app.catalog.default_profile.duplicate(true))
	viewport.add_child(app)
	app.canvas=Control.new()
	app.canvas.theme=UI.theme()
	app.canvas.size=Vector2(1920,1080)
	app.add_child(app.canvas)
	var view := RaceView.new()
	viewport.add_child(view)
	var load_start := Time.get_ticks_usec()
	await view.start(app,spec,track_data,{"opponents":7,"laps":100,"seed":1867,"difficulty":"hard" if hard else "normal","camera":app.settings.camera,"skip_countdown":true,"present_loading":true})
	var load_seconds := (Time.get_ticks_usec() - load_start) / 1000000.0
	var track_instances := view.find_child("NativeTrackInstances",true,false)
	var track_batches := track_instances.get_child_count() if track_instances else 0
	var car_mesh_counts: Array=view.car_nodes.map(func(node):return node.find_children("*","MeshInstance3D",true,false).size())
	var authored_cars := view.wheel_nodes.filter(func(binding):return binding.geometry.authored).size()
	var driver=Driver.new(view.sim.player,view.sim.track,{"tier":"normal","jitter":0.0,"seed":1867})
	var frames: Array=[]
	var cpu_frames: Array=[]
	var draws: Array=[]
	var primitives: Array=[]
	var peak_memory := 0.0
	var peak_video_memory := 0.0
	var max_speed := 0.0
	var max_steer := 0.0
	var max_brake := 0.0
	var max_pitch := 0.0
	var max_roll := 0.0
	var max_travel := 0.0
	var max_constraint_residual := 0.0
	var max_applied_pitch:=0.0
	var max_applied_roll:=0.0
	var per_camera:={}
	var unreachable_steering_frames := 0
	var draw_start := Engine.get_frames_drawn()
	var sampled_draw_start := -1
	var start := Time.get_ticks_usec()
	var previous := start
	var cameras: Array=[]
	var interrupted := 0
	var draw_pipelines := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	var pipeline_events: Array = []
	var sample_start := 0.0
	var elapsed := 0.0
	while elapsed<warmup+duration:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var dt := (now-previous)/1000000.0
		previous=now
		elapsed=(now-start)/1000000.0
		view.touch_input=driver.update(minf(dt,0.1),view.sim.cars,{"state":view.sim.state,"lights_out":true,"clock":view.sim.clock})
		if elapsed>warmup+duration*0.65 and elapsed<warmup+duration*0.8:
			view.touch_input.throttle=0.0
			view.touch_input.brake=0.8
		var camera_mode: String = view.camera_mode
		var next_camera: String=["chase","hood","cockpit","tv"][clampi(int(maxf(0.0,elapsed-warmup)/duration*4),0,3)]
		if cockpit: next_camera = "cockpit"
		if camera_mode!=next_camera:
			view.camera_mode=next_camera
			view.did_position_camera=false
		var compiled := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
		if elapsed<warmup:
			draw_pipelines=compiled
		else:
			if compiled>draw_pipelines:
				pipeline_events.append({"frame":frames.size(),"elapsed_s":elapsed-warmup,
					"station_m":view.sim.player.surface.s,"frame_ms":dt*1000.0,"count":compiled-draw_pipelines})
				draw_pipelines=compiled
			if sampled_draw_start<0:
				sampled_draw_start=Engine.get_frames_drawn()-1
				sample_start=Time.get_unix_time_from_system()-dt
			if fullscreen and (root.mode!=Window.MODE_FULLSCREEN or not root.has_focus()):
				interrupted+=1
			if not cameras.has(camera_mode): cameras.append(camera_mode)
			frames.append(dt*1000.0)
			if not per_camera.has(camera_mode):per_camera[camera_mode]={"frames":0,"seconds":0.0,"times":[]}
			per_camera[camera_mode].frames+=1;per_camera[camera_mode].seconds+=dt
			per_camera[camera_mode].times.append(dt*1000.0)
			cpu_frames.append(float(Performance.get_monitor(Performance.TIME_PROCESS))*1000.0)
			draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			peak_memory=maxf(peak_memory,Performance.get_monitor(Performance.MEMORY_STATIC))
			peak_video_memory=maxf(peak_video_memory,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
			max_speed=maxf(max_speed,view.sim.player.speed_kmh)
			max_steer=maxf(max_steer,absf(view.sim.player.steer))
			max_brake=maxf(max_brake,view.sim.player.brake)
			max_pitch=maxf(max_pitch,absf(view.sim.player.pitch))
			max_roll=maxf(max_roll,absf(view.sim.player.roll))
			for binding: Dictionary in view.wheel_nodes:
				max_applied_pitch=maxf(max_applied_pitch,absf(float(binding.get("body_pitch",0.0))))
				max_applied_roll=maxf(max_applied_roll,absf(float(binding.get("body_roll",0.0))))
				max_constraint_residual=maxf(max_constraint_residual,float(binding.get("max_constraint_residual",0.0)))
				unreachable_steering_frames=maxi(unreachable_steering_frames,int(binding.get("unreachable_steering_frames",0)))
				for corner: Dictionary in binding.get("corners",{}).values():
					max_travel=maxf(max_travel,absf(float(corner.get("travel",0.0))))
	await RenderingServer.frame_post_draw
	var sample_end:=Time.get_unix_time_from_system()
	var capture := viewport.get_texture().get_image()
	var color_range := Vector2(1.0,0.0)
	for y in range(10,capture.get_height(),60):
		for x in range(10,capture.get_width(),60):
			var color := capture.get_pixel(x,y)
			var luma := (color.r+color.g+color.b)/3.0
			color_range.x=minf(color_range.x,luma)
			color_range.y=maxf(color_range.y,luma)
	var visual_ok := color_range.y-color_range.x>0.15
	var report := {"schema_version":1,"viewport":"offscreen SubViewport UPDATE_ALWAYS","resolution":[1920,1080],"vsync":false,"adaptive":false,"quality":quality,"shadows":view.sun_light.shadow_enabled,"msaa":"2x","renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"gpu_vendor":RenderingServer.get_video_adapter_vendor(),"cpu":OS.get_processor_name(),"godot":Engine.get_version_info().string,"track":track_id,"cars":view.sim.cars.size(),"asset_ids":["aurora-player","aurora-race"],"cameras":cameras,"warmup_seconds":warmup,"sample_seconds":duration,"samples":frames.size(),"frame_median_ms":percentile(frames,0.5),"frame_p95_ms":percentile(frames,0.95),"frame_p99_ms":percentile(frames,0.99),"cpu_median_ms":percentile(cpu_frames,0.5),"cpu_p95_ms":percentile(cpu_frames,0.95),"draw_calls_median":percentile(draws,0.5),"draw_calls_p95":percentile(draws,0.95),"primitives_median":percentile(primitives,0.5),"static_memory_peak_bytes":peak_memory,"video_memory_peak_bytes":peak_video_memory,"race_clock":view.sim.race_clock,"max_player_speed_kmh":max_speed,"max_player_steer_deg":rad_to_deg(max_steer),"max_player_brake":max_brake,"capture_luma_range":color_range.y-color_range.x,"rendered_image_nonblank":visual_ok,"save_profile_written":false}
	report.rendered_frames_including_warmup=Engine.get_frames_drawn()-draw_start
	report.rendered_frames_sampled=Engine.get_frames_drawn()-sampled_draw_start
	report.render_sample_valid=report.rendered_frames_sampled>=frames.size()-1 and cameras.size()==(1 if cockpit else 4) and interrupted==0
	if cockpit:report.render_sample_valid=report.render_sample_valid and cameras.has("cockpit")
	if fullscreen:report.viewport="native fullscreen"
	report.difficulty="hard" if hard else "normal"
	report.fullscreen_interruptions=interrupted
	report.draw_pipeline_events=pipeline_events
	report.window_size_px=[root.size.x,root.size.y]
	report.sample_start_unix=sample_start
	report.sample_end_unix=sample_end
	report.frames_over_60hz_budget=frames.filter(func(ms):return ms>1000.0/60.0).size()
	report.sample_phase="RenderingServer.frame_post_draw"
	report.window_mode=root.mode
	report.track_prop_batches=track_batches
	report.car_mesh_instances=car_mesh_counts
	report.authored_geometry_cars=authored_cars
	report.msaa=["disabled","2x","4x","8x"][viewport.msaa_3d]
	report.msaa_matches_requested=report.msaa==("disabled" if msaa_samples==0 else "%dx"%msaa_samples)
	# Use elapsed time including overruns. A slow last frame must not inflate FPS.
	var measured_seconds := 0.0
	for sample: Dictionary in per_camera.values():
		measured_seconds += sample.seconds
		sample.average_fps = sample.frames / sample.seconds
		sample.frame_p99_ms = percentile(sample.times, .99)
		sample.erase("times")
	report.average_fps = frames.size()/maxf(measured_seconds,.000001)
	report.measured_seconds = measured_seconds
	report.load_seconds = load_seconds
	report.resolution = [capture.get_width(), capture.get_height()]
	report.internal_scale = viewport.scaling_3d_scale
	report.adaptive = app.settings.adaptive
	report.frame_budget_level = view.frame_budget.level
	report.fps_limit = fps_limit
	report.engine_cap = Engine.max_fps
	report.vsync = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	report.architecture = Engine.get_architecture_name()
	report.mixed = mixed
	report.frame_max_ms = percentile(frames,1.0)
	report.frames_over_33ms = frames.filter(func(ms):return ms>1000.0/30.0).size()
	report.frames_over_50ms = frames.filter(func(ms):return ms>50.0).size()
	report.max_native_body_pitch_deg=rad_to_deg(max_pitch)
	report.max_native_body_roll_deg=rad_to_deg(max_roll)
	report.max_applied_body_pitch_deg=rad_to_deg(max_applied_pitch)
	report.max_applied_body_roll_deg=rad_to_deg(max_applied_roll)
	report.camera_samples=per_camera
	report.max_visual_wheel_travel_m=max_travel
	report.max_rigid_link_endpoint_residual_m=max_constraint_residual
	report.unreachable_steering_frames=unreachable_steering_frames
	report.asset_ids=[]
	for vehicle in view.sim.cars:
		var asset_id := str(vehicle.spec.id)+("-player" if vehicle.is_player else "-race")
		if not report.asset_ids.has(asset_id): report.asset_ids.append(asset_id)
	report.suspension_model="Existing native axle forces and visual suspension rig"
	report.asset_override_caches=cache_records
	var rig_batches := 0
	var rig_sources := 0
	var rig_surfaces := 0
	for binding in view.wheel_nodes:
		var batch: Dictionary=binding.get("render_batch",{})
		if not batch.is_empty() and batch.active:
			rig_batches+=1
			rig_sources+=batch.sources.size()
			rig_surfaces+=batch.mesh.mesh.get_surface_count()
	report.rigid_render_batches=rig_batches
	report.rigid_source_meshes=rig_sources
	report.rigid_batch_surfaces=rig_surfaces
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output).get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file==null:
		push_error("Cannot write benchmark output: "+output)
		quit(2)
		return
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	view.set_process(false)
	view.native_audio.stop_all()
	view.camera_mode = "tv"
	var switch_camera := InputEventKey.new()
	switch_camera.keycode = KEY_C
	switch_camera.pressed = true
	for camera_mode in ["chase","cockpit","hood","tv"]:
		view._unhandled_key_input(switch_camera)
		var inside: bool = camera_mode == "cockpit"
		if (view.camera_mode != camera_mode or view.instruments.visible == inside
				or not view.standings_panel.visible or not view.minimap.visible
				or view.order_panel.visible == inside or view.timing_panel.visible == inside):
			push_error("Incorrect race overlay after camera switch to " + camera_mode)
			quit(2)
			return
		view.did_position_camera=false
		# The live cockpit renders one mirror each frame, even when the car is stationary.
		for frame in 3:
			view._update_visuals(0.0)
			await RenderingServer.frame_post_draw
		if camera_mode=="cockpit" and is_instance_valid(view.cockpit_presentation):
			var player = view.sim.player
			var snapshot := FileAccess.open(output.get_basename()+"-sensors.json",FileAccess.WRITE)
			var instruments: Dictionary = view.cockpit_presentation.dashboard.readings.duplicate()
			for key in instruments:
				if instruments[key] is float and not is_finite(instruments[key]): instruments[key] = null
			snapshot.store_string(JSON.stringify({"car":car_id,"physics_speed_kmh":player.speed_kmh,"engine_fraction":player.rpm,"gear":player.gear,"thermal":player.thermal,"electric":player.electric,"instruments":instruments},"  "))
		var camera_capture := viewport.get_texture().get_image()
		camera_capture.save_png(output.get_basename()+"-"+camera_mode+".png")
		if camera_mode=="chase": camera_capture.save_png(output.get_basename()+".png")
	print("VEHICLE_RACE_BENCHMARK ",JSON.stringify(report))
	quit(0 if visual_ok and frames.size()>20 and view.sim.cars.size()==(2 if track_id=="drag-strip" else 8) and track_batches>0 and car_mesh_counts.all(func(count):return count>0) and max_constraint_residual<0.0005 and unreachable_steering_frames==0 and report.msaa_matches_requested and report.render_sample_valid else 1)
