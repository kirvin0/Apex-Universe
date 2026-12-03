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
	app.show_screen("career")
	app.settings.difficulty = "insane"
	app.settings.laps = 5
	app.settings.opponents = 7
	var pick: Dictionary = app.career.next_season_event(app.selected_car)
	check(pick.event.id == event.id and pick.carId == "aurora","A new season recommends the accessible promotion trial")
	var start = app.body.find_child("SeasonStart",true,false)
	check(start != null and start.text == "На старт","First-time pilot sees a direct start")
	if start != null: start.pressed.emit()
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	var view = app.race_view
	check(view!=null,"Unlocked career event must start")
	if view:
		view.set_process(false)
		check(view.source_track.id==event.trackId,"Career launch must use prescribed venue")
		check(view.sim.laps==event.laps and view.sim.cars.size()==event.opponents+1,"Career launch must use prescribed laps and field")
		check(view.sim.settings.difficulty=="insane" and view.sim.ai.all(func(driver):return driver.tier=="insane"),"Career must honor expert selection in the actual grid")
		check(app.career.event_difficulty({"difficulty":"hard"},"easy")=="hard","A championship retains its minimum field strength")
		app.weekend.state.lock = {"test":true}
		app.weekend.state.grid = {"test":true}
		view.sim.begin_racing()
		view.sim.player.finished = true
		view.sim.player.position = 1
		view._finished(view.sim.results())
		check(app.weekend.state.lock.is_empty() and app.weekend.state.grid.is_empty(),"Ordinary finish must release parc ferme and old qualifying grid")
		var continue_button = view.overlay.find_children("*","Button",true,false).filter(func(b):return b.text == "Продолжить карьеру")
		check(continue_button.size()==1,"Career results offer a route to the updated season")
		if continue_button.size()==1: continue_button[0].pressed.emit()
		await process_frame
		check(app.screen=="career" and app.career_tab=="season","Career finish returns to the season overview")
		check(app.career.next_season_event("aurora").event.id != event.id,"After the first win recommend a different scoring event")
		var career_screen = preload("res://scripts/presentation/career_screen.gd")
		career_screen._tab(app,"events")
		var picker = app.body.find_child("CalendarLeague",true,false)
		check(picker != null and picker.selected == 0,"Calendar opens on the pilot's league")
		picker.item_selected.emit(4)
		var locked = app.body.find_children("*","Button",true,false).filter(func(b):return b.text == "Закрыто")
		check(locked.size()>0 and locked.all(func(b):return b.disabled),"Future league events remain locked")
		var trial = app.career.event("silver-aurora-cup")
		var probe = {"unlocked":true,"canEnter":true,"inspection":{"ok":true}}
		check(career_screen._event_route(app,trial,probe,"aurora")=="qualifying","Parc ferme routes to qualifying first")
		var rules = app.catalog.regulations[trial.regulationId]
		app.weekend.configure(trial,"aurora",trial.trackId,app.career.active_setup("aurora"),rules)
		app.weekend.begin_qualification()
		app.weekend.accept_qualification([{"nid":1,"best":90000}])
		check(career_screen._event_route(app,trial,probe,"aurora")=="race","Qualified car can proceed directly to its race")
		check(not app.career.claim_league_prize("bronze","veloce"),"Locked leagues cannot issue prize cars")
		app.career.record_race({"eventId":"drag-open-night","trackId":"drag-strip","mode":"drag","carId":"aurora","position":1,"opponents":1,"dragTimeMs":15000})
		app.career.record_race({"eventId":"drift-invitational","mode":"drift","carId":"aurora","trackId":"sierra-alta","position":1,"opponents":3,"laps":2,"driftSeconds":20,"offTrackSeconds":0,"collisions":0,"resets":0})
		check(app.profile.data.leagueProgress.unlockedLeague == "rookie","Winning drag or drift does not count towards circuit league promotion")
		var second = app.career.record_race({"eventId":"rookie-harbor","mode":"race","carId":"aurora","trackId":"port-aurora","position":2,"opponents":3,"laps":2,"offTrackSeconds":0,"collisions":0,"resets":0})
		check(second.get("leaguePromotion") is Dictionary and app.career.featured_prize().unlocked,"Meeting the circuit season objectives unlocks the first car prize")
		career_screen._tab(app,"leagues")
		var claim = app.body.find_children("*","Button",true,false).filter(func(b):return b.text=="Забрать Veloce GT")
		check(claim.size()==1,"Earned car has a claim button")
		var credits: int = app.profile.data.credits
		if claim.size()==1: claim[0].pressed.emit()
		check(app.screen=="garage" and app.selected_car=="veloce" and "veloce" in app.profile.data.ownedCars and app.profile.data.credits==credits,"Prize goes to the garage without a charge")
		check(app.profile.load_from(app.profile.path) and app.career.league_prize("bronze").claimed=="veloce","Choice survives a save and reload")
		check(not app.career.claim_league_prize("bronze","kerbside"),"Cannot take the second car after reloading")
		app.profile.data.leagueProgress.unlockedLeague = "silver"
		app.profile.data.ownedCars.append_array(["nord","tempest"])
		check(app.profile.transact(func():return app.career.claim_league_prize("silver","credits")) and app.profile.data.credits == credits+8000,"Returning owners of both cars can take the listed credits")
		check(not app.career.claim_league_prize("silver","credits"),"Credit substitute is issued once")
		app.weekend.cancel()
		app._open_free_race()
		check(app.active_event.is_empty() and app.difficulty=="insane" and app.laps==5 and app.opponents==7,"Career events preserve the pilot's free-race difficulty and grid preferences")
		app.show_screen("home")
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
	# Let Godot drain stopped audio streams before shutting down the test runner.
	await create_timer(0.25).timeout
	print("INTEGRATION_REGRESSIONS: ",checks," checks, ",failures," failures")
	quit(failures)
