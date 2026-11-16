extends SceneTree
var failed := 0
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(message)

func same(actual, expected, label: String) -> void:
	if (actual is int or actual is float) and (expected is int or expected is float):
		check(absf(float(actual)-float(expected)) <= maxf(0.000001,absf(float(expected))*0.00000001),label+": %s != %s" % [actual,expected])
	elif actual is Dictionary and expected is Dictionary:
		check(actual.size()==expected.size(),label+": dictionary size differs")
		for key in expected:
			if not actual.has(key): check(false,label+": missing "+str(key))
			else: same(actual[key],expected[key],label+"."+str(key))
	elif actual is Array and expected is Array:
		check(actual.size()==expected.size(),label+": array size differs")
		for index in mini(actual.size(),expected.size()): same(actual[index],expected[index],label+"[%d]" % index)
	else: check(actual==expected,label+": %s != %s" % [actual,expected])

func _initialize() -> void:
	var bench_script = load("res://scripts/engineering/native_bench.gd")
	var telemetry_script = load("res://scripts/engineering/native_telemetry.gd")
	if not bench_script or not telemetry_script:
		check(false,"Native shared bench and telemetry must exist")
		quit(1)
		return
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var car: Dictionary = catalog.cars[0]
	var bench = bench_script.new(car,car.setup,{"mode":"pull"})
	var first: Dictionary = bench.frame()
	check(first.elapsed == 0 and not first.finished,"Bench starts cold and stopped")
	bench.step(18)
	check(bench.frame().finished and bench.power_peaks().powerKw > 0,"Completed pull retains measured power peaks")
	var peak: Dictionary = bench.power_peaks()
	check(peak.powerKw >= bench.frame().powerKw,"Peaks retain the complete pull, not only its last point")
	bench.reset()
	bench.step(6)
	var thermal_before: Dictionary = bench.thermal.duplicate(true)
	check(bench.set_live_values({"fanDuty":100.0}),"Live cooling control is accepted")
	check(bench.elapsed == 6 and bench.thermal == thermal_before and bench.control_changes.size() == 1,"Live cooling preserves hot state and physical time")
	check(not bench.set_live_values({"gear1":3.0}),"Mechanical changes are rejected during a live bench run")
	check(not bench.set_live_values({"ecu":0.8},{"acceptSetup":func(_setup): return false}),"Parc or failed persistence callback can reject a live control")
	var a = bench_script.new(car,car.setup,{"mode":"endurance"})
	var b = bench_script.new(car,car.setup,{"mode":"endurance"})
	for index in 600: a.step(1.0/30.0)
	for index in 1200: b.step(1.0/60.0)
	check(absf(a.thermal.coolant-b.thermal.coolant)<0.000001,"Thermal rig output does not depend on render frame rate")
	var recorder = telemetry_script.new(car.id,"apex-park",car.setup,{"conditions":{"ambient":25},"initialThermal":a.thermal})
	recorder.append_sample({"t":0.1,"speed":1.0,"gear":1})
	check(recorder.record.samples.size()==1,"Road recorder accepts actual finite samples")
	var incomplete: Dictionary = recorder.record.duplicate(true)
	check(not telemetry_script.replay_factory(car,incomplete).available,"Missing exact thermal inputs cannot fabricate a factory trace")
	check(telemetry_script.load_history("user://nonexistent-test-archive.json").is_empty(),"Missing archive is an empty optional history")
	var saved: Dictionary = telemetry_script.save_history([recorder.record],"user://engineering-test-archive.json")
	check(saved.ok and telemetry_script.load_history("user://engineering-test-archive.json").size()==1,"Actual recorded history survives a save and reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://engineering-test-archive.json"))
	var goldens: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/domain/engineering-goldens.json"))
	for fixture in goldens.benches:
		var spec: Dictionary = {}
		for item in catalog.cars:
			if item.id == fixture.id: spec = item
		var rig = bench_script.new(spec,fixture.setup,{"mode":fixture.mode,"ambient":fixture.ambient})
		rig.step(rig.duration)
		same(rig.frame(),fixture.frame,"rig "+fixture.id+"/"+fixture.mode)
		same(rig.power_peaks(),fixture.peaks,"rig peaks")
		same([rig.samples[0],rig.samples[floori(rig.samples.size()/2.0)],rig.samples[-1]],fixture.samples,"rig sampled history")
	for fixture in goldens.replays:
		var spec: Dictionary = {}
		for item in catalog.cars:
			if item.id == fixture.id: spec = item
		same(telemetry_script.replay_factory(spec,fixture.record),fixture.expected,"recorded-load factory replay")
		var current: Dictionary = fixture.record.duplicate(true)
		var prior: Dictionary = fixture.record.duplicate(true)
		check(telemetry_script.comparison_window(current,prior).available,"Matching complete recorded runs are comparable")
		prior.initialThermal.coolant += 1
		check(not telemetry_script.comparison_window(current,prior).warning.is_empty(),"Warm-start comparisons warn about actual starting temperatures")
		current.samples[10].erase("thermalSlip")
		check(not telemetry_script.replay_factory(spec,current).available,"A missing physical thermal input invalidates factory replay")
		current = fixture.record.duplicate(true)
		current.samples = current.samples.slice(10)
		check(not telemetry_script.comparison_window(current,prior).available,"A truncated beginning cannot be compared as a complete history")
	check(telemetry_script.has_method("metrics"),"Focused live metrics must expose relevant ICE and EV sensors")
	if telemetry_script.has_method("metrics"):
		for fixture in goldens.metrics:
			var spec: Dictionary = {}
			for item in catalog.cars:
				if item.id == fixture.id: spec = item
			same(telemetry_script.metrics(spec,fixture.sample,fixture.focus),fixture.expected,"focused metrics")
	print("ENGINEERING: %d checks, %d failures" % [checks,failed])
	quit(1 if failed else 0)
