extends SceneTree

const Race = preload("res://scripts/driving/native_race.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var tempest: Dictionary=catalog.cars.filter(func(car): return car.id=="tempest")[0]
	var park: Dictionary=catalog.tracks.filter(func(track): return track.id=="apex-park")[0]
	var race=Race.create(tempest,park,{"opponents":1,"laps":8,"difficulty":"insane","seed":87,"skip_countdown":true})
	race.player.ghost=true
	race.player.pos+=Vector3(10000.0,0.0,10000.0)
	var driver: NativeVehicle=race.cars[1]
	var cores: Array[float]=[]
	var pressures: Array[float]=[]
	for tick in range(52000):
		race.step(1.0/60.0,{})
		if driver.laps_done>cores.size():
			cores.append(driver.wheel_tyre_core.max())
			pressures.append(driver.wheel_tyre_pressure.max())
		if driver.finished: break
	if cores.size()!=8:
		push_error("Tempest failed to complete the eight-lap Apex Park stint")
		quit(1)
		return
	# Compare the same point on the circuit after the tyres are warm. An
	# undercooled carcass used to exceed 130 C and cost over 14 seconds per lap.
	var settled := cores[7]<100.0 and absf(cores[7]-cores[5])<3.0
	var pressure_settled := pressures[7]<33.0 and absf(pressures[7]-pressures[5])<0.4
	var pace_held := driver.lap_times[7]<1.10*driver.lap_times[1]
	var worn: bool=driver.tyre_wear[0]>0.01 and driver.tyre_wear[1]>0.0
	var passed := settled and pressure_settled and pace_held and worn
	print("TEMPEST EIGHT-LAP STINT ", "PASS" if passed else "FAIL",
		", core C=",cores,", psi=",pressures,", lap ms=",driver.lap_times,", wear=",driver.tyre_wear)
	quit(0 if passed else 1)
