extends SceneTree
const Driver = preload("res://scripts/driving/native_ai.gd")
const STEP := 1.0/60.0
var checks := 0
var failures := 0
var app: Node
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, label: String) -> void:
	checks+=1
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures+=1
func ready() -> bool:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim!=null and not is_instance_valid(app.race_view.loading_card):
			return true
	return false
func _run() -> void:
	var local:=OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated:=OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Port flow requires an isolated QA profile")
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	app.settings.quality="high"
	app.settings.reduced_motion=true
	app._open_free_race()
	app._select_track("port-aurora")
	app.opponents=7
	app._start_race()
	if not await ready():
		check(false,"Real free race opens Port Aurora")
		quit(1)
		return
	var view: Node=app.race_view
	view.set_process(false)
	var sim=view.sim
	check(sim.track.id=="port-aurora" and sim.cars.size()==8,"Real menu loads Port Aurora with seven rivals")
	check(view.find_child("HarborWholeLap",true,false)!=null,"Game scene uses the full harbor art")
	check(view.road_mesh.get_active_material(0)==view.road_finish,"Production asphalt material remains bound")
	for mode: String in ["hood","cockpit","chase","tv"]:
		view.camera_mode=mode
		view.did_position_camera=false
		view._update_visuals(0.0)
		check(view.camera.global_position.is_finite() and view.did_position_camera,"Actual camera poses: "+mode)
	var toggle := InputEventKey.new()
	toggle.physical_keycode=KEY_F9
	toggle.pressed=true
	view._unhandled_key_input(toggle)
	check(view.performance_panel!=null and view.performance_panel.visible,"F9 enables the opt-in frame monitor")
	for i in 105:
		view.visual_time+=1.0/60.0
		view._update_performance_panel(1.0/60.0)
	check(view.performance_label.text.contains("FPS: 60") and view.performance_label.text.contains("1% low"),"HUD reports a representative fast and slow frame sample")
	view._unhandled_key_input(toggle)
	check(not view.performance_panel.visible,"F9 hides the overlay again")
	sim.laps=1
	sim.begin_racing()
	var pilot=Driver.new(sim.player,sim.track,{"tier":"hard","jitter":0.0,"seed":1867})
	for tick in 13800:
		var action: Dictionary=pilot.update(STEP,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock})
		sim.step(STEP,action)
		if sim.state=="finished": break
	check(sim.player.laps_done>=1 and sim.player.best_lap>0.0,"Original checkpoints and timing score a complete driven lap")
	check(view.results_shown and sim.state=="finished","Race reaches the production classification screen")
	var rows: Array=sim.results()
	check(rows.size()==8 and rows.filter(func(r):return r.is_player).size()==1,"Result rows contain the full eight-car field")
	print("PORT FULL FLOW: ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures>0 else 0)
