class_name NativeBench
extends RefCounted

const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const Roller = preload("res://scripts/engineering/manual_roller.gd")
const MANUAL_PROGRAMS := ["pull","gearing","brakes","vehicle"]
var manual := false
var rig: Roller
const Wear = preload("res://scripts/engineering/part_wear.gd")
var service: Wear
var garage_bank: Dictionary
var preview_service := false
var sample_number := 0
const MODES = [
	{"id":"pull","name":"Проверка мощности","duration":18,"section":"engine"},
	{"id":"endurance","name":"Проверка охлаждения","duration":180,"section":"engine"},
	{"id":"gearing","name":"Разгон и торможение","duration":120,"section":"gearing"},
	{"id":"suspension","name":"Проверка на неровностях","duration":150,"section":"suspension"},
	{"id":"vehicle","name":"Машина на роликах","duration":18,"section":"vehicle"},
	{"id":"brakes","name":"Циклы торможения","duration":72,"section":"brakes"},
	{"id":"chassis","name":"Проверка прижимной силы","duration":48,"section":"chassis"}]
const LIVE_VALUES = {"ecu":{"min":0.75,"max":1.0,"step":0.01},"fanDuty":{"min":30.0,"max":100.0,"step":1},"coolingDuct":{"min":25.0,"max":100.0,"step":1}}
const TICK = 1.0 / 60.0
const GRAVITY = 9.81
const AXLES = ["F","R"]
var spec: Dictionary
var setup: Dictionary
var model: Dictionary
var mode: String
var duration: float
var ambient: float
var elapsed: float = 0.0
var ticks: int = 0
var thermal: Dictionary = {}
var samples: Array = []
var control_changes: Array = []
var contact := Vector2.ONE
# Only the S1 fixture has a calibrated four-post profile. Each set of four
# values is ordered FL, FR, RL, RR. Positions are relative to static sag.
var sprung := Vector4.ZERO
var unsprung := Vector4.ZERO
var sprung_speed := Vector4.ZERO
var unsprung_speed := Vector4.ZERO
var travel := Vector4.ZERO

func _init(car: Dictionary, configuration: Dictionary = {}, options: Dictionary = {}) -> void:
	setup = (car.setup if configuration.is_empty() else configuration).duplicate(true)
	spec = car.duplicate(true) if car.has("stockPhys") else Tuning.tuned_car(car,setup.installed)
	model = Tuning.drivetrain(spec, setup)
	mode = str(options.get("mode","pull"))
	var definition = mode_definition(mode)
	mode = definition.id
	manual = options.get("manual",false) and mode in MANUAL_PROGRAMS
	preview_service = options.has("service") and Wear.supports(spec.id)
	garage_bank = options.get("service",{})
	duration = definition.duration
	ambient = clampf(Tuning.number(options.get("ambient"),25),15,40)
	reset()

static func mode_definition(id: String) -> Dictionary:
	for definition in MODES:
		if definition.id == id: return definition
	return MODES[0]

func reset() -> Dictionary:
	if preview_service:
		model = Tuning.drivetrain(spec,setup)
		service = Wear.new(spec.id,setup,garage_bank)
		service.bind(model,setup.values)
	if manual: rig = Roller.new(mode,model,spec)
	sample_number = 0
	elapsed = 0
	ticks = 0
	control_changes.clear()
	thermal = Thermal.create(ambient)
	if service:
		thermal.powerFactor=service.power
		thermal.clutchSlip=0.0
		thermal.engineLoss=1-service.power
	contact = Vector2.ONE
	sprung = Vector4.ZERO
	unsprung = Vector4.ZERO
	sprung_speed = Vector4.ZERO
	unsprung_speed = Vector4.ZERO
	travel = Vector4.ZERO
	samples.clear()
	record_sample(0)
	return frame()

func set_pedals(gas: float, brake: float) -> void:
	if manual:
		rig.pedals = Vector2(clampf(Tuning.number(gas),0,1),clampf(Tuning.number(brake),0,1))

func shift(direction: int) -> bool:
	return manual and rig.shift(direction,model)

func _point(time: float) -> Dictionary:
	return rig.point(model,thermal,ambient) if manual else sample_model(model,mode,time,ambient,thermal.powerFactor)

func frame() -> Dictionary:
	var output = {"elapsed":elapsed,"duration":duration,"finished":not manual and elapsed >= duration,"liveAdjusted":not control_changes.is_empty(),"thermal":thermal.duplicate(true)}
	var point := _point(elapsed)
	output.merge(point,true)
	output.merge(program_metrics(point),true)
	output.fanDuty = float(setup.values.get("fanDuty",70.0))
	if mode == "suspension" and spec.id == "aurora":
		output.wheel_travel = {"fl":travel.x,"fr":travel.y,"rl":travel.z,"rr":travel.w}
	return output

func power_peaks() -> Dictionary:
	var peaks = {"powerKw":0.0,"wheelPowerKw":0.0,"torqueNm":0.0}
	for sample in samples:
		for key in ["powerKw","wheelPowerKw","torqueNm"]: peaks[key] = maxf(peaks[key],Tuning.number(sample.get(key)))
	peaks.powerHp = peaks.powerKw / Tuning.KW_PER_METRIC_HP
	peaks.wheelPowerHp = peaks.wheelPowerKw / Tuning.KW_PER_METRIC_HP
	return peaks

func live_limits(key: String) -> Dictionary:
	if manual and mode in ["brakes","vehicle","gearing"] and key in ["brakeBias","brakeForce"]:
		for parameter in spec.schema:
			if parameter.key==key: return parameter
	if key=="ecu" and preview_service: return {"min":.75,"max":Tuning.max_ecu(spec.id),"step":.01}
	return LIVE_VALUES.get(key,{})

func set_live_values(values: Dictionary, options: Dictionary = {}) -> bool:
	var changes = {}
	for key in values:
		var limits := live_limits(key)
		if limits.is_empty(): return false
		var value = values[key]
		if not (value is int or value is float) or not is_finite(value) or value < limits.min or value > limits.max: return false
		if setup.values[key] != value: changes[key] = value
	if changes.is_empty(): return true
	var next = setup.duplicate(true)
	next.values.merge(changes,true)
	var callback = options.get("acceptSetup")
	if callback is Callable and callback.is_valid() and callback.call(next.duplicate(true)) == false: return false
	setup = next
	model = Tuning.drivetrain(spec,setup)
	if service: service.bind(model,setup.values)
	control_changes.append({"t":elapsed,"values":changes})
	if control_changes.size() > 100: control_changes.pop_front()
	record_sample(elapsed)
	samples[-1].controlChange = true
	return true

func record_sample(time: float) -> void:
	var point = _point(time)
	var sample = {"t":time}
	sample.merge(thermal,true)
	for key in ["rpm","gear","powerKw","powerHp","wheelPowerKw","wheelPowerHp","torqueNm","suspensionPhase","shifting"]: sample[key] = point[key]
	if manual: sample.regenKw = point.regenKw
	sample.merge(point.input,true)
	if point.has("stage"): sample.stage = point.stage
	sample.merge(program_metrics(point),true)
	samples.append(sample)
	sample_number += 1
	if samples.size() > (201 if manual else 360): samples.pop_front()

func step(dt: float) -> Dictionary:
	if not is_finite(dt) or dt <= 0 or (not manual and elapsed >= duration): return frame()
	elapsed = elapsed+dt if manual else minf(duration,elapsed + dt)
	if not manual and duration - elapsed < 0.00000001: elapsed = duration
	var target = floori((elapsed + 0.00000001) / TICK)
	while ticks < target:
		if manual: rig.advance(TICK,model,spec,setup.values,thermal)
		var point = rig.point(model,thermal,ambient) if manual else sample_model(model,mode,(ticks + 0.5)*TICK,ambient)
		if manual and point.brake>0.0:
			# Effective pressure determines heat. Pedal travel remains independent
			# for the calipers, on-screen pedals and sound.
			point.input.brake *= setup.values.brakeForce*.01*thermal.brakeFactor
		var pedal: float = point.brake
		if service: point.input.slip += service.slip
		Thermal.step(thermal,spec,model.effects,point.input,TICK)
		if service:
			point.input.brake = pedal
			service.step(TICK,thermal,model.effects,point.input,point.gear,0,mode)
			thermal["clutchSlip"] = service.slip
			thermal["engineLoss"] = 1-service.power
			thermal["brakeLoss"] = 1-lerpf(service.rear_brake,service.front_brake,setup.values.brakeBias*.01)
		if manual and mode=="pull":
			# Stand-alone motor has no clutch or gearbox attached.
			thermal.gearbox=ambient
			thermal.clutch=ambient
		if mode == "suspension":
			step_suspension_contact(point.roadLoad)
			if spec.id == "aurora": _step_posts(point.speedKmh / 3.6)
		ticks += 1
		if ticks % (6 if manual else 60) == 0: record_sample(ticks*TICK)
	return frame()

# A pair of different roller profiles. The rear tyres meet the same feature
# one wheelbase later. Smooth the start of the programme from static sag.
static func _post_height(seconds: float, right: bool) -> float:
	if seconds <= 0.0: return 0.0
	var a := TAU * seconds
	var main := 0.032 * sin(a * 1.6 + (1.3 if right else 0.0))
	var ripple := 0.009 * sin(a * (3.4 if right else 2.7))
	var kerb := 0.021 * pow(maxf(0.0,cos(a * 0.71 - (2.1 if right else 1.2))), 8.0)
	return (main + ripple + kerb) * smoothstep(0.0,0.12,seconds)

func _step_posts(speed: float) -> void:
	# Two masses per corner, tyre stiffness in N/m, damper coefficients in
	# N·s/m. The test is integrated at 240 Hz independently of rendering.
	const H := TICK / 4.0
	var delay := float(spec.phys.wb) / maxf(0.1,speed)
	var support := float(model.effects.damperSupport) * float(thermal.damperFactor)
	var values: Dictionary = setup.values
	for substep in 4:
		var t := ticks * TICK + (substep + 1) * H
		var previous := unsprung - sprung
		for i in 4:
			var axle: String = "F" if i < 2 else "R"
			var road := _post_height(t if i < 2 else t - delay, i % 2 == 1)
			var wheel_mass := 38.0 if i < 2 else 41.0
			var body_mass := maxf(100.0,float(model.mass) * (0.27 if i < 2 else 0.23) - wheel_mass)
			var rate := float(values["spring" + axle]) * 1000.0
			var compression := unsprung_speed[i] - sprung_speed[i]
			var damping := float(values[("bump" if compression >= 0 else "rebound") + axle]) * 570.0 * support
			var anti_roll := float(values["arb" + axle]) * 360.0 * (previous[i] - previous[i ^ 1])
			var jounce := clampf(float(values["ride" + axle]) * 0.00065,0.035,0.065)
			var stop := previous[i] - clampf(previous[i], -0.055, jounce)
			var force := rate * previous[i] + damping * compression + anti_roll + 425000.0 * stop
			var tyre_rate := 195000.0 * float(values["pressure" + axle]) / 28.0
			var tyre_force := maxf(-(body_mass + wheel_mass) * GRAVITY, tyre_rate * (road - unsprung[i]))
			unsprung_speed[i] += (tyre_force - force) * H / wheel_mass
			sprung_speed[i] += force * H / body_mass
			unsprung[i] += unsprung_speed[i] * H
			sprung[i] += sprung_speed[i] * H
			travel[i] = clampf(unsprung[i] - sprung[i], -0.055, jounce)

func step_suspension_contact(road_load: float) -> void:
	# Recover the rig's vertical excitation from the game's thermal road-load mapping
	# for a straight road. Apply the same contact and rebound response used in driving.
	var road_rate := (road_load - 0.04) / 0.02
	var support: float = model.effects.damperSupport * thermal.damperFactor
	var values: Dictionary = setup.values
	for index in AXLES.size():
		var axle: String = AXLES[index]
		var bump: float = values.get("bump"+axle,4.0)
		var spring: float = values.get("spring"+axle,70.0)
		var ride: float = values.get("ride"+axle,100.0)
		var rebound: float = values.get("rebound"+axle,6.0)
		var target := clampf(1.0 - road_rate * 0.006 * (bump / 4.0) * (spring / 70.0) * (100.0 / ride) / support, 0.65, 1.0)
		contact[index] = lerpf(contact[index],target,1.0 - exp(-TICK * (12.0 / (rebound / 6.0))))

func program_metrics(point: Dictionary) -> Dictionary:
	var values: Dictionary = setup.values
	match mode:
		"suspension":
			return {"contactF":contact.x,"contactR":contact.y}
		"brakes":
			# Axle demand from the driving model on clean pavement before tyre limits.
			# Roller speed follows its own programmed profile.
			var demand: float = point.brake * spec.phys.brake * values.get("brakeForce",100.0) / 100.0 * thermal.brakeFactor
			if manual and point.speedKmh<=0.0: demand=0.0
			var force: float = model.mass * demand
			var front: float = force * values.get("brakeBias",60.0) / 100.0
			return {"brakeDemandMS2":demand,"brakeForceN":force,"brakeForceFrontN":front,"brakeForceRearN":force-front,"brakeBias":values.get("brakeBias",60.0)}
		"chassis":
			# Driving-model aero load at a fixed setup wing angle and the prescribed air speed.
			var air_speed: float = point.speedKmh / 3.6
			var wing: float = values.get("wing",10.0)
			var force: float = model.mass * GRAVITY * spec.phys.down * air_speed * air_speed * (1.0 + (wing - 10.0) * 0.035)
			var front: float = force * values.get("aeroBalance",45.0) / 100.0
			return {"downforceN":force,"downforceFrontN":front,"downforceRearN":force-front}
	return {}

static func sample_model(motor: Dictionary, id: String, seconds: float, air_temperature: float = 25, power_factor: float = 1) -> Dictionary:
	var definition = mode_definition(id)
	var time = clampf(seconds if is_finite(seconds) else 0,0,definition.duration)
	var gear = mini(3,motor.gears)
	var fraction = 0.2 + 0.78*time/definition.duration
	var throttle = 1.0
	var brake = 0.0
	var slip = 0.0
	var road_load = 0.05
	var speed_kmh = 0.0
	var suspension_phase = 0.0
	var shifting = false
	var stage := ""
	if definition.id == "endurance":
		fraction = 0.88 + 0.035*sin(time*PI/12)
	elif definition.id == "gearing":
		var segment = 3.4
		var count = maxi(1,motor.gears*2)
		var slot = floori(time/segment)%count
		var phase = fmod(time,segment)/segment
		var descending = slot >= motor.gears
		gear = count-slot if descending else slot+1
		var previous = maxi(1,gear-1)
		var start = 0.28 if gear == 1 else minf(0.82,0.94*motor.ratios[gear-1]/motor.ratios[previous-1])
		fraction = 0.85-0.35*phase if descending else start+(0.94-start)*phase
		shifting = motor.gears > 1 and phase*segment < motor.effects.get("shiftTime",0.12)
		throttle = 0.12 if descending or shifting else 1.0
		brake = 0.55 if descending else 0.0
		slip = 0.7 if shifting else 0.0
		speed_kmh = Tuning.speed_at(motor,motor.redline*fraction,gear)*3.6
	elif definition.id == "suspension":
		suspension_phase = time*TAU*1.6
		var bump = 0.5+0.5*sin(suspension_phase)
		road_load = 0.35+1.65*bump*bump
		fraction = 0.42
		throttle = 0.3
		speed_kmh = 45
	elif definition.id == "brakes":
		# Rollers spin the wheels up, slow under commanded braking, then hold cooling speed.
		var phase := 12.0 if time == definition.duration else fmod(time,12.0)
		gear = 0
		fraction = 0.0
		throttle = 0.0
		road_load = 0.0
		if phase < 4.0:
			stage = "ready"
			speed_kmh = lerpf(60.0,160.0,phase / 4.0)
		elif phase < 8.0:
			stage = "braking"
			brake = 0.85
			speed_kmh = lerpf(160.0,60.0,(phase - 4.0) / 4.0)
		else:
			stage = "cooling"
			speed_kmh = 60.0
	elif definition.id == "chassis":
		# A fixed-wing sweep isolates aero response from the powertrain and road inputs.
		var phase := 24.0 if time == definition.duration else fmod(time,24.0)
		gear = 0
		fraction = 0.0
		throttle = 0.0
		road_load = 0.0
		if phase < 9.0:
			stage = "accelerating"
			speed_kmh = lerpf(65.0,180.0,phase / 9.0)
		elif phase < 15.0:
			stage = "holding"
			speed_kmh = 180.0
		else:
			stage = "coasting"
			speed_kmh = lerpf(180.0,65.0,(phase - 15.0) / 9.0)
	var rpm = maxf(motor.idle,motor.redline*fraction)
	if definition.id == "vehicle": speed_kmh = Tuning.speed_at(motor,rpm,gear)*3.6
	var torque_nm = Tuning.torque_at(motor,rpm)*throttle*power_factor
	var power_kw = torque_nm*rpm*PI/30000
	var wheel_power = power_kw*motor.efficiency
	var input = {"rpmFraction":rpm/motor.redline,"throttle":throttle,"speedKmh":speed_kmh,"brake":brake,"slip":slip,"roadLoad":road_load,"ambient":air_temperature}
	var out = {"input":input,"rpm":rpm,"gear":gear,"shifting":shifting,"powerKw":power_kw,"powerHp":power_kw/Tuning.KW_PER_METRIC_HP,"wheelPowerKw":wheel_power,"wheelPowerHp":wheel_power/Tuning.KW_PER_METRIC_HP,"torqueNm":torque_nm,"suspensionPhase":suspension_phase}
	out.merge(input,true)
	if not stage.is_empty(): out.stage = stage
	return out
