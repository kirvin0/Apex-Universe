class_name NativeBench
extends RefCounted

const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const MODES = [
	{"id":"pull","name":"Проверка мощности","duration":18,"section":"engine"},
	{"id":"endurance","name":"Проверка охлаждения","duration":180,"section":"engine"},
	{"id":"gearing","name":"Разгон и торможение","duration":120,"section":"gearing"},
	{"id":"suspension","name":"Проверка на неровностях","duration":150,"section":"suspension"},
	{"id":"vehicle","name":"Машина на роликах","duration":18,"section":"vehicle"}]
const LIVE_VALUES = {"ecu":{"min":0.75,"max":1.0,"step":0.01},"fanDuty":{"min":30.0,"max":100.0,"step":1},"coolingDuct":{"min":25.0,"max":100.0,"step":1}}
const TICK = 1.0 / 60.0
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

func _init(car: Dictionary, configuration: Dictionary = {}, options: Dictionary = {}) -> void:
	setup = (car.setup if configuration.is_empty() else configuration).duplicate(true)
	spec = car.duplicate(true) if car.has("stockPhys") else Tuning.tuned_car(car,setup.installed)
	model = Tuning.drivetrain(spec, setup)
	mode = str(options.get("mode","pull"))
	var definition = mode_definition(mode)
	mode = definition.id
	duration = definition.duration
	ambient = clampf(Tuning.number(options.get("ambient"),25),15,40)
	reset()

static func mode_definition(id: String) -> Dictionary:
	for definition in MODES:
		if definition.id == id: return definition
	return MODES[0]

func reset() -> Dictionary:
	elapsed = 0
	ticks = 0
	control_changes.clear()
	thermal = Thermal.create(ambient)
	samples.clear()
	record_sample(0)
	return frame()

func frame() -> Dictionary:
	var output = {"elapsed":elapsed,"duration":duration,"finished":elapsed >= duration,"liveAdjusted":not control_changes.is_empty(),"thermal":thermal.duplicate(true)}
	output.merge(sample_model(model,mode,elapsed,ambient,thermal.powerFactor),true)
	return output

func power_peaks() -> Dictionary:
	var peaks = {"powerKw":0.0,"wheelPowerKw":0.0,"torqueNm":0.0}
	for sample in samples:
		for key in ["powerKw","wheelPowerKw","torqueNm"]: peaks[key] = maxf(peaks[key],Tuning.number(sample.get(key)))
	peaks.powerHp = peaks.powerKw / Tuning.KW_PER_METRIC_HP
	peaks.wheelPowerHp = peaks.wheelPowerKw / Tuning.KW_PER_METRIC_HP
	return peaks

func set_live_values(values: Dictionary, options: Dictionary = {}) -> bool:
	var changes = {}
	for key in values:
		if not LIVE_VALUES.has(key): return false
		var value = values[key]
		if not (value is int or value is float) or not is_finite(value) or value < LIVE_VALUES[key].min or value > LIVE_VALUES[key].max: return false
		if setup.values[key] != value: changes[key] = value
	if changes.is_empty(): return true
	var next = setup.duplicate(true)
	next.values.merge(changes,true)
	var callback = options.get("acceptSetup")
	if callback is Callable and callback.is_valid() and callback.call(next.duplicate(true)) == false: return false
	setup = next
	model = Tuning.drivetrain(spec,setup)
	control_changes.append({"t":elapsed,"values":changes})
	if control_changes.size() > 100: control_changes.pop_front()
	record_sample(elapsed)
	samples[-1].controlChange = true
	return true

func record_sample(time: float) -> void:
	var point = sample_model(model,mode,time,ambient,thermal.powerFactor)
	var sample = {"t":time}
	sample.merge(thermal,true)
	for key in ["rpm","gear","powerKw","powerHp","wheelPowerKw","wheelPowerHp","torqueNm","suspensionPhase","shifting"]: sample[key] = point[key]
	sample.merge(point.input,true)
	samples.append(sample)
	if samples.size() > 360: samples.pop_front()

func step(dt: float) -> Dictionary:
	if not is_finite(dt) or dt <= 0 or elapsed >= duration: return frame()
	elapsed = minf(duration,elapsed + dt)
	if duration - elapsed < 0.00000001: elapsed = duration
	var target = floori((elapsed + 0.00000001) / TICK)
	while ticks < target:
		var point = sample_model(model,mode,(ticks + 0.5)*TICK,ambient)
		Thermal.step(thermal,spec,model.effects,point.input,TICK)
		ticks += 1
		if ticks % 60 == 0: record_sample(ticks*TICK)
	return frame()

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
	var rpm = maxf(motor.idle,motor.redline*fraction)
	if definition.id == "vehicle": speed_kmh = Tuning.speed_at(motor,rpm,gear)*3.6
	var torque_nm = Tuning.torque_at(motor,rpm)*throttle*power_factor
	var power_kw = torque_nm*rpm*PI/30000
	var wheel_power = power_kw*motor.efficiency
	var input = {"rpmFraction":rpm/motor.redline,"throttle":throttle,"speedKmh":speed_kmh,"brake":brake,"slip":slip,"roadLoad":road_load,"ambient":air_temperature}
	var out = {"input":input,"rpm":rpm,"gear":gear,"shifting":shifting,"powerKw":power_kw,"powerHp":power_kw/Tuning.KW_PER_METRIC_HP,"wheelPowerKw":wheel_power,"wheelPowerHp":wheel_power/Tuning.KW_PER_METRIC_HP,"torqueNm":torque_nm,"suspensionPhase":suspension_phase}
	out.merge(input,true)
	return out
