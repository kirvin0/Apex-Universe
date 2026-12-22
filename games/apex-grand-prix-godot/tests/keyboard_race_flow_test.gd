extends SceneTree

var checks := 0
var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		root.push_input(event,true)
	await process_frame

func focus_text() -> String:
	var focus := root.gui_get_focus_owner()
	if focus is Button:
		return focus.text if not focus.text.is_empty() else focus.accessibility_name
	return "" if focus == null else str(focus.name)

func tab_to(label: String) -> bool:
	for i in 48:
		if focus_text().begins_with(label): return true
		await key(KEY_TAB)
	return false

func loaded() -> bool:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): return true
	return false

func finish() -> void:
	print("KEYBOARD FLOW ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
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
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	check(await tab_to("Гонка на трассе"),"Tab reaches Free Race from the paddock")
	await key(KEY_ENTER)
	check(app.screen=="races","Enter opens race setup")
	if app.screen!="races":
		await finish()
		return
	check(await tab_to("MOTERRAIN Drag Strip"),"Tab reaches the Drag Strip venue")
	await key(KEY_ENTER)
	check(app.track_id=="drag-strip" and focus_text()=="MOTERRAIN Drag Strip","Venue selection retains visible keyboard focus after rebuilding")
	var vehicle := app.body.get_node("FreeRaceVehicle") as Button
	vehicle.grab_focus()
	await key(KEY_ENTER)
	check(app.screen == "garage" and app.body.has_node("GarageReturnToRace"),"Changing the car offers a direct route back to this race")
	await key(KEY_ESCAPE)
	check(app.screen == "races" and app.track_id == "drag-strip","Garage Back restores the configured race and its venue")
	check(root.gui_get_focus_owner() == app.body.get_node_or_null("FreeRaceVehicle"),"Returning from the garage restores focus to the car selector")
	check(app.body.get_node_or_null("RaceSummary1") != null and not app.race_options_open,"Free Race opens with a summary, not a wall of settings")
	check(await tab_to("Настроить заезд"),"Tab reaches the settings disclosure")
	await key(KEY_ENTER)
	check(app.race_options_open and focus_text().begins_with("Свернуть настройки"),"Opening details retains keyboard focus")
	check(app.body.get_node_or_null("RaceSummary1") == null,"Advanced controls replace the summary instead of duplicating it")
	check(await tab_to("0"),"Tab reaches the opponent setting")
	await key(KEY_ENTER)
	check(app.opponents==0 and focus_text()=="0","Enter changes the opponent count without losing focus")
	check(await tab_to("Свернуть настройки"),"Tab can return to the disclosure from advanced controls")
	await key(KEY_ENTER)
	var summary := app.body.get_node_or_null("RaceSummary1") as Label
	check(not app.race_options_open and summary != null and summary.text == "Без соперников","Closing details shows the new setting in the summary")
	check(focus_text().begins_with("Настроить заезд"),"Closing details retains keyboard focus")
	check(await tab_to("На старт"),"Tab reaches Start after changing a race parameter")
	await key(KEY_ENTER)
	if not await loaded():
		check(false,"Keyboard can enter the actual drag race")
		await finish()
		return
	var view: Node = app.race_view
	view.set_process(false)
	check(view.sim.settings.mode=="drag","Keyboard enters the actual drag race")
	app.radio.select(1)
	await key(KEY_T)
	check(app.radio.driving and app.radio.station==2,"Radio station from the driver seat")
	var dial = view.hud.get_node_or_null("RadioDial")
	check(is_instance_valid(dial) and dial.visible and not dial is Panel,"Floating radio dial on the HUD")
	var song_before:String=app.radio.title()
	await key(KEY_Y)
	check(app.radio.title()!=song_before,"Radio track from the driver seat")
	if is_instance_valid(dial):
		check(dial==view.hud.get_node_or_null("RadioDial") and dial._caption==app.radio.title(),"One live dial through a skip")
		dial._process(4.)
		check(not dial.visible and not dial.is_processing(),"No rendering cost after dismissal")
		app.settings.notices=false
		app.settings.reduced_motion=false
		app.radio_notice(true)
		dial._process(.34)
		check(dial.visible and dial.modulate.a>.99,"Explicit request works without automatic notices")
		var click := InputEventMouseButton.new()
		click.position = Vector2(510,34)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		dial._gui_input(click)
		check(app.radio.station==3 and dial._needle<3.,"Station selection begins a glide")
		dial._process(.4)
		check(is_equal_approx(dial._needle,3.),"Needle lands on Redline")
		app.settings.notices=true
		app.settings.reduced_motion=true
	app.radio.select(0)
	await key(KEY_ESCAPE)
	check(is_instance_valid(view.pause_panel) and focus_text()=="Продолжить","Escape opens pause with Resume already focused")
	if is_instance_valid(view.pause_panel):
		var simulated: float = view.sim.clock
		var visual: float = view.visual_time
		view._process(.05)
		view._process(.05)
		check(view.sim.clock==simulated and view.visual_time==visual and view.native_audio.paused,"Offline pause sleeps audio and redundant race work")
		var viewed: String = view.camera_mode
		await key(KEY_C)
		view._process(.05)
		check(view.camera_mode!=viewed and view.did_position_camera and view.visual_time==visual,"Changing camera while paused produces exactly one fresh view")
	if is_instance_valid(view.pause_panel):
		var inside := true
		for i in 10:
			await key(KEY_TAB)
			var focused := root.gui_get_focus_owner()
			inside = inside and focused != null and view.pause_panel.is_ancestor_of(focused)
		check(inside,"Tab wraps within pause rather than reaching obscured HUD buttons")
		await tab_to("Продолжить")
		await key(KEY_ENTER)
		check(not is_instance_valid(view.pause_panel) and view.sim.state!="paused","Enter on Resume returns to the race")
		view._process(.05)
		check(not view.native_audio.paused and view.sim.clock>0,"Resuming restores normal audio and clock ticks")
		if is_instance_valid(view.pause_panel): await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(not is_instance_valid(view.pause_panel) and root.gui_get_focus_owner()==null,"Esc closes pause and leaves no hidden control focused while driving")
	var sim = view.sim
	for tick in 2200:
		if sim.state=="finished": break
		var input := {} if sim.state!="racing" else {"throttle":1.0,"shift_up":sim.player.rpm>.89 and sim.player.gear<sim.player.powertrain.gears}
		sim.step(1.0/60.0,input)
	await process_frame
	check(view.results_shown and focus_text()=="Ещё заезд","A real quarter-mile finish focuses the primary result action")
	if view.results_shown:
		check(await tab_to("Главная"),"Tab reaches Home on the results screen")
		await key(KEY_ENTER)
		check(app.screen=="home" and not is_instance_valid(app.race_view),"Enter returns to the paddock without using a mouse")
		if app.screen == "home":
			check(root.gui_get_focus_owner()==null,"Returning to the paddock does not force a preselected control")
			var resume := app.body.get_node_or_null("HomeResumeCareer") as Button
			check(resume != null and resume.accessibility_name == "Продолжить карьеру","Returning player sees a dedicated career action")
			if resume != null:
				app.career_tab = "leagues"
				resume.pressed.emit()
				check(app.screen == "career" and app.career_tab == "season","Resume opens the next career stage, not the last viewed submenu")
				app.show_screen("home")
			var prepare := app.body.get_node("HomePrepareRace") as Button
			var pointer := prepare.get_global_transform_with_canvas() * (prepare.size*0.5)
			for down in [true,false]:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = pointer
				click.global_position = pointer
				click.pressed = down
				root.push_input(click,true)
				await process_frame
			check(app.screen=="races","The same entry still works with a mouse click")
			await key(KEY_ESCAPE)
			check(app.screen=="home","Escape still returns from setup to the paddock")
	await finish()