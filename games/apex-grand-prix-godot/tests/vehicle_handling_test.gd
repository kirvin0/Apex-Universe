extends SceneTree

const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const DT := Race.FIXED_STEP
var failures := 0

# An unbounded proving ground isolates vehicle forces from walls, kerbs and opponents.
class TestRoad extends RefCounted:
	var n := 4
	var half_width := 10000.0
	var apron := 10010.0
	var grade := 0.0
	func project(_x: float, z: float, _index: int = 0) -> Dictionary:
		return {"index":0, "s":z, "lateral":0.0, "y":z * grade}
	func project_height(_x: float, z: float, _index: int) -> float:
		return z * grade

func car_at(spec: Dictionary, speed_mps: float, selected_gear: int = 3, grade: float = 0.0):
	var road := TestRoad.new()
	road.grade = grade
	var car = Vehicle.new(spec, road)
	car.place_at(0.0, 0.0, 0.0)
	car.manual = true
	car.gear_sel = mini(selected_gear, int(car.powertrain.gears))
	car.vz = speed_mps
	return car

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func coast(spec: Dictionary, gear: int, grade: float = 0.0) -> float:
	var car = car_at(spec, 22.2222, gear, grade)
	for tick in roundi(2.0/DT):
		car.step(DT, {})
	return car.speed_kmh

func stop(spec: Dictionary, steering: float) -> Dictionary:
	var car = car_at(spec, 100.0 / 3.6)
	var distance := 0.0
	var angle_at_speed := 0.0
	var peak_slip := 0.0
	for tick in roundi(10.0/DT):
		var before: Vector3 = car.pos
		car.step(DT, {"brake":1.0, "steer":steering})
		distance += before.distance_to(car.pos)
		if car.speed_kmh > 35.0:
			peak_slip = maxf(peak_slip, absf(car.slip))
		if car.speed_kmh > 70.0:
			angle_at_speed = car.yaw
		if car.speed_kmh < 0.5:
			break
	check(car.speed_kmh < 0.5 and car.forward_speed >= -0.01, "Service brakes must stop the car")
	return {"m":distance, "yaw":angle_at_speed, "slip":peak_slip}

func check_slopes_and_reverse(spec: Dictionary) -> void:
	var parked = car_at(spec, 0.0, 1, -0.06)
	for tick in roundi(2.0/DT):
		parked.step(DT, {"brake":1.0})
	check(parked.pos.z < 0.02 and parked.speed < 0.01, "Service brake must hold a six-percent grade")
	for tick in roundi(2.0/DT):
		parked.step(DT, {})
	check(parked.pos.z > 0.35 and parked.forward_speed > 0.4, "A released car must roll downhill")
	var latched = car_at(spec, 0.0, 1, -0.06)
	latched.is_player=true
	latched.step(DT,{"handbrake":true})
	for tick in roundi(2.0/DT):latched.step(DT,{})
	check(latched.parking and absf(latched.pos.z)<.02 and latched.speed<.01,"Parking brake holds a six-percent grade after release")
	latched.step(DT,{"handbrake":true})
	for tick in roundi(2.0/DT):latched.step(DT,{})
	check(not latched.parking and latched.pos.z>.35,"Release the parking brake on a grade")
	var reversing = car_at(spec, -7.0)
	reversing.step(DT, {"brake":1.0})
	check(reversing.forward_speed < -6.0, "Applying the brake in reverse must preserve momentum")
	for tick in roundi(2.5/DT):
		reversing.step(DT, {"brake":1.0})
	check(reversing.speed < 0.1, "Reverse braking must settle at standstill")

func check_regen(spec: Dictionary) -> void:
	var electric = car_at(spec, 25.0)
	electric.electric.soc = 0.5
	electric.electric.energyJ = electric.electric.capacityJ * 0.5
	var initial: float = electric.electric.energyJ
	for tick in roundi(1.0/DT):
		electric.step(DT, {"brake":0.55})
	var recovered: float = electric.electric.energyJ - initial
	var kinetic_loss: float = 0.5*electric.powertrain.mass*(25.0*25.0-electric.speed*electric.speed)
	check(recovered > 0.0 and recovered < kinetic_loss and electric.electric.regenKw > 0.0, "Regeneration must recover a fraction of removed kinetic energy")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec in catalog.cars:
		var launch = car_at(spec, 0.0, 1)
		launch.manual = false
		var seconds := 0.0
		while launch.speed_kmh < 100.0 and seconds < 30.0:
			launch.step(DT, {"throttle":1.0})
			seconds += DT
		check(seconds < 18.0 and launch.is_finite_state(), "%s must complete the standing start" % spec.id)
		var straight := stop(spec, 0.0)
		var turning := stop(spec, 0.48)
		var low := coast(spec, 3)
		var high := coast(spec, 6)
		var uphill := coast(spec, 3, 0.06)
		var downhill := coast(spec, 3, -0.06)
		check(turning.slip < 0.35 and turning.yaw > 0.02, "%s must remain steerable while braking" % spec.id)
		check(turning.m > straight.m + 0.5, "%s cannot use full straight-line braking and cornering grip together" % spec.id)
		check(downhill > low+2.0 and uphill < low-2.0, "%s coast must respond to gravity in both directions" % spec.id)
		var drifting = car_at(spec, 12.0)
		drifting.vx = 16.0
		drifting.step(DT, {})
		check(absf(drifting.driven_wheel_speed-12.0) < 0.1, "%s driveline must use rolling speed during a slide" % spec.id)
		if launch.powertrain.electric:
			check(launch.electric.soc < 1.0 and launch.electric.driveKw > 0.0, "Electric acceleration must draw energy")
			check_regen(spec)
		else:
			check(high-low > 2.0, "%s engine overrun must depend on its engaged gear" % spec.id)
		print("HANDLING %s 0-100=%.2fs stop=%.2fm turn_stop=%.2fm yaw70=%.3f slip=%.3f coast3=%.2f coast6=%.2f uphill=%.2f downhill=%.2f" % [spec.id, seconds, straight.m, turning.m, turning.yaw, turning.slip, low, high, uphill, downhill])
	check_slopes_and_reverse(catalog.cars[0])
	quit(failures)
