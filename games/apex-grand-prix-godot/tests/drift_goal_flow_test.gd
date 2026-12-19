extends SceneTree

const Driver = preload("res://scripts/driving/native_ai.gd")
var checks := 0
var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func ready() -> bool:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): return true
	return false

func done() -> void:
	print("DRIFT GOAL FLOW ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.3).timeout
	quit(1 if failures else 0)

func run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Isolated profile not verified; did not start game")
		quit(2)
		return
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	app.settings.quality="low"
	app.settings.reduced_motion=true
	app.settings.hud="minimal"
	app.settings.camera="cockpit"
	app.career_calendar_league="rookie"
	app.career_tab="events"
	app.show_screen("career")
	var entry := app.body.find_child("LeagueStage_drift-invitational",true,false) as Button
	check(entry != null and not entry.disabled,"The real career calendar offers the existing drift event")
	if not entry or entry.disabled:
		await done()
		return
	entry.pressed.emit()
	var begin:=app.popup.find_child("LeagueStageDetailStart_drift-invitational",true,false) as Button
	check(begin!=null and not begin.disabled,"Details offer the drift briefing")
	if not begin or begin.disabled:
		await done()
		return
	begin.pressed.emit()
	check(app.body.find_child("BriefingRating",true,false).text == "Этап не влияет на повышение","Drift preview does not promise championship rating")
	app.body.get_node("BriefingStart").pressed.emit()
	if not await ready():
		check(false,"Drift challenge loads")
		await done()
		return
	var view: Node = app.race_view
	view.set_process(false)
	var sim = view.sim
	var target: float = view.event.driftTargetSeconds
	check(view.source_track.id=="sierra-alta" and target==18.0 and sim.laps==2 and sim.cars.size()==4,"Sierra uses the unchanged 18-second challenge and regular field")
	var meter := view.overlay.find_child("DriftGoalReadout",true,false) as Label
	check(meter != null and meter.is_visible_in_tree() and meter.text=="0,0 / 18 с","Minimal cockpit HUD shows the goal from the start")
	# Make the real car slide at speed, without seeding the counter.
	for i in 2000:
		if sim.player.speed >= 23.0: break
		sim.step(1.0/60.0,{"throttle":1.0})
	for i in 150:
		if float(sim.session_stats.drift_seconds) >= .15: break
		sim.step(1.0/60.0,{"throttle":1.0,"steer":-1.0,"handbrake":i<75})
	view._update_hud()
	print("Physical drift probe: ",sim.session_stats.drift_seconds)
	check(float(sim.session_stats.drift_seconds) >= .15 and meter != null and meter.text != "0,0 / 18 с","A driven slide advances the live count from the real simulation")
	if meter:
		sim.session_stats.drift_seconds = target - .01
		view._update_hud()
		check(meter.text=="17,9 / 18 с","Partial progress does not round up into success")
		sim.session_stats.drift_seconds = target
		view._update_hud()
		check(meter.text.contains("ЦЕЛЬ ВЫПОЛНЕНА"),"The unrounded threshold triggers success at exactly 18 seconds")
		view._pause()
		check(not meter.is_visible_in_tree(),"Pause hides the live objective")
		view._resume()
		check(meter.is_visible_in_tree(),"Resume restores the objective")
		view._restart()
		view._update_hud()
		check(meter.text=="0,0 / 18 с" and sim.session_stats.drift_seconds==0.0,"Restart resets the actual objective")
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 16000:
		if sim.state=="finished": break
		sim.step(1.0/60.0,driver.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))
	check(sim.player.laps_done==2 and view.results_shown,"An actual two-lap race reaches classification")
	print("Driven drift seconds: ",sim.session_stats.drift_seconds)
	var outcome := view.overlay.find_child("FinishDriftGoal",true,false) as Label
	var goal_met: bool = sim.session_stats.drift_seconds >= target
	check(outcome != null and outcome.text.contains("18 с") and outcome.text.begins_with("Цель выполнена" if goal_met else "Цель не выполнена"),"Results show the measured target and truthful outcome")
	view.leave("races")
	await process_frame
	app._select_track("sierra-alta")
	app._start_race()
	if await ready():
		view = app.race_view
		check(view.event.is_empty() and view.overlay.find_child("DriftGoalReadout",true,false)==null,"A free race on the same road has no career objective overlay")
		view.leave("home")
		await process_frame
	else:
		check(false,"Refresh opens the regular free race")
	await done()
