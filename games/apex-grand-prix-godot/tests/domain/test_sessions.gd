extends SceneTree
var checks := 0
var failures := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var weekend_script = load("res://scripts/engineering/native_weekend.gd")
	var rewards_script = load("res://scripts/domain/native_rewards.gd")
	if not weekend_script or not rewards_script:
		check(false,"Native weekend and reward transaction controllers must exist")
		quit(1)
		return
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var profile_script = load("res://scripts/domain/native_profile.gd")
	var career_script = load("res://scripts/domain/native_career.gd")
	var profile = profile_script.new(catalog)
	profile.path = "user://session-controller-test.json"
	var career = career_script.new(catalog,profile.data)
	var car: Dictionary = career.car("aurora")
	var event: Dictionary = career.event("elite-aurora-cup")
	var weekend = weekend_script.new()
	weekend.configure(event,"aurora",event.trackId,car.setup,catalog.regulations.pro)
	check(not weekend.can_start({"ok":true}).ok,"Parc-ferme weekend requires a qualification grid")
	check(weekend.begin_qualification(),"Eligible weekend can begin qualifying")
	var changed: Dictionary = car.setup.duplicate(true)
	changed.values.finalDrive *= 1.1
	check(not weekend.can_edit(changed),"Parc ferme prevents gearbox changes")
	changed = car.setup.duplicate(true)
	changed.values.brakeBias += 1
	changed.values.pressureF += 1
	changed.values.tc = 0.4
	check(weekend.can_edit(changed),"Permitted braking pressure and TC adjustments remain editable")
	check(not weekend.accept_qualification([{"nid":1,"validBest":NAN}]),"Nonfinite qualification times cannot become a starting grid")
	check(weekend.accept_qualification([{"nid":1,"name":"Local","validBest":65000,"local":true},{"nid":2,"name":"AI","validBest":62000},{"nid":3,"validBest":0}]),"Actual qualification rows build a grid")
	check(weekend.state.grid.rows[0].nid == 2 and weekend.state.grid.rows[2].nid == 3,"Valid clean laps sort before drivers without a valid time")
	check(weekend.setup_changed(changed) and weekend.can_start({"ok":true}).ok,"Allowed operational edits preserve the closed-park grid")
	check(not weekend.can_start({"ok":false}).ok,"A qualifying grid cannot bypass failed technical inspection")
	weekend.configure(event,"nord",event.trackId,career.car("nord").setup,catalog.regulations.pro)
	check(weekend.state.grid.is_empty() and weekend.state.lock.is_empty(),"Changing the qualified vehicle invalidates its grid and lock")
	weekend.configure(career.event("club-sprint"),"aurora","apex-park",car.setup,catalog.regulations.club)
	check(weekend.can_start({"ok":true}).ok,"A non-parc weekend can start at the back without qualification")
	weekend.begin_qualification()
	weekend.accept_qualification([{"nid":1,"validBest":65000}])
	weekend.setup_changed(changed)
	check(weekend.state.grid.is_empty(),"Changing any non-parc setup invalidates its old qualifying result")
	var rewards = rewards_script.new(profile,career)
	var input = {"session_id":"first-test-race","carId":"aurora","mode":"circuit","trackId":"apex-park","position":1,"participants":4,"opponents":3,"laps":2,"difficulty":"easy","collisions":0,"resets":0,"offTrackSeconds":0.0}
	var paid: Dictionary = rewards.complete(input)
	check(paid.ok and paid.reward.credits>0,"Completed race pays and commits its receipt together")
	var balance = profile.data.credits
	check(not rewards.complete(input).ok and profile.data.credits == balance,"Opening results twice cannot award the same race twice")
	var reloaded = profile_script.new(catalog)
	check(reloaded.load_from(profile.path),"Reward receipt profile reloads")
	var reopened_career = career_script.new(catalog,reloaded.data)
	check(not rewards_script.new(reloaded,reopened_career).complete(input).ok and reloaded.data.credits == balance,"Receipt prevents a duplicate payout after restarting the game")
	var before: Dictionary = profile.data.duplicate(true)
	input.session_id = "unpaid-engineering"
	check(not rewards.complete(input,"practice").ok and profile.data == before,"Workshop practice cannot mint credits or save a reward receipt")
	var blocker_path := "user://session-test-blocker"
	var blocker = FileAccess.open(blocker_path,FileAccess.WRITE)
	blocker.store_string("x")
	blocker.close()
	profile.path = blocker_path+"/profile.json"
	input.session_id = "failed-save"
	check(not rewards.complete(input).ok,"A failed disk save cannot acknowledge a reward")
	check(profile.data == before and career.profile == before,"Failed-save rollback preserves wallet counters receipts and shared career reference")
	profile.path = "user://session-controller-test.json"
	check(rewards.complete(input).ok,"The exact race may be retried after a failed persistence operation")
	for path in [profile.path,profile.path+".bak",blocker_path]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SESSIONS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
