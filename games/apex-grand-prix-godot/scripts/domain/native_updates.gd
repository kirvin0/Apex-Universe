extends Node
## A launcher session is scoped to one running executable. Only the local
## launcher may fetch main, build the game or switch the installed package.
signal changed

const RELEASES := "https://github.com/kirvin0/Apex-Universe/releases"
const LATEST := "https://api.github.com/repos/kirvin0/Apex-Universe/releases/latest"
const BUSY := ["checking","downloading","building"]
const STATES := ["current","available","ready","failed","offline","blocked","busy"]
const PREFIX := "--apex-session="
var version := str(ProjectSettings.get_setting("application/config/version",""))
var running := ""
var target := ""
var state := "idle"
var directory := ""
var checked_at := 0
var _last_report := ""
var _deadline := 0
var _elapsed := 0.0
var _http: HTTPRequest

func _ready() -> void:
	set_process(false)
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with(PREFIX): continue
		var key := arg.trim_prefix(PREFIX)
		var id := key.trim_prefix("apex-session-")
		if key == id or id.length() != 32 or not id.is_valid_hex_number(false) or id.begins_with("-") or id.begins_with("+"): continue
		var base := OS.get_executable_path().get_base_dir()
		if OS.get_name() == "macOS":
			# release-*/APEX Grand Prix.app/Contents/MacOS → build store.
			for i in 4: base = base.get_base_dir()
		attach(base.path_join(key))
		return

func attach(folder: String) -> void:
	if not FileAccess.file_exists(folder.path_join("state.json")): return
	directory = folder
	_begin("checking")
	_read_status()

func _begin(phase: String) -> void:
	state = phase
	_deadline = Time.get_ticks_msec() + (2000000 if phase == "building" else 900000 if phase == "downloading" else 120000)
	set_process(true)
	changed.emit()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < .45: return
	_elapsed = 0
	_read_status()
	if state in BUSY and Time.get_ticks_msec() > _deadline:
		_finish("failed")
		# A slow fetch can complete after the retry button appears.
		if not directory.is_empty(): set_process(true)

func _read_status() -> void:
	if directory.is_empty() or FileAccess.file_exists(directory.path_join("request.txt")): return
	var file := FileAccess.open(directory.path_join("state.json"),FileAccess.READ)
	if not file or file.get_length() > 4096: return
	var data := file.get_as_text()
	file.close()
	if data == _last_report: return
	var report = JSON.parse_string(data)
	if not report is Dictionary: return
	var phase := str(report.get("state",""))
	if phase not in BUSY and phase not in STATES: return
	_last_report = data
	running = str(report.get("running","")).left(8)
	var next := str(report.get("version","")).left(20)
	target = next if not next.is_empty() and next != version else str(report.get("revision","")).left(8)
	if phase in BUSY:
		_begin(phase)
	else:
		_finish(phase,int(report.get("timestamp",0)))

func _finish(result: String, when: int = 0) -> void:
	state = result
	checked_at = when if when > 0 else int(Time.get_unix_time_from_system())
	set_process(false)
	changed.emit()

func _send(filename: String, text: String) -> bool:
	if directory.is_empty(): return false
	var path := directory.path_join(filename)
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file: return false
	file.store_string(text)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path+".tmp",path) == OK

func request() -> void:
	if state in BUSY or state == "ready": return
	if directory.is_empty():
		if state == "release":
			if OS.shell_open(RELEASES) != OK: _finish("failed")
			return
		_check_release()
		return
	var action := "install" if state == "available" else "check"
	if _send("request.txt",action):
		_last_report = ""
		_begin("checking")
	else:
		_finish("failed")

func restart_after_exit() -> bool:
	return state == "ready" and _send("restart","restart")

func _check_release() -> void:
	if not _http:
		_http = HTTPRequest.new()
		_http.timeout = 12.0
		_http.body_size_limit = 1048576
		add_child(_http)
		_http.request_completed.connect(_on_release)
	_begin("checking")
	if _http.request(LATEST,["Accept: application/vnd.github+json","User-Agent: APEX-Grand-Prix"]) != OK:
		_finish("offline")

func _on_release(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_finish("offline")
		return
	var payload = JSON.parse_string(body.get_string_from_utf8())
	var tag := str(payload.get("tag_name","")).trim_prefix("v") if payload is Dictionary else ""
	if not _valid_version(tag) or not _valid_version(version):
		_finish("failed")
		return
	target = tag
	var incoming := tag.split(".")
	var installed := version.split(".")
	for i in 3:
		if int(incoming[i]) == int(installed[i]): continue
		_finish("release" if int(incoming[i]) > int(installed[i]) else "current")
		return
	_finish("current")

static func _valid_version(value: String) -> bool:
	var parts := value.split(".")
	if parts.size() != 3: return false
	for part in parts:
		if not part.is_valid_int() or part.begins_with("+") or part.begins_with("-") or part.length()>8: return false
	return true

func caption() -> String:
	match state:
		"available": return "Обновить"
		"release": return "Открыть релизы"
		"ready": return "Перезапустить"
		"checking": return "Проверяем…"
		"downloading": return "Загружаем…"
		"building": return "Собираем…"
		"blocked","failed","offline","busy": return "Повторить"
		_: return "Проверить обновления"

func description() -> String:
	match state:
		"checking": return "Проверяем обновления на GitHub"
		"downloading": return "Загружаем файлы в фоне. Можно играть"
		"building": return "Готовим сборку %s. Можно играть" % target
		"available": return "Доступна версия %s" % target
		"ready": return "Версия %s готова к запуску" % target
		"release": return "Доступен новый релиз %s" % target
		"blocked": return "Обновление остановлено. Проверьте правки и ветку main"
		"failed": return "Не удалось обновить игру. Установленная версия доступна"
		"offline": return "Нет связи с GitHub. Можно играть без сети"
		"busy": return "Уже идёт другая проверка. Повторите позже"
		"current":
			var stamp := Time.get_datetime_dict_from_unix_time(checked_at+int(Time.get_time_zone_from_system().bias)*60)
			var label := "Новых релизов нет" if directory.is_empty() else "Установлена последняя версия   ·   Автопроверка при запуске"
			return "%s   ·   %02d:%02d" % [label,stamp.hour,stamp.minute]
		_: return "Проверка опубликованных релизов GitHub"
