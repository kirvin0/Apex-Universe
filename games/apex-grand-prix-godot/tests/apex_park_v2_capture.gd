extends SceneTree
## Matched A/B renders from the real APEX Park RaceView; benchmark is a separate run.
## Requires GPU display driver, isolated APPDATA/APEX_ISOLATED_ROOT, and APEX_RENDER_OUTPUT.
const RaceView = preload("res://scripts/presentation/race_view.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const SEED := 1867
const STATIONS := [25,180,325,490,660,835,980,1125,1275,1440,1610,1780,1945,2115,2315,2525]
const HEROES := [25,660,1440,2315]
const STEP := 1.0/60.0

class ReviewApp extends Node:
	var catalog: Dictionary
	var career
	var tuning = preload("res://scripts/domain/native_tuning.gd")
	var canvas: Control
	var opponents := 3
	var workshop_section := "overview"
	var settings := {"quality":"high","fps":0,"camera":"hood","hud":"minimal","hud_scale":1.0,"master":0.0,"engine":0.8,"rivals":0.8,"gearbox":0.7,"tyres":0.6,"impact":0.8,"ambient":0.5,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false,"adaptive":false,"map":true,"notices":true,"vsync":false,"audio_quality":"auto","audio_output":"speakers","audio_range":"full","audio_preset":"standard"}
	func paint_color(_id: String) -> Color: return Color("e8e7e2")
	func car(id: String) -> Dictionary:
		for entry in catalog.cars:
			if entry.id==id: return entry
		return catalog.cars[0]
	func _save_settings() -> void: pass
	func _picture(parent: Control, path: String, rect: Rect2) -> TextureRect:
		var logo := TextureRect.new()
		logo.texture = load(path)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		UI.place(logo,parent,rect)
		return logo
	func _controls() -> void: pass
	func notify(_text: String) -> void: pass

var viewport: SubViewport
var view: RaceView
var output: String
var capture_records: Array[Dictionary] = []
var review_stations: Array = STATIONS
var hero_stations: Array = HEROES
var verge_close_stations: Array = []
var focused := false
var counts_only := false
var benchmark_draws := 0
var benchmark_drag := false
var failed := false

func _initialize() -> void:
	root.borderless = true
	root.unfocusable = true
	root.size = Vector2i(32,32)
	if DisplayServer.get_name() != "headless":
		root.position = DisplayServer.screen_get_position(0)+Vector2i(DisplayServer.screen_get_size(0).x-48,48)
	if OS.get_environment("APEX_REVIEW_HIDDEN")== "1": root.hide()
	call_deferred("run")

func run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	output = OS.get_environment("APEX_RENDER_OUTPUT")
	if isolated.is_empty() or not local.begins_with(isolated+"/") or DisplayServer.get_name() == "headless" or output.is_empty() or not DirAccess.dir_exists_absolute(output):
		push_error("A GPU window, existing output folder and isolated profile are required.")
		quit(2)
		return
	var quality := OS.get_environment("APEX_REVIEW_QUALITY")
	if quality not in ["low","medium","high","cinematic"]: quality = "high"
	var bench := "--benchmark" in OS.get_cmdline_user_args()
	focused = "--quick" in OS.get_cmdline_user_args()
	var concept := OS.get_environment("APEX_REVIEW_CONCEPT") == "1"
	counts_only = "--counts" in OS.get_cmdline_user_args()
	if focused:
		review_stations = [25,510,1920]
		hero_stations = review_stations
	if concept:
		# Begin before the start line to compare the gantry from the same
		# driving position rather than through a free camera or a post-start shot.
		review_stations = [2620,25,660,1385,1945,2410]
		hero_stations = review_stations
	if OS.get_environment("APEX_REVIEW_START_BUILDINGS") == "1":
		# Approach and starting grid, plus each separate building. The 25 m
		# feature angle matches the original visual review of the plain booths.
		review_stations = [2578,2620,5,25,48,62]
		hero_stations = review_stations
	if OS.get_environment("APEX_REVIEW_WHOLE_LAP") == "1":
		review_stations = [90,134,272,374,480,510,630,700,795,955,1065,1200,1350,1460,1530,1700,1830,1910,1990,2160,2280,2400,2490,2580]
		hero_stations = [90,630,1065,1460,1910,2400]
	var alpine := OS.get_environment("APEX_REVIEW_SIERRA") == "1"
	if alpine and not bench:
		review_stations = [38,116,192,290,380,500,630,686,800,920,1030,1160,1270,1410,1500,1650,1750,1830,1980,2110,2240,2400,2520,2670,2820,2890]
		hero_stations = [116,500,686,1270,1500,1830,2240,2670]
	var port := OS.get_environment("APEX_REVIEW_PORT") == "1"
	if port and not bench:
		review_stations = [38,116,192,275,382,480,555,640,760,840,920,1030,1135,1240,1390,1510,1660,1780,1940,2060,2170,2290,2410,2540,2640]
		hero_stations = [116,382,555,840,1135,1510,1940,2290,2540]
	if counts_only: hero_stations = []
	if bench:
		# The benchmark launcher checks that the player's actual game is not
		# running before placing this tiny unfocusable render helper on top.
		root.always_on_top = true
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1920,1080)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_2X
	root.add_child(viewport)
	var app := ReviewApp.new()
	app.settings.quality = quality
	app.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = app.car("aurora")
	var track_id := OS.get_environment("APEX_BENCH_TRACK") if bench else ""
	if track_id.is_empty(): track_id = "port-aurora" if port else ("sierra-alta" if alpine else "apex-park")
	var matches: Array = app.catalog.tracks.filter(func(t): return t.id == track_id)
	if matches.is_empty():
		push_error("Unknown benchmark track: " + track_id)
		quit(2)
		return
	var track_data: Dictionary = matches[0]
	if not bench and track_data.id == "apex-park":
		for station in [510,630,1910,1920]:
			if station in review_stations: verge_close_stations.append(station)
	benchmark_drag = str(track_data.mode) == "drag"
	var opponents := clampi(OS.get_environment("APEX_BENCH_OPPONENTS").to_int(), 1, 15) if bench and OS.has_environment("APEX_BENCH_OPPONENTS") else 3
	app.career = NativeCareer.new(app.catalog,app.catalog.default_profile.duplicate(true))
	viewport.add_child(app)
	app.canvas = Control.new()
	app.canvas.theme = UI.theme()
	app.canvas.size = Vector2(1920,1080)
	app.canvas.visible = false
	app.add_child(app.canvas)
	view = RaceView.new()
	viewport.add_child(view)
	print("Loading isolated RaceView …")
	var load_started := Time.get_ticks_usec()
	view.start(app,spec,track_data,{"opponents":opponents,"laps":10,"seed":SEED,"difficulty":"normal","skip_countdown":true,"camera":"hood"})
	var race_build_ms := (Time.get_ticks_usec()-load_started)/1000.0
	view.set_process(false)
	# Measure the track, not results UI, which expects a real player profile.
	if bench and view.sim.race_finished.is_connected(view._finished):
		view.sim.race_finished.disconnect(view._finished)
	print("RaceView ready; laps=",view.sim.player.laps_done," initial station=",view.sim.player.surface.s)
	var driver = Driver.new(view.sim.player,view.sim.track,{"tier":"hard","jitter":0.0,"seed":SEED})
	var report := {"mode":"benchmark" if bench else "stills","quality":quality,"size":[1920,1080],"msaa":viewport.msaa_3d,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info().string,"cpu":OS.get_processor_name(),"os":OS.get_name(),"seed":SEED,"track":track_data.id,"track_sha256":FileAccess.get_sha256("res://assets/tracks/%s.json" % track_id),"car_count":view.sim.cars.size(),"race_build_ms":race_build_ms,"fixed_simulation_hz":60,"adaptive":false,"vsync":false}
	if bench:
		report.merge(await benchmark(driver),true)
	else:
		await stills(driver)
		report.shots = capture_records
		report.lap_verified = view.sim.player.laps_done > 0
		var expected := review_stations.size() if counts_only else review_stations.size()+hero_stations.size()*4+1+int(alpine or port)+verge_close_stations.size()
		failed = failed or capture_records.size() != expected or not report.lap_verified
	report["failed"] = failed
	var file := FileAccess.open(output.path_join("benchmark.json" if bench else "shots.json"),FileAccess.WRITE)
	if not file:
		failed = true
	else:
		file.store_string(JSON.stringify(report,"  "))
		file.close()
	print("APEX PARK REVIEW: ",JSON.stringify(report if bench else {"total_shots":capture_records.size(),"quality":quality,"failed":failed}))
	viewport.queue_free()
	await create_timer(.2).timeout
	quit(1 if failed else 0)

func step(driver) -> void:
	var sim = view.sim
	sim.step(STEP,{"throttle":1.0,"steer":0.0,"brake":0.0,"shift_up":sim.player.rpm > .89 and sim.player.gear < sim.player.powertrain.gears} if benchmark_drag else driver.update(STEP,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))

func draw_frame() -> void:
	await process_frame
	RenderingServer.force_draw(false,STEP)

func warm_render(mode: String) -> void:
	view.camera_mode = mode
	view.did_position_camera = false
	view._update_visuals(0.0)
	for i in 12:
		view._update_visuals(0.0)
		await draw_frame()

func stills(driver) -> void:
	var index := 0
	var last := float(view.sim.player.surface.s)
	for tick in 16000:
		step(driver)
		var s := float(view.sim.player.surface.s)
		if index < review_stations.size() and s >= review_stations[index] and last < review_stations[index] and s-last < 10:
			var station: int = review_stations[index]
			await warm_render("hood")
			save_shot("%02d-%04dm-hood" % [index+1,station],station,"hood")
			if station in hero_stations:
				await warm_render("cockpit")
				save_shot("cockpit-%04dm" % station,station,"cockpit")
				await warm_render("chase")
				save_shot("chase-%04dm" % station,station,"chase")
				await warm_render("hood")
				var cam := view.camera
				var origin: Vector3 = cam.global_position
				var forward := -cam.global_basis.z
				cam.global_position = origin-22.0*forward+Vector3.UP*18.0+cam.global_basis.x*11.0
				cam.look_at(origin+50.0*forward+Vector3.UP*3.0)
				cam.fov = 77.0
				await draw_frame()
				save_shot("panorama-%04dm" % station,station,"panorama")
				cam.global_position = origin-10.0*forward+Vector3.UP*6.0-cam.global_basis.x*8.0
				cam.look_at(origin+28.0*forward+Vector3.UP*2.0)
				cam.fov = 62.0
				await draw_frame()
				save_shot("feature-%04dm" % station,station,"feature")
			if station in verge_close_stations:
				var track = view.sim.track
				var frame: Dictionary = track.at(float(station))
				var next_frame: Dictionary = track.at(float(station)+8.0)
				var side := 1.0
				var camera_lateral: float = side*(track.half_width+track.kerb_width+.62)
				var target_lateral: float = side*(track.half_width+track.kerb_width+2.05)
				var camera := view.camera
				camera.global_position = Vector3(frame.x+frame.rx*camera_lateral,frame.y+.78,frame.z+frame.rz*camera_lateral)
				camera.look_at(Vector3(next_frame.x+next_frame.rx*target_lateral,next_frame.y+.12,next_frame.z+next_frame.rz*target_lateral),Vector3.UP)
				camera.fov = 67.0
				await draw_frame()
				save_shot("verge-low-%04dm" % station,station,"verge-low")
			index += 1
		last = s
		if index == review_stations.size() and view.sim.player.laps_done > 0: break
	if counts_only: return
	var track = view.sim.track
	var start: Dictionary = track.at(0.0)
	view.camera.global_position = Vector3(start.x,start.y+230.0,start.z)
	view.camera.look_at(Vector3(start.x,start.y,start.z),Vector3.FORWARD)
	view.camera.fov = 70.0
	await draw_frame()
	save_shot("arena-overhead",0,"overhead")
	if OS.get_environment("APEX_REVIEW_SIERRA")== "1":
		view.camera.global_position = Vector3(-23,825,-7)
		view.camera.look_at(Vector3(-23,20,-7),Vector3.FORWARD)
		view.camera.fov = 61.0
		await draw_frame()
		save_shot("sierra-whole-overhead",0,"overhead-full")
	elif OS.get_environment("APEX_REVIEW_PORT")== "1":
		view.camera.global_position = Vector3(0,770,0)
		view.camera.look_at(Vector3.ZERO,Vector3.FORWARD)
		view.camera.fov = 58.0
		await draw_frame()
		save_shot("port-whole-overhead",0,"overhead-full")

func save_shot(stem: String, station: int, camera_kind: String) -> void:
	var img := viewport.get_texture().get_image()
	var span := Vector2(1.0,0.0)
	for y in range(50,1030,60):
		for x in range(50,1870,60):
			var lum := img.get_pixel(x,y).get_luminance()
			span.x = minf(span.x,lum)
			span.y = maxf(span.y,lum)
	var camera := view.camera
	var p := camera.global_position
	var f := -camera.global_basis.z
	var valid := span.y-span.x >= 0.12 and (counts_only or img.save_png(output.path_join(stem+".png")) == OK)
	capture_records.append({"file":stem+".png","station_m":station,"actual_station_m":view.sim.player.surface.s,"camera":camera_kind,"position":[p.x,p.y,p.z],"forward":[f.x,f.y,f.z],"fov":camera.fov,"speed_kmh":view.sim.player.speed_kmh,"luminance_spread":span.y-span.x,"draw_calls_global":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"visible_draw_calls_subviewport":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"valid":valid})
	failed = failed or not valid
	print("CAPTURE ",stem," ",roundi(view.sim.player.speed_kmh)," km/h valid=",valid)

func percentile(sample: Array, fraction: float) -> float:
	var sorted := sample.duplicate()
	sorted.sort()
	return float(sorted[clampi(ceili(sorted.size()*fraction)-1,0,sorted.size()-1)]) if not sorted.is_empty() else 0.0

func _route_complete() -> bool:
	return view.sim.player.finished if benchmark_drag else view.sim.player.laps_done > 0

func benchmark(driver) -> Dictionary:
	# A fixed number of physics ticks per rendered frame produces the same
	# route, AI and workload regardless of machine speed. This is a relative
	# GPU/production-view benchmark, not an interactive physics-cadence run.
	var ticks_per_frame := 2 if benchmark_drag else 6
	# Allow production-rate (one 60 Hz simulation tick per rendered frame)
	# comparisons as well as accelerated full-lap profiling. The latter is
	# useful for repeatable sector coverage, while one tick reflects the normal
	# interactive render workload more faithfully.
	var tick_override := OS.get_environment("APEX_BENCH_TICKS_PER_FRAME")
	if tick_override.is_valid_int():
		ticks_per_frame = clampi(tick_override.to_int(), 1, 8)
	var force := OS.get_environment("APEX_REVIEW_FORCE_DRAW") == "1"
	if force:
		RenderingServer.render_loop_enabled = false
		RenderingServer.frame_post_draw.connect(func(): benchmark_draws += 1)
	var frames: Array[float] = []
	var script_ms: Array[float] = []
	var queue_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var scene_draws: Array[float] = []
	var sectors := {}
	var static_peak := 0.0
	var video_peak := 0.0
	var sample_limit := 4000 if ticks_per_frame > 1 else 18000
	var sample_override := OS.get_environment("APEX_BENCH_MAX_FRAMES")
	if sample_override.is_valid_int():
		sample_limit = clampi(sample_override.to_int(), 300, 24000)
	var warm := 0
	for i in 90:
		view._update_visuals(0.0)
		if force:
			await process_frame
			RenderingServer.force_draw(true, STEP)
		else:
			await RenderingServer.frame_post_draw
		warm += 1
	var before := benchmark_draws if force else Engine.get_frames_drawn()
	while not _route_complete() and frames.size()<sample_limit:
		var frame_start := Time.get_ticks_usec()
		var s := float(view.sim.player.surface.s)
		for j in ticks_per_frame: step(driver)
		var mode := "cockpit" if (int(s/160.0) % 2) else "hood"
		if mode != view.camera_mode:
			view.camera_mode = mode
			view.did_position_camera = false
		view._update_visuals(STEP)
		var script_ready := Time.get_ticks_usec()
		script_ms.append((script_ready-frame_start)/1000.0)
		if force:
			await process_frame
			queue_ms.append((Time.get_ticks_usec()-script_ready)/1000.0)
			RenderingServer.force_draw(true, STEP)
		else:
			await RenderingServer.frame_post_draw
		var ms := (Time.get_ticks_usec()-frame_start)/1000.0
		frames.append(ms)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		scene_draws.append(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		var sector := str(clampi(int((s-view.sim.track.drag_start_s)/maxf(1.0,view.sim.drag_distance_m*.2)) if benchmark_drag else int(s/(view.sim.track.length*.2)),0,4))
		if not sectors.has(sector): sectors[sector] = []
		sectors[sector].append(ms)
		static_peak = maxf(static_peak,Performance.get_monitor(Performance.MEMORY_STATIC))
		video_peak = maxf(video_peak,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var actual_drawn := (benchmark_draws if force else Engine.get_frames_drawn())-before
	failed = failed or frames.size()<(150 if benchmark_drag else 300) or not _route_complete() or actual_drawn<frames.size()-1
	var sector_summary := {}
	for sector in sectors:
		var sample: Array = sectors[sector]
		sector_summary[sector] = {"samples":sample.size(),"median_ms":percentile(sample,.5),"p99_ms":percentile(sample,.99)}
	var p99 := percentile(frames,.99)
	var slowest := frames.duplicate()
	slowest.sort()
	var one_percent := slowest.slice(-maxi(1,ceili(0.01*frames.size())))
	var slow_mean: float = one_percent.reduce(func(acc,v):return acc+v,0.0)/maxi(1,one_percent.size())
	return {"submission":"forced-single-draw" if force else "engine-frame-post-draw","samples":frames.size(),"warmup_frames":warm,"ticks_per_frame":ticks_per_frame,"rendered_frames":actual_drawn,"lap_verified":_route_complete(),"average_fps":1000.0*frames.size()/maxf(frames.reduce(func(acc,v):return acc+v,0.0),.001),"one_percent_low_fps":1000.0/maxf(slow_mean,.001),"fps_at_p99_frame_time":1000.0/maxf(p99,.001),"script_p99_ms":percentile(script_ms,.99),"queue_p99_ms":percentile(queue_ms,.99),"median_frame_ms":percentile(frames,.5),"p95_frame_ms":percentile(frames,.95),"p99_frame_ms":p99,"draw_calls_median":percentile(draw_calls,.5),"draw_calls_p95":percentile(draw_calls,.95),"race_view_visible_draw_calls_median":percentile(scene_draws,.5),"static_memory_peak_bytes":static_peak,"video_memory_driver_peak_bytes":video_peak,"sector_samples":sector_summary,"camera_sequence":"alternating hood and cockpit by 160m band, production mirrors"}
