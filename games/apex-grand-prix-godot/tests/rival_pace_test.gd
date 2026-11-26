extends SceneTree

const Race = preload("res://scripts/driving/native_race.gd")
const TIERS := ["easy","normal","hard","insane"]
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var factory: Dictionary = catalog.cars[0]
	for track in catalog.tracks:
		if track.get("mode","circuit") == "drag": continue
		var previous := INF
		for tier in TIERS:
			var race = Race.create(factory,track,{"opponents":1,"laps":2,"difficulty":tier,"seed":87,"skip_countdown":true})
			# Isolate driver skill from traffic, with the same factory setup and physics on each run.
			race.player.ghost = true
			race.player.pos += Vector3(10000,0,10000)
			var rival = race.cars[1]
			var handbrake_frames := 0
			for tick in range(16500):
				race.step(Race.FIXED_STEP,Race.PARKED)
				if rival.handbrake: handbrake_frames += 1
				if rival.finished: break
			var lap: float = rival.best_lap / 1000.0
			check(rival.finished and lap > 0,"%s/%s failed to finish" % [track.id,tier])
			check(lap < previous - 0.75,"%s/%s tier pace overlaps the preceding tier" % [track.id,tier])
			check(handbrake_frames == 0,"%s/%s pulled the handbrake during a circuit race" % [track.id,tier])
			print("RIVAL_PACE ",track.id," ",tier," ",snappedf(lap,.01))
			previous = lap
	var circuit: Dictionary = catalog.tracks.filter(func(t):return t.id == "apex-park")[0]
	var field = Race.create(factory,circuit,{"opponents":7,"laps":2,"difficulty":"insane","seed":87,"skip_countdown":true,"opponent_specs":catalog.cars})
	var rivals: Array = field.cars.slice(1)
	# A player standing on the live grid must not trap the field on the following lap.
	for tick in range(15000):
		field.step(Race.FIXED_STEP,Race.PARKED)
		if rivals.all(func(car):return car.finished): break
	check(rivals.all(func(car):return car.finished),"Mixed expert grid did not clear the parked player")
	print("RIVAL_PACE_FIELD ",rivals.map(func(car):return snappedf(car.finish_time/1000.0,.01))," failures=",failures)
	var tempest: Dictionary = catalog.cars.filter(func(c):return c.id=="tempest")[0]
	var pinnacle: Dictionary = catalog.cars.filter(func(c):return c.id=="pinnacle")[0]
	var limits := {"apex-park":68.5,"port-aurora":69.0,"sierra-alta":73.5}
	for track in catalog.tracks:
		if limits.has(track.id): check_tempest_pace(tempest,track,limits[track.id])
		if track.id=="port-aurora": check_rolling_pass(tempest,pinnacle,track)
	quit(failures)

func check_tempest_pace(spec: Dictionary, track: Dictionary, limit_seconds: float) -> void:
	var race = Race.create(spec,track,{"opponents":1,"laps":2,"difficulty":"insane","seed":87,"skip_countdown":true})
	race.player.ghost = true
	race.player.pos += Vector3(10000,0,10000)
	var rival = race.cars[1]
	for tick in 12000:
		race.step(Race.FIXED_STEP,Race.PARKED)
		if rival.finished: break
	var lap: float = rival.best_lap / 1000.0
	check(rival.finished and lap > 0 and lap < limit_seconds,"%s expert missed the reference pace (%.3f s)" % [track.id,lap])
	print("TEMPEST_EXPERT ",track.id," ",snappedf(lap,.001))

func check_rolling_pass(tempest: Dictionary,pinnacle: Dictionary,port: Dictionary) -> void:
	var race = Race.create(tempest,port,{"opponents":1,"opponent_specs":[pinnacle],"difficulty":"insane","skip_countdown":true})
	var expert = race.cars[1]
	# Same entry speed and gear. The human-input Tempest holds full throttle;
	# the Pinnacle driver must choose a lane and pass before the braking zone.
	for car in race.cars:
		var frame: Dictionary = race.track.at(245.0 if car.is_player else 236.0)
		car.place_at(frame.x,frame.z,race.track.tangent_to_yaw(frame.tx,frame.tz))
		car.vx = car.forward.x*34.0
		car.vz = car.forward.z*34.0
		car.gear_sel = 3
	for tick in 1200:
		race.step(Race.FIXED_STEP,{"throttle":1.0})
		if maxf(expert.surface.s,race.player.surface.s)>=740.0: break
	var lead: float = expert.surface.s-race.player.surface.s
	check(expert.surface.s>=740.0 and lead>4.5,"Pinnacle failed to clear the Tempest on the Port straight")
	check(race.session_stats.collisions==0,"Rolling pass caused contact")
	print("ROLLING_PASS lead_m=",snappedf(lead,.1)," contacts=",race.session_stats.collisions)
