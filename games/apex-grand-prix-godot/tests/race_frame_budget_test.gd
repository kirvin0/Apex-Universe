extends SceneTree
const Budget = preload("res://scripts/presentation/race_frame_budget.gd")
const Road = preload("res://scripts/presentation/rendered_road.gd")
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
	var budget:=Budget.new()
	feed(budget,60,8)
	check(budget.level==0 and budget.distance("high")==105.0,"Stable 60 FPS retains the full preset")
	budget.tick(.10,true)
	feed(budget,60,2)
	check(budget.level==0,"A brief loading spike does not reduce a graphics tier")
	var target:=Budget.new()
	feed(target,60,8)
	feed(target,55,4)
	check(target.level==1 and target.distance("high")<=68.3,"Sustained sub-60 performance reduces only the distant shadow budget")
	feed(budget,37,5)
	check(budget.level==1 and budget.distance("high")<105.0 and budget.distance("high")>68.0,"Sustained pressure first shortens distant shadows")
	feed(budget,29,5)
	check(budget.level==2 and budget.shadow_mode("cinematic")==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,"Lower performance preserves nearby shadows at a cheaper distance")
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
