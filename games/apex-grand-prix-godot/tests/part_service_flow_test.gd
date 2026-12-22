extends SceneTree

var checks := 0
var failures := 0
var app

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolated+"/"):
		push_error("Use an isolated directory for the profile flow.")
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	app.settings.ui=0
	app.settings.master=0
	app.settings.quality="low"
	app.profile.path="user://service-test.json"
	app.settings_path="user://service-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.selected_car="aurora"
	app.transmission="manual"
	app.active_event={}
	app.opponents=0
	app.track_id="apex-park"
	app.profile.data.service={"aurora":{"oil@0":.81,"turbo@0":.52,"gear1@0":.34,"reversePair@0":.57}}
	app.show_screen("home")
	app.body.get_node("HomeWorkshop").pressed.emit()
	await process_frame
	var w=app.workshop
	w._select_section("engine")
	w.tab_buttons.service.pressed.emit()
	var panel=w.service_panel
	check(panel.visible and panel.active=="oil" and not panel.replace.disabled,"Show the most worn installed part")
	var cash: int = app.profile.data.credits
	panel.replace.pressed.emit()
	app._close_dialog()
	check(app.profile.data.credits==cash,"Cancel leaves balance intact")
	panel.replace.pressed.emit()
	app.popup.find_child("ConfirmReplacement",true,false).pressed.emit()
	await process_frame
	check(panel.state.loss.oil==0 and panel.state.loss.turbo==.52 and app.profile.data.credits==cash-45,"Pay once for the selected part")
	for entry in w.SECTIONS:
		w.section_buttons[entry[0]].pressed.emit()
		check(not panel.options.is_empty(),"Service category "+entry[0])
		for key in panel.options:
			panel.options[key].pressed.emit()
			check(panel.active==key and not panel.diagnosis.text.is_empty(),"Diagnosis "+key)
	check(panel.options.size()==30,"Full vehicle inventory including reverse")
	w.section_buttons.gearing.pressed.emit()
	panel.options.reversePair.pressed.emit()
	check(panel.active=="reversePair" and not panel.replace.disabled and panel.diagnosis.text.contains("Тяга назад") and not panel.diagnosis.text.contains("+0.0 %"),"Independent reverse service estimate")
	panel.options.gear1.pressed.emit()
	w._process(.05)
	check(w.working_view and w.motion.fitted,"Inspect the selected pair")
	w.tab_buttons.settings.pressed.emit()
	w._queue_value("gear1",3.17)
	w._flush_pending()
	var found := 0
	for entry in w.motion.entries:
		if entry.data.has("tooth_count") and entry.data.gear==1:
			found+=1
			if entry.data.gear_shaft_index==1: check(absf(entry.data.ratio-1/3.17)<.00001,"Custom transmission reduction")
	check(found==2,"Custom driver and driven pinions")
	w.section_buttons.engine.pressed.emit()
	var ecu = w.pane.find_children("*","SpinBox",true,false)[0]
	check(ecu.suffix=="%" and ecu.max_value==112,"Engine power in percent")
	ecu.value=112
	w._flush_pending()
	check(is_equal_approx(app.career.active_setup("aurora").values.ecu,1.12),"Boost stored in active setup")
	var before := JSON.stringify(app.profile.data.service)
	w.manual_shortcut.pressed.emit()
	w.bench.set_pedals(1,0)
	w.bench.step(12)
	check(w.bench.service.loss.oil>.001 and JSON.stringify(app.profile.data.service)==before,"Simulated wear cannot charge the profile")
	app.start_engineering("practice")
	while is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	var view=app.race_view
	view.set_process(false)
	var sim=view.sim
	sim.begin_racing()
	for i in 240: sim.step(1./60,{"throttle":1.0,"shift_up":i==100})
	check(sim.player.service.loss.oil>0 and sim.player.service.loss.sync>0,"Race physics supplies gear and thermal loads")
	view._restart()
	var first: float=app.profile.data.service.aurora["oil@0"]
	check(first>0 and sim.player.service.loss.oil==first,"Restart persists wear and reloads actual parts")
	sim.begin_racing()
	for i in 240: sim.step(1./60,{"throttle":1.0,"shift_up":i==100})
	sim.finish_session()
	var total: float=app.profile.data.service.aurora["oil@0"]
	check(total>first and sim.player.service.committed,"Practice finish charges wear once")
	var button=view.overlay.find_child("ServiceReport",true,false)
	check(is_instance_valid(button),"Post-run report")
	if button:
		button.pressed.emit()
		await process_frame
		check(is_instance_valid(app.popup),"Detailed wear report opens")
		app._close_dialog()
	view.leave("home")
	await process_frame
	check(app.profile.data.service.aurora["oil@0"]==total and app.profile.data.credits==cash-45,"Practice exit cannot double-charge")
	app._start_race()
	while is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	view=app.race_view
	view.sim.begin_racing()
	for i in 150: view.sim.step(1./60,{"throttle":1.0})
	view.leave("home")
	await process_frame
	check(app.profile.data.service.aurora["oil@0"]>total,"Early exit is not a free reset")
	app.queue_free()
	await create_timer(.3).timeout
	print("SERVICE FLOW ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
