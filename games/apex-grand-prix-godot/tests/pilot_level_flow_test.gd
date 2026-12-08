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

func button_named(parent: Node, title: String) -> Button:
	for button: Button in parent.find_children("*","Button",true,false):
		if button.text.begins_with(title): return button
	return null

func drive() -> Node:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card): break
	var view: Node = app.race_view
	if not is_instance_valid(view) or view.sim == null: return null
	view.set_process(false)
	var sim = view.sim
	var driver = Driver.new(sim.player,sim.track,{"tier":"hard","seed":10})
	for i in 16000:
		if sim.state=="finished": break
		sim.step(1.0/60.0,driver.update(1.0/60.0,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock}))
	return view if view.results_shown and sim.player.laps_done == 2 else null

func check_pace() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	check([NativeCareer.xp_for_level(2),NativeCareer.xp_for_level(3),NativeCareer.xp_for_level(4)] == [280,760,1440],"Existing XP and level gates stay calibrated and compatible with saves")
	var requirements := {"veloce":4,"nord":6,"kerbside":7,"tempest":8,"cinder":10,"pinnacle":12,"volt":14,"stratos":17,"apex-gt":20}
	for id: String in requirements:
		var data := NativeProfile.new(catalog)
		var shop := NativeCareer.new(catalog,data.data)
		var gate := int(requirements[id])
		var spec := shop.car_status(id)
		var price := int(spec.price)
		data.data.xp = NativeCareer.xp_for_level(gate)-0.25
		data.data.credits = price
		check(int(spec.level)==gate and shop.car_status(id).missingXp == 1 and not shop.purchase_car(id) and data.data.credits == price,"Credits cannot bypass the actual level even a fraction of XP before: "+id)
		data.data.xp = NativeCareer.xp_for_level(gate)
		data.data.credits = price-1
		check(not shop.purchase_car(id),"Level cannot bypass the price: "+id)
		data.data.credits = price
		check(shop.purchase_car(id) and data.data.credits == 0 and not shop.purchase_car(id),"Exact thresholds charge the price once: "+id)
		data.data.xp = 0
		check(shop.car_status(id).owned,"Raising showroom requirements never affects owned cars: "+id)
	for place: int in [1,2,4]:
		var data := NativeProfile.new(catalog)
		var pilot := NativeCareer.new(catalog,data.data)
		pilot.profile.daily.contractIds = ["finish","podium","win"]
		pilot.profile.daily.claimed = ["finish","podium","win"]
		var event := pilot.event("club-sprint")
		var sample := {"eventId":event.id,"carId":"aurora","mode":event.mode,"trackId":event.trackId,"position":place,"participants":int(event.opponents)+1,"opponents":event.opponents,"laps":event.laps,"difficulty":event.difficulty,"bestLapMs":82000,"offTrackSeconds":0.0,"collisions":0,"resets":0,"distanceKm":5.3}
		var milestones := [0,0,0]
		var first_purse_xp := 0
		var first_purse_credits := 0
		var first_buy := 0
		var nord_available := 0
		for race in range(1,51):
			var reward := pilot.record_race(sample)
			check(reward.xp > 0,"Every valid completed sprint, including P4, grants XP")
			if race == 1:
				first_purse_xp = reward.raceXp
				first_purse_credits = reward.raceCredits
				check(not reward.get("repeatPilotXp",false),"New career results award full base XP")
			if race == 2:
				check(reward.get("repeatPilotXp",false) and reward.raceXp == roundi(first_purse_xp*0.65),"A repeated finish pays exactly 65% of original pilot race XP")
				check(reward.raceCredits == roundi(first_purse_credits*0.62),"A repeated finish pays exactly 62% of the original base purse")
			if first_buy == 0 and pilot.car_status("veloce").canBuy: first_buy = race
			if nord_available == 0 and pilot.car_status("nord").canBuy: nord_available = race
			for i in milestones.size():
				if milestones[i] == 0 and NativeCareer.level(pilot.profile.xp) >= i+2:
					milestones[i] = race
		print("CLUB P",place," · no daily/levels 2/3/4 ",milestones," · Veloce ",first_buy," · Nord ",nord_available)
		check(first_buy in range(5,11) and nord_available in range(25,49) and nord_available > first_buy,"Veloce remains affordable without daily contracts; repeat-only Nord cannot match diverse league progression")
		check(milestones[0] in [1,2] and milestones[0] < milestones[2] and milestones[2] <= 12,"Early progress rewards finishing without requiring a victory or an instant jump to level 4")
		check(pilot.promotion_progress().points <= 17,"XP from repeated finishes cannot farm promotion")
		if place > 1:
			sample.position = place-1
			var improvement := pilot.record_race(sample)
			check(not improvement.get("repeatPilotXp",false) and improvement.leagueFeedback.ratingAdded > 0,"An improved finish pays full XP and can still improve rating")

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
	app.body.get_node("BriefingStart").pressed.emit()
	var view := await drive()
	if view == null:
		check(false,"First sprint completes")
		await finish()
		return
	var xp := float(app.profile.data.xp)
	var progress := NativeCareer.xp_progress(xp)
	var hint := "До ур. %d: %d XP" % [int(progress.level)+1,ceili(float(progress.next)-xp)]
	print("ACTUAL Club Sprint: ",xp," XP, level ",progress.level)
	check(int(progress.level) >= 2,"Real first sprint reaches results and a higher level")
	check(text_at(view.overlay,"FinishPilotLevel") == "Уровень 1 → %d" % int(progress.level) and text_at(view.overlay,"FinishPilotNextLevel") == hint,"Results show the level gained and what remains, also with reduced motion")
	view.leave("home")
	await process_frame
	check(text_at(app.top,"HeaderPilotLevel") == "Уровень %d" % int(progress.level) and text_at(app.top,"HeaderPilotNextLevel") == hint,"Paddock immediately reflects the finish reward")
	var start_again: Dictionary = app.career.event("club-sprint")
	const Career = preload("res://scripts/presentation/career_screen.gd")
	Career._event(app,start_again,"aurora")
	app.body.get_node("BriefingStart").pressed.emit()
	view = await drive()
	if view == null:
		check(false,"Repeated sprint completes")
		await finish()
		return
	check(text_at(view.overlay,"FinishRepeatPilotXP").contains("−35%"),"Real repeated finish explains the discount")
	var settled_xp := float(app.profile.data.xp)
	check(settled_xp > xp,"Repeating a race still pays XP")
	view.leave("home")
	await process_frame
	app.queue_free()
	await process_frame
	app = new_app()
	var settled_progress := NativeCareer.xp_progress(settled_xp)
	check(float(app.profile.data.xp) == settled_xp and text_at(app.top,"HeaderPilotNextLevel") == "До ур. %d: %d XP" % [int(settled_progress.level)+1,ceili(float(settled_progress.next)-settled_xp)],"Exact XP and header survive a reload")
	app.show_screen("garage")
	app.viewed_index = 1
	app.show_screen("garage")
	check(text_at(app.body,"GaragePilotRequirement").begins_with("Уровень 4") and text_at(app.body,"GarageCreditRequirement").contains("CR"),"Showroom displays the purchase level and cash gate separately")
	var before := float(app.profile.data.credits)
	app.profile.data.credits = 60000
	app.profile.data.xp = NativeCareer.xp_for_level(4)-1
	app.show_screen("garage")
	var buy := button_named(app.body,"Купить за")
	check(buy.disabled and text_at(app.body,"GaragePilotRequirement").ends_with("ещё 1 XP"),"Real garage disables the purchase with enough credits and shows exact XP shortfall")
	app.profile.data.credits = before
	app.profile.data.xp = settled_xp
	app.show_screen("home")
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