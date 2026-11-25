extends SceneTree
## Render the production race view into a 1080p offscreen viewport. No profile IO.
## godot --path games/apex-grand-prix-godot --script res://tests/vehicle_race_benchmark.gd -- --output=D:/report.json --seconds=12
const RaceView = preload("res://scripts/presentation/race_view.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const UI = preload("res://scripts/presentation/ui.gd")

class BenchmarkApp extends Node:
	var catalog: Dictionary
	var career
	var tuning = preload("res://scripts/domain/native_tuning.gd")
	var canvas: Control
	var opponents := 7
	var workshop_section := "overview"
	var settings := {"quality":"high","fps":0,"camera":"chase","hud":"full","hud_scale":1.0,"master":0.0,"engine":0.8,"rivals":0.8,"gearbox":0.7,"tyres":0.6,"impact":0.8,"ambient":0.5,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false,"adaptive":false,"map":true,"notices":true,"vsync":false,"audio_quality":"auto","audio_output":"speakers","audio_range":"full","audio_preset":"standard"}
	func paint_color(_id: String) -> Color: return Color("e8e7e2")
	func car(id: String) -> Dictionary:
		for entry in catalog.cars:
			if entry.id==id: return entry
		return catalog.cars[0]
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
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# A fully offscreen/minimized Windows window may suppress drawing while
	# process_frame keeps ticking. A tiny unfocusable window keeps the real
	# display driver active; the measured race stays in its1080p SubViewport.
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.unfocusable=true
	root.always_on_top=true
	root.size=Vector2i(32,32)
	root.position=DisplayServer.screen_get_position(0)+Vector2i(DisplayServer.screen_get_size(0).x-48,48)
	var viewport := SubViewport.new()
	viewport.name="ProductionRaceBenchmark"
	viewport.size=Vector2i(1920,1080)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d=Viewport.MSAA_DISABLED if msaa_samples==0 else Viewport.MSAA_2X if msaa_samples==2 else Viewport.MSAA_8X if msaa_samples==8 else Viewport.MSAA_4X
	root.add_child(viewport)
	var app := BenchmarkApp.new()
	app.settings.quality = quality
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
	# Use the selected model for the player and all seven rivals.
	app.catalog.cars=[spec]
	app.career=load("res://scripts/domain/native_career.gd").new(app.catalog,app.catalog.default_profile.duplicate(true))
	viewport.add_child(app)
	app.canvas=Control.new()
	app.canvas.theme=UI.theme()
	app.canvas.size=Vector2(1920,1080)
	app.add_child(app.canvas)
	var view := RaceView.new()
	viewport.add_child(view)
	view.start(app,spec,track_data,{"opponents":7,"laps":100,"seed":1867,"difficulty":"normal","skip_countdown":true})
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
		var camera_mode: String=["chase","hood","cockpit","tv"][clampi(int(maxf(0.0,elapsed-warmup)/duration*4),0,3)]
		if view.camera_mode!=camera_mode:
			view.camera_mode=camera_mode
			view.did_position_camera=false
		if elapsed>=warmup:
			if sampled_draw_start<0: sampled_draw_start=Engine.get_frames_drawn()-1
			if not cameras.has(camera_mode): cameras.append(camera_mode)
			frames.append(dt*1000.0)
			if not per_camera.has(camera_mode):per_camera[camera_mode]={"frames":0,"seconds":0.0}
			per_camera[camera_mode].frames+=1;per_camera[camera_mode].seconds+=dt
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
	var capture := viewport.get_texture().get_image()
	var color_range := Vector2(1.0,0.0)
	for y in range(50,1030,60):
		for x in range(50,1870,60):
			var color := capture.get_pixel(x,y)
			var luma := (color.r+color.g+color.b)/3.0
			color_range.x=minf(color_range.x,luma)
			color_range.y=maxf(color_range.y,luma)
	var visual_ok := color_range.y-color_range.x>0.15
	var report := {"schema_version":1,"viewport":"offscreen SubViewport UPDATE_ALWAYS","resolution":[1920,1080],"vsync":false,"adaptive":false,"quality":quality,"shadows":view.sun_light.shadow_enabled,"msaa":"2x","renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"gpu_vendor":RenderingServer.get_video_adapter_vendor(),"cpu":OS.get_processor_name(),"godot":Engine.get_version_info().string,"track":track_id,"cars":view.sim.cars.size(),"asset_ids":["aurora-player","aurora-race"],"cameras":cameras,"warmup_seconds":warmup,"sample_seconds":duration,"samples":frames.size(),"frame_median_ms":percentile(frames,0.5),"frame_p95_ms":percentile(frames,0.95),"frame_p99_ms":percentile(frames,0.99),"cpu_median_ms":percentile(cpu_frames,0.5),"cpu_p95_ms":percentile(cpu_frames,0.95),"draw_calls_median":percentile(draws,0.5),"draw_calls_p95":percentile(draws,0.95),"primitives_median":percentile(primitives,0.5),"static_memory_peak_bytes":peak_memory,"video_memory_peak_bytes":peak_video_memory,"race_clock":view.sim.race_clock,"max_player_speed_kmh":max_speed,"max_player_steer_deg":rad_to_deg(max_steer),"max_player_brake":max_brake,"capture_luma_range":color_range.y-color_range.x,"rendered_image_nonblank":visual_ok,"save_profile_written":false}
	report.rendered_frames_including_warmup=Engine.get_frames_drawn()-draw_start
	report.rendered_frames_sampled=Engine.get_frames_drawn()-sampled_draw_start
	report.render_sample_valid=report.rendered_frames_sampled>=frames.size()-1
	report.sample_phase="RenderingServer.frame_post_draw"
	report.window_mode=root.mode
	report.track_prop_batches=track_batches
	report.car_mesh_instances=car_mesh_counts
	report.authored_geometry_cars=authored_cars
	report.msaa=["disabled","2x","4x","8x"][viewport.msaa_3d]
	report.msaa_matches_requested=report.msaa==("disabled" if msaa_samples==0 else "%dx"%msaa_samples)
	report.average_fps=frames.size()/duration
	report.max_native_body_pitch_deg=rad_to_deg(max_pitch)
	report.max_native_body_roll_deg=rad_to_deg(max_roll)
	report.max_applied_body_pitch_deg=rad_to_deg(max_applied_pitch)
	report.max_applied_body_roll_deg=rad_to_deg(max_applied_roll)
	report.camera_samples=per_camera
	report.max_visual_wheel_travel_m=max_travel
	report.max_rigid_link_endpoint_residual_m=max_constraint_residual
	report.unreachable_steering_frames=unreachable_steering_frames
	report.asset_ids=[car_id+"-player",car_id+"-race"]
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
	view.camera_mode = "tv"
	var switch_camera := InputEventKey.new()
	switch_camera.keycode = KEY_C
	switch_camera.pressed = true
	for camera_mode in ["chase","cockpit","hood","tv"]:
		view._unhandled_key_input(switch_camera)
		var inside: bool = camera_mode == "cockpit"
		if (view.camera_mode != camera_mode or view.instruments.visible == inside
				or not view.standings_panel.visible or view.minimap.visible == inside
				or view.order_panel.visible == inside or view.timing_panel.visible == inside):
			push_error("Incorrect race overlay after camera switch to " + camera_mode)
			quit(2)
			return
		view.did_position_camera=false
		view._update_visuals(0.0)
		for frame in range(3): await process_frame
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
