extends SceneTree
## Exercise the same keyboard, controller and UI signals as a running game.
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func key(code: Key, pressed: bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=pressed
	root.push_input(event,true)

func _run() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolated+"/"):
		push_error("Run the menu tests with a separate user data directory.")
		quit(2)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	app.settings.ui=0
	app.settings.master=.5
	app.settings.quality="low"
	app.profile.path="user://manual-test.json"
	app.settings_path="user://manual-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.show_screen("home")
	app.body.get_node("HomeWorkshop").pressed.emit()
	await process_frame
	var w=app.workshop
	w._select_section("engine")
	var bus_count:=AudioServer.bus_count
	w.manual_shortcut.pressed.emit()
	check(w.tab=="bench" and w.manual and w.heat and w.manual_panel.visible,"Direct entry")
	key(KEY_W,true)
	for i in 50: w._process(.05)
	check(w.running and w.bench.frame().rpm>w.bench.model.idle and w.bench.frame().pedalGas==1,"W starts and revs")
	check(w.bench_sound.race_active and w.bench_sound.voices[0].signal_state.rpm>w.bench.model.idle,"Bench routes live rpm into engine voice")
	key(KEY_S,true)
	var before: float=w.bench.frame().rpm
	for i in 6: w._process(.05)
	check(w.bench.frame().rpm<before and w.bench.frame().brake==0 and w.bench.frame().pedalBrake==1,"Absorber loads shaft without road brakes (%.0f → %.0f rpm)" % [before,w.bench.frame().rpm])
	w._focus_lost()
	var time: float=w.bench.elapsed
	w._process(.2)
	check(not w.running and w.bench_sound.paused and w.held_keys.is_empty() and w.bench.elapsed==time,"Focus loss pauses rig and sound")
	key(KEY_W,false)
	key(KEY_S,false)
	w._toggle_inspection()
	check(w.inspection.visible and w.manual_panel.is_visible_in_tree(),"Fullscreen controls")
	w.manual_panel.gas.button_down.emit()
	w._process(.2)
	w.manual_panel.gas.button_up.emit()
	w._process(.2)
	check(w.running and w.bench.frame().pedalGas==0,"Release on-screen pedal")
	w._toggle_inspection()
	w.section_buttons.gearing.pressed.emit()
	check(not w.running and w.bench.elapsed==0 and not w.bench_sound.race_active,"New assembly resets inputs and sound")
	key(KEY_W,true)
	for i in 12: w._process(.05)
	key(KEY_E,true)
	key(KEY_E,false)
	w._process(.03)
	check(w.bench.frame().shifting and w.bench.frame().torqueNm==0,"E opens clutch")
	w._process(.22)
	check(w.bench.frame().gear==2,"Second gear")
	key(KEY_W,false)
	key(KEY_Q,true)
	key(KEY_Q,false)
	w._process(.22)
	check(w.bench.frame().gear==1,"Q downshift")
	w.section_buttons.brakes.pressed.emit()
	var trigger:=InputEventJoypadMotion.new()
	trigger.axis=JOY_AXIS_TRIGGER_RIGHT
	trigger.axis_value=.54
	root.push_input(trigger,true)
	w._process(.2)
	check(w.running and absf(w.bench.frame().pedalGas-.5)<.01,"Progressive controller trigger")
	w._pad_changed(0,false)
	w._process(.2)
	check(w.bench.frame().pedalGas==0,"Unplug releases trigger")
	key(KEY_W,true)
	w._process(.25)
	key(KEY_W,false)
	key(KEY_S,true)
	w._process(.15)
	check(w.bench.frame().brakeForceN>0 and w.bench.frame().speedKmh>0,"S brakes on rollers")
	w._queue_value("brakeBias",62.0)
	w._flush_pending()
	check(w.running and w.bench.frame().brakeBias==62 and w.bench.elapsed>0,"Live brake bias does not reset run")
	key(KEY_S,false)
	w.automatic_button.pressed.emit()
	check(not w.running and not w.manual and not w.bench_sound.race_active and w.automatic_panel.visible,"Return to automatic")
	w.play_button.pressed.emit()
	w._process(.2)
	key(KEY_W,true)
	key(KEY_W,false)
	check(w.running and not w.manual and w.bench.elapsed>0,"Running autoprogram cannot be interrupted by W")
	w.section_buttons.suspension.pressed.emit()
	check(not w.manual and w.manual_button.disabled,"Automatic suspension")
	w.section_buttons.engine.pressed.emit()
	key(KEY_W,true)
	w._process(.1)
	check(w.running and w.manual and w.bench.frame().throttle>0,"Quick-start from idle bench")
	w._select_tab("settings")
	check(not w.running and w.bench_sound.paused and w.held_keys.is_empty(),"Tab exit releases pedals")
	key(KEY_W,false)
	w.done_button.pressed.emit()
	await process_frame
	await process_frame
	check(AudioServer.bus_count==bus_count,"No leaked audio buses")
	app.queue_free()
	await create_timer(.2).timeout
	print("MANUAL WORKSHOP FLOW ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
