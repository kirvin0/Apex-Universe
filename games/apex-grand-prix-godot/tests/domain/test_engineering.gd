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

func test_brake_program(bench_script: Script, car: Dictionary) -> void:
	var bench = bench_script.new(car,car.setup,{"mode":"brakes"})
	check(bench.mode == "brakes" and bench.frame().get("stage") == "ready","Brake bench starts with rollers gaining speed")
	var cold: float = bench.thermal.brakes
	var application: Dictionary = bench.step(5)
	check(application.get("stage") == "braking" and application.brake > 0,"Brake bench applies the pedal after bringing up roller speed")
	check(application.get("brakeForceN",0.0) > 0 and bench.thermal.brakes > cold,"Applied brakes have a force demand and heat the rotor reservoir")
	same(application.get("brakeDemandMS2"),10.625,"Cold Aurora brake demand in m/s²")
	same(application.get("brakeForceN"),12537.5,"Cold Aurora brake demand in newtons")
	check(bench.samples[-1].get("brakeForceN",0.0) == application.get("brakeForceN") and bench.samples[-1].t == 5,"Brake chart uses the current modeled force at whole-second intervals")
	var reduced_force: Dictionary = car.setup.duplicate(true)
	reduced_force.values.brakeForce = 80.0
	var reduced: Dictionary = bench_script.new(car,reduced_force,{"mode":"brakes"}).step(5)
	check(reduced.get("brakeForceN",0.0) < application.get("brakeForceN",0.0),"Reducing brake force reduces the demanded force on the rollers")
	var rear_bias: Dictionary = car.setup.duplicate(true)
	rear_bias.values.brakeBias = 50.0
	var distributed: Dictionary = bench_script.new(car,rear_bias,{"mode":"brakes"}).step(5)
	check(distributed.get("brakeForceFrontN",0.0) < application.get("brakeForceFrontN",0.0) and distributed.get("brakeForceRearN",0.0) > application.get("brakeForceRearN",0.0),"Brake bias redistributes total force between axles")
	var released: Dictionary = bench.step(4)
	check(released.get("stage") == "cooling" and released.brake == 0 and released.get("brakeForceN") == 0 and released.speedKmh < application.speedKmh,"Brake rig releases at a lower roller speed")
	var brake_temp: float = bench.thermal.brakes
	bench.step(1)
	check(bench.thermal.brakes < brake_temp,"Temperature falls when the pedal is released")
	bench.step(bench.duration)
	var upgraded_cooling: Dictionary = car.setup.duplicate(true)
	upgraded_cooling.components.brakeCooling = 2
	var cooled = bench_script.new(car,upgraded_cooling,{"mode":"brakes"})
	cooled.step(cooled.duration)
	check(bench.frame().finished and bench.thermal.brakes > cooled.thermal.brakes,"Brake duct upgrades reduce heat buildup in a full cycle test")
	check(bench.samples.size() == int(bench.duration)+1 and bench.samples[-1].get("stage") == "cooling","Brake bench ends with the final release sample")

func test_chassis_program(bench_script: Script, car: Dictionary) -> void:
	var bench = bench_script.new(car,car.setup,{"mode":"chassis"})
	var start: Dictionary = bench.frame()
	check(bench.mode == "chassis" and start.get("stage") == "accelerating","Chassis program starts with an airflow sweep")
	var holding: Dictionary = bench.step(10)
	check(holding.get("stage") == "holding" and holding.speedKmh > start.speedKmh and holding.get("downforceN",0.0) > start.get("downforceN",0.0),"Higher airflow increases the aero load estimate")
	same(holding.get("downforceN"),3038.6475,"Stock Veloce aero load in newtons at 180 km/h")
	check(bench.samples[-1].get("downforceN") == holding.get("downforceN") and bench.samples[-1].t == 10,"Chassis load is recorded at the rig cadence")
	var higher_wing: Dictionary = car.setup.duplicate(true)
	higher_wing.values.wing = 17.0
	var with_wing: Dictionary = bench_script.new(car,higher_wing,{"mode":"chassis"}).step(10)
	check(with_wing.speedKmh == holding.speedKmh and with_wing.get("downforceN",0.0) > holding.get("downforceN",0.0),"Increasing wing angle raises estimated load at the same airflow speed")
	var forward_balance: Dictionary = car.setup.duplicate(true)
	forward_balance.values.aeroBalance = 55.0
	var distributed: Dictionary = bench_script.new(car,forward_balance,{"mode":"chassis"}).step(10)
	check(distributed.get("downforceFrontN",0.0) > holding.get("downforceFrontN",0.0) and distributed.get("downforceRearN",0.0) < holding.get("downforceRearN",0.0),"Aero balance redistributes total estimate between axles")
	var coasting: Dictionary = bench.step(8)
	check(coasting.get("stage") == "coasting" and coasting.get("downforceN",0.0) < holding.get("downforceN",0.0),"Aero load falls during the declining airflow stage")
	var different_step = bench_script.new(car,car.setup,{"mode":"chassis"})
	for index in 540: different_step.step(1.0/30.0)
	check(different_step.samples == bench.samples,"Chassis samples agree at different render frame rates")

func test_suspension_contact(bench_script: Script, car: Dictionary) -> void:
	var bench = bench_script.new(car,car.setup,{"mode":"suspension"})
	check(bench.frame().get("contactF") == 1.0 and bench.frame().get("contactR") == 1.0,"Suspension test starts at rested contact")
	var normal: Dictionary = bench.step(2)
	check(normal.get("contactF",0.0) >= 0.65 and normal.get("contactF",0.0) < 1.0,"Road excitation lowers the bounded axle contact factor")
	check(bench.samples[-1].get("contactF") == normal.get("contactF"),"Suspension samples record the integrated contact factor")
	var stiffer_setup: Dictionary = car.setup.duplicate(true)
	stiffer_setup.values.springF = 130.0
	var stiffer: Dictionary = bench_script.new(car,stiffer_setup,{"mode":"suspension"}).step(2)
	check(stiffer.get("contactF",0.0) < normal.get("contactF",0.0) and stiffer.get("contactR") == normal.get("contactR"),"Stiffer front springs change front axle contact under the same road input")
	var different_step = bench_script.new(car,car.setup,{"mode":"suspension"})
	for index in 60: different_step.step(1.0/30.0)
	check(different_step.samples == bench.samples,"Suspension contact and temperature share the deterministic fixed step")
	check(bench.reset().get("contactF") == 1.0 and bench.samples.size() == 1,"Suspension reset restores rested contact and clears previous samples")

func _initialize() -> void:
	var bench_script = load("res://scripts/engineering/native_bench.gd")
	var telemetry_script = load("res://scripts/engineering/native_telemetry.gd")
	if not bench_script or not telemetry_script:
		check(false,"Native shared bench and telemetry must exist")
		quit(1)
		return
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var car: Dictionary = catalog.cars[0]
	test_brake_program(bench_script,car)
	test_chassis_program(bench_script,catalog.cars[1])
	test_suspension_contact(bench_script,car)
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
		var frame: Dictionary = rig.frame()
		var sampled: Array = [rig.samples[0],rig.samples[floori(rig.samples.size()/2.0)],rig.samples[-1]].duplicate(true)
		if fixture.mode == "suspension":
			# The legacy snapshot predates suspension contact. Its existing data still matches exactly.
			for point in sampled + [frame]:
				point.erase("contactF")
				point.erase("contactR")
		# Compare the added live instrument channels separately from the
		# archived drivetrain and thermal snapshots.
		same(frame.get("fanDuty"), fixture.setup.values.get("fanDuty",70.0),"Fan follows the active setup")
		frame.erase("fanDuty")
		if fixture.mode == "suspension" and fixture.id == "aurora":
			var posts: Dictionary = frame.get("wheel_travel",{})
			check(posts.size()==4,"Four suspension channels in the S1 fixture")
			for corner in ["fl","fr","rl","rr"]:
				var travel := float(posts.get(corner,INF))
				check(is_finite(travel) and travel>=-.055001 and travel<=.065001,"Bounded S1 post travel "+corner)
			frame.erase("wheel_travel")
		same(frame,fixture.frame,"rig "+fixture.id+"/"+fixture.mode)
		same(rig.power_peaks(),fixture.peaks,"rig peaks")
		same(sampled,fixture.samples,"rig sampled history")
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
