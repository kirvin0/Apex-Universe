extends SceneTree

const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const Chart = preload("res://scripts/presentation/line_chart.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
var checks := 0
var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1

func button(parent: Node, title: String) -> Button:
	for b: Button in parent.find_children("*","Button",true,false):
		if b.text == title: return b
	return null

func label(parent: Node, title: String) -> bool:
	for item: Label in parent.find_children("*","Label",true,false):
		if title in item.text: return true
	return false

func drive(section: String) -> bool:
	app.show_screen("workshop")
	app.workshop.section_buttons[section].pressed.emit()
	var practice := button(app.workshop,"Практика")
	if not is_instance_valid(practice) or practice.disabled: return false
	practice.pressed.emit()
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): break
	if not is_instance_valid(app.race_view) or app.race_view.sim == null: return false
	var view: Node = app.race_view
	view.set_process(false)
	var sim = view.sim
	sim.settings.sessionSeconds = 12.0
	sim.begin_racing()
	var pilot = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 750:
		var action: Dictionary = pilot.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock})
		view.touch_input = action
		view._process(1.0/60.0)
		if section == "chassis" and i == 480:
			var last: Dictionary = view.telemetry.record.samples[-1]
			check(view.sensor_panel.visible and view.sensor_label.text.contains("%.0f° / %.1f" % [last.tempFL,last.pressureFL]),"Chassis practice shows the sampled front-left tread and gauge pressure under load")
			view.camera_mode = "cockpit"
			check(not view.sensor_panel.visible,"The tyre readout stays outside the cockpit")
			view.camera_mode = "chase"
			var native: Dictionary = sim.telemetry[-1]
			check(is_equal_approx(native.pressureR,(native.pressureRL+native.pressureRR)*0.5) and native.has("coreFL") and native.has("wearFR"),"Race telemetry carries the same wheel channels and axle pressure average")
		if sim.state == "finished": break
	return view.results_shown and view.telemetry.record.samples.size() > 90 and view.telemetry.record.top > 10

func find_chart(parent: Node, unit: String) -> Control:
	for panel: Panel in parent.find_children("*","Panel",true,false):
		for child: Node in panel.get_children():
			if child.get_script() == Chart and child.unit == unit:
				return child
	return null

func run() -> void:
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	var folder := "user://tests/engineering-history-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(folder)
	app.profile.path = folder.path_join("profile.json")
	app.settings_path = folder.path_join("settings.json")
	app.practice_history_path = folder.path_join("history.json")
	check(app.profile.import_legacy(app.catalog.default_profile.duplicate(true)),"Isolated guest")
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.settings.camera = "chase"
	app.selected_car = "aurora"
	app.track_id = "apex-park"
	check(await drive("brakes"),"Aurora brakes practice records moving data through the real finish")
	var history := Telemetry.load_history(app.practice_history_path)
	check(history.size() == 1 and history[0].focus == "chassis","Brakes run persists with chassis focus")
	check(label(app.race_view.overlay,"Температура охлаждения"),"Combustion results still display coolant temperature")
	app.race_view.leave("garage")
	await process_frame
	app.selected_car = "volt"
	check(await drive("vehicle"),"Volt vehicle practice records moving data through the real finish")
	history = Telemetry.load_history(app.practice_history_path)
	check(history.size() == 2 and history[-1].car == "volt","Volt practice survives disk reload")
	check(label(app.race_view.overlay,"Температура электромотора") and not label(app.race_view.overlay,"Температура охлаждения"),"Volt results show motor, not coolant")
	var heat := find_chart(app.race_view.overlay,"°C")
	var recorded: Array = app.race_view.telemetry.record.samples
	check(is_instance_valid(heat) and heat.series.size() == 2 and not heat.series[0].values.is_empty() and not recorded.is_empty()
		and is_equal_approx(heat.series[0].values[-1].y,recorded[-1].motor),"Volt plots the recorded motor sensor and the factory comparison")
	app.race_view.leave("garage")
	await process_frame
	check(await drive("engine"),"Second Volt practice records comparable inputs")
	history = Telemetry.load_history(app.practice_history_path)
	check(history.size() == 3 and Telemetry.comparison_window(history[-1],history[-2]).available and Telemetry.replay_factory(app.car(),history[-1]).available,"Reloaded Volt runs support real and factory comparisons")
	var speed := find_chart(app.race_view.overlay,"км/ч")
	check(is_instance_valid(speed) and speed.series.size() == 2 and speed.series[1].name == "Предыдущий заезд","Live results compare the new recording with the previous run from disk")
	if history.size() == 3:
		var different: Dictionary = history[-2].duplicate(true)
		different.conditions.ambient += 2.0
		check(not Telemetry.comparison_window(history[-1],different).available,"A real difference in conditions still disqualifies comparison")
	check(app.profile.data.credits == 900.0,"None of the engineering runs awarded ordinary race credits")
	app.race_view.leave("garage")
	await process_frame
	app.show_screen("workshop")
	app.workshop.tab_buttons.history.pressed.emit()
	var history_button := button(app.workshop,"Измерения и сравнение")
	check(is_instance_valid(history_button),"Saved history can be opened in Workshop")
	if is_instance_valid(history_button):
		history_button.pressed.emit()
		await process_frame
		check(label(app.canvas,"Температуры в начале") or label(app.canvas,"Предыдущий совместимый заезд"),"Workshop renders comparison from the saved trace")
		var scrub: HSlider = app.popup.find_children("*","HSlider",true,false)[0]
		var saved: Array = history[-1].samples
		check(label(app.popup,"Переднее левое") and label(app.popup,"Внутри, °C") and label(app.popup,"%.1f" % saved[-1].pressureRR),"Four-corner history opens on the final measured pressures")
		scrub.value = 0
		check(label(app.popup,"Шины  ·  %.1f с" % saved[0].t),"History slider selects the first recorded instant")
		app._close_dialog()
	var legacy: Dictionary = Telemetry._decode({"car":"volt","track":"apex-park","setup":app.career.active_setup("volt"),"columns":["t","tempF","tempR","pressureF","pressureR","wearF","wearR"],"data":[[0.1,60.0,66.0,27.7,28.2,0.01,0.03]]})
	app.workshop._trace_dialog(legacy,[])
	check(label(app.popup,"Передняя ось") and label(app.popup,"27.7") and not label(app.popup,"Переднее левое"),"Version-one axle history retains original readings without inventing four corners")
	app._close_dialog()
	check(await drive("chassis"),"Chassis practice runs with the four-wheel readout")
	print("ENGINEERING HISTORY ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)
