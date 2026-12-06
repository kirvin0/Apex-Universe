extends SceneTree

const Driver = preload("res://scripts/driving/native_ai.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/league-race-profile.json"
	app.settings_path = "user://tests/league-race-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.settings.difficulty = "easy"
	app.career_tab = "season"
	app.show_screen("career")
	await process_frame
	var start := app.body.find_child("SeasonStart",true,false) as Button
	if start == null:
		push_error("A new pilot needs a playable first recommendation")
		quit(1)
		return
	var balance: int = app.profile.data.credits
	start.pressed.emit()
	var briefing := app.body.get_node_or_null("BriefingStart") as Button
	if briefing: briefing.pressed.emit()
	for i in 12:
		await process_frame
	var view = app.race_view
	if not is_instance_valid(view) or view.event.get("id","") != "club-sprint" or view.sim == null:
		push_error("Career must launch the actual Rookie control race")
		quit(1)
		return
	view.set_process(false)
	var sim = view.sim
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	var ticks := 0
	while sim.state != "finished" and ticks < 22000:
		var input: Dictionary = driver.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock})
		sim.step(1.0/60.0,input)
		ticks += 1
	await process_frame
	var progress: Dictionary = app.career.promotion_progress()
	var stored: Dictionary = app.profile.data.leagueProgress
	var finish_card := view.overlay.find_child("FinishLeagueObjectives",true,false) as VBoxContainer
	var details := view.overlay.find_child("FinishDetailsBody",true,false) as VBoxContainer
	var toggle := view.overlay.find_child("FinishDetailsToggle",true,false) as Button
	var rated := view.overlay.find_child("FinishLeagueRatingAward",true,false) as Label
	var hidden_at_first := details != null and not details.is_visible_in_tree() and rated != null and rated.is_visible_in_tree()
	var revenue: float = app.profile.data.credits
	var xp: float = app.profile.data.xp
	var details_work := false
	if toggle != null and details != null:
		toggle.grab_focus()
		for down in [true,false]:
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.physical_keycode = KEY_ENTER
			enter.pressed = down
			root.push_input(enter,true)
		await process_frame
		details_work = toggle.has_focus() and details.is_visible_in_tree() and finish_card != null and finish_card.is_visible_in_tree()
		for down in [true,false]:
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.physical_keycode = KEY_ENTER
			enter.pressed = down
			root.push_input(enter,true)
		await process_frame
		details_work = details_work and toggle.has_focus() and not details.is_visible_in_tree() and app.profile.data.credits == revenue and app.profile.data.xp == xp
	if not hidden_at_first or not details_work:
		push_error("Finish summary must show rating by default; Enter reveals and collapses objectives without paying twice")
	var ok: bool = hidden_at_first and details_work and finish_card != null and finish_card.get_child_count() == 5 and sim.player.finished and sim.player.laps_done == 2 and view.results_shown and progress.points > 0 and stored.bestPositionByEvent.has("club-sprint") and app.profile.data.credits > balance
	if ok:
		var repeat: Array = view.overlay.find_children("*","Button",true,false).filter(func(button):return button.text == "Ещё заезд")
		if repeat.size() == 1: repeat[0].pressed.emit()
		ok = app.screen == "briefing" and not is_instance_valid(app.race_view) and app.active_event.id == "club-sprint" and app.profile.data.credits == revenue
	if not ok:
		push_error("A league finish must pay once and allow the same race to be prepared again without launching it")
	print("LEAGUE RACE FLOW: ",ok," ticks=",ticks," position=",sim.player.position," rating=",progress.points," credits=",app.profile.data.credits-balance)
	quit(0 if ok else 1)
