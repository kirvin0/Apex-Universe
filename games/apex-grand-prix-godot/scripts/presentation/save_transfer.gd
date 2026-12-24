extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const RadioCatalog = preload("res://scripts/audio/radio_catalog.gd")
const MAX_BYTES = 16000000
const PRACTICE_PATH = "user://practice-history.json"

static func build(app) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1010,470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.add_theme_constant_override("separation",18)
	var overview := UI.label("В копию входят гараж, карьера, настройки и история практики. Перед загрузкой другого сохранения создай копию текущего.",20,UI.SECONDARY)
	overview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(overview)

	var actions := UI.row(content,18)
	var import_section := _transfer_section(actions,"Загрузить сохранение","Заменяет текущую карьеру после проверки выбранного файла.")
	var import_button := UI.button("Импортировать JSON",_choose_import.bind(app))
	UI.slanted(import_button)
	import_section.add_child(import_button)

	var export_section := _transfer_section(actions,"Создать копию","Сохраняет текущую карьеру в отдельном файле для переноса или восстановления.")
	var export_button := UI.button("Экспортировать JSON",_choose_export.bind(app))
	UI.slanted(export_button,true)
	actions.move_child(export_section.get_parent(),0)
	export_section.add_child(export_button)

	var browser := _transfer_section(content,"Перенос из браузера","Открой страницу переноса в том же браузере и по тому же адресу, где играл. Скачай JSON и выбери его при импорте.")
	var web:Control=browser.get_parent()
	web.hide()
	var legacy:=UI.button("Перенос из браузера    ↓",func():
		web.visible=not web.visible)
	legacy.name="BrowserTransfer"
	content.add_child(legacy)
	content.move_child(legacy,web.get_index())
	legacy.pressed.connect(func():
		legacy.text="Свернуть    ↑" if web.visible else "Перенос из браузера    ↓")
	var origins := UI.row(browser,12)
	origins.add_child(UI.button("127.0.0.1:8123  ↗",func(): OS.shell_open("http://127.0.0.1:8123/save-transfer.html")))
	origins.add_child(UI.button("localhost:8123  ↗",func(): OS.shell_open("http://localhost:8123/save-transfer.html")))
	app.dialog("Сохранение и перенос",scroll)

static func _transfer_section(parent: Node,title: String,description: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("f3f5f9"),Color.TRANSPARENT,8,0)
	style.content_margin_left = 23
	style.content_margin_right = 23
	style.content_margin_top = 19
	style.content_margin_bottom = 19
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var section := UI.column(panel,12)
	section.add_child(UI.label(title,28))
	var body := UI.label(description,20,UI.SECONDARY)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.y = 54
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.add_child(body)
	return section

static func _choose_import(app) -> void:
	var picker := FileDialog.new()
	picker.title = "Импортировать сохранение MOTERRAIN"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = true
	picker.filters = PackedStringArray(["*.json ; Сохранение MOTERRAIN"])
	app.add_child(picker)
	picker.file_selected.connect(func(path: String):
		var result = import_file(app,path)
		picker.queue_free()
		if result.ok:
			app.show_screen("settings")
		app.notify(result.message))
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered(Vector2i(1000,680))

static func _choose_export(app) -> void:
	var picker := FileDialog.new()
	picker.title = "Экспортировать сохранение MOTERRAIN"
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = true
	picker.filters = PackedStringArray(["*.json ; Сохранение MOTERRAIN"])
	picker.current_file = "MOTERRAIN-save-%s.json" % Time.get_date_string_from_system()
	app.add_child(picker)
	picker.file_selected.connect(func(path: String):
		var target = path if path.to_lower().ends_with(".json") else path+".json"
		var result = export_file(app,target)
		picker.queue_free()
		app.notify(result.message))
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered(Vector2i(1000,680))

static func export_envelope(app, options: Dictionary = {}) -> Dictionary:
	var path = options.get("practice_path",app.get("practice_history_path") if app.get("practice_history_path") is String else PRACTICE_PATH)
	var practice: Dictionary = {"version":1,"records":[]}
	if FileAccess.file_exists(path):
		var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _practice_valid(raw): practice = raw
	var envelope := {"format":"apex-save","version":1,"career":app.profile.data.duplicate(true),"settings":app.settings.duplicate(true),"practice":practice.duplicate(true)}

	var accounts = app.get("accounts")
	if accounts and not accounts.state.active.is_empty():
		envelope["player"] = {"id":accounts.state.active,"name":accounts.display_name()}
	return envelope

static func export_file(app, path: String, options: Dictionary = {}) -> Dictionary:
	var payload = JSON.stringify(export_envelope(app,options),"\t")
	return {"ok":true,"message":"Копия сохранения экспортирована."} if _write_atomic(path,payload) else {"ok":false,"message":"Не удалось записать файл. Выбери другую папку и повтори экспорт."}

static func import_file(app, path: String, options: Dictionary = {}) -> Dictionary:
	var file = FileAccess.open(path,FileAccess.READ)
	if not file: return _failure("Не удалось открыть файл сохранения.")
	if file.get_length() > MAX_BYTES: return _failure("Файл сохранения слишком большой.")
	var raw = JSON.parse_string(file.get_as_text())
	return import_payload(app,raw,options)

static func validate_payload(raw, catalog: Dictionary) -> Dictionary:
	if not raw is Dictionary: return _failure("Нужен JSON-файл сохранения MOTERRAIN.")
	var envelope = raw.get("format") == "apex-save"
	if raw.has("format") and not envelope: return _failure("Неизвестный формат сохранения.")
	if envelope and raw.get("version") != 1: return _failure("Неподдерживаемая версия файла переноса.")
	var career = raw.get("career") if envelope else raw
	if not _career_valid(career,catalog): return _failure("В файле нет корректной карьеры MOTERRAIN версии 10.")
	var has_settings = envelope and raw.has("settings") and raw.settings != null
	if has_settings and not _settings_valid(raw.settings,catalog): return _failure("В файле некорректные настройки. Текущее сохранение не изменено.")
	var has_practice = envelope and raw.has("practice") and raw.practice != null
	if has_practice and not _practice_valid(raw.practice): return _failure("Архив практики в файле повреждён. Текущее сохранение не изменено.")
	return {"ok":true,"career":career.duplicate(true),"has_settings":has_settings,"settings":raw.settings.duplicate(true) if has_settings else {},"has_practice":has_practice,"practice":raw.practice.duplicate(true) if has_practice else {}}

static func import_payload(app, raw, options: Dictionary = {}) -> Dictionary:
	var checked = validate_payload(raw,app.catalog)
	if not checked.ok: return checked
	# Normalize without writing the active profile. No live Dictionary changes before commit.
	var prepared = Profile.new(app.catalog)
	if not prepared._replace(checked.career): return _failure("Не удалось проверить импортированную карьеру.")
	var new_settings = _settings(checked.settings,app.settings) if checked.has_settings else app.settings.duplicate(true)
	if new_settings.get("car","aurora") not in prepared.data.ownedCars: new_settings.car = "aurora"
	var practice_path = str(options.get("practice_path",app.get("practice_history_path") if app.get("practice_history_path") is String else PRACTICE_PATH))
	var writes: Array = [{"path":app.profile.path,"payload":JSON.stringify(prepared.data,"\t")}]
	if checked.has_settings: writes.append({"path":app.settings_path,"payload":JSON.stringify(new_settings,"\t")})
	if checked.has_practice: writes.append({"path":practice_path,"payload":JSON.stringify(checked.practice)})
	var committed = transact_files(writes,options.get("file_ops",{}))
	if not committed.ok: return committed
	app.profile.data.clear()
	app.profile.data.merge(prepared.data,true)
	app.profile.last_error = ""
	app.settings.clear()
	app.settings.merge(new_settings,true)
	app.selected_car = str(new_settings.get("car","aurora"))
	for index in app.catalog.cars.size():
		if app.catalog.cars[index].id == app.selected_car: app.viewed_index = index
	app.transmission = str(new_settings.get("transmission","auto"))
	app.track_id = str(new_settings.get("track_id",app.track_id))
	app.laps = int(new_settings.get("laps",app.laps))
	app.opponents = int(new_settings.get("opponents",app.opponents))
	app.difficulty = str(new_settings.get("difficulty",app.difficulty))
	app.active_event = {}
	if app.weekend != null: app.weekend.cancel()
	if checked.has_settings and app.has_method("apply_preferences"):
		app.apply_preferences()
	return {"ok":true,"message":"Сохранение импортировано. Карьера и гараж обновлены."}

static func _career_valid(raw, catalog: Dictionary) -> bool:
	if not raw is Dictionary or raw.get("version") != 10: return false
	for key in ["credits","xp","races","wins","podiums","distanceKm"]:
		if not Telemetry._finite(raw.get(key)) or raw[key] < 0: return false
	if not raw.get("ownedCars") is Array or "aurora" not in raw.ownedCars or not raw.get("upgrades") is Dictionary: return false
	for key in ["workshop","mastery","dragRecords","eventStats","leagueProgress","daily","programs"]:
		if raw.has(key) and not raw[key] is Dictionary: return false
	var programs = raw.get("programs",{})
	for key in ["stats","sponsors","venues"]:
		if programs.has(key) and not programs[key] is Dictionary: return false
	for saved in programs.get("sponsors",{}).values():
		if not saved is Dictionary: return false
	for saved in programs.get("venues",{}).values():
		if not saved is Dictionary or (saved.has("records") and not saved.records is Dictionary): return false
	var known: Array = []
	for car in catalog.cars: known.append(car.id)
	for id in raw.ownedCars:
		if id not in known: return false
	for car in catalog.cars:
		var owned = raw.upgrades.get(car.id)
		if not owned is Dictionary: return false
		for part in Tuning.PARTS:
			if not Telemetry._finite(owned.get(part)) or owned[part] < 0 or owned[part] > 3 or owned[part] != floor(owned[part]): return false
		var workshop = raw.get("workshop",{})
		if not workshop is Dictionary: return false
		if workshop.has(car.id):
			var entry = workshop[car.id]
			if not entry is Dictionary or not Tuning.validate_setup(car,entry.get("active"),owned).errors.is_empty(): return false
	return true

static func _settings_valid(raw, catalog: Dictionary) -> bool:
	if not raw is Dictionary: return false
	if raw.has("quality_auto") and not raw.quality_auto is bool:return false
	var ids: Array = []
	for car in catalog.cars: ids.append(car.id)
	var enums = {"car":ids,"quality":["low","medium","high","cinematic"],"camera":["chase","hood","cockpit","tv"],"hud":["full","compact","minimal"],"hudMode":["full","compact","minimal"],"transmission":["auto","manual"],"frameRate":["auto","30","60"],"hudScale":["normal","large"],"difficulty":["easy","normal","hard","insane"]}
	enums["map_corner"]=preload("res://scripts/presentation/minimap_camera.gd").CORNERS
	for key in enums:
		if raw.has(key) and raw[key] not in enums[key]: return false
	if raw.has("fps") and (not Telemetry._finite(raw.fps) or float(raw.fps) not in [0.0,30.0,60.0,120.0]): return false
	if raw.has("radio_station") and raw.radio_station not in [0,1,2,3]: return false
	if raw.has("radio_tracks"):
		if not raw.radio_tracks is Array or raw.radio_tracks.size()!=3: return false
		for slot in raw.radio_tracks.size():
			if not RadioCatalog.valid_index(slot,raw.radio_tracks[slot]): return false
	for key in ["master","engine","tyres","music","radio","ui","volume","engineVolume","roadVolume","uiVolume"]:
		if raw.has(key) and (not Telemetry._finite(raw[key]) or raw[key] < 0 or raw[key] > 1): return false
	if raw.has("hud_scale") and (not Telemetry._finite(raw.hud_scale) or raw.hud_scale < 0.5 or raw.hud_scale > 2): return false
	for key in ["reduced_motion","touch","muted","map_zoom","map_rotate"]:
		if raw.has(key) and not raw[key] is bool: return false
	var track_ids: Array = []
	for track in catalog.tracks: track_ids.append(track.id)
	for key in ["track_id","trackId"]:
		if raw.has(key) and raw[key] not in track_ids: return false
	if raw.has("laps") and (not Telemetry._finite(raw.laps) or raw.laps < 1 or raw.laps > 8): return false
	if raw.has("opponents") and (not Telemetry._finite(raw.opponents) or raw.opponents < 0 or raw.opponents > 7): return false
	return true

static func _settings(raw: Dictionary, current: Dictionary) -> Dictionary:
	var output = current.duplicate(true)
	output.merge(raw,true)
	if raw.has("quality") and not raw.has("quality_auto"):output.quality_auto=false
	var mapping = {"hudMode":"hud","volume":"master","engineVolume":"engine","roadVolume":"tyres","uiVolume":"ui","trackId":"track_id"}
	for key in mapping:
		if raw.has(key) and not raw.has(mapping[key]): output[mapping[key]] = raw[key]
	if raw.has("frameRate") and not raw.has("fps"): output.fps = 60 if str(raw.frameRate) == "auto" else int(raw.frameRate)
	if raw.has("hudScale") and not raw.has("hud_scale"): output.hud_scale = 1.25 if raw.hudScale == "large" else 1.0
	return output

static func _practice_valid(raw) -> bool:
	if not raw is Dictionary or raw.get("version") != 1 or not raw.get("records") is Array or raw.records.size() > 8: return false
	if JSON.stringify(raw).length() > 1800000: return false
	for record in raw.records:
		if Telemetry._decode(record).is_empty(): return false
	return true

static func transact_files(writes: Array, operations: Dictionary = {}) -> Dictionary:
	# The filesystem callbacks are optional failure-injection seams; production uses real files.
	# Stage and flush ALL bytes before moving any current file. Rollback only renames backups.
	var jobs: Array = []
	var seen: Array = []
	var nonce = str(Time.get_ticks_usec())
	for write in writes:
		if not write is Dictionary or not write.get("path") is String or not write.get("payload") is String: return _transaction_error("invalid-targets",true,[])
		var target = ProjectSettings.globalize_path(write.path).simplify_path()
		var identity = target.to_lower() if OS.get_name() == "Windows" else target
		if identity in seen: return _transaction_error("invalid-targets",true,[])
		seen.append(identity)
		jobs.append({"path":target,"payload":write.payload,"stage":target+".import-stage-"+nonce,"backup":target+".import-backup-"+nonce,"existed":_fs_exists(target,operations),"backed_up":false,"published":false})
	for job in jobs:
		if _fs_exists(job.stage,operations) or _fs_exists(job.backup,operations) or not _fs_write(job.stage,job.payload,operations):
			_cleanup_stages(jobs,operations)
			return _transaction_error("staging-failed",true,[])
	for job in jobs:
		if job.existed:
			if _fs_rename(job.path,job.backup,operations) != OK: return _recover_transaction(jobs,operations)
			job.backed_up = true
		if _fs_rename(job.stage,job.path,operations) != OK: return _recover_transaction(jobs,operations)
		job.published = true
	# Every new file is complete. Preserve prior files as ordinary .bak copies when possible.
	# Backup housekeeping cannot invalidate a successfully committed import; keep an unrotated
	# transaction backup if the filesystem refuses to remove/replace an older .bak.
	var retained: Array = []
	for job in jobs:
		if not job.backed_up: continue
		var ordinary_backup = job.path+".bak"
		if _fs_exists(ordinary_backup,operations) and _fs_remove(ordinary_backup,operations) != OK:
			retained.append({"path":job.path,"backup":job.backup})
			continue
		if _fs_rename(job.backup,ordinary_backup,operations) != OK: retained.append({"path":job.path,"backup":job.backup})
	return {"ok":true,"rollback_ok":true,"recovery":retained}

static func _recover_transaction(jobs: Array, operations: Dictionary) -> Dictionary:
	var restored = true
	var recovery: Array = []
	for index in range(jobs.size()-1,-1,-1):
		var job = jobs[index]
		if job.published and _fs_exists(job.path,operations):
			if _fs_remove(job.path,operations) != OK:
				restored = false
				if job.backed_up: recovery.append({"path":job.path,"backup":job.backup})
				continue
		if job.backed_up:
			if _fs_rename(job.backup,job.path,operations) != OK:
				restored = false
				recovery.append({"path":job.path,"backup":job.backup})
	_cleanup_stages(jobs,operations)
	return _transaction_error("commit-failed" if restored else "rollback-failed",restored,recovery)

static func _transaction_error(reason: String, rollback_ok: bool, recovery: Array) -> Dictionary:
	var message = "Не удалось подготовить все файлы. Импорт отменён; текущее сохранение не изменено."
	if reason == "commit-failed": message = "Не удалось записать все данные. Предыдущие файлы восстановлены; импорт отменён."
	if not rollback_ok: message = "Импорт не завершён: часть файлов не удалось восстановить. Полные предыдущие копии сохранены рядом с файлами игры для восстановления."
	return {"ok":false,"reason":reason,"rollback_ok":rollback_ok,"recovery":recovery,"message":message}

static func _cleanup_stages(jobs: Array, operations: Dictionary) -> void:
	for job in jobs:
		if _fs_exists(job.stage,operations): _fs_remove(job.stage,operations)

static func _fs_exists(path: String, operations: Dictionary) -> bool:
	var callback = operations.get("exists")
	return bool(callback.call(path)) if callback is Callable and callback.is_valid() else FileAccess.file_exists(path)

static func _fs_write(path: String, payload: String, operations: Dictionary) -> bool:
	var callback = operations.get("write")
	return bool(callback.call(path,payload)) if callback is Callable and callback.is_valid() else _stage_write(path,payload)

static func _fs_rename(source: String, target: String, operations: Dictionary) -> Error:
	var callback = operations.get("rename")
	return callback.call(source,target) if callback is Callable and callback.is_valid() else DirAccess.rename_absolute(source,target)

static func _fs_remove(path: String, operations: Dictionary) -> Error:
	var callback = operations.get("remove")
	return callback.call(path) if callback is Callable and callback.is_valid() else DirAccess.remove_absolute(path)

static func _stage_write(path: String, payload: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return false
	var file = FileAccess.open(path,FileAccess.WRITE)
	if not file: return false
	file.store_string(payload)
	file.flush()
	var okay = file.get_error() == OK
	file.close()
	return okay

static func _write_atomic(path: String, payload: String) -> bool:
	var absolute = ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir()) != OK: return false
	var file = FileAccess.open(absolute+".tmp",FileAccess.WRITE)
	if not file: return false
	file.store_string(payload)
	file.flush()
	var okay = file.get_error() == OK
	file.close()
	if not okay: return false
	var existed = FileAccess.file_exists(absolute)
	if existed:
		if FileAccess.file_exists(absolute+".bak"): DirAccess.remove_absolute(absolute+".bak")
		if DirAccess.rename_absolute(absolute,absolute+".bak") != OK: return false
	if DirAccess.rename_absolute(absolute+".tmp",absolute) != OK:
		if existed: DirAccess.rename_absolute(absolute+".bak",absolute)
		return false
	return true

static func _failure(message: String) -> Dictionary:
	return {"ok":false,"message":message}
