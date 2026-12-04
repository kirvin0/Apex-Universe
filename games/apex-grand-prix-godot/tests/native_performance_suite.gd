extends SceneTree
## Fixed input simulation benchmark; no renderer, user files or RNG outside the seed.
const Race = preload("res://scripts/driving/native_race.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const STEP := 1.0 / 60.0
const TICKS := 1200

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c): return c.id == "aurora")[0]
	var result := {}
	for record: Dictionary in catalog.tracks:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % record.id))
		var race = Race.create(spec, data, {"opponents":7,"seed":1867,"laps":30,"skip_countdown":true})
		var driver = Driver.new(race.player,race.track,{"tier":"hard","jitter":0.0,"seed":1867})
		var snapshot := HashingContext.new()
		snapshot.start(HashingContext.HASH_SHA256)
		var timings := PackedInt64Array()
		for tick in TICKS:
			var start := Time.get_ticks_usec()
			var action: Dictionary = driver.update(STEP,race.cars,{"state":race.state,"lights_out":race.lights_out,"clock":race.clock})
			if record.mode == "drag":
				action = {"throttle":1.0,"steer":0.0,"brake":0.0}
			race.step(STEP,action)
			if tick >= 80:
				timings.append(Time.get_ticks_usec() - start)
			if tick % 20 == 19:
				snapshot.update(var_to_bytes(race.snapshot()))
		timings.sort()
		result[record.id] = {"ticks":TICKS,"cars":race.cars.size(),"median_us":timings[timings.size()/2],"p95_us":timings[ceili(timings.size()*.95)-1],"p99_us":timings[ceili(timings.size()*.99)-1],"state_sha256":snapshot.finish().hex_encode()}
	print("NATIVE PERF: ",JSON.stringify(result))
	quit()
