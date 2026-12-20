extends SceneTree
const Budget = preload("res://scripts/presentation/race_frame_budget.gd")
const Road = preload("res://scripts/presentation/rendered_road.gd")
const RaceView = preload("res://scripts/presentation/race_view.gd")
class AppStub extends RefCounted:
	var settings := {"adaptive":true}
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
func feed(budget, fps: float,seconds: float,enabled := true) -> void:
	for i in roundi(fps*seconds): budget.tick(1.0/fps,enabled)
func _run() -> void:
	check(Budget.engine_cap(60,true,60.0,true)==0 and Budget.engine_cap(60,true,59.94,true)==0,
		"Metal uses display pacing when VSync matches the requested cap")
	check(Budget.engine_cap(60,true,120.0,true)==60 and Budget.engine_cap(30,true,60.0,true)==30,
		"Higher refresh rates preserve the lower player-selected frame limit")
	check(Budget.engine_cap(60,false,60.0,true)==60 and Budget.engine_cap(60,true,-1.0,true)==60
		and Budget.engine_cap(60,true,60.0,false)==60,"No VSync, unknown refresh and other drivers retain the engine cap")
	check(Budget.auto_pacing(60,75.0) and Budget.auto_pacing(60,144.0),"Fractional refresh ratios use the capped clock in Auto")
	check(not Budget.auto_pacing(60,59.94) and not Budget.auto_pacing(60,120.0) and not Budget.auto_pacing(30,60.0),"Matching presentation intervals retain sync")
	check(not Budget.auto_pacing(0,75.0) and not Budget.auto_pacing(60,-1.0),"Uncapped or unknown refresh leaves sync alone")
	var budget:=Budget.new()
	feed(budget,60,8)
	check(budget.level==0 and budget.distance("high")==105.0,"Stable 60 FPS retains the full preset")
	budget.tick(.10,true)
	feed(budget,60,2)
	check(budget.level==0,"A brief loading spike does not reduce a graphics tier")
	var capped:=Budget.new()
	capped.set_fps_limit(30)
	feed(capped,30,12)
	check(capped.level==0,"A deliberate 30 FPS cap keeps the full preset at 30 FPS")
	feed(capped,23,5)
	check(capped.level>0,"A missed 30 FPS budget still lowers detail")
	feed(capped,30,15)
	check(capped.level==0,"Recovery remains possible under the chosen cap")
	var target:=Budget.new()
	feed(target,60,8)
	feed(target,55,4)
	check(target.level==1 and target.distance("high")<=68.3,"Sustained sub-60 performance reduces only the distant shadow budget")
	feed(budget,37,5)
	check(budget.level==1 and budget.distance("high")<105.0 and budget.distance("high")>68.0,"Sustained pressure first shortens distant shadows")
	feed(budget,29,5)
	check(budget.level==2 and budget.shadow_mode("cinematic")==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,"Lower performance preserves nearby shadows at a cheaper distance")
	check(budget.distance("cinematic",true)==175. and budget.shadow_mode("cinematic",true)==DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,"An explicit shadow override keeps its distance and cascades")
	feed(budget,20,6)
	check(budget.level==3 and budget.distance("high")>=30.0,"Severe pressure keeps nearby depth rather than removing all shadows")
	feed(budget,75,1)
	check(budget.level==3,"A short fast interval cannot toggle visuals back")
	feed(budget,70,19)
	check(budget.level==0 and budget.shadow_mode("cinematic")==DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,"Sustained recovery restores the saved preset progressively")
	feed(budget,33,8)
	check(budget.level>0 and budget.tick(.016,false) and budget.level==0,"Toggling Adaptive off restores full graphics immediately")
	var alpine:=Budget.new()
	alpine.configure_thresholds([.0170,.0195,.0240],[.0167,.0182,.0215])
	feed(alpine,60,8)
	check(alpine.level==0,"Sierra Alta's tighter adaptive threshold preserves stable 60 FPS without reducing quality")
	feed(alpine,55,4)
	check(alpine.level==1,"Sierra Alta begins trimming distant scenery and render scale during a sustained sub-60 interval")
	var harbor:=Budget.new()
	harbor.configure_thresholds([.0170,.0195,.0240],[.0167,.0182,.0215])
	feed(harbor,60,8)
	check(harbor.level==0,"Port Aurora keeps native 3D resolution while meeting the 60 FPS budget")
	feed(harbor,55,4)
	check(harbor.level==1,"Port Aurora enters adaptive 3D scaling after sustained sub-60 FPS")
	var render_view:=RaceView.new()
	root.add_child(render_view)
	render_view.app=AppStub.new()
	render_view.frame_budget=harbor
	var viewport:=render_view.get_viewport()
	var original_scale:=viewport.scaling_3d_scale
	var original_mode:=viewport.scaling_3d_mode
	var original_msaa:=viewport.msaa_3d
	harbor.level=0
	render_view._apply_port_frame_budget("high")
	check(is_equal_approx(viewport.scaling_3d_scale,original_scale) and viewport.msaa_3d==original_msaa,
		"Port Aurora leaves stable high-quality rendering untouched")
	harbor.level=1
	render_view._apply_port_frame_budget("high")
	var fixed_targets := Budget.uses_metal()
	check(is_equal_approx(viewport.scaling_3d_scale,original_scale if fixed_targets else .92),
		"Port Aurora preserves Metal targets and scales the Compatibility viewport under pressure")
	harbor.level=2
	render_view._apply_port_frame_budget("high")
	var pressure_scale := original_scale if fixed_targets else .84
	var pressure_msaa := original_msaa if fixed_targets else Viewport.MSAA_DISABLED
	check(is_equal_approx(viewport.scaling_3d_scale,pressure_scale) and viewport.msaa_3d==pressure_msaa,
		"Port Aurora retains MSAA and scale on Metal without changing the existing Compatibility policy")
	render_view._restore_port_viewport()
	render_view._apply_sierra_frame_budget("high")
	check(is_equal_approx(viewport.scaling_3d_scale,pressure_scale) and viewport.msaa_3d==pressure_msaa,
		"Sierra Alta uses the same render target policy as Port Aurora")
	render_view._restore_sierra_viewport()
	check(is_equal_approx(viewport.scaling_3d_scale,original_scale) and viewport.scaling_3d_mode==original_mode and viewport.msaa_3d==original_msaa,
		"Port Aurora restores the user's viewport settings after leaving the race")
	render_view.free()
	alpine.restore_default_thresholds()
	check(is_equal_approx(float(alpine.pressure_thresholds[0]),.018),"Non-Sierra tracks restore the shared default adaptive thresholds")
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/port-aurora.json"))
	var a:=NativeTrack.new(data)
	var b:=NativeTrack.new(data)
	var settings:Dictionary={"mode":"circuit","crown":.025}
	Road.ribbon_cache.clear()
	var start:=Time.get_ticks_usec()
	Road.configure(a,settings)
	var cold:=(Time.get_ticks_usec()-start)/1000.0
	var a_revision:=int(a.get_meta("rendered_road_revision"))
	start=Time.get_ticks_usec()
	Road.configure(b,settings)
	var warm:=(Time.get_ticks_usec()-start)/1000.0
	check(Road.ribbon_cache.size()==1 and int(b.get_meta("rendered_road_revision"))>a_revision,"Recreated same-track sessions reuse geometry with independently invalidated queries")
	var spot:=a.at(550.0)
	var pa:=Road.sample(a,spot.x,spot.z,spot.index)
	var pb:=Road.sample(b,spot.x,spot.z,spot.index)
	check(pa==pb,"The cached road gives the exact same wheel contact")
	b.py[550]+=1.0
	Road.configure(b,settings)
	check(Road.ribbon_cache.size()==2,"A custom road may not borrow another track's cached height data")
	print("RACE FRAME BUDGET: ",checks," checks, ",failures," failures. Port ribbon setup cold/warm ms: ",cold," / ",warm)
	quit(1 if failures>0 else 0)
