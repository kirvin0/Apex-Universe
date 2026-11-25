extends SceneTree
var checks := 0
var failures := 0

func check(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/integration-profile.json"
	app.settings_path = "user://tests/integration-settings.json"
	app.practice_history_path = "user://tests/integration-practice.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.selected_car = "aurora"
	app.viewed_index = 0
	app.set_process(false)
	var event: Dictionary = app.catalog.career.CAREER_EVENTS[0]
	app.active_event = event
	app.track_id = "port-aurora"
	app.laps = 8
	app.opponents = 0
	app.difficulty = "insane"
	app._start_race()
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	var view = app.race_view
	check(view!=null,"Unlocked career event must start")
	if view:
		view.set_process(false)
		check(view.source_track.id==event.trackId,"Career launch must use prescribed venue")
		check(view.sim.laps==event.laps and view.sim.cars.size()==event.opponents+1,"Career launch must use prescribed laps and field")
		check(view.sim.settings.difficulty==event.difficulty,"Career launch must use prescribed AI difficulty")
		app.weekend.state.lock = {"test":true}
		app.weekend.state.grid = {"test":true}
		view.sim.begin_racing()
		view.sim.player.finished = true
		view.sim.player.position = 1
		view._finished(view.sim.results())
		check(app.weekend.state.lock.is_empty() and app.weekend.state.grid.is_empty(),"Ordinary finish must release parc ferme and old qualifying grid")
		view.leave("home")
		await process_frame
	app.active_event = {}
	app.track_id = "apex-park"
	app.start_engineering("practice")
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	view = app.race_view
	view.set_process(false)
	view.telemetry.record.time = 9.0
	view.telemetry.record.samples.append({"t":9.0,"speed":20.0})
	var old_record = view.telemetry
	view._restart()
	check(view.telemetry!=old_record and view.telemetry.record.samples.is_empty(),"Restart must create a fresh engineering recorder")
	check(float(view.telemetry.record.time)==0.0,"Restart must reset engineering timeline")
	var old_popup = app.popup
	app._save_transfer()
	check(app.popup==old_popup,"Save transfer must not rebuild controls beneath an active race")
	app.set_setting("camera","hood")
	check(view.camera_mode=="hood","Camera setting must apply in active race")
	app.set_setting("transmission","manual")
	check(view.sim.player.manual,"Transmission setting must apply in active race")
	view.leave("home")
	await process_frame
	app._set_laps("5")
	app._set_opponents("3")
	app._set_difficulty("hard")
	check(app.settings.get("laps")==5 and app.settings.get("opponents")==3 and app.settings.get("difficulty")=="hard","Preparation preferences must persist")
	app._flush_settings()
	app.queue_free()
	await process_frame
	print("INTEGRATION_REGRESSIONS: ",checks," checks, ",failures," failures")
	quit(failures)
