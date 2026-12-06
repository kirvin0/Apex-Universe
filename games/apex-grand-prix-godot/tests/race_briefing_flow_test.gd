extends SceneTree

var app: Node
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func button(id: String) -> Button:
	return app.body.find_child(id,true,false) as Button

func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)
	await process_frame

func click(target: Button) -> void:
	var point := target.get_global_transform_with_canvas()*(target.size*0.5)
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	root.push_input(move,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event,true)
		await process_frame

func _done() -> void:
	app.queue_free()
	await create_timer(.2).timeout
	print("RACE BRIEFING AND WORKSHOP: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func run() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Isolated profile required")
		quit(2)
		return
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.settings.ui = 0.0
	app.show_screen("garage")
	await process_frame
	await click(button("GarageWorkshop"))
	check(app.screen == "workshop" and root.gui_get_focus_owner() == button("WorkshopBack"),"Garage opens workshop and focuses its top-level Back")
	if app.screen != "workshop":
		await _done()
		return
	check(root.get_visible_rect().encloses(button("WorkshopBack").get_global_rect()) and root.get_visible_rect().encloses(button("WorkshopDone").get_global_rect()),"Both exit controls fit 1280×720")
	await key(KEY_ESCAPE)
	check(app.screen == "garage" and root.gui_get_focus_owner() == button("GarageWorkshop"),"Escape leaves workshop for Garage and restores focus")

	app._open_free_race()
	app._select_track("drag-strip")
	app._toggle_race_options()
	await process_frame
	await click(button("FreeRaceWorkshop"))
	check(app.screen == "workshop" and app.track_id == "drag-strip","Free Race opens the workshop for the chosen track")
	await click(button("WorkshopDone"))
	check(app.screen == "races" and app.track_id == "drag-strip" and app.race_options_open and root.gui_get_focus_owner() == button("FreeRaceWorkshop"),"Done returns to the exact Free Race setup and keeps the editor open")

	app.career_tab = "season"
	app.show_screen("career")
	button("SeasonStart").grab_focus()
	await key(KEY_ENTER)
	check(app.screen == "briefing" and not is_instance_valid(app.race_view) and root.gui_get_focus_owner() == button("BriefingStart"),"League opens a preparatory screen without starting or losing focus")
	if app.screen != "briefing":
		await _done()
		return
	var active: Dictionary = app.active_event
	var serialized := JSON.stringify(app.profile.data)
	var quote: Dictionary = app.career.event_reward_preview(active,"normal")
	var preview := app.body.get_node_or_null("BriefingPayout") as Label
	check(active.id == "club-sprint" and preview != null and preview.text.contains(str(quote.xp)) and quote.rating > 0 and not quote.firstWin.is_empty(),"Clean-win purse, experience, rating and unclaimed first-win bonus are shown")
	check(JSON.stringify(app.profile.data) == serialized,"Calculating the reward preview does not edit the save")
	await key(KEY_ESCAPE)
	check(app.screen == "career" and root.gui_get_focus_owner() == button("SeasonStart"),"Briefing Escape restores the original Career action")
	await key(KEY_ENTER)
	await click(button("BriefingGearbox_manual"))
	check(app.transmission == "manual" and button("BriefingGearbox_manual").button_pressed,"A league driver can change gearbox without changing the race format")
	await click(button("BriefingWorkshop"))
	var old: float = app.career.active_setup(app.selected_car).values.pressureF
	app.workshop._queue_value("pressureF",old+.1)
	await click(button("WorkshopBack"))
	check(app.screen == "briefing" and app.active_event.id == active.id and root.gui_get_focus_owner() == button("BriefingWorkshop"),"Workshop Back returns to the same league briefing")
	check(is_equal_approx(app.career.active_setup(app.selected_car).values.pressureF,old+.1),"Leaving the workshop flushes an edited value before departure")

	var result := {"position":1,"participants":int(active.opponents)+1,"opponents":active.opponents,
		"laps":active.laps,"trackId":active.trackId,"mode":active.mode,"eventId":active.id,"carId":"aurora",
		"difficulty":app.career.event_difficulty(active,"normal"),"collisions":0,"resets":0,"offTrackSeconds":0}
	var paid: Dictionary = app.career.record_race(result)
	check(paid.raceCredits == quote.credits and paid.raceXp == quote.xp and paid.leagueAward.ratingAdded == quote.rating,"Preview uses the same calculation as the paid clean win")
	var repeat: Dictionary = app.career.event_reward_preview(active,"normal")
	var repeated: Dictionary = app.career.record_race(result)
	check(repeat.rating == 0 and repeat.firstWin.is_empty() and repeat.credits < quote.credits and repeat.xp < quote.xp,"The preview drops the already earned rating/bonus and reflects the repeat discount")
	check(repeat.credits == repeated.raceCredits and repeat.xp == repeated.raceXp,"Repeat forecast matches settlement exactly")
	app.show_screen("briefing")
	check(app.body.get_node_or_null("BriefingFirstWin") == null,"A won stage no longer advertises a first-win bonus")
	app._leave_briefing()
	await _done()
