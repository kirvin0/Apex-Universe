extends SceneTree
## GPU benchmark. Use an isolated guest with a normal windowed GPU driver.
## One identical car, turn inputs from the route follower, no camera animation
## substituted for driving. Optional fixed step mode is only for A/B tests.
const Driver=preload("res://tests/valley_driver.gd")
const Routes=preload("res://tests/valley_routes.gd")
const Timing=preload("res://scripts/presentation/race_frame_budget.gd")
const SITES="pass,factory,fen,grove,strip,pit,lake,highway,works,skid,summit,fuel"
var viewport:=SubViewport.new()
var app
var view
var args:Dictionary={}
var report:Dictionary={}
var output:=""
var seconds:=8.
var camera:="chase"
var fixed:=false
var warmup:=2.

func _initialize():
	for token in OS.get_cmdline_user_args():
		if not token.begins_with("--"):continue
		args[token.trim_prefix("--").get_slice("=",0)]=token.get_slice("=",1)
	var isolate:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	var own:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if isolate.is_empty() or not own.begins_with(isolate+"/") or DisplayServer.get_name()=="headless":
		push_error("A GPU and an isolated user directory are required")
		quit(2)
		return
	if args.has("tour"):
		args.sites="grove"
		args.rounds=1
	output=args.get("output","user://blackstone-performance.json")
	camera=args.get("camera","chase")
	fixed=args.has("fixed")
	seconds=maxf(1.,float(args.get("seconds","8")))
	warmup=maxf(0.,float(args.get("warmup","2")))
	call_deferred("_start")

func set_up():
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.unfocusable=true
	root.size=Vector2i(32,32)
	root.position=DisplayServer.screen_get_position(0)+Vector2i(DisplayServer.screen_get_size(0).x-2,52)
	root.always_on_top=true
	viewport.size=Vector2i(1920,1080)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	app=load("res://main.tscn").instantiate()
	viewport.add_child(app)
	var requested:String=args.get("quality","cinematic")
	var sync:=args.has("vsync")
	var fps:=int(args.get("fps","0"))
	var antialias:=int(args.get("msaa","-1"))
	app.settings.merge({"transmission":"auto","quality":requested,"adaptive":args.has("adaptive"),
		"camera":"chase" if camera=="mixed" else camera,"fps":fps,"vsync":sync,
		"sync_mode":"auto" if sync else "off","window_mode":"window"},true)
	app.apply_preferences()
	Timing.apply_frame_limit(fps)
	if antialias in [0,2,4,8]:
		viewport.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_8X][[0,2,4,8].find(antialias)]
	var car:String=args.get("car","aurora")
	# Restrict the fixture to an isolated fresh guest. Never unlock a car
	# in a live profile and never alter the normal planner selection rule.
	if not car in app.profile.data.ownedCars:
		if app.profile.data.races>0 or not car in Book.Energy.FLEET:return false
		app.profile.data.ownedCars.append(car)
	app._select_owned_car(car)
	app.open_valley()
	app.valley_nav.select(str(args.get("sites",SITES)).get_slice(",",0))
	await process_frame
	var begin:=Time.get_ticks_usec()
	app.enter_valley()
	view=app.race_view
	for i in 4096:
		await process_frame
		if not is_instance_valid(view):return false
		if view.cabin_ready:break
	if not view.cabin_ready:return false
	if fixed:view.set_process(false)
	report={"godot":Engine.get_version_info().string,"cpu":OS.get_processor_name(),
		"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"driver":RenderingServer.get_current_rendering_driver_name(),"viewport":"SubViewport UPDATE_ALWAYS",
		"resolution":[viewport.size.x,viewport.size.y],"quality":requested,"adaptive":app.settings.adaptive,
		"msaa":[0,2,4,8][viewport.msaa_3d],"car":view.sim.player.spec.id,"camera":camera,"fixed":fixed,
		"vsync":DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED,"cap":Engine.max_fps,
		"loading_s":(Time.get_ticks_usec()-begin)*.000001,"warmup_s":warmup,"samples":[]}
	print("BLACKSTONE ",JSON.stringify(report))
	return report.car==car

const Book=preload("res://scripts/roam/planner.gd")
func _driver(site:String)->Driver:
	if args.has("tour"):return Routes.tour(view.field,ceili(seconds/200.)+2)
	return Routes.launch(view.field,site)

func _travel(site:String)->bool:
	if not site in view.guide.sites:return false
	if not view.sim.travel(view.field.spawn(site)):return false
	view.guide.select(site)
	return true

static func q(a,f:float):
	return a[clampi(ceili(f*a.size())-1,0,a.size()-1)]

func _write()->bool:
	var handle:=FileAccess.open(output,FileAccess.WRITE)
	if not handle:return false
	handle.store_string(JSON.stringify(report,"  "))
	handle.close()
	return true

func _run(site:String):
	var player=view.sim.player
	var driver:=_driver(site)
	var span:=0.
	# Do not grow four arrays of Variants and a per-camera copy while we
	# measure the game's memory slope. Size the log once before the warmup.
	var marks:=PackedFloat64Array()
	var calls:=PackedInt32Array()
	var tris:=PackedInt32Array()
	var cpu:=PackedFloat32Array()
	var guess:=ceili(seconds*float(maxi(64,Engine.max_fps)))+64
	for log in [marks,calls,tris,cpu]:log.resize(guess)
	var nr:=0
	var segments:=[]
	var lane:=""
	var readings:=[]
	var over33:=0
	var over50:=0
	var ram:=0
	var vram:=0
	var moments:Dictionary={}
	var tracing:=args.has("trace")
	var pre_draw:=PackedInt64Array([0])
	var measure:=func():pre_draw[0]=Time.get_ticks_usec()
	if tracing:RenderingServer.frame_pre_draw.connect(measure)
	var trace:=[]
	var moved:=float(view.sim.distance_m)
	var collisions:=int(view.sim.collisions)
	var log_at:=30.
	var stalls:=0
	var idle:=0.
	var cycle:=float(args.get("cycle","0"))
	var stamp:=Time.get_ticks_usec()
	var prev:=stamp
	var start:=0
	var drawn:=Engine.get_frames_drawn()
	while true:
		var tick:=Time.get_ticks_usec()
		var t:=span-warmup
		var mode:=camera
		if camera=="mixed":
			var phase:=fmod(maxf(.0,t),cycle)/cycle if cycle>0. else t/seconds
			mode=["chase","hood","cockpit","tv"][clampi(floori(phase*4.),0,3)]
		if view.camera_mode!=mode:
			view.camera_mode=mode
			view.did_position_camera=false
		view.touch_input=driver.controls(player)
		if fixed:view._process(1./60.)
		if fixed:await process_frame
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		var duration:=float(now-prev)*.001
		prev=now
		span+=1./60. if fixed else duration*.001
		if t<0.:continue
		if start==0:start=tick
		if lane!=mode:
			lane=mode
			segments.append([nr,mode])
		if nr>=marks.size():
			var capacity:=nr*2
			for stream in [marks,calls,tris,cpu]:stream.resize(capacity)
		marks[nr]=duration
		calls[nr]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris[nr]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		cpu[nr]=Performance.get_monitor(Performance.TIME_PROCESS)*1000.
		nr+=1
		if tracing:
			var actor=view.cockpit_presentation
			var mirror="—"
			for entry in actor.mirrors:
				if entry.viewport.render_target_update_mode==SubViewport.UPDATE_ONCE:mirror=entry.role
			trace.append([mode,(pre_draw[0]-tick)*.001,(now-pre_draw[0])*.001,calls[nr-1],tris[nr-1],actor.mirror_render_requests,mirror,int(player.pos.x),int(player.pos.z),view.forest.last.x,view.grime.active])
		if duration>1000./30.:over33+=1
		if duration>50.:over50+=1
		ram=maxi(ram,OS.get_static_memory_usage())
		vram=maxi(vram,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		if player.speed<.22:
			idle+=duration*.001
			if idle>2.:stalls+=1
		else:idle=0.
		if nr%90==1:
			readings.append([roundi(span*1000),roundi(player.pos.x),roundi(player.pos.z),roundi(player.speed_kmh),
				OS.get_static_memory_usage(),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
				view.field.ruts.hot.size(),view.field.ruts.cold.size(),view.field.ruts.reloads,
				view.field.ruts._end,roundi(driver.along),view.sim.collisions-collisions,view.sim.clock])
		if t>=log_at:
			print("TRIP s %.1f  fps %.1f  route %.1f  km/h %.1f  cache %d + %d  misses %d  hit %d  late %d  cpu/gpu %d/%d"%[
				t,nr/t,driver.along,player.speed_kmh,view.field.ruts.hot.size(),view.field.ruts.cold.size(),
				view.field.ruts.reloads,view.sim.collisions-collisions,over50,OS.get_static_memory_usage()>>20,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)>>20])
			log_at+=30.
		if t>=seconds:break
	var elapsed:=float(prev-start)*.000001
	var count:=nr
	for stream in [marks,calls,tris,cpu]:stream.resize(count)
	segments.append([count,""])
	for i in segments.size()-1:
		var id:String=segments[i][1]
		if not moments.has(id):moments[id]=[]
		for j in range(segments[i][0],segments[i+1][0]):moments[id].append(marks[j])
	var data:Dictionary={"site":site,"measured_s":elapsed,"samples":count,"mean_fps":count/elapsed,
		"over_33_ms":over33,"over_50_ms":over50,"rendered_total":Engine.get_frames_drawn()-drawn,
		"memory_peak":ram,"vram_peak":vram,"snapshots":readings,
		"distance_m":view.sim.distance_m-moved,"peak_speed":driver.highest*3.6,
		"max_deviation":driver.max_error,"contacts":view.sim.collisions-collisions,"idle_frames_after_2s":stalls,"retrieved":view.field.ruts.reloads,"pagefile":view.field.ruts._end,
		"position":[player.pos.x,player.pos.y,player.pos.z],"fuel":view.sim.journey.energy.left}
	if tracing:
		RenderingServer.frame_pre_draw.disconnect(measure)
		data.trace=trace
	data.cameras={}
	for key in moments:
		var times:Array=moments[key]
		times.sort()
		data.cameras[key]={"fps":times.size()*1000./float(times.reduce(func(a,b):return a+b,0.)),
			"samples":times.size(),"p95":q(times,.95),"p99":q(times,.99),"max":times.back()}
	if args.has("frames"):data.frame_ms=marks.duplicate()
	marks.sort()
	cpu.sort()
	calls.sort()
	tris.sort()
	data.merge({"median_ms":q(marks,.5),"p95_ms":q(marks,.95),"p99_ms":q(marks,.99),"max_ms":marks[-1],
		"p95_process":q(cpu,.95),"calls":q(calls,.5),"primitives":q(tris,.5)})
	print("ZONE %s   %.2f fps  %.2f,%.2f,%.2f,max %.2f ms  >50 %d   %d/%dk   %d/%d MiB   %dm %dkm/h %d hits"%[
		site,data.mean_fps,data.median_ms,data.p95_ms,data.p99_ms,data.max_ms,over50,data.calls,
		data.primitives/1000,ram>>20,vram>>20,roundi(data.distance_m),roundi(data.peak_speed),data.contacts])
	report.samples.append(data)
	if stalls or data.contacts or data.max_deviation>9.:return false
	if not args.has("tour") and driver.along+2.>=driver.total:
		push_error("Endpoint reached. Shorten --seconds or use --tour for long tests")
		return false
	return data.rendered_total>=count-1 and count>10 and data.distance_m>.5 and data.primitives>5000 and data.calls>20

func _start()->void:
	if not await set_up():
		push_error("Cannot launch the benchmark")
		quit(2)
		return
	var good:=true
	for run in maxi(1,int(args.get("rounds","1"))):
		for site in str(args.get("sites",SITES)).split(","):
			if not _travel(site) or not await _run(site):
				good=false
				break
			if not _write():
				push_error("Cannot write benchmark")
				good=false
				break
	var shot=viewport.get_texture().get_image()
	shot.resize(32,18,Image.INTERPOLATE_BILINEAR)
	var hi:=0.
	var lo:=1.
	for y in 18:
		for x in 32:
			var lum:float=shot.get_pixel(x,y).get_luminance()
			hi=maxf(lum,hi)
			lo=minf(lum,lo)
	report.luma_range=hi-lo
	good=good and report.luma_range>.11 and _write()
	view.leave("valley")
	await process_frame
	app.queue_free()
	for i in 14:await process_frame
	print("VALLEY BENCH ",good)
	quit(0 if good else 1)
