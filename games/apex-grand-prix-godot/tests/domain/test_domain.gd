extends SceneTree

var failed := 0
var checks := 0

# Oracle snapshots contain daily rewards from their own recorded date. Keep
# that clock inside the fixture; the production career still uses today's date.
class FixtureCareer extends NativeCareer:
	var fixture_day: Dictionary
	func _init(content: Dictionary,state: Dictionary,day: String) -> void:
		var pieces:=day.split("-")
		fixture_day={"year":int(pieces[0]),"month":int(pieces[1]),"day":int(pieces[2])}
		super(content,state)
	func ensure_daily(now: Dictionary={}) -> bool:
		return super.ensure_daily(fixture_day if now.is_empty() else now)

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(message)

func same(actual, expected, label: String) -> void:
	if (actual is int or actual is float) and (expected is int or expected is float):
		expect(absf(float(actual)-float(expected)) <= maxf(0.000001, absf(float(expected))*0.00000001), label + ": %s != %s" % [actual, expected])
	elif actual is Dictionary and expected is Dictionary:
		expect(actual.size() == expected.size(), label + ": dictionary size differs")
		for key in expected:
			if not actual.has(key):
				expect(false, label + ": missing " + str(key))
			else:
				same(actual[key], expected[key], label + "." + str(key))
	elif actual is Array and expected is Array:
		expect(actual.size() == expected.size(), label + ": array size differs")
		for index in mini(actual.size(), expected.size()): same(actual[index],expected[index],label + "[%d]" % index)
	else:
		expect(actual == expected, label + ": %s != %s" % [actual,expected])

func _initialize() -> void:
	var tuning_script = load("res://scripts/domain/native_tuning.gd")
	var career_script = load("res://scripts/domain/native_career.gd")
	var profile_script = load("res://scripts/domain/native_profile.gd")
	if not tuning_script or not career_script or not profile_script:
		expect(false, "Native career and tuning domain must exist")
		quit(1)
		return
	var catalog_file := FileAccess.open("res://data/catalog.json", FileAccess.READ)
	if not catalog_file:
		expect(false, "Source-derived catalog must exist")
		quit(1)
		return
	var catalog: Dictionary = JSON.parse_string(catalog_file.get_as_text())
	var profile = profile_script.new(catalog)
	var career = career_script.new(catalog, profile.data)
	expect(profile.data.credits == 900 and profile.data.ownedCars == ["aurora"], "Fresh career starts with 900 credits and Aurora")
	expect(career_script.xp_for_level(3) == 760, "Pilot XP thresholds preserve browser economy")
	var base: Dictionary = career.active_setup("aurora")
	var aurora: Dictionary = career.car("aurora")
	expect(tuning_script.validate_setup(aurora, base, {}).errors.is_empty(), "Factory Aurora is valid without purchased parts")
	var stolen := base.duplicate(true)
	stolen.installed.engine = 3
	expect(not tuning_script.validate_setup(aurora, stolen, {}).errors.is_empty(), "Imports cannot install unowned hardware")
	var short: Dictionary = tuning_script.preset(aurora, base, "acceleration", "apex-park")
	var stock_model: Dictionary = tuning_script.drivetrain(aurora, base)
	var short_model: Dictionary = tuning_script.drivetrain(aurora, short)
	expect(tuning_script.wheel_force(short_model, 2, 1) > tuning_script.wheel_force(stock_model, 2, 1), "Shorter gearing changes actual wheel force")
	profile.data.credits = 100000
	expect(not career.purchase_car("veloce"), "Money cannot bypass pilot-level purchase gates")
	profile.data.xp = 1440
	expect(career.purchase_car("veloce") and profile.data.credits == 95500, "Eligible purchase deducts exact catalog price once")
	expect(not career.purchase_car("veloce") and profile.data.credits == 95500, "Duplicate purchase cannot charge twice")
	expect(career.purchase_upgrade("aurora", "engine"), "Owned vehicle can buy first package")
	expect(career.active_setup("aurora").installed.engine == 0, "Buying a package does not auto-install it")
	expect(not career.purchase_component("aurora", "cooling", 2), "Component purchases require preceding tier")
	expect(career.purchase_component("aurora", "cooling", 1), "First cooling component is purchasable")
	var result := {"carId":"aurora", "mode":"circuit", "trackId":"apex-park", "eventId":"club-sprint", "position":1, "participants":4, "opponents":3, "laps":2, "difficulty":"easy", "offTrackSeconds":0.0, "collisions":0, "resets":0, "distanceKm":3.0}
	var first: Dictionary = career.record_race(result)
	expect(first.leagueAward.pointsAdded == 16 and first.leagueAward.ratingAdded == 17, "First clean event earns source championship points")
	var repeated: Dictionary = career.record_race(result)
	expect(repeated.leagueAward.ratingAdded == 0 and repeated.leagueFeedback.reason == "best-not-improved", "Repeated results do not farm league rating")
	var before: Dictionary = profile.data.duplicate(true)
	var engineering := result.duplicate(true)
	engineering.sessionKind = "practice"
	expect(career.record_race(engineering).is_empty() and profile.data == before, "Engineering sessions never change career money or counters")
	var free_run := result.duplicate(true)
	free_run.erase("eventId")
	free_run.opponents = 0
	free_run.participants = 1
	var free_reward: Dictionary = career.record_race(free_run)
	expect(free_reward.credits > 0 and not free_reward.leagueFeedback.eligible, "Home free driving keeps ordinary solo payout without league rating")
	var fresh = profile_script.new(catalog)
	fresh.data.credits = 4321
	var stored_path := "user://domain-test-profile.json"
	expect(fresh.load_from(stored_path) == false, "Missing profile cannot overwrite a current career")
	fresh.path = stored_path
	expect(fresh.save(), "Profile persists atomically")
	var restored = profile_script.new(catalog)
	expect(restored.load_from(stored_path) and restored.data.credits == 4321, "Saved wallet round-trips")
	var linked_career = career_script.new(catalog,restored.data)
	var before_rejected: Dictionary = restored.data.duplicate(true)
	expect(not restored.transact(func(): linked_career.profile.credits -= 100; return false),"Rejected transaction cannot publish a mutation")
	expect(linked_career.profile == before_rejected and linked_career.profile.credits == 4321,"Rollback keeps existing career helper linked to restored data")
	expect(not restored.import_legacy({"version":999,"credits":9000000}) and restored.data == before_rejected,"Future saves cannot replace or erase a valid current career")
	var accepted_setup: Dictionary = linked_career.active_setup("aurora")
	accepted_setup.values.tc = 0.2
	expect(linked_career.update_setup("aurora",accepted_setup),"Free setup changes install the validated current configuration")
	var saved_index: int = linked_career.save_setup("aurora","First","apex-park")
	expect(saved_index == 0 and linked_career.duplicate_setup("aurora",0),"Named setup can be saved and duplicated")
	expect(linked_career.rename_setup("aurora",1,"Second") and linked_career.saved_setups("aurora")[1].name == "Second","Saved setup rename targets the requested record")
	accepted_setup.values.tc = 1.0
	linked_career.update_setup("aurora",accepted_setup)
	expect(linked_career.load_setup("aurora",0) and linked_career.active_setup("aurora").values.tc == 0.2,"Loading a saved setup restores its actual values")
	expect(linked_career.delete_setup("aurora",0) and linked_career.saved_setups("aurora").size() == 1,"Deleting a named setup preserves the other record")
	var exported: String = tuning_script.encode_setup("Roundtrip","apex-park",linked_career.active_setup("aurora"))
	expect(tuning_script.decode_setup(exported,aurora,{}).ok,"Browser-compatible setup JSON transfers without changing hardware")
	DirAccess.rename_absolute(ProjectSettings.globalize_path(stored_path),ProjectSettings.globalize_path(stored_path+".bak"))
	var recovered = profile_script.new(catalog)
	expect(recovered.load_from(stored_path) and recovered.data.credits == 4321,"Interrupted profile replacement recovers the last complete backup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(stored_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(stored_path+".bak"))
	var golden_file := FileAccess.open("res://tests/domain/goldens.json", FileAccess.READ)
	if golden_file:
		var goldens: Dictionary = JSON.parse_string(golden_file.get_as_text())
		for fixture in goldens.quotes:
			same(career.calculate_reward(fixture.input), fixture.expected, "reward quote")
		for fixture in goldens.races:
			# Native championship scoring and purses intentionally diverge
			# from the web season. See test_league_season.gd for that matrix.
			if not str(fixture.input.get("eventId","")).is_empty(): continue
			var state: Dictionary = fixture.before.duplicate(true)
			var oracle_career = FixtureCareer.new(catalog,state,fixture.after.daily.date)
			# Shared fixtures are still references for vehicle stats and the
			# raw purse oracle, not the native progression layer's wallet.
			var before_cash := float(state.credits)
			var before_xp := float(state.xp)
			var before_races := int(state.races)
			var reward := oracle_career.record_race(fixture.input)
			same(state.credits,before_cash+reward.credits,"native settlement preserves credit accounting")
			same(state.xp,before_xp+reward.xp,"native settlement preserves XP accounting")
			same(reward.credits,reward.raceCredits+reward.bonusCredits,"native credit breakdown")
			same(reward.xp,reward.raceXp+reward.bonusXp,"native XP breakdown")
			same(state.races,before_races+1,"native free race records one result")
			same(state.ownedCars,fixture.before.ownedCars,"a free result does not grant a vehicle")
			same(state.leagueProgress,fixture.before.leagueProgress,"a free result cannot add championship progress")
		for fixture in goldens.tuning:
			var spec: Dictionary = career.car(fixture.carId)
			var tuned: Dictionary = tuning_script.tuned_car(spec,fixture.setup.installed)
			same(tuning_script.forecast(tuned,fixture.setup),fixture.forecast,"forecast "+fixture.carId)
			same(tuning_script.classification(tuned,fixture.setup),fixture.classification,"class "+fixture.carId)
			var owned: Dictionary = fixture.setup.installed.duplicate(true)
			owned.components = fixture.setup.components.duplicate(true)
			var inspected: Dictionary = tuning_script.inspection(spec,fixture.setup,owned,career.event("club-sprint"),catalog.regulations)
			expect(inspected.ok == fixture.inspection.ok,"inspection outcome "+fixture.carId)
			for index in fixture.inspection.checks.size(): expect(inspected.checks[index].ok == fixture.inspection.checks[index].ok,"inspection check %s %d" % [fixture.carId,index])
		for fixture in goldens.daily:
			var state: Dictionary = catalog.default_profile.duplicate(true)
			var daily_career = career_script.new(catalog,state)
			var pieces: PackedStringArray = fixture.date.split("-")
			daily_career.ensure_daily({"year":int(pieces[0]),"month":int(pieces[1]),"day":int(pieces[2])})
			same(state.daily,fixture.expected,"daily "+fixture.date)
		for fixture in goldens.programs:
			var oracle_career = career_script.new(catalog,fixture.before.duplicate(true))
			var sponsor: Dictionary = oracle_career.sponsor_progress(fixture.id)
			var reference: Dictionary = fixture.expected
			same(sponsor.id,reference.id,"sponsor ID")
			same(sponsor.state,reference.state,"sponsor progress")
			same(sponsor.goals,reference.goals,"sponsor base goals")
			expect(int(sponsor.credits) > 0 and int(sponsor.credits) <= 868 and int(sponsor.xp) in range(140,197),"Sponsored purses do not grow into large repeat payouts")
		expect(tuning_script.has_method("engineer"),"Workshop advice must derive from actual driving measurements")
		if tuning_script.has_method("engineer"):
			for fixture in goldens.advice: same(tuning_script.engineer(fixture.record,fixture.setup),fixture.expected,"measurement-based engineer advice")
		for fixture in goldens.migrations:
			var migrated = profile_script.new(catalog)
			migrated.path = "user://domain-test-import.json"
			expect(migrated.import_legacy(fixture.raw),"import legacy version %s" % fixture.raw.version)
			var migrated_career = FixtureCareer.new(catalog,migrated.data,fixture.expected.daily.date)
			same(migrated_career.profile,fixture.expected,"migration version %s" % fixture.raw.version)
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://domain-test-import.json"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://domain-test-import.json.bak"))
	var source_file := FileAccess.open("res://data/source-fixtures.json",FileAccess.READ)
	if source_file:
		var source: Dictionary = JSON.parse_string(source_file.get_as_text())
		for fixture in source.rewards: same(career.calculate_reward(fixture.input),fixture.expected,"root reward oracle")
		var source_state: Dictionary = catalog.default_profile.duplicate(true)
		var source_career = FixtureCareer.new(catalog,source_state,source.sequence[0].profile.daily.date)
		for fixture in source.sequence:
			source_career.record_event_start(fixture.input.eventId)
			var settled: Dictionary = source_career.record_race(fixture.input)
			same(settled.leagueAward.ratingAdded,fixture.reward.leagueAward.ratingAdded,"circuit scoring still follows the reference table")
			same(settled.leagueAward.pointsAdded,fixture.reward.leagueAward.pointsAdded,"circuit points still follow the reference table")
			same(source_state.eventStats,fixture.profile.eventStats,"career event starts and competitive bests match the source")
		for fixture in source.tuning:
			var spec: Dictionary = career.car(fixture.id)
			same(tuning_script.forecast(spec,spec.setup),fixture.factory,"root factory forecast")
			same(tuning_script.preset(spec,spec.setup,"grip","apex-park"),fixture.preset,"root grip preset")
	print("DOMAIN: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)
