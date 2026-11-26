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
	quit(failures)
