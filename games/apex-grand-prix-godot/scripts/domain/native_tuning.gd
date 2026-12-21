class_name NativeTuning
extends RefCounted

const CATEGORIES = ["induction", "internals", "cooling", "transmission", "clutch", "dampers", "brakeCooling"]
const PARTS = ["engine", "tyres", "brakes", "aero"]
const PARC_ALLOWED = ["brakeBias", "brakeForce", "pressureF", "pressureR", "tc"]
const COMPOUNDS = ["road", "sport", "soft", "hard"]
const KW_PER_METRIC_HP = 0.73549875

static func number(value, fallback: float = 0.0) -> float:
	return float(value) if (value is float or value is int) and is_finite(float(value)) else fallback

static func js_round(value: float) -> int:
	return int(floor(value + 0.5))

static func factory_setup(car: Dictionary) -> Dictionary:
	return car.get("setup", {}).duplicate(true)

static func max_ecu(id: String) -> float:
	return 1.12 if id=="aurora" else 1.08 if id in ["veloce","nord","kerbside","apex-gt"] else 1.04 if id in ["tempest","pinnacle","cinder","stratos"] else 1.0

static func validate_setup(car: Dictionary, raw, owned: Dictionary = {}) -> Dictionary:
	var output = factory_setup(car)
	var errors: Array = []
	var valid = raw is Dictionary and raw.get("version") == 1 and raw.get("carId") == car.get("id")
	if raw != null and not valid:
		errors.append("Этот набор настроек не подходит машине или версии игры")
	var source: Dictionary = raw if valid else {}
	var values: Dictionary = source.get("values", {}) if source.get("values", {}) is Dictionary else {}
	for parameter in car.get("schema", []):
		var key = parameter.key
		var value = values.get(key, parameter.value) if not valid or key in ["coolingDuct", "fanDuty"] else values.get(key)
		var numeric = (value is int or value is float) and is_finite(float(value))
		var limit: float = max_ecu(car.id) if key=="ecu" else parameter.max
		output.values[key] = clampf(float(value), parameter.min, limit) if numeric else parameter.value
		if valid and (not numeric or value < parameter.min or value > limit):
			errors.append("Недопустимо: " + parameter.label)
	var h = hardware(car)
	for index in range(2, int(h.gears) + 1):
		if output.values.get("gear%d" % index, 0) >= output.values.get("gear%d" % (index - 1), INF):
			errors.append("Передаточные числа должны уменьшаться с номером передачи")
	var installed: Dictionary = source.get("installed", {}) if source.get("installed", {}) is Dictionary else {}
	for key in PARTS:
		var unlocked = clampi(int(number(owned.get(key))), 0, 3)
		var value = installed.get(key) if valid else unlocked
		if valid and (not (value is float or value is int) or number(value, -1) != floor(number(value, -1)) or number(value, -1) < 0 or number(value) > unlocked):
			errors.append("Недоступная деталь: " + key)
		output.installed[key] = clampi(int(number(value)), 0, unlocked)
	var components = source.get("components", {})
	if not components is Dictionary:
		components = {}
		errors.append("Некорректные компоненты")
	for key in components:
		if key not in CATEGORIES:
			errors.append("Неизвестный компонент: " + str(key))
	for key in CATEGORIES:
		var value = components.get(key, 0)
		var maximum = clampi(int(number(owned.get("components", {}).get(key))), 0, 2)
		if h.electric and key in ["induction", "clutch"]:
			maximum = 0
		if not (value is float or value is int) or number(value, -1) != floor(number(value, -1)) or number(value, -1) < 0 or number(value) > maximum:
			errors.append("Недоступный компонент: " + key)
		output.components[key] = clampi(int(number(value)), 0, maximum)
	output.compound = source.get("compound", "sport") if source.get("compound", "sport") in COMPOUNDS else "sport"
	if output.compound in ["soft", "hard"] and not output.installed.tyres:
		output.compound = "sport"
		errors.append("Для сликов нужен купленный шинный пакет")
	return {"setup": output, "errors": errors}

static func hardware(car: Dictionary) -> Dictionary:
	var h: Dictionary = car.get("hardware", car.get("powertrain", {})).duplicate(true)
	var physics: Dictionary = car.get("stockPhys", car.phys)
	h.mass = js_round(car.phys.mass * 1180)
	h.finalDrive = h.redline * 0.95 * TAU * h.radius / (60 * physics.top * h.ratios[-1])
	return h

static func tuned_car(car: Dictionary, installed: Dictionary) -> Dictionary:
	var output = car.duplicate(true)
	output.stockPhys = car.get("stockPhys", car.phys).duplicate(true)
	var tables = {"engine": [1.0, 1.05, 1.10, 1.16], "tyres": [1.0, 1.04, 1.08, 1.13], "brakes": [1.0, 1.05, 1.10, 1.16], "aero": [1.0, 1.15, 1.32, 1.52]}
	var physics_keys = {"engine": "base", "tyres": "grip", "brakes": "brake", "aero": "down"}
	var bonuses = {"engine": {"accel": [0, 5, 10, 16], "speed": [0, 1, 2, 3]}, "tyres": {"grip": [0, 4, 8, 13]}, "brakes": {"brake": [0, 5, 10, 16]}, "aero": {"grip": [0, 2, 4, 6]}}
	for key in PARTS:
		var tier = clampi(int(number(installed.get(key))), 0, 3)
		output.phys[physics_keys[key]] *= tables[key][tier]
		for stat in bonuses[key]:
			output.stats[stat] = minf(100, output.stats[stat] + bonuses[key][stat][tier])
	return output

static func component_effects(car: Dictionary, setup: Dictionary) -> Dictionary:
	var c = setup.get("components", {})
	var v = setup.get("values", {})
	var electric = car.get("engineering", {}).get("electric", car.get("id") == "volt")
	var induction = 0 if electric else clampi(int(number(c.get("induction"))), 0, 2)
	var internals = clampi(int(number(c.get("internals"))), 0, 2)
	var cooling = clampi(int(number(c.get("cooling"))), 0, 2)
	var transmission = clampi(int(number(c.get("transmission"))), 0, 2)
	var clutch = 0 if electric else clampi(int(number(c.get("clutch"))), 0, 2)
	var dampers = clampi(int(number(c.get("dampers"))), 0, 2)
	var brakes = clampi(int(number(c.get("brakeCooling"))), 0, 2)
	var duct = clampf(number(v.get("coolingDuct"), 65), 25, 100)
	var fan = clampf(number(v.get("fanDuty"), 70), 30, 100)
	var gain = [1.0, 1.35, 1.75][cooling]
	return {"power": (1 + [0.0, 0.03, 0.07][induction]) * (1 + [0.0, 0.02, 0.05][internals]),
		"efficiency": (1 + 0.01 * transmission + 0.003 * clutch) * (1 - (fan - 70) * 0.00008),
		"mass": 1 - 0.002 * internals - 0.002 * transmission + 0.003 * cooling,
		"drag": 1 + (duct - 65) * 0.00035 + 0.002 * cooling + 0.002 * brakes,
		"cooling": gain * (0.5 + 0.5 * duct / 65), "fanCooling": gain * fan / 70,
		"gearCooling": 1 + 0.18 * transmission + 0.08 * cooling,
		"clutchCooling": [1.0, 1.3, 1.65][clutch], "damperSupport": [1.0, 1.12, 1.25][dampers],
		"damperCooling": [1.0, 1.35, 1.75][dampers], "brakeCooling": [1.0, 1.4, 1.85][brakes],
		"heat": (1 + [0.0, 0.05, 0.12][induction]) * (1 + 0.02 * internals), "shiftTime": 0.12 * (1 - 0.15 * transmission - 0.06 * clutch)}

static func drivetrain(car: Dictionary, setup: Dictionary) -> Dictionary:
	var h = hardware(car)
	var s = factory_setup(car) if setup.is_empty() else setup
	var v = s.values
	var e = component_effects(car, s)
	var efficiency = 0.95 if h.electric else 0.9
	var peak = h.mass * car.phys.base * 0.92 * h.radius / (h.ratios[0] * h.finalDrive * efficiency)
	var model = h.duplicate(true)
	model.mass = h.mass * e.mass
	model.efficiency = efficiency * e.efficiency
	model.peakTorque = peak * e.power
	model.effects = e
	model.ratios = [1.0] if h.electric else h.ratios.duplicate()
	if not h.electric:
		for index in model.ratios.size():
			model.ratios[index] = v.get("gear%d" % (index + 1), model.ratios[index])
	model.final = v.finalDrive
	model.ecu = v.ecu
	model.shiftRpm = v.get("shiftRpm", h.redline)
	var stock = model.duplicate(true)
	stock.mass = h.mass
	stock.efficiency = efficiency
	stock.ratios = h.ratios
	stock.final = h.finalDrive
	stock.ecu = 1
	stock.peakTorque = peak * car.get("stockPhys", car.phys).base / car.phys.base
	var force = 0.0
	var top = car.get("stockPhys", car.phys).top
	for gear in range(1, int(h.gears) + 1):
		force = maxf(force, wheel_force(stock, top, gear))
	var wing = v.get("wing", 10)
	var wing_drag = 1 + (wing - 10) * 0.008 + (wing * wing - 100) * 0.00025
	model.drag = maxf(0.12, (force - h.mass * 9.81 * 0.012) / (top * top)) * wing_drag * e.drag
	model.rolling = model.mass * 9.81 * 0.012 * (1 + maxf(0, 28 - (v.pressureF + v.pressureR) / 2.0) * 0.015 + abs(v.toeF) * 0.1 + abs(v.toeR) * 0.1)
	return model

static func rpm_at(model: Dictionary, speed: float, gear: int) -> float:
	var ratio = model.ratios[gear - 1] if gear >= 1 and gear <= model.ratios.size() else model.ratios[-1]
	return absf(speed) * 60 / (TAU * model.radius) * ratio * model.final

static func speed_at(model: Dictionary, rpm: float, gear: int) -> float:
	return rpm * TAU * model.radius / (60 * model.ratios[gear - 1] * model.final)

static func torque_at(model: Dictionary, rpm: float) -> float:
	if rpm > model.redline * 1.015:
		return 0
	var fraction = clampf(rpm / model.redline, 0, 1)
	var curve = minf(1, 0.42 / maxf(0.1, fraction)) if model.electric else 0.62 + 0.38 * sin(PI * clampf((fraction - 0.08) / 1.23, 0, 1))
	return model.peakTorque * curve * model.ecu

static func wheel_force(model: Dictionary, speed: float, gear: int) -> float:
	return torque_at(model, maxf(model.idle, rpm_at(model, speed, gear))) * model.ratios[gear - 1] * model.final * model.efficiency / model.radius

static func forecast(car: Dictionary, setup: Dictionary) -> Dictionary:
	var model = drivetrain(car, setup)
	var power = 0.0
	for index in range(101):
		var rpm = model.redline * index / 100.0
		power = maxf(power, torque_at(model, rpm) * rpm * PI / 30000)
	var top = 0.0
	for index in range(560):
		var speed = index * 0.25
		var sufficient = false
		for gear in range(1, int(model.gears) + 1):
			if wheel_force(model, speed, gear) > model.drag * speed * speed + model.rolling:
				sufficient = true
		if sufficient:
			top = speed
		elif speed > 1:
			break
	var gears: Array = []
	for index in model.ratios.size():
		gears.append({"gear": index + 1, "max": speed_at(model, model.redline, index + 1) * 3.6, "shift": speed_at(model, model.shiftRpm, index + 1) * 3.6, "drop": model.shiftRpm * model.ratios[index + 1] / model.ratios[index] if index < model.gears - 1 else 0})
	return {"topKmh": top * 3.6, "powerKw": power, "mass": model.mass, "powerWeight": power / model.mass * 1000, "gears": gears, "model": model}

static func preset(car: Dictionary, base: Dictionary, id: String, track_id: String = "apex-park") -> Dictionary:
	var output = base.duplicate(true)
	var v = output.values
	var f = factory_setup(car).values
	match id:
		"balanced": v.merge(f, true)
		"speed":
			v.finalDrive = f.finalDrive * 0.84
			if "wing" in v: v.wing = 3
		"acceleration": v.finalDrive = f.finalDrive * 1.15
		"grip":
			v.camberF = -2.4
			v.camberR = -2.1
			v.tc = 0.9
			if "wing" in v: v.wing = 16
		"stable": v.merge({"brakeBias":65, "toeR":0.18, "coastLock":45, "arbR":18, "tc":1}, true)
		"drift":
			v.merge({"tc":0.15, "powerLock":75, "coastLock":25, "arbR":45, "brakeBias":62}, true)
			if "frontSplit" in v: v.frontSplit = 25
		"track": return preset(car, base, "speed" if track_id == "port-aurora" else "grip" if track_id == "sierra-alta" else "stable", track_id)
	return output

static func classification(car: Dictionary, setup: Dictionary) -> Dictionary:
	return _classification_from_forecast(car, forecast(car, setup))

static func _classification_from_forecast(car: Dictionary, f: Dictionary) -> Dictionary:
	var s = car.stats
	var grip = clampf(s.grip * (1 + 0.15 * (f.model.effects.damperSupport - 1)), 0, 100)
	var score = 0.22 * clampf(s.accel, 0, 100) + 0.20 * clampf(s.speed, 0, 100) + 0.20 * grip + 0.14 * clampf(s.brake, 0, 100) + 0.10 * clampf(f.topKmh / 2.85, 0, 100) + 0.07 * clampf((f.powerWeight - 40) / 2.2, 0, 100) + 0.04 * clampf(car.phys.down / 0.00027 * 100, 0, 100) + 0.03 * clampf((1.25 - f.mass / 1180) / 0.45 * 100, 0, 100)
	var rating = js_round(clampf(score * 10, 0, 1000))
	var class_id = "X"
	for threshold in [[650, "C"], [725, "B"], [805, "A"], [850, "S"], [1000, "X"]]:
		if rating <= threshold[0]:
			class_id = threshold[1]
			break
	return {"rating":rating, "classId":class_id, "label":"Class " + class_id}

static func event_rule(event: Dictionary, regulations: Dictionary) -> Dictionary:
	var key = event.get("regulationId", "")
	if not regulations.has(key):
		key = "free" if event.is_empty() or event.get("mode") == "drag" or event.has("driftTargetSeconds") else "pro" if event.get("level", 1) >= 3 else "sport" if event.get("level", 1) >= 2 else "club"
	return regulations.get(key, {"id":"free", "name":"Свободный заезд", "classes":["club","gt"], "maxPower":1000,"minMass":800,"maxPW":1000,"maxUpgrade":3,"tyres":COMPOUNDS,"minRide":65,"wing":true,"qualiSeconds":180,"attempts":2,"parc":false}).duplicate(true)

static func inspection(car: Dictionary, setup: Dictionary, owned: Dictionary, event: Dictionary = {}, regulations: Dictionary = {}) -> Dictionary:
	var checked = validate_setup(car, setup, owned)
	var tuned = tuned_car(car, checked.setup.installed) if not car.has("stockPhys") else car
	var f = forecast(tuned, checked.setup)
	var rule = event_rule(event, regulations)
	if event.has("maxUpgrade"): rule.maxUpgrade = mini(rule.maxUpgrade, event.maxUpgrade)
	var checks: Array = []
	checks.append(_check("Совместимость настроек", checked.errors.is_empty(), "; ".join(checked.errors) if not checked.errors.is_empty() else "Настройки совместимы", "saved"))
	checks.append(_check("Класс", f.model.classId in rule.classes, str(f.model.classId).to_upper(), "overview"))
	checks.append(_check("Мощность", f.powerKw <= rule.maxPower, "%.1f / %s кВт" % [f.powerKw, rule.maxPower], "engine"))
	checks.append(_check("Масса", f.mass >= rule.minMass, "%.1f кг · минимум %s кг" % [f.mass, rule.minMass], "overview"))
	checks.append(_check("Мощность / масса", f.powerWeight <= rule.maxPW, "%.1f / %s кВт/т" % [f.powerWeight, rule.maxPW], "engine"))
	var packages_ok = true
	for tier in checked.setup.installed.values(): packages_ok = packages_ok and tier <= rule.maxUpgrade
	checks.append(_check("Установленные пакеты", packages_ok, "Допустимый уровень: 0–%s" % rule.maxUpgrade, "overview"))
	var components_ok = true
	for tier in checked.setup.components.values(): components_ok = components_ok and tier <= mini(2, rule.maxUpgrade)
	checks.append(_check("Компоненты", components_ok, "Допустимый уровень: 0–%s" % mini(2, rule.maxUpgrade), "engine"))
	checks.append(_check("Шины", checked.setup.compound in rule.tyres, "Допуск: " + ", ".join(rule.tyres), "tyres"))
	checks.append(_check("Клиренс", minf(checked.setup.values.rideF, checked.setup.values.rideR) >= rule.minRide, "Минимум %s мм на обеих осях" % rule.minRide, "suspension"))
	checks.append(_check("Аэродинамика", rule.wing or not checked.setup.installed.aero, "Штатные элементы разрешены", "aero"))
	var vehicle = _classification_from_forecast(tuned, f)
	if event.has("allowedClasses"): checks.append(_check("Спортивный класс", vehicle.classId in event.allowedClasses, vehicle.label + " · допуск: " + "/".join(event.allowedClasses), "overview"))
	if event.has("monocupCar"): checks.append(_check("Монокубок", car.id == event.monocupCar, "Требуется " + event.monocupCar, "overview"))
	if event.has("maxRating"): checks.append(_check("Performance Rating", vehicle.rating <= event.maxRating, "%s / %s PR" % [vehicle.rating, event.maxRating], "overview"))
	var okay = true
	for check in checks: okay = okay and check.ok
	vehicle.merge({"ok":okay,"checks":checks,"forecast":f,"rule":rule})
	return vehicle

static func _check(label: String, okay: bool, detail: String, section: String) -> Dictionary:
	return {"name":label,"ok":okay,"detail":detail,"section":section}

static func parc_signature(car_id: String, track_id: String, setup: Dictionary) -> String:
	var locked = setup.duplicate(true)
	for key in PARC_ALLOWED: locked.values.erase(key)
	return JSON.stringify([car_id, track_id, locked], "", true)

static func encode_setup(name: String, track_id: String, setup: Dictionary) -> String:
	return JSON.stringify({"format":"apex-setup","version":1,"name":name.left(60),"trackId":track_id,"setup":setup}, "  ")

static func decode_setup(text: String, car: Dictionary, owned: Dictionary) -> Dictionary:
	if text.length() > 30000: return {"ok":false,"error":"Файл настроек слишком большой"}
	var raw = JSON.parse_string(text)
	if not raw is Dictionary or raw.get("format") != "apex-setup" or raw.get("version") != 1: return {"ok":false,"error":"Неизвестный формат настроек"}
	var checked = validate_setup(car, raw.get("setup"), owned)
	if not checked.errors.is_empty(): return {"ok":false,"error":". ".join(checked.errors)}
	return {"ok":true,"name":str(raw.get("name","Импорт")).left(60),"trackId":str(raw.get("trackId","apex-park")).left(40),"setup":checked.setup}

static func engineer(telemetry: Dictionary, setup: Dictionary) -> Array:
	var samples = telemetry.get("samples",[])
	if not samples is Array or samples.is_empty(): return ["Общий совет: сначала проедь два чистых круга. Без измерений нельзя определить, что именно ограничивает темп."]
	var rev_limit = 0
	var wheel_spin = 0
	var brake_rotation = 0
	for sample in samples:
		if number(sample.get("rpm")) > 0.985 and number(sample.get("throttle")) > 0.8: rev_limit += 1
		if number(sample.get("slip")) > 0.25 and number(sample.get("throttle")) > 0.6: wheel_spin += 1
		if number(sample.get("brake")) > 0.5 and absf(number(sample.get("yaw"))) > 0.6: brake_rotation += 1
	var notes: Array = []
	if float(rev_limit)/samples.size() > 0.06: notes.append("Двигатель часто упирался в предел оборотов. Уменьши число главной передачи: обороты на той же скорости станут ниже.")
	if float(wheel_spin)/samples.size() > 0.1: notes.append("Колёса часто буксовали при разгоне. Усиль помощь при пробуксовке или удлини низшие передачи, чтобы тяга на колёсах была мягче.")
	if float(brake_rotation)/samples.size() > 0.025: notes.append("Измерено: сильное вращение на торможении. Сдвиг баланса вперёд оставит задней оси больше бокового сцепления.")
	if setup.values.pressureF < 25 or setup.values.pressureR < 25: notes.append("Общий совет: низкое давление повышает сопротивление качению и чувствительность к нагреву.")
	return notes if not notes.is_empty() else ["Измерения не выявили устойчивой проблемы. Сравни чистые круги на одинаковой трассе, машине и составе шин."]
