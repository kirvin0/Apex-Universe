extends SceneTree

const Driver = preload("res://scripts/driving/native_ai.gd")
const EVENT := "silver-aurora-cup"
var tally := 0
var failures := 0
var app: Node
var folder: String

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	tally += 1
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func ready(kind: String) -> bool:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card):
			app.race_view.set_process(false)
			return app.race_view.session_kind == kind and app.race_view.event.id == EVENT
	return false

func drive() -> bool:
	var view: Node = app.race_view
	var sim = view.sim
	var pilot = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	sim.cars[-1].ghost = true
	var counted := 0
	for i in 45000:
		var action: Dictionary = pilot.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock})
		var previous: float = sim.race_clock
		sim.step(1.0/60.0,action)
		if sim.race_clock > previous:
			view.telemetry.update(sim.race_clock-previous,sim.player)
		if sim.player.laps_done > counted:
			counted = sim.player.laps_done
			print("QUALIFYING LAP ",counted," valid=",sim.player.valid_best>0.0," invalid=",sim.player.lap_invalid," time=",sim.race_clock)
		if sim.player.finished and sim.state!="finished":
			print("FAIL Results waited for an unfinished opponent at ",sim.race_clock," s")
			return false
		if sim.state=="finished": break
	print("QUALIFYING END laps=",sim.player.laps_done," attempts=",sim.settings.get("sessionAttempts")," player_finished=",sim.player.finished," state=",sim.state," time=",sim.race_clock," best=",sim.player.valid_best," lap_times=",sim.player.lap_times)
	return sim.state=="finished" and sim.player.finished and sim.player.laps_done >= sim.settings.sessionAttempts and view.results_shown and sim.cars.any(func(car):return not car.finished)

func done() -> void:
	if is_instance_valid(app.race_view):
		# Use the as-played exit before freeing the entire application, so the
		# departing race and its audio resources get a normal frame to drain.
		app.race_view.leave("career")
		await process_frame
		check(app.screen == "career" and not is_instance_valid(app.race_view),"The player can leave the grid back to Career")
		await create_timer(.2).timeout
	print("QUALIFYING FLOW ",tally," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)

func run() -> void:
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	folder = "user://tests/qualifying-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(folder)
	app.profile.path = folder.path_join("profile.json")
	app.settings_path = folder.path_join("settings.json")
	app.practice_history_path = folder.path_join("history.json")
	var progress: Dictionary = app.catalog.default_profile.duplicate(true)
	progress.leagueProgress.unlockedLeague = "silver"
	progress.xp = 12000
	check(app.profile.import_legacy(progress),"Isolated Silver profile")
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.settings.camera = "chase"
	app.settings.playerLast = false
	app.career_tab = "events"
	app.career_calendar_league = "silver"
	app.show_screen("career")
	var entry := app.body.find_child("LeagueStage_"+EVENT,true,false) as Button
	check(is_instance_valid(entry) and not entry.disabled,"Silver calendar opens event details")
	if entry:
		entry.pressed.emit()
		entry=app.popup.find_child("LeagueStageDetailStart_"+EVENT,true,false) as Button
	check(is_instance_valid(entry) and not entry.disabled and entry.text.begins_with("Подготовка к заезду"),"Silver calendar offers preparation")
	if failures:
		await done()
		return
	entry.pressed.emit()
	var briefing := app.body.get_node_or_null("BriefingStart") as Button
	check(briefing != null and "квалификац" in briefing.text,"Silver briefing explains the qualifying requirement")
	if briefing: briefing.pressed.emit()
	check(await ready("qualifying") and not app.weekend.state.lock.is_empty(),"Qualifying starts and applies parc fermé")
	if failures:
		await done()
		return
	check(drive(),"Complete the actual league qualifying attempts through track timing")
	var view: Node = app.race_view
	var local_id: int = view.sim.player.nid
	var sim = view.sim
	check(view.results_shown and not app.weekend.state.grid.is_empty(),"Finish the session and receive a grid")
	var grid: Array = app.weekend.state.grid.get("rows",[])
	var ids: Array = grid.map(func(row):return row.nid)
	var local: Array = grid.filter(func(row):return row.nid == local_id)
	check(grid.size()==8 and local.size()==1 and local[0].best>0,"The grid uses the timed lap and all eight qualifying entrants")
	check(app.profile.data.credits==900.0 and app.profile.data.xp==12000.0,"Qualifying pays no race purse or XP")
	var display: Node = view.overlay.find_child("QualifyingGrid",true,false)
	var next := view.overlay.find_child("StartQualifiedRace",true,false) as Button
	var menu_exit: Button
	for button: Button in view.overlay.find_children("*","Button",true,false):
		if button.text=="Главная":
			menu_exit=button
			break
	var order_list: Node = display.find_child("QualifyingOrder",true,false) if is_instance_valid(display) else null
	var player_row: Node = order_list.get_node_or_null("QualifyingPlayerRow") if is_instance_valid(order_list) else null
	check(is_instance_valid(order_list) and order_list.get_child_count() == grid.size(),"Results display all qualified entrants")
	check(is_instance_valid(player_row) and player_row.get_index() == ids.find(local_id),"Results highlight the player at the correct starting place")
	check(is_instance_valid(next) and next.is_visible_in_tree() and not next.disabled and next.has_focus(),"Results focus preparation for the same event")
	check(is_instance_valid(menu_exit) and menu_exit.is_visible_in_tree(),"Qualifying results let the player exit straight to the main menu")
	var telemetry := view.overlay.find_child("QualificationEngineeringDetails",true,false) as Control
	var disclosure := view.overlay.find_child("QualificationEngineeringToggle",true,false) as Button
	check(telemetry != null and not telemetry.is_visible_in_tree() and disclosure != null,"Qualifying shows the grid without telemetry by default")
	if telemetry != null and disclosure != null:
		disclosure.button_pressed = true
		check(telemetry.is_visible_in_tree() and display.is_visible_in_tree() and next.is_visible_in_tree(),"Telemetry opens without hiding the grid or start")
		disclosure.button_pressed = false
		check(not telemetry.is_visible_in_tree(),"Telemetry can be collapsed again")
	if not is_instance_valid(next):
		await done()
		return
	next.pressed.emit()
	briefing = app.body.get_node_or_null("BriefingStart") as Button
	check(briefing != null and briefing.text.begins_with("На старт") and ids == app.weekend.state.grid.rows.map(func(row):return row.nid),"Qualified briefing preserves the grid and unlocks Start")
	var workshop := app.body.get_node_or_null("BriefingWorkshop") as Button
	if workshop: workshop.pressed.emit()
	check(app.screen == "workshop" and app.workshop._locked(),"Post-qualifying workshop retains parc fermé restrictions")
	app._leave_workshop()
	briefing = app.body.get_node_or_null("BriefingStart") as Button
	if briefing: briefing.pressed.emit()
	check(await ready(""),"Prepared action launches the same regular career race")
	if is_instance_valid(app.race_view) and app.race_view.session_kind.is_empty():
		var order: Array = app.race_view.sim.grid_cars().map(func(car):return car.nid)
		check(order == ids and ids.find(local_id) == order.find(app.race_view.sim.player.nid),"The actual race starts in the displayed order")
		check(app.profile.data.eventStats.get(EVENT,{}).get("starts",0) == 1,"Only the regular race records an event start")
	await done()
