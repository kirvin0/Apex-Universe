extends SceneTree

const Driver = preload("res://scripts/driving/native_ai.gd")
var checks := 0
var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func new_app() -> Node:
	var instance := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(instance)
	return instance

func text_at(parent: Node, id: String) -> String:
	var label := parent.find_child(id,true,false) as Label
	return label.text if label else ""

func check_pace() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	check([NativeCareer.xp_for_level(2),NativeCareer.xp_for_level(3),NativeCareer.xp_for_level(4)] == [280,760,1440],"Existing XP and level gates stay calibrated and compatible with saves")
	for place: int in [1,2,4]:
		var data := NativeProfile.new(catalog)
		var pilot := NativeCareer.new(catalog,data.data)
		pilot.profile.daily.contractIds = ["finish","podium","win"]
		var event := pilot.event("club-sprint")
		var sample := {"eventId":event.id,"carId":"aurora","mode":event.mode,"trackId":event.trackId,"position":place,"participants":int(event.opponents)+1,"opponents":event.opponents,"laps":event.laps,"difficulty":event.difficulty,"bestLapMs":82000,"offTrackSeconds":0.0,"collisions":0,"resets":0,"distanceKm":5.3}
		var milestones := [0,0,0]
		for race in range(1,13):
			var reward := pilot.record_race(sample)
			check(reward.xp > 0,"Every valid completed sprint, including P4, grants XP")
			for i in milestones.size():
				if milestones[i] == 0 and NativeCareer.level(pilot.profile.xp) >= i+2:
					milestones[i] = race
		print("CLUB P",place," · races to levels 2/3/4: ",milestones)
		check(milestones[0] in [1,2] and milestones[0] < milestones[2] and milestones[2] <= 12,"Early progress rewards finishing without requiring a victory or an instant jump to level 4")
		check(pilot.promotion_progress().points <= 17,"XP from repeated finishes cannot farm promotion")

func run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Isolated profile not verified; did not start game")
		quit(2)
		return
	check_pace()
	app = new_app()
	root.size = Vector2i(1280,720)
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	await process_frame
	var header: Control = app.top
	check(text_at(header,"HeaderPilotLevel") == "Уровень 1" and text_at(header,"HeaderPilotNextLevel") == "До ур. 2: 280 XP","Fresh paddock explains starting level and next XP alongside wallet")
	check(app.wallet.text == "900 CR","The header still displays credits separately")
	var bar := header.find_child("HeaderPilotXP",true,false) as ProgressBar
	check(bar != null and bar.value == 0.0 and bar.mouse_filter == Control.MOUSE_FILTER_IGNORE,"Progress starts empty and doesn't capture mouse input")
	var title := header.find_child("HeaderPilotLevel",true,false) as Label
	var detail := header.find_child("HeaderPilotNextLevel",true,false) as Label
	var separated := title != null and detail != null
	if separated:
		for button: Button in header.find_children("*","Button",true,false):
			separated = separated and not title.get_global_rect().intersects(button.get_global_rect()) and not detail.get_global_rect().intersects(button.get_global_rect())
	check(separated,"All header buttons have clear space away from XP labels")
	var start := app.body.find_child("HomeFirstRace",true,false) as Button
	start.pressed.emit()
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): break
	var view: Node = app.race_view
	if not is_instance_valid(view) or view.sim == null:
		check(false,"First sprint loads")
		await finish()
		return
	view.set_process(false)
	var sim = view.sim
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 16000:
		if sim.state=="finished": break
		sim.step(1.0/60.0,driver.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))
	var xp := float(app.profile.data.xp)
	var progress := NativeCareer.xp_progress(xp)
	var hint := "До ур. %d: %d XP" % [int(progress.level)+1,ceili(float(progress.next)-xp)]
	print("ACTUAL Club Sprint: ",xp," XP, level ",progress.level)
	check(view.results_shown and sim.player.laps_done == 2 and int(progress.level) >= 2,"Real first sprint reaches results and a higher level")
	check(text_at(view.overlay,"FinishPilotLevel") == "Уровень 1 → %d" % int(progress.level) and text_at(view.overlay,"FinishPilotNextLevel") == hint,"Results show the level gained and what remains, also with reduced motion")
	view.leave("home")
	await process_frame
	check(text_at(app.top,"HeaderPilotLevel") == "Уровень %d" % int(progress.level) and text_at(app.top,"HeaderPilotNextLevel") == hint,"Paddock immediately reflects the finish reward")
	app.queue_free()
	await process_frame
	app = new_app()
	check(float(app.profile.data.xp) == xp and text_at(app.top,"HeaderPilotNextLevel") == hint,"Exact XP and header survive a reload")
	app.profile.data.xp = NativeCareer.xp_for_level(99)
	app.show_screen("home")
	bar = app.top.find_child("HeaderPilotXP",true,false) as ProgressBar
	check(text_at(app.top,"HeaderPilotLevel") == "Уровень 99" and text_at(app.top,"HeaderPilotNextLevel") == "Макс. уровень" and bar != null and bar.value == 1.0,"Veteran cap is full with no fictional level 100")
	await finish()

func finish() -> void:
	print("PILOT LEVEL FLOW: ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures else 0)