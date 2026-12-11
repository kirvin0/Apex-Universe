class_name NativeTelemetry
extends RefCounted

const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const WHEEL_SUFFIXES = ["FL","FR","RL","RR"]
const WHEEL_CHANNELS = {"temp":"wheel_tyre_temp","core":"wheel_tyre_core","pressure":"wheel_tyre_pressure","wear":"wheel_tyre_wear"}
const THERMAL_KEYS = ["coolant","oil","gearbox","clutch","brakes","damperF","damperR","motor","inverter"]
const INPUT_KEYS = {"rpmFraction":"thermalRpmFraction","throttle":"thermalThrottle","brake":"thermalBrake","slip":"thermalSlip","roadLoad":"thermalRoadLoad","speedKmh":"thermalSpeedKmh","ambient":"thermalAmbient"}
const META = ["id","car","track","setup","conditions","initialThermal","focus","time","top","accelerationMs","bestLap","laps","kind","savedAt"]
const SECTION_FOCUS = {"engine":"engine","gearing":"gearing","diff":"gearing","suspension":"suspension","chassis":"chassis","tyres":"chassis","brakes":"chassis","aero":"chassis"}
var record: Dictionary
var next: float = 0.0
var launch = null

func _init(car_id: String, track_id: String, setup: Dictionary, options: Dictionary = {}) -> void:
	record = {"car":car_id,"track":track_id,"setup":setup.duplicate(true),"samples":[],"time":0.0,"top":0.0,"accelerationMs":0,"bestLap":0,"laps":[],"focus":options.get("focus","engine"),"initialThermal":options.get("initialThermal",{}).duplicate(true),"conditions":options.get("conditions",{}).duplicate(true)}

func begin_recording(vehicle) -> void:
	if record.time > 0 or not record.samples.is_empty(): return
	var initial = vehicle.get("thermal")
	if initial is Dictionary: record.initialThermal = initial.duplicate(true)

func update(dt: float, vehicle) -> void:
	if not is_finite(dt) or dt <= 0: return
	record.time += dt
	var speed = Tuning.number(vehicle.get("speed_kmh"))
	var throttle = Tuning.number(vehicle.get("throttle"))
	record.top = maxf(record.top,speed)
	if speed < 0.5 and throttle < 0.2: launch = null
	if launch == null and throttle > 0.9 and speed < 3: launch = record.time
	if launch != null and record.accelerationMs == 0 and speed >= 100: record.accelerationMs = (record.time-launch)*1000
	if record.time < next: return
	next = record.time+0.1
	var sample = sample_vehicle(vehicle)
	sample.t = record.time
	append_sample(sample)

func append_sample(raw: Dictionary) -> bool:
	if not _finite(raw.get("t")) or raw.t < 0 or (not record.samples.is_empty() and raw.t <= record.samples[-1].t): return false
	var sample = {}
	for key in raw:
		if _finite(raw[key]): sample[key] = raw[key]
	record.samples.append(sample)
	if record.samples.size() > 1800: record.samples.pop_front()
	record.time = maxf(record.time,raw.t)
	return true

func finish(kind: String, best_lap: float = 0, laps: Array = []) -> Dictionary:
	record.kind = kind
	record.bestLap = best_lap
	record.laps = laps.duplicate(true)
	record.savedAt = int(Time.get_unix_time_from_system()*1000)
	record.id = "%d-%s" % [record.savedAt,record.car]
	return record.duplicate(true)

static func _finite(value) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func sample_vehicle(vehicle) -> Dictionary:
	var output = {}
	var mapping = {"speed":"speed_kmh","rpm":"rev_frac","gear":"gear","throttle":"throttle","brake":"brake","lat":"last_lat_accel","yaw":"omega","steering":"steer","engineLoad":"engine_load"}
	for key in mapping:
		var value = vehicle.get(mapping[key])
		if _finite(value): output[key] = rad_to_deg(value) if key == "steering" else value
	var long_acceleration = vehicle.get("a_long")
	if _finite(long_acceleration): output.g = long_acceleration/9.81
	var kf = vehicle.get("kap_f")
	var kr = vehicle.get("kap_r")
	if _finite(kf) and _finite(kr): output.slip = maxf(absf(kf),absf(kr))
	var thermal = vehicle.get("thermal")
	if thermal is Dictionary:
		for key in thermal:
			if _finite(thermal[key]): output[key] = thermal[key]
	var exact_input = vehicle.get("thermal_input")
	if exact_input is Dictionary:
		for key in INPUT_KEYS:
			if _finite(exact_input.get(key)): output[INPUT_KEYS[key]] = exact_input[key]
	var model = vehicle.get("powertrain")
	var rpm = vehicle.get("rpm")
	if model is Dictionary and _finite(model.get("redline")) and _finite(model.get("idle")):
		if _finite(rpm): output.actualRpm = model.idle+rpm*(model.redline-model.idle)
		elif output.has("rpm"): output.actualRpm = output.rpm*model.redline
	var contact = vehicle.get("contact")
	if contact is Array:
		if contact.size()>0 and _finite(contact[0]): output.contactF = contact[0]
		if contact.size()>1 and _finite(contact[1]): output.contactR = contact[1]
	write_tyre_sample(output,vehicle)
	return output

static func write_tyre_sample(output: Dictionary, vehicle) -> void:
	for key in WHEEL_CHANNELS:
		var values = vehicle.get(WHEEL_CHANNELS[key])
		if not values is Array or values.size() != 4: continue
		for wheel in 4:
			if _finite(values[wheel]): output[key+WHEEL_SUFFIXES[wheel]] = values[wheel]
		if key == "pressure":
			if _finite(values[0]) and _finite(values[1]): output.pressureF = (values[0]+values[1])*0.5
			if _finite(values[2]) and _finite(values[3]): output.pressureR = (values[2]+values[3])*0.5
	var temperatures = vehicle.get("tyre_temp")
	var wear = vehicle.get("tyre_wear")
	for index in 2:
		var suffix = "F" if index == 0 else "R"
		if temperatures is Array and temperatures.size() > index and _finite(temperatures[index]):
			output["temp"+suffix] = temperatures[index]
		if wear is Array and wear.size() > index and _finite(wear[index]): output["wear"+suffix] = wear[index]

static func focus(spec: Dictionary, setup: Dictionary, section: String = "") -> String:
	if SECTION_FOCUS.has(section): return SECTION_FOCUS[section]
	var baseline = Tuning.factory_setup(spec)
	var scores = {"engine":0,"gearing":0,"suspension":0,"chassis":0}
	var components = {"induction":"engine","internals":"engine","cooling":"engine","transmission":"gearing","clutch":"gearing","dampers":"suspension","brakeCooling":"chassis"}
	for key in components:
		if setup.get("components",{}).get(key,0) != baseline.components.get(key,0): scores[components[key]] += 2
	for key in {"engine":"engine","tyres":"chassis","brakes":"chassis","aero":"chassis"}:
		if setup.get("installed",{}).get(key,0) != baseline.installed.get(key,0): scores["engine" if key == "engine" else "chassis"] += 2
	for parameter in spec.schema:
		if _finite(setup.get("values",{}).get(parameter.key)) and absf(setup.values[parameter.key]-baseline.values[parameter.key]) > 0.00000001: scores[SECTION_FOCUS[parameter.section]] += 1
	if setup.get("compound","sport") != baseline.compound: scores.chassis += 1
	var best = "engine"
	for key in scores:
		if scores[key] > scores[best]: best = key
	return best

static func metrics(spec: Dictionary, sample: Dictionary, subsystem: String = "engine") -> Array:
	var electric = spec.get("engineering",{}).get("electric",spec.get("id") == "volt")
	var keys: Array
	match subsystem:
		"gearing": keys = ["gearbox","actualRpm","powerFactor","slip"] if electric else ["gearbox","clutch","actualRpm","gear"]
		"suspension": keys = ["damperF","damperR","contactF","contactR"]
		"chassis": keys = ["brakes","pressureF","pressureR","slip"]
		_: keys = ["motor","inverter","actualRpm","powerFactor"] if electric else ["coolant","oil","actualRpm","powerFactor"]
	var definitions = {"actualRpm":["Обороты","об/мин"],"powerFactor":["Доступная мощность","%",100],"gear":["Передача",""],"coolant":["Охлаждающая жидкость","°C"],"oil":["Масло","°C"],"motor":["Электромотор","°C"],"inverter":["Инвертор","°C"],"gearbox":["Коробка передач","°C"],"clutch":["Сцепление","°C"],"brakes":["Тормоза","°C"],"damperF":["Амортизаторы спереди","°C"],"damperR":["Амортизаторы сзади","°C"],"contactF":["Контакт спереди","%",100],"contactR":["Контакт сзади","%",100],"pressureF":["Давление спереди","psi"],"pressureR":["Давление сзади","psi"],"slip":["Продольное скольжение","%",100]}
	var thresholds = spec.get("engineering",{}).get("thermal",{})
	var output: Array = []
	for key in keys:
		var definition = definitions[key]
		var raw = sample.get(key)
		var multiplier = definition[2] if definition.size() > 2 else 1
		var value = raw*multiplier if _finite(raw) else null
		if value != null and not _finite(value): value = null
		var label = "Редуктор" if electric and key == "gearbox" else definition[0]
		var state = "unavailable" if value == null else "normal"
		if value != null and key in THERMAL_KEYS:
			state = "hot" if raw >= thresholds.get("hot",{}).get(key,INF) else "warm" if raw >= thresholds.get("warm",{}).get(key,INF) else "normal"
		if key == "powerFactor" and value != null and raw < 0.98: state = "hot"
		output.append({"key":key,"label":label,"value":value,"unit":definition[1],"state":state})
	return output

static func trace_issue(run: Dictionary) -> String:
	var samples = run.get("samples")
	if not samples is Array or samples.size() < 2: return "Недостаточно отсчётов для сравнения."
	if samples.size() > 1800: return "История превышает допустимый объём."
	var previous = -INF
	for sample in samples:
		if not sample is Dictionary or not _finite(sample.get("t")) or sample.t < 0 or sample.t <= previous: return "Временная история некорректна."
		if previous != -INF and sample.t-previous > 0.500001: return "В истории есть пропуск нагрузки; сравнение недоступно."
		previous = sample.t
	if samples[0].t > 0.25: return "Начало истории отсечено; сравнение недоступно."
	if _finite(run.get("time")) and (run.time < 0 or run.time+0.001 < samples[-1].t): return "Длительность истории некорректна."
	if _finite(run.get("time")) and run.time-samples[-1].t > 0.500001: return "Конец истории отсечён; сравнение недоступно."
	return ""

static func replay_factory(spec: Dictionary, run: Dictionary) -> Dictionary:
	var label = "Заводская комплектация · расчёт по той же записанной нагрузке"
	var issue = ""
	if not spec.has("phys") or run.get("car") != spec.get("id"): issue = "Машина для заводского расчёта не определена."
	if issue.is_empty(): issue = trace_issue(run)
	var initial = run.get("initialThermal",{})
	if issue.is_empty():
		for key in THERMAL_KEYS:
			if not initial is Dictionary or not _finite(initial.get(key)): issue = "Начальные температуры не записаны; заводской расчёт недоступен."
	if issue.is_empty():
		for sample in run.samples:
			for key in INPUT_KEYS.values():
				if not _finite(sample.get(key)): issue = "Точные входы тепловой модели не записаны; заводской расчёт недоступен."
	if not issue.is_empty(): return {"available":false,"reason":issue,"samples":[],"label":label}
	var state = Thermal.create()
	var setup = Tuning.factory_setup(spec)
	var effects = Tuning.component_effects(spec,setup)
	for key in state:
		if _finite(initial.get(key)): state[key] = initial[key]
	var samples: Array = []
	var previous = 0.0
	for sample in run.samples:
		var inputs = {}
		for key in INPUT_KEYS: inputs[key] = sample[INPUT_KEYS[key]]
		Thermal.step(state,spec,effects,inputs,sample.t-previous)
		var point = {"t":sample.t}
		point.merge(state.duplicate(true),true)
		samples.append(point)
		previous = sample.t
	return {"available":true,"reason":"","label":label,"samples":samples}

static func _same_conditions(current, previous) -> bool:
	if not current is Dictionary or current.is_empty() or not previous is Dictionary: return false
	# The history file decodes numbers as floats; a fresh run can contain integers.
	return JSON.parse_string(JSON.stringify(current)) == JSON.parse_string(JSON.stringify(previous))

static func comparison_window(run: Dictionary, previous: Dictionary = {}) -> Dictionary:
	var issue = ""
	if previous.is_empty(): issue = "Предыдущий совместимый заезд ещё не записан."
	elif run.get("car","").is_empty() or run.get("track","").is_empty() or run.get("car") != previous.get("car") or run.get("track") != previous.get("track"): issue = "Машина или трасса не совпадают; заезды несовместимы."
	elif not _same_conditions(run.get("conditions"),previous.get("conditions")): issue = "Условия заездов не совпадают или не записаны."
	else:
		for key in THERMAL_KEYS:
			if not _finite(run.get("initialThermal",{}).get(key)) or not _finite(previous.get("initialThermal",{}).get(key)): issue = "Начальные температуры не записаны корректно."
	if issue.is_empty(): issue = trace_issue(run)
	if issue.is_empty(): issue = trace_issue(previous)
	if not issue.is_empty(): return {"available":false,"reason":issue,"samples":[],"current":[],"previous":[]}
	var start = maxf(run.samples[0].t,previous.samples[0].t)
	var end = minf(run.samples[-1].t,previous.samples[-1].t)
	var duration = end-start
	if duration < 5: return {"available":false,"reason":"Недостаточно общего времени: нужно не менее 5 с непрерывных измерений.","samples":[],"current":[],"previous":[]}
	var warning = ""
	for key in THERMAL_KEYS:
		if absf(run.initialThermal[key]-previous.initialThermal[key]) > 0.100001: warning = "Температуры в начале различались; учитывай прогрев."
	var current_samples: Array = []
	var prior_samples: Array = []
	for point in run.samples:
		if point.t >= start and point.t <= end: current_samples.append(point)
	for point in previous.samples:
		if point.t >= start and point.t <= end: prior_samples.append(point)
	return {"available":true,"reason":"","warning":warning,"start":start,"end":end,"duration":duration,"current":current_samples,"previous":prior_samples}

static func select_previous(run: Dictionary, runs: Array) -> Dictionary:
	for index in range(runs.size()-1,-1,-1):
		if runs[index] != run and comparison_window(run,runs[index]).available: return runs[index]
	return {}

static func _valid(run) -> bool:
	if not run is Dictionary or not run.get("car") is String or run.car.length() > 64 or not run.get("track") is String or run.track.length() > 80 or not run.get("setup") is Dictionary: return false
	if run.has("id") and (not run.id is String or run.id.length() > 100): return false
	if run.has("focus") and run.focus not in ["engine","gearing","suspension","chassis"]: return false
	for key in ["savedAt","time","top","accelerationMs","bestLap"]:
		if run.has(key) and (not _finite(run[key]) or run[key] < 0): return false
	if run.get("savedAt",0) > 8640000000000000: return false
	if not run.get("samples") is Array or run.samples.is_empty() or run.samples.size() > 1800: return false
	var previous = -INF
	for sample in run.samples:
		if not sample is Dictionary or not _finite(sample.get("t")) or sample.t < 0 or sample.t <= previous: return false
		previous = sample.t
	return true

static func _encode(run: Dictionary) -> Dictionary:
	var columns: Array = []
	for sample in run.samples:
		for key in sample:
			if key not in columns and str(key).is_valid_identifier() and not str(key).begins_with("_") and _finite(sample[key]): columns.append(key)
	var output = {}
	for key in META:
		if run.has(key): output[key] = run[key]
	output.columns = columns
	output.data = []
	for sample in run.samples:
		var row: Array = []
		for key in columns: row.append(Tuning.js_round(sample[key]*10000)/10000.0 if _finite(sample.get(key)) else null)
		output.data.append(row)
	return output

static func _decode(raw) -> Dictionary:
	if not raw is Dictionary or not raw.get("columns") is Array or raw.columns.size() > 100 or not raw.get("data") is Array or raw.data.size() > 1800: return {}
	for key in raw.columns:
		if not key is String or not key.is_valid_identifier() or key.begins_with("_") or key in ["prototype","constructor"]: return {}
	var output = {}
	for key in META:
		if raw.has(key): output[key] = raw[key]
	output.samples = []
	for row in raw.data:
		if not row is Array or row.size() != raw.columns.size(): return {}
		var sample = {}
		for index in row.size():
			if _finite(row[index]): sample[raw.columns[index]] = row[index]
		output.samples.append(sample)
	return output if _valid(output) else {}

static func load_history(path: String = "user://practice-history.json") -> Array:
	if not FileAccess.file_exists(path): return []
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() > 1800000: return []
	var raw = JSON.parse_string(file.get_as_text())
	if not raw is Dictionary or raw.get("version") != 1 or not raw.get("records") is Array: return []
	var output: Array = []
	for item in raw.records.slice(maxi(0,raw.records.size()-8)):
		var run = _decode(item)
		if not run.is_empty(): output.append(run)
	return output

static func save_history(runs: Array, path: String = "user://practice-history.json") -> Dictionary:
	var retained: Array = []
	for run in runs:
		if _valid(run): retained.append(_encode(run))
	retained = retained.slice(maxi(0,retained.size()-8))
	var payload = JSON.stringify({"version":1,"records":retained})
	while payload.length() > 1800000 and retained.size() > 1:
		retained.pop_front()
		payload = JSON.stringify({"version":1,"records":retained})
	if payload.length() > 1800000: return {"ok":false,"count":0,"reason":"Отчёт доступен в этой игре, но локальный архив переполнен."}
	var file = FileAccess.open(path,FileAccess.WRITE)
	if not file: return {"ok":false,"count":0,"reason":"Не удалось сохранить архив испытаний. Текущий отчёт остаётся доступен."}
	file.store_string(payload)
	file.flush()
	var okay = file.get_error() == OK
	file.close()
	return {"ok":okay,"count":retained.size() if okay else 0,"reason":"" if okay else "Не удалось сохранить архив испытаний."}
