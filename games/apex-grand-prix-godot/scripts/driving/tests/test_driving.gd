extends SceneTree

# Run: godot --headless --path games/apex-grand-prix-godot --script res://scripts/driving/tests/test_driving.gd
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/driving/native_race.gd"):
		push_error("Native driving simulation is missing")
		quit(1)
		return
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func fixture_spec() -> Dictionary:
	return {"id":"aurora", "name":"Aurora S1", "body":{"L":4.115,"W":1.79,"wheelR":0.33,"track":1.545},
		"phys":{"top":178.0/3.6,"base":11.2,"grip":6.4,"down":0.00006,"brake":12.5,"steer":49.0,"wb":2.5,"mass":1.0,"drift":0.55,"offroad":0.55}}

func fixture_track(radius_value: float = 10000.0) -> Dictionary:
	var data := {"id":"test","ds":TAU*radius_value/1024.0,"halfWidth":8.0,"apron":1000.0,"gates":10,"px":[],"py":[],"pz":[],"tx":[],"tz":[],"rx":[],"rz":[],"curv":[],"radius":[],"lineOffset":[],"lineCurv":[],"speedLimit":[]}
	for i in range(1024):
		var a := TAU*i/1024.0
		for key in ["px","py","pz","tx","tz","rx","rz","curv","radius","lineOffset","lineCurv","speedLimit"]:
			var value: float = 0.0
			match key:
				"px": value = radius_value*cos(a)
				"pz": value = radius_value*sin(a)
				"tx": value = -sin(a)
				"tz": value = cos(a)
				"rx": value = -cos(a)
				"rz": value = -sin(a)
				"curv", "lineCurv": value = 1.0/radius_value
				"radius": value = radius_value
				"speedLimit": value = 72.0
			data[key].append(value)
	return data

func run() -> void:
	var Race = load("res://scripts/driving/native_race.gd")
	var Track = load("res://scripts/driving/native_track.gd")
	var Vehicle = load("res://scripts/driving/native_vehicle.gd")
	if not Race.can_instantiate() or not Track.can_instantiate() or not Vehicle.can_instantiate():
		quit(1)
		return
	var raw := fixture_track()
	var track = Track.new(raw)
	var frame: Dictionary = track.at(20.25)
	var projection: Dictionary = track.project(frame.x+frame.rx*2.0,frame.z+frame.rz*2.0)
	check(absf(projection.s-20.25)<0.1,"Projection preserves sub-sample arc position")
	check(absf(projection.lateral-2.0)<0.1,"Projection preserves signed right-hand offset")
	check(track.idx(-track.ds)==track.n-1,"Negative arc length wraps")
	var car = Vehicle.new(fixture_spec(),track)
	car.place_at(10000.0,0.0,0.0)
	for i in range(360): car.step(1.0/60.0,{"throttle":1.0})
	check(car.speed>15.0,"Throttle accelerates through physical contact patches")
	check(car.pos.z>30.0,"Yaw zero moves toward positive Z")
	var accelerated: float = car.speed
	for i in range(480): car.step(1.0/60.0,{"brake":1.0})
	check(car.speed<0.8 and car.forward_speed>=-0.01,"Braking stops without rolling backwards")
	for i in range(120): car.step(1.0/60.0,{"reverse":true})
	check(car.forward_speed < -0.5,"Reverse engages at standstill")
	check(car.gear>=1 and car.gear<=car.powertrain.gears,"Gear stays within actual gearbox")
	car.place_at(10000.0,0.0,0.0)
	for i in range(1200): car.step(1.0/60.0,{"throttle":1.0,"steer":0.35,"handbrake":i%180<25})
	check(car.is_finite_state(),"Sustained combined-slip manoeuvres remain finite")
	check(car.thermal.coolant>25.0 and car.tyre_temp[0]>=25.0,"Thermal reservoirs and tyre temperatures evolve")
	check(car.tyre_wear[1]>0.0,"Loaded tyres accumulate wear")
	car.step(NAN,{"throttle":1.0})
	check(car.is_finite_state(),"Invalid dt cannot poison physics")
	var settings := {"skip_countdown":true,"mode":"practice","opponents":0,"seed":42}
	var a = Race.create(fixture_spec(),raw,settings)
	var b = Race.create(fixture_spec(),raw,settings)
	for i in range(240): a.step(1.0/60.0,{"throttle":1.0})
	for i in range(120): b.step(1.0/30.0,{"throttle":1.0})
	check(a.player.pos.distance_to(b.player.pos)<0.00001,"Fixed step is independent of render cadence")
	check(absf(a.race_clock-4.0)<0.00001,"Race clock uses fixed simulation time")
	a.pause()
	var old_pos: Vector3 = a.player.pos
	a.step(0.1,{"throttle":1.0})
	check(a.player.pos==old_pos,"Pause freezes the vehicle")
	a.resume()
	a.respawn()
	check(a.player.lap_invalid,"Respawn invalidates current practice lap")
	# Gate sequence prevents finish-line rocking from awarding a lap.
	a.player.started=true
	a.player.last_s=track.length-1.0
	a.player.surface.s=1.0
	a.player.gate_count=0
	a.update_timing()
	check(a.player.laps_done==0,"Finish crossing cannot bypass mandatory gates")
	a.player.last_s=track.length-1.0
	a.player.surface.s=1.0
	a.player.gate_count=track.gates-1
	a.update_timing()
	check(a.player.laps_done==1,"Full gate sequence awards a completed lap")
	check(a.state=="racing","Practice continues after a completed lap")
	var drag = Race.create(fixture_spec(),raw,{"mode":"drag","opponents":0,"seed":8,"dragDistanceM":30.0})
	drag.step(1.0/60.0,{"throttle":1.0})
	check(drag.player.false_start,"Throttle during drag countdown marks a false start")
	drag.begin_racing()
	for i in range(1200):
		drag.step(1.0/60.0,{"throttle":1.0})
		if drag.state=="finished": break
	check(drag.player.finished,"Drag race reaches the measured distance")
	check(drag.player.drag_penalty_ms==1000,"False start adds exactly one second")
	check(drag.player.finish_time==drag.player.drag_raw_time_ms+1000,"Drag result includes penalty")
	check(drag.player.drag_trap_speed_kmh>0.0,"Trap speed comes from actual vehicle speed")
	var qualifying = Race.create(fixture_spec(),raw,{"sessionKind":"qualifying","sessionAttempts":1,"opponents":1,"skip_countdown":true})
	qualifying.player.started=true
	qualifying.player.last_s=track.length-1.0
	qualifying.player.surface.s=1.0
	qualifying.player.gate_count=0
	qualifying.player.lap_invalid=true
	qualifying.update_timing()
	check(qualifying.player.finished and qualifying.player.laps_done==1 and qualifying.player.best_lap==0.0,"A lap that misses checkpoints still counts as an invalid qualifying attempt")
	check(qualifying.player.lap_times.size()==1,"An invalid qualifying attempt is visible in the timing record")
	check(qualifying.state=="finished" and not qualifying.cars[1].finished,"Local qualifying ends on the last player attempt even with an unfinished rival")
	var timed_quali = Race.create(fixture_spec(),raw,{"session_kind":"qualifying","sessionAttempts":1,"opponents":0,"skip_countdown":true})
	timed_quali.race_clock=95.0
	timed_quali.player.started=true
	timed_quali.player.last_s=track.length-1.0
	timed_quali.player.surface.s=1.0
	timed_quali.player.gate_count=track.gates-1
	timed_quali.update_timing()
	var quali_row: Dictionary=timed_quali.results()[0]
	check(quali_row.get("valid_best",0.0)==95000.0 and quali_row.get("validBest",0.0)==95000.0,"Actual qualifying result exposes the clean lap in both domain key formats")
	check(timed_quali.state=="finished","Snake-case engineering settings honor attempt completion")
	var untimed_qualifying = Race.create(fixture_spec(),raw,{"sessionKind":"qualifying","sessionAttempts":3,"sessionSeconds":1,"opponents":1,"skip_countdown":true})
	untimed_qualifying.race_clock=1.0
	untimed_qualifying.step(1.0/60.0,{})
	check(untimed_qualifying.state=="racing" and not untimed_qualifying.player.finished,"The qualifying clock does not stop the player before the required attempts")
	var grid_race = Race.create(fixture_spec(),raw,{"opponents":2,"qualifying_grid":[101,1,100]})
	var leader_frame: Dictionary=grid_race.track.at(grid_race.track.length-36.0)
	check(grid_race.car_by_nid(101).pos.distance_to(Vector3(leader_frame.x+leader_frame.rx*(-3.4),leader_frame.y,leader_frame.z+leader_frame.rz*(-3.4)))<0.01,"Qualifying nids determine actual grid slots")
	var ordered = Race.create(fixture_spec(),raw,{"opponents":2})
	check(ordered.player.progress<ordered.cars[1].progress,"Default start preserves the original player-last rule")
	check(not a.telemetry.is_empty() and a.telemetry[0].has("thermalFrames"),"Telemetry retains actual fixed-step thermal inputs for replay")
	check(accelerated>0.0,"Acceleration fixture exercised")
	print("DRIVING CHECKS: %d, failures: %d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
