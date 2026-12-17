extends SceneTree

const CareerScreen = preload("res://scripts/presentation/career_screen.gd")
const Results = preload("res://scripts/presentation/results_screen.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const STEP := 1.0 / 60.0

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1

func _run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Promotion flow requires an isolated QA profile")
		quit(2)
		return
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	app.profile.path = "user://league-promotion-profile.json"
	app.settings_path = "user://league-promotion-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.settings.difficulty = "easy"

	var harbor: Dictionary = app.career.event("rookie-harbor")
	var sample := {"session_id":"fixture-harbor","eventId":harbor.id,"carId":"aurora","mode":harbor.mode,"trackId":harbor.trackId,"position":2,"participants":int(harbor.opponents)+1,"opponents":harbor.opponents,"laps":harbor.laps,"difficulty":harbor.difficulty,"bestLapMs":82000,"offTrackSeconds":0.0,"collisions":0,"resets":0,"distanceKm":5.3}
	var rules := NativeRewards.new(app.profile,app.career)
	var staged: Dictionary = rules.complete(sample)
	check(staged.ok and staged.after.leagueId == "rookie" and Results._settled_promotion(staged).is_empty(),"First podium alone is not a promotion")
	check(Results._settled_promotion(rules.complete(sample)).is_empty(),"An already-recorded receipt cannot trigger a second celebration")
	check(Results._settled_promotion({"ok":false,"reward":{"leaguePromotion":{"from":"rookie","to":"bronze"}},"before":{"leagueId":"rookie"},"after":{"leagueId":"bronze"}}).is_empty(),"A failed save can never celebrate")
	var sierra: Dictionary = app.career.event("rookie-sierra")
	var sierra_result := {"session_id":"fixture-sierra","eventId":sierra.id,"carId":"aurora","mode":sierra.mode,"trackId":sierra.trackId,"position":4,"participants":int(sierra.opponents)+1,"opponents":sierra.opponents,"laps":sierra.laps,"difficulty":sierra.difficulty,"bestLapMs":82000,"offTrackSeconds":0.0,"collisions":0,"resets":0,"distanceKm":5.3}
	var second_venue := rules.complete(sierra_result)
	check(second_venue.ok and second_venue.after.leagueId == "rookie","The Rookie campaign requires a third distinct circuit venue before promotion")

	CareerScreen._event(app,app.career.event("club-sprint"),"aurora")
	app.body.get_node("BriefingStart").pressed.emit()
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): break
	var view: Node = app.race_view
	check(is_instance_valid(view) and view.sim != null,"The actual Rookie control race loads")
	if not is_instance_valid(view) or view.sim == null:
		await _finish(app)
		return
	view.set_process(false)
	var sim = view.sim
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 22000:
		if sim.state == "finished": break
		sim.step(STEP,driver.update(STEP,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))
	await process_frame

	var hero := view.overlay.find_child("FinishLeaguePromotion",true,false) as PanelContainer
	var transition := view.overlay.find_child("FinishPromotionTransition",true,false) as Label
	var rating := view.overlay.find_child("FinishPromotionRating",true,false) as Label
	var button := view.overlay.find_child("FinishOpenNewLeague",true,false) as Button
	check(view.results_shown and sim.player.position == 1 and app.profile.data.leagueProgress.unlockedLeague == "bronze","A real win finishes the Rookie requirements and records Bronze")
	check(hero != null and is_equal_approx(hero.modulate.a,1.0),"Promotion is immediately readable with reduced motion")
	var progress_panel := view.overlay.find_child("FinishProgress",true,false) as PanelContainer
	check(hero != null and progress_panel != null and progress_panel.get_global_rect().encloses(hero.get_global_rect()),"The full promotion banner fits inside the visible results panel at 1280×720")
	check(transition != null and transition.text == "Кубок дебютантов  →  Клубный кубок","The real results name both series")
	var series_offer := view.overlay.find_child("FinishPromotionSeriesOffer",true,false) as Label
	check(series_offer != null and series_offer.text.contains("Кольцо C/B") and series_offer.text.contains("145 XP"),"The promotion card previews eligible classes and the next season prize")
	check(rating != null and rating.text.contains("0 / 40") and rating.text.ends_with(": 40"),"The new league clearly states current and remaining rating")
	check(button != null and button.has_focus(),"The keyboard primary action opens the newly unlocked league")
	var reloaded := NativeProfile.new(app.catalog)
	check(reloaded.load_from(app.profile.path) and reloaded.data.leagueProgress.unlockedLeague=="bronze","The celebration follows promotion persisted to disk")
	if button:
		button.pressed.emit()
		await process_frame
		check(app.career_tab == "leagues" and app.career_detail_league == "bronze" and app.screen == "career" and app.race_view == null,"Primary action goes directly to the new league in Career")

	app.settings.reduced_motion = false
	var stage := VBoxContainer.new()
	root.add_child(stage)
	Results._promotion_card(stage,app,{"from":"rookie","to":"bronze"})
	var animated := stage.get_child(0) as PanelContainer
	check(animated.modulate.a < 1.0,"Standard motion starts a subtle one-time reveal")
	await create_timer(.65).timeout
	check(is_equal_approx(animated.modulate.a,1.0),"Reveal settles at full contrast")
	stage.queue_free()
	await _finish(app)

func _finish(app: Node) -> void:
	print("LEAGUE PROMOTION: ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures>0 else 0)
