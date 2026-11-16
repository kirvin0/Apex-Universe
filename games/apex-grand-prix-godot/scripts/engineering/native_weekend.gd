class_name NativeWeekend
extends RefCounted

const Tuning = preload("res://scripts/domain/native_tuning.gd")
var state: Dictionary = {"event":{},"carId":"","trackId":"","setup":{},"regulation":{},"lock":{},"grid":{},"qualifying":false}

func configure(event: Dictionary, car_id: String, track_id: String, setup: Dictionary, regulation: Dictionary) -> void:
	var identity_changed = state.event.get("id","") != event.get("id","") or state.carId != car_id or state.trackId != track_id
	var rules_changed = not state.regulation.is_empty() and state.regulation != regulation
	if identity_changed or rules_changed:
		cancel()
	elif not state.setup.is_empty() and state.setup != setup:
		if not can_edit(setup):
			cancel()
		else:
			setup_changed(setup)
	state.event = event.duplicate(true)
	state.carId = car_id
	state.trackId = track_id
	state.setup = setup.duplicate(true)
	state.regulation = regulation.duplicate(true)

func begin_qualification() -> bool:
	if state.carId.is_empty() or state.trackId.is_empty() or state.setup.is_empty(): return false
	state.grid = {}
	state.qualifying = true
	if state.regulation.get("parc",false):
		state.lock = {"car":state.carId,"track":state.trackId,"eventId":state.event.get("id",""),"signature":Tuning.parc_signature(state.carId,state.trackId,state.setup)}
	else:
		state.lock = {}
	return true

func can_edit(next_setup: Dictionary) -> bool:
	if next_setup.get("carId") != state.carId or next_setup.get("version") != 1 or not next_setup.get("values") is Dictionary: return false
	if state.lock.is_empty(): return true
	return state.lock.signature == Tuning.parc_signature(state.carId,state.trackId,next_setup)

func setup_changed(next_setup: Dictionary) -> bool:
	if not can_edit(next_setup): return false
	if state.setup != next_setup and state.lock.is_empty():
		state.grid = {}
		state.qualifying = false
	state.setup = next_setup.duplicate(true)
	return true

func accept_qualification(rows: Array) -> bool:
	if not state.qualifying or rows.is_empty() or state.setup.is_empty(): return false
	var output: Array = []
	var ids: Array = []
	for index in rows.size():
		var row = rows[index]
		if not row is Dictionary: return false
		var id = row.get("nid",row.get("num",row.get("id")))
		var best = row.get("validBest",row.get("valid_best",row.get("best",0)))
		if id == null or id in ids or not (best is int or best is float) or not is_finite(float(best)) or best < 0: return false
		ids.append(id)
		output.append({"nid":id,"name":str(row.get("name",row.get("driver_name","Пилот"))),"car":str(row.get("car","")),"best":best,"index":index,"local":row.get("local",row.get("is_player",false)),"attempts":row.get("attempts",row.get("lapsDone",row.get("laps_done",0)))})
	output.sort_custom(func(a,b):
		var at = a.best if a.best > 0 else INF
		var bt = b.best if b.best > 0 else INF
		return a.index < b.index if at == bt else at < bt)
	for index in output.size():
		output[index].position = index+1
		output[index].gap = output[index].best-output[0].best if output[index].best > 0 and output[0].best > 0 else null
	state.grid = {"eventId":state.event.get("id",""),"car":state.carId,"track":state.trackId,"fingerprint":_fingerprint(state.setup),"rows":output}
	state.qualifying = false
	return true

func can_start(inspection: Dictionary) -> Dictionary:
	if not inspection.get("ok",false): return {"ok":false,"reason":"Машина не прошла техническую инспекцию."}
	if state.regulation.get("parc",false) and state.grid.is_empty(): return {"ok":false,"reason":"Сначала пройди квалификацию."}
	if not state.lock.is_empty() and not can_edit(state.setup): return {"ok":false,"reason":"Настройки не соответствуют закрытому парку."}
	if not state.grid.is_empty():
		if state.grid.get("eventId","") != state.event.get("id","") or state.grid.get("car") != state.carId or state.grid.get("track") != state.trackId: return {"ok":false,"reason":"Квалификация проведена для другого этапа, автомобиля или трассы."}
		if state.lock.is_empty() and state.grid.fingerprint != _fingerprint(state.setup): return {"ok":false,"reason":"Настройки изменились: нужна новая квалификация."}
	return {"ok":true,"reason":""}

func cancel() -> void:
	state.lock = {}
	state.grid = {}
	state.qualifying = false

func _fingerprint(setup: Dictionary) -> String:
	return JSON.stringify([state.carId,state.trackId,setup],"",true)
