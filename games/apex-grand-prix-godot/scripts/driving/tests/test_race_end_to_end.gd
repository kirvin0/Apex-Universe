extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var Race=load("res://scripts/driving/native_race.gd")
	var Driver=load("res://scripts/driving/native_ai.gd")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":2,"laps":1,"skip_countdown":true,"difficulty":"hard","seed":9})
	var pilot=Driver.new(race.player,race.track,{"tier":"hard","seed":10})
	var ticks := 0
	var invalid := false
	while race.state!="finished" and ticks<12000:
		var input: Dictionary=pilot.update(1.0/60.0,race.cars,{"state":race.state,"lights_out":race.lights_out,"clock":race.clock})
		race.step(1.0/60.0,input)
		for car in race.cars:
			if not car.is_finite_state(): invalid=true
		ticks+=1
	var ok: bool=race.player.finished and race.player.laps_done==1 and race.player.best_lap>0.0 and race.state=="finished" and not invalid
	print("END-TO-END CIRCUIT: %s, ticks %d, race %.3f s, completed laps %d, best %.3f ms, position %d"%["PASS" if ok else "FAIL",ticks,race.race_clock,race.player.laps_done,race.player.best_lap,race.player.position])
	if not ok: push_error("Actual APEX Park race must cross start, every gate, and finish through driven vehicle physics")
	quit(0 if ok else 1)
