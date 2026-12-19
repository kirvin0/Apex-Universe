extends Node
## A high entropy recovery key identifies one save. It never appears in an
## exported save, URL, command line, log or public player identifier.
signal changed
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
const Accounts = preload("res://scripts/domain/native_accounts.gd")
const URL := "https://moterrain.ru/pilot/v1/save"
const LEGACY_URL := "https://apex.138-124-99-171.sslip.io/pilot/v1/save"
const MAX_BYTES := 4194304
const EMPTY := '{"version":1,"records":[]}'
var app
var endpoint := URL
var primary_ready := false
var links := {}
var statuses := {}
var conflicts := {}
var due := {}
var checks := {}
var stamps := {}
var errors := {}
var http: HTTPRequest
var clock := 0.0
var job := {}
# Checkpoint a long drive without ever applying another PC's save on the track.
const DRIVE_INTERVAL_MS := 45000
var drive_due := {}
var prepare := Thread.new()
var validation_catalog := {}
var join_error := ""
var expired := {}

func setup(owner) -> void:
	app = owner
	validation_catalog = {"cars":app.catalog.cars.duplicate(true)}
	http = HTTPRequest.new()
	http.use_threads = true
	http.timeout = 28
	http.max_redirects = 0
	http.body_size_limit = MAX_BYTES
	add_child(http)
	http.request_completed.connect(_complete)
	# On Windows a cold DNS lookup can block for 11s. Use the existing HTTPS
	# gateway immediately; only promote the new name after an anonymous probe.
	get_tree().create_timer(1.0).timeout.connect(_probe_primary)
	for id in [""] + app.accounts.state.players.keys():
		var file := _path(id, "pilot-cloud.json")
		if not FileAccess.file_exists(file): continue
		var link = JSON.parse_string(FileAccess.get_file_as_string(file))
		if link is Dictionary and valid_key(link.get("key","")) and link.get("revision") is float and link.revision >= 0 and link.get("hash") is String:
			links[id] = link
			statuses[id] = "Проверяем сохранение…"
		else:
			statuses[id] = "Не удалось прочитать ключ на этом ПК."

func _probe_primary() -> void:
	if endpoint != URL or not is_inside_tree(): return
	var probe := HTTPRequest.new()
	probe.use_threads = true
	probe.timeout = 16
	probe.max_redirects = 0
	probe.body_size_limit = 2048
	add_child(probe)
	probe.request_completed.connect(func(result, code, _headers, bytes):
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var health = JSON.parse_string(bytes.get_string_from_utf8())
			primary_ready = health is Dictionary and health.get("api") == 1 and health.get("ok") == true
		probe.queue_free(),CONNECT_ONE_SHOT)
	if probe.request(URL.trim_suffix("/save")+"/health") != OK: probe.queue_free()

static func valid_key(key) -> bool:
	return key is String and key.length() == 64 and key == key.to_lower() and key.is_valid_hex_number(false) and not key.begins_with("+") and not key.begins_with("-")

# The form owns the request. Closing it or changing pilots cancels the response.
# Keep credentials out of save data, background jobs and retries.
func account(action: String, data: Dictionary, finish: Callable) -> void:
	var panel: Control = app.popup
	var id: String = app.accounts.state.active
	if not is_instance_valid(panel) or panel.has_node("AccountRequest"): return
	var target := gateway().trim_suffix("/save") + "/account"
	if not (target.begins_with("https://") or target.begins_with("http://127.0.0.1:")):
		finish.call({}, "Для входа нужно защищённое соединение.")
		return
	var headers := PackedStringArray(["Content-Type: application/json"])
	if action != "login":
		if not links.has(id):
			finish.call({}, "Сначала включи синхронизацию.")
			return
		headers.append("Authorization: Bearer " + str(links[id].key))
	var request := HTTPRequest.new()
	request.name = "AccountRequest"
	request.use_threads = true
	request.max_redirects = 0
	request.timeout = 20
	request.body_size_limit = 4096
	panel.add_child(request)
	var done := func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		request.queue_free()
		if not is_instance_valid(panel) or panel != app.popup or id != app.accounts.state.active: return
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code in [200,409] else null
		if code == 200 and reply is Dictionary and (valid_key(reply.get("key")) if action == "login" else reply.get("login") is String):
			finish.call(reply, "")
			return
		var message := "Нет связи с облаком. Проверь интернет и попробуй снова."
		if code == 401: message = "Сессия завершена. Войди в профиль снова."
		if code == 404: message = "Служба входа обновляется. Повтори попытку позже."
		if code == 429: message = "Слишком много попыток. Попробуй через минуту."
		if code == 409 and reply is Dictionary: message = ACCOUNT_ERRORS.get(reply.get("error"), "Не удалось выполнить запрос. Попробуй ещё раз.")
		finish.call({}, message)
	request.request_completed.connect(done, CONNECT_ONE_SHOT)
	data.action = action
	if request.request(target, headers, HTTPClient.METHOD_POST, JSON.stringify(data)) != OK:
		done.call(-1, 0, PackedStringArray(), PackedByteArray())

const ACCOUNT_ERRORS := {
	"missing": "Сначала дождись первой синхронизации.",
	"bad_credentials": "Неверный логин или пароль. Проверь язык ввода и Caps Lock.",
	"bad_current": "Текущий пароль не подошёл.",
	"bad_login": "Логин от 3 до 32 символов. Начни с буквы или цифры. Разрешены также точка, дефис и подчёркивание.",
	"weak_password": "Выбери пароль от 15 до 128 символов. Подойдёт фраза из нескольких слов.",
	"login_taken": "Этот логин уже занят. Выбери другой.",
	"already_setup": "Вход уже настроен. Открой «Моё облако» заново.",
	"stale_account": "Пароль уже изменился на другом ПК. Открой профиль заново.",
	"need_owner": "Для сброса пароля нужен исходный ПК или ключ восстановления."
}

func _path(id: String, name: String) -> String:
	return app.accounts.directory_for(id).path_join(name)

func _status(id: String, text: String) -> void:
	if statuses.get(id) == text: return
	statuses[id] = text
	changed.emit()

func status() -> String:
	return statuses.get(app.accounts.state.active, "Только на этом компьютере")

func _store(id: String, link: Dictionary) -> bool:
	var result := Transfer.transact_files([{"path":_path(id,"pilot-cloud.json"),"payload":JSON.stringify(link)}])
	if not result.ok:
		_status(id,"Не удалось записать связь с облаком. Проверь место на диске.")
		return false
	links[id] = link
	return true

func enable() -> bool:
	var id: String = app.accounts.state.active
	if links.has(id) or FileAccess.file_exists(_path(id,"pilot-cloud.json")) or not app.save_readable or not app._save_player(): return false
	var key := Crypto.new().generate_random_bytes(32).hex_encode()
	if not valid_key(key) or not _store(id, {"key":key,"revision":0,"hash":""}): return false
	retry(id)
	return true

func retry(id: String) -> void:
	due[id] = 0
	checks[id] = 0
	stamps.erase(id)
	clock = 0.0
	_status(id, "Проверяем сохранение…")

func _signature(id: String) -> String:
	var stamps_out := ""
	for name in ["profile.json","practice-history.json"]:
		var path := _path(id,name)
		if not FileAccess.file_exists(path):
			stamps_out += "-;"
			continue
		var f := FileAccess.open(path,FileAccess.READ)
		if not f: return ""
		stamps_out += "%s/%s;" % [FileAccess.get_modified_time(path), f.get_length()]
	return stamps_out

func _snapshot(id: String) -> String:
	return _read_save(_path(id,"profile.json"),_path(id,"practice-history.json"),app.catalog)

static func _read_save(profile: String, practice: String, catalog: Dictionary) -> String:
	if not FileAccess.file_exists(profile): return ""
	var raw = JSON.parse_string(FileAccess.get_file_as_string(profile))
	if not Transfer._career_valid(raw,catalog): return ""
	var history := FileAccess.get_file_as_string(practice) if FileAccess.file_exists(practice) else EMPTY
	if history.is_empty() or history.length() > MAX_BYTES: return ""
	return '{"format":"apex-save","version":1,"career":'+JSON.stringify(raw)+',"practice":'+history+'}'

# The worker reads only complete files and a separate, read-only catalog.
# The large practice history is compressed off the rendering thread.
static func _drive_bytes(profile: String, practice: String, catalog: Dictionary, known: String) -> Dictionary:
	var snapshot := _read_save(profile,practice,catalog)
	var raw := snapshot.to_utf8_buffer()
	if raw.is_empty() or raw.size() > MAX_BYTES: return {}
	var digest := snapshot.sha256_text()
	if digest == known: return {"hash":digest}
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	if packed.is_empty() or packed.size() >= raw.size():
		return {"hash":digest,"body":raw,"compressed":false}
	return {"hash":digest,"body":packed,"compressed":true}

func _exit_tree() -> void:
	if prepare.is_started(): prepare.wait_to_finish()

func _checkpoint(id: String, stamp: String, now: int) -> void:
	var link: Dictionary = links[id]
	drive_due[id] = now + DRIVE_INTERVAL_MS
	var task := _drive_bytes.bind(_path(id,"profile.json"),_path(id,"practice-history.json"),validation_catalog,link.hash)
	if prepare.start(task,Thread.PRIORITY_LOW) != OK: return
	var rev := int(link.revision)
	job = {"id":id,"mode":"drive","put":true,"stamp":stamp,"current":rev,"rev":rev}
	changed.emit()

func _prepared() -> void:
	var data: Dictionary = prepare.wait_to_finish()
	var j := job
	var id: String = j.id
	job = {}
	if not links.has(id) or int(links[id].revision) != j.current or j.stamp != _signature(id):
		drive_due.erase(id)
		changed.emit()
		return
	if data.is_empty():
		_status(id,"Не удалось подготовить сохранение. Проверь профиль после заезда.")
		changed.emit()
		return
	if not data.has("body"):
		stamps[id] = j.stamp
		changed.emit()
		return
	j.hash = data.hash
	_request(j,links[id].key,"",data.body,data.compressed)

func _process(delta: float) -> void:
	if prepare.is_started():
		if not prepare.is_alive(): _prepared()
		return
	if not app or not job.is_empty() or not app.accounts.readable: return
	# Reserve the slot until the sign-in form can submit its save request.
	if is_instance_valid(app.popup) and app.popup.has_node("AccountRequest"): return
	if app.get("social") and app.social.signing_in(): return
	clock -= delta
	if clock > 0.0: return
	clock = 2.5
	var now := Time.get_ticks_msec()
	for id in links:
		if expired.has(id) or conflicts.has(id) or now < due.get(id,0): continue
		if id == app.accounts.state.active and not app.save_readable: continue
		var stamp := _signature(id)
		if stamp == stamps.get(id) and now < checks.get(id,0): continue
		if app.screen == "race":
			if id != app.accounts.state.active or now < drive_due.get(id,0) or stamp.is_empty() or stamp == stamps.get(id): continue
			_checkpoint(id,stamp,now)
			return
		_sync(id, "auto")
		return

func _safe(id: String) -> bool:
	if id != app.accounts.state.active: return true
	return app.screen in ["start","home"] and (not app.online_session or app.online_session.role.is_empty()) and not is_instance_valid(app.popup) and app.active_event.is_empty()

func _sync(id: String, mode: String) -> void:
	if not job.is_empty() or not links.has(id): return
	var snapshot := _snapshot(id)
	if snapshot.is_empty() or snapshot.to_utf8_buffer().size() > MAX_BYTES:
		due[id] = Time.get_ticks_msec()+30000
		_status(id,"Проверь локальное сохранение. Отправка остановлена.")
		return
	var link: Dictionary = links[id]
	var hash := snapshot.sha256_text()
	var put: bool = mode == "local" or (mode == "auto" and hash != link.hash)
	var rev := int(link.revision)
	if mode == "local": rev = conflicts[id]
	if mode == "server": rev = 0
	_request({"id":id,"mode":mode,"hash":hash,"put":put,"rev":rev,"current":int(link.revision),"stamp":_signature(id)},link.key,snapshot if put else "")

func gateway() -> String:
	return LEGACY_URL if endpoint == URL and not primary_ready else endpoint

func _request(info: Dictionary, key: String, content: String, prepared := PackedByteArray(), compressed := false) -> void:
	job = info
	var headers := PackedStringArray(["Authorization: Bearer "+key,"X-Save-Revision: "+str(job.rev),"Content-Type: application/json"])
	var method := HTTPClient.METHOD_PUT if job.put else HTTPClient.METHOD_GET
	if job.mode != "join" and job.put: _status(job.id,"Сохраняем в облаке…")
	if compressed: headers.append("Content-Encoding: gzip")
	var bytes := content.to_utf8_buffer() if prepared.is_empty() else prepared
	job.target = gateway()
	if http.request_raw(job.target,headers,method,bytes) != OK: _failed("Сервер недоступен.")
	changed.emit()

func _failed(text: String) -> void:
	var j := job
	job = {}
	if j.mode == "join":
		join_error = text
		changed.emit()
		return
	var id: String = j.id
	errors[id] = mini(5,errors.get(id,0)+1)
	due[id] = Time.get_ticks_msec()+mini(90000,3000*(1<<errors[id]))
	_status(id,text+" Данные на ПК сохранены. Повторим автоматически.")

func _complete(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if job.is_empty(): return
	var j := job
	var id: String = j.id
	var head := {}
	for line in headers:
		var colon := line.find(":")
		if colon>0: head[line.left(colon).to_lower()] = line.substr(colon+1).strip_edges()
	var rev := int(head.get("x-save-revision","0"))
	var digest: String = head.get("x-save-sha256","")
	if result != HTTPRequest.RESULT_SUCCESS:
		# Only retry on the original host when no HTTP request could have reached the server.
		if j.get("target","") == URL and result in [HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR]:
			endpoint = LEGACY_URL
			if j.mode == "join":
				_request(j,j.key,"")
			else:
				job = {}
				retry(id)
			return
		_failed("Нет связи с облаком.")
		return
	if code == 401:
		if j.mode == "join":
			_failed("Доступ отозван. Войди по логину и паролю.")
		else:
			job = {}
			expired[id] = true
			_status(id,"Сессия завершена. Войди снова. Прогресс сохранён на ПК.")
		return
	if code == 409 and j.put and rev > j.current:
		job = {}
		conflicts[id] = rev
		_status(id,"Есть изменения на двух ПК. Выбери версию в профиле.")
		if id == app.accounts.state.active and app.screen in ["home","start"]: app.notify("Профиль обновили на другом ПК. Выбери сохранение в разделе «Облако».")
		return
	if code not in [200,304] or rev <= 0 or digest.length() != 64:
		_failed("Такой код не найден." if code == 404 else ("Сохранение не прошло проверку." if code == 422 else "Облако временно недоступно."))
		return
	if j.mode == "join":
		if code!=200 or digest != _digest(body):
			_failed("Не удалось проверить сохранение.")
			return
		_joined(j,rev,body,head.get("x-pilot-slot",""))
		return
	if not links.has(id) or int(links[id].revision) != j.current or rev < j.current:
		_failed("Версия изменилась.")
		return
	if j.put or code == 304:
		if (j.put and digest != j.hash) or (code == 304 and (j.put or rev!=j.current or digest != links[id].get("remote",j.hash))):
			_failed("Сохранение не совпадает с отправленным.")
			return
		_accept(j,rev,j.hash)
		return
	if digest != _digest(body):
		_failed("Ошибка проверки сохранения.")
		return
	if j.mode == "server" and int(conflicts.get(id,-1)) != rev:
		job = {}
		conflicts[id] = rev
		_status(id,"На сервере уже другая версия. Повтори выбор.")
		return
	if not _safe(id):
		job = {}
		due[id] = Time.get_ticks_msec()+8000
		_status(id,"Новая версия загрузится в главном меню.")
		return
	if _snapshot(id).sha256_text() != j.hash:
		job = {}
		conflicts[id] = rev
		_status(id,"Сохранение изменилось на двух ПК. Выбери версию.")
		return
	var checked := _decode(body)
	if not checked.ok:
		_failed("Полученная карьера несовместима.")
		return
	var saved := _write_slot(id,checked,rev,links[id].key,digest)
	if not saved:
		_failed("Не удалось записать сохранение.")
		return
	if id == app.accounts.state.active:
		app._load_player()
		app._after_player_change()
		app.notify("Прогресс загружен из облака")
	_done(id)

func _digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

func _decode(bytes: PackedByteArray) -> Dictionary:
	var raw = JSON.parse_string(bytes.get_string_from_utf8())
	if not raw is Dictionary or raw.get("format") != "apex-save" or raw.has("settings") or not raw.has("practice"): return {"ok":false}
	return Transfer.validate_payload(raw,app.catalog)

func _write_slot(id: String, payload: Dictionary, rev: int, key: String, remote: String) -> bool:
	# Same filesystem transaction for the remote save, cursor and recoverable local copy.
	var previous := _snapshot(id)
	var career := JSON.stringify(payload.career)
	var practice := JSON.stringify(payload.practice)
	var text := '{"format":"apex-save","version":1,"career":'+career+',"practice":'+practice+'}'
	var link := {"key":key,"revision":rev,"hash":text.sha256_text(),"remote":remote}
	link.slot = _slot(links[id])
	var writes := [{"path":_path(id,"profile.json"),"payload":career},{"path":_path(id,"practice-history.json"),"payload":practice},{"path":_path(id,"pilot-cloud.json"),"payload":JSON.stringify(link)}]
	if not previous.is_empty(): writes.append({"path":_path(id,"before-cloud.json"),"payload":previous})
	if not Transfer.transact_files(writes).ok: return false
	links[id] = link
	return true

func _accept(j: Dictionary, rev: int, hash: String) -> void:
	var id: String = j.id
	if rev!=j.current and not _store(id,{"key":links[id].key,"revision":rev,"hash":hash,"slot":_slot(links[id])}):
		_failed("Не удалось сохранить номер версии.")
		return
	_done(id)
	if j.stamp != _signature(id): retry(id)

func _done(id: String) -> void:
	job = {}
	errors.erase(id)
	conflicts.erase(id)
	stamps[id] = _signature(id)
	checks[id] = Time.get_ticks_msec()+25000
	due[id] = 0
	_status(id,"Синхронизировано · версия %d" % int(links[id].revision))
	changed.emit()

func resolve(local: bool) -> void:
	var id: String = app.accounts.state.active
	if not conflicts.has(id) or not job.is_empty(): return
	if not local: app._close_dialog()
	_sync(id, "local" if local else "server")

func free_alias(preferred: String) -> String:
	var base := preferred.strip_edges()
	if not Accounts.valid_name(base) or base.nocasecmp_to("Гость")==0: base="Пилот"
	var used := {}
	for name in app.accounts.state.players.values(): used[str(name).to_lower()]=true
	var candidate := base
	var suffix := 2
	while used.has(candidate.to_lower()):
		candidate=base.left(22)+" "+str(suffix)
		suffix+=1
	return candidate

func join(key: String, pilot: String) -> void:
	if not job.is_empty(): return
	join_error = ""
	if not valid_key(key) or not Accounts.valid_name(pilot) or pilot.nocasecmp_to("Гость")==0:
		join_error = "Укажи новое имя пилота и полный код доступа."
		changed.emit()
		return
	for link in links.values():
		if key == link.key:
			join_error = "Этот профиль уже подключён на этом ПК."
			changed.emit()
			return
	_request({"id":app.accounts.state.active,"mode":"join","put":false,"rev":0,"key":key,"pilot":pilot,"panel":app.popup},""+key,"")

func _slot(link: Dictionary) -> String:
	return link.slot if valid_key(link.get("slot")) else _digest(str(link.key).hex_decode())

# A second sign-in may supply a new device key for an existing local career.
# Preserve its save cursor so pending progress goes through normal conflict resolution.
func _reconnect(existing: String, key: String, slot: String) -> void:
	var link: Dictionary = links[existing].duplicate()
	if not app._before_player_change() or _snapshot(existing).is_empty():
		join_error = "Не удалось открыть сохранение на этом ПК. Проверь локальный профиль."
		changed.emit()
		return
	# Keep a full recovery key when already present or explicitly supplied.
	if _digest(str(link.key).hex_decode()) != slot or expired.has(existing):
		link.key = key
		link.slot = slot
		if not _store(existing, link):
			join_error = "Не удалось сохранить вход на этом ПК."
			changed.emit()
			return
	var selected: Dictionary = app.accounts.select(existing)
	if not selected.ok:
		join_error = selected.message
		changed.emit()
		return
	expired.erase(existing)
	app._close_dialog()
	app._load_player()
	app._after_player_change()
	if not conflicts.has(existing): retry(existing)
	app.social.refresh()
	app.notify("Профиль подключён · " + app.accounts.display_name())

func _joined(j: Dictionary, rev: int, bytes: PackedByteArray, slot: String) -> void:
	job = {}
	if not is_instance_valid(j.panel) or app.popup!=j.panel or app.accounts.state.active!=j.id: return
	if not valid_key(slot): slot = _digest(str(j.key).hex_decode())
	for existing in links:
		if _slot(links[existing]) == slot:
			_reconnect(existing,j.key,slot)
			return
	var checked := _decode(bytes)
	if not checked.ok or not app._before_player_change():
		join_error = "Не удалось проверить данные профиля."
		changed.emit()
		return
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var hash := ('{"format":"apex-save","version":1,"career":'+JSON.stringify(checked.career)+',"practice":'+JSON.stringify(checked.practice)+'}').sha256_text()
	var link := {"key":j.key,"revision":rev,"hash":hash,"remote":_digest(bytes),"slot":slot}
	var result: Dictionary = app.accounts.create_player(j.pilot,checked.career,app.settings,checked.practice,id,link)
	if not result.ok:
		join_error = result.message
		changed.emit()
		return
	links[id] = link
	app._close_dialog()
	app._load_player()
	app._after_player_change()
	_done(id)
	app.notify("Пилот подключён. Прогресс загружен из облака.")
