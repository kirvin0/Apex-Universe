extends SceneTree

const Driver = preload("res://scripts/driving/native_ai.gd")
const GATE := "port-cup"
const FUNDING := "silver-aurora-cup"
var app: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func control(id: String) -> Control:
	return app.body.find_child(id,true,false) as Control

func press_key(key: Key = KEY_ENTER) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event,true)
	await process_frame

func confirm_stage(id:String)->void:
	var action:=app.popup.find_child("LeagueStageDetailStart_"+id,true,false) as Button if is_instance_valid(app.popup) else null
	check(action!=null and not action.disabled,"Event details allow the selected route for "+id)
	if action and not action.disabled:
		action.grab_focus()
		await press_key()

func open_silver() -> void:
	app.career_tab = "events"
	app.career_calendar_league = "silver"
	app.show_screen("career")
	await process_frame

func _run() -> void:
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
	app.settings.ui = 0.0
	var fixture: Dictionary = app.catalog.default_profile.duplicate(true)
	fixture.leagueProgress.unlockedLeague = "silver"
	check(app.profile.import_legacy(fixture),"The disposable Silver fixture only owns Aurora S1")
	await open_silver()
	var gate := control("LeagueStage_"+GATE) as Button
	check(gate != null and not gate.disabled,"Open the real first car gate through the calendar")
	if gate == null:
		await _done()
		return
	gate.grab_focus()
	await press_key()
	await confirm_stage(GATE)
	check(app.screen == "garage" and app.catalog.cars[app.viewed_index].id == "veloce" and app.selected_car == "aurora","Career previews the qualifying car without changing the race car")
	var needed := control("GarageCreditRequirement") as Label
	var level := control("GaragePilotRequirement") as Label
	check(needed != null and "3 600 CR" in needed.text and "4 500 CR" in needed.text,"One line shows the credit shortfall and full price")
	check(level != null and "Уровень 4" in level.text and "1440 XP" in level.text,"Separate line shows the level gate and remaining experience")
	var funding := control("GarageFundingRace") as Button
	var hint := control("GarageFundingHint") as Label
	check(control("GarageBuyCar") == null and funding != null and root.gui_get_focus_owner() == funding and funding.text == "Заработать кредиты и опыт","An actionable path replaces a disabled purchase and gets keyboard focus")
	check(hint != null and hint.text == app.career.event(FUNDING).title,"The recommended funding event is named before leaving the garage")
	if funding == null:
		await _done()
		return
	check(root.get_visible_rect().encloses(funding.get_global_rect()),"Funding CTA is within the compact 1280×720 canvas")
	var custom := control("GarageCustomFunding") as Button
	check(custom != null and root.get_visible_rect().encloses(custom.get_global_rect()),"A free-race alternative also fits the garage")
	if custom:
		custom.pressed.emit()
		await process_frame
		check(app.screen=="races" and app.laps==5 and app.opponents==5 and app.difficulty=="normal" and not is_instance_valid(app.race_view),"Free-race funding gives a configurable circuit suggestion, not a forced start")
		check(app.funding_return_for("").get("car")=="veloce" and app.funding_return_for("").get("event")==GATE,"A custom run remembers the target car and stage")
		await open_silver()
		gate = control("LeagueStage_"+GATE) as Button
		gate.pressed.emit()
		await process_frame
		await confirm_stage(GATE)
	await press_key()
	var next := control("LeagueStage_"+FUNDING) as Button
	check(app.screen == "career" and app.career_calendar_league == "silver" and not is_instance_valid(app.race_view),"Funding opens the right calendar without silently launching a session")
	check(next != null and not next.disabled and root.gui_get_focus_owner() == next and app.career.event_status(FUNDING,"aurora").canEnter,"Focus moves to a real eligible stage for the owned Aurora")
	check(app.profile.data.credits == 900.0 and app.profile.data.ownedCars == ["aurora"],"The entire blocked path is read-only")
	gate = control("LeagueStage_"+GATE) as Button
	if gate: gate.pressed.emit()
	await process_frame
	await confirm_stage(GATE)
	var back := control("GarageReturnToStage") as Button
	check(back != null and back.is_visible_in_tree(),"The player may return to the original blocked stage instead")
	if back:
		back.grab_focus()
		await press_key()
		gate = control("LeagueStage_"+GATE) as Button
		check(gate != null and root.gui_get_focus_owner() == gate,"Returning restores focus to the original event")
	# Practice/qualifying/start without finishing does not use up a fresh race.
	# A Silver driver has already collected the one-time awards from first races.
	for warmup_id: String in ["club-sprint","rookie-harbor","club-sprint"]:
		var warmup: Dictionary = app.career.event(warmup_id)
		app.career.record_race(clean_win(warmup))
	app.career.record_event_start(FUNDING)
	app.profile.data.credits = 1500 # Fixture: near the gate after the first funding race.
	var Career = preload("res://scripts/presentation/career_screen.gd")
	var goal: Dictionary = app.career.event(GATE)
	check(Career.funding_event(app,goal).id == FUNDING,"Entering but not finishing keeps the fresh current-league pick")
	var stage: Dictionary = app.career.event(FUNDING)
	var before: Dictionary = app.career.event_reward_preview(stage,"normal")
	var finish: Dictionary = app.career.record_race(clean_win(stage))
	var after: Dictionary = app.career.event_reward_preview(stage,"normal")
	print("After payout: ",app.profile.data.credits," CR, ",app.profile.data.xp," XP, canBuy=",app.career.car_status("veloce").canBuy," first win=",finish.eventFirstClear)
	check(finish.eventFirstClear and after.credits < before.credits and after.xp < before.xp and not app.career.car_status("veloce").canBuy,"A real settled win makes the repeat worth less but the required car is still out of reach")
	await open_silver()
	gate = control("LeagueStage_"+GATE) as Button
	gate.grab_focus()
	await press_key()
	await confirm_stage(GATE)
	var replacement: Dictionary = Career.funding_event(app,goal)
	var candidate: String = replacement.get("id","")
	print("After ",stage.id," -> ",candidate,"; clean win base ",before.credits," -> ",after.credits)
	hint = control("GarageFundingHint") as Label
	funding = control("GarageFundingRace") as Button
	check(not candidate.is_empty() and candidate != FUNDING and hint != null and hint.text == replacement.title,"After a win the actual Garage offers another playable stage")
	check(funding != null and funding.text == "Заработать кредиты","The button names the remaining credit shortfall, not an already met XP gate")
	if funding:
		await press_key()
	next = control("LeagueStage_"+candidate) as Button
	check(next != null and root.gui_get_focus_owner() == next and app.career.event_status(candidate,"aurora").canEnter,"The alternative is focused and accepts the player's car")
	check(int(app.profile.data.eventStats.get(candidate,{}).get("bestPosition",0)) == 0,"The alternative has not already paid out")
	if next:
		await press_key()
		await confirm_stage(candidate)
		check(app.screen == "briefing" and app.active_event.id == candidate and control("BriefingPayout") != null,"The alternative opens its own briefing and estimated payout")
	var saved_stats: Dictionary = app.profile.data.eventStats.duplicate(true)
	for owned_stage: Dictionary in app.career.league_events():
		app.profile.data.eventStats[owned_stage.id] = {"starts":1,"wins":1,"bestPosition":1}
	check(Career.funding_event(app,goal).id == FUNDING,"When everything has a result, a playable repeat remains available")
	app.profile.data.eventStats = saved_stats
	await press_key(KEY_ESCAPE)
	check(app.screen == "career" and app.funding_route.is_empty(),"Leaving the briefing cancels the detour")
	await open_silver()
	var origin := control("LeagueStage_"+GATE) as Button
	origin.grab_focus()
	await press_key()
	await confirm_stage(GATE)
	await press_key() # Earn credits.
	await press_key() # Open the recommended event.
	await confirm_stage(candidate)
	var setup := control("BriefingWorkshop") as Button
	if setup:
		setup.grab_focus()
		await press_key()
		await press_key(KEY_ESCAPE)
	check(app.screen == "briefing" and not app.funding_return_for(candidate).is_empty(),"Workshop and back retain the specific funding race")
	var pre_race_balance: int = app.profile.data.credits
	var start := control("BriefingStart") as Button
	if not start:
		check(false,"The recommended funding race can start")
		await _done()
		return
	start.grab_focus()
	await press_key()
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): break
	var view: Node = app.race_view
	check(is_instance_valid(view) and view.sim != null and view.session_kind.is_empty() and view.event.id == candidate,"Start the recommended race through the briefing")
	if failures:
		await _done()
		return
	view.set_process(false)
	var sim = view.sim
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 28000:
		if sim.state == "finished": break
		sim.step(1.0/60.0,driver.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))
	await process_frame
	var earned_balance: int = app.profile.data.credits
	print("Funding finish: P",sim.player.position," +",earned_balance-pre_race_balance," CR; total ",earned_balance)
	check(view.results_shown and sim.player.finished and earned_balance > pre_race_balance and app.career.car_status("veloce").canBuy,"Actual race payout makes Veloce affordable without editing the balance")
	var target := view.overlay.find_child("FinishFundingCar",true,false) as Button
	check(target != null and target.text.contains("Veloce GT") and target.has_focus(),"Finish names the target car and focuses its action")
	if target: check(root.get_visible_rect().encloses(target.get_global_rect()),"The finish action fits at 1280×720")
	if not target:
		view.leave("career")
		await _done()
		return
	await press_key()
	check(app.screen == "garage" and app.garage_entry_event == GATE and app.garage_entry_car == "veloce","Enter opens the original car and keeps the original event")
	check(app.profile.data.credits == earned_balance,"Opening the target or leaving results does not pay twice")
	var buy := control("GarageBuyCar") as Button
	check(buy != null and not buy.disabled and root.gui_get_focus_owner() == buy and control("GarageFundingRace") == null,"An affordable car focuses Buy instead of suggesting another race")
	if buy:
		await press_key()
		check("veloce" in app.profile.data.ownedCars and app.profile.data.credits == earned_balance - 4500,"Buying charges the written price and actually owns the car")
		back = control("GarageReturnToStage") as Button
		check(back != null and root.gui_get_focus_owner() == back,"After the purchase, returning to the stage is the next explicit action")
		await press_key()
		gate = control("LeagueStage_"+GATE) as Button
		check(gate != null and root.gui_get_focus_owner() == gate and app.career.event_status(GATE,"veloce").canEnter,"The original round is now open and keyboard-focused")
	check(app.funding_route.is_empty(),"Funding context is consumed and will not affect another race")
	app.show_screen("garage")
	check(control("GarageCareerStage") == null and control("GarageFundingRace") == null,"A normal garage visit does not inherit the career detour")
	await _done()

func clean_win(stage: Dictionary) -> Dictionary:
	return {"eventId":stage.id,"carId":"aurora","mode":stage.mode,"trackId":stage.trackId,
		"position":1,"opponents":stage.opponents,"laps":stage.laps,
		"difficulty":app.career.event_difficulty(stage,"normal"),"collisions":0,"resets":0,"offTrackSeconds":0}

func _done() -> void:
	print("GARAGE CAREER GATE: %d checks, %d failures" % [checks,failures])
	if is_instance_valid(app.race_view):
		app.race_view.leave("career")
		await process_frame
	app.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures else 0)
