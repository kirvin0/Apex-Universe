extends Node
## A session belongs to one running game. The Mac launcher, the developer
## launcher and the worker bundled in Windows all use the same menu protocol.
signal changed

const RELEASES := "https://github.com/kirvin0/Apex-Universe/releases"
const LATEST := "https://api.github.com/repos/kirvin0/Apex-Universe/releases/latest"
const BUSY := ["checking","scanning","downloading","building","verifying"]
const STATES := ["current","available","ready","failed","offline","blocked","busy",
	"pending","limited","invalid","readonly","activation_failed"]
const WORKER := "res://windows-main/worker.bin"
const REVISION := "res://windows-main/revision.txt"
const PREFIX := "--apex-session="
const RenderProfile = preload("res://scripts/presentation/render_profile.gd")
var version := str(ProjectSettings.get_setting_with_override("application/config/version"))
var running := ""
var target := ""
var state := "idle"
var directory := ""
var checked_at := 0
# The Windows launcher supplies a session. A direct EXE owns its worker.
# Both use the APEX channel, including when a launcher session is attached.
var apex_channel := OS.get_name() == "Windows" and not OS.has_feature("editor")
var windows_main := false
var percent := 0
var download_bytes := 0
var full_bytes := 0
var changed_files := 0
var _worker_pid := -1
var _last_report := ""
var _deadline := 0
var _elapsed := 0.0
var _http: HTTPRequest

func _ready() -> void:
	set_process(false)
	if OS.has_feature("moterrain_local"):
		apex_channel = false
		state = "local"
		return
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
		if not directory.is_empty(): return
	if apex_channel:
		windows_main = true
		_start_windows()

# Only use the copy embedded by the Windows exporter. Verify the local cache
# on every launch. The helper resolves the game path from its parent process.
func _worker_path(base: String) -> String:
	return cached_executable(base,WORKER,"ApexUpdate")

static func cached_executable(base:String,resource:String,prefix:String)->String:
	if not FileAccess.file_exists(resource): return ""
	var digest := FileAccess.get_sha256(resource)
	if digest.length()!=64: return ""
	var dest := base.path_join(prefix+"-"+digest+".exe")
	if FileAccess.file_exists(dest) and FileAccess.get_sha256(dest)==digest: return dest
	var stage := dest+".tmp-"+str(OS.get_process_id())
	var file := FileAccess.open(stage,FileAccess.WRITE)
	if not file: return ""
	file.store_buffer(FileAccess.get_file_as_bytes(resource))
	file.close()
	if FileAccess.get_sha256(stage)!=digest or DirAccess.rename_absolute(stage,dest)!=OK:
		DirAccess.remove_absolute(stage)
	if FileAccess.file_exists(dest) and FileAccess.get_sha256(dest)==digest: return dest
	return ""

func _start_windows() -> void:
	_worker_pid = -1
	directory = ""
	_last_report = ""
	var revision := FileAccess.get_file_as_string(REVISION).strip_edges()
	if revision.length()!=40 or not revision.is_valid_hex_number(false):
		_finish("invalid")
		return
	running = revision.left(8)
	var base := OS.get_cache_dir().path_join("APEX Grand Prix/windows-main")
	var key := "apex-session-"+Crypto.new().generate_random_bytes(16).hex_encode()
	if DirAccess.make_dir_recursive_absolute(base.path_join(key))!=OK:
		_finish("readonly")
		return
	var worker := _worker_path(base)
	if not worker.is_empty():
		_worker_pid = OS.create_process(worker,[key,revision,version],false)
	if _worker_pid<=0:
		DirAccess.remove_absolute(base.path_join(key))
		_finish("failed")
		return
	directory = base.path_join(key)
	_begin("checking")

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
	if windows_main and state in BUSY and not OS.is_process_running(_worker_pid):
		_finish("failed")
		return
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
	percent = clampi(int(report.get("percent",0)),0,100)
	download_bytes = maxi(0,int(report.get("bytes",0)))
	full_bytes = maxi(0,int(report.get("full_bytes",0)))
	changed_files = maxi(0,int(report.get("files",0)))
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
	if OS.has_feature("moterrain_local"): return
	if state in BUSY or state == "ready": return
	if windows_main and (_worker_pid<=0 or not OS.is_process_running(_worker_pid)):
		_start_windows()
		return
	if directory.is_empty():
		if apex_channel:
			windows_main = true
			_start_windows()
			return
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

func request_renderer_restart()->bool:
	return not windows_main and _send("renderer-restart","renderer")

func restart_after_exit() -> bool:
	if windows_main and (_worker_pid<=0 or not OS.is_process_running(_worker_pid)): return false
	return state == "ready" and _send("restart","restart")

func _check_release() -> void:
	if not _http:
		_http = HTTPRequest.new()
		_http.timeout = 12.0
		_http.body_size_limit = 1048576
		add_child(_http)
		_http.request_completed.connect(_on_release)
	_begin("checking")
	if _http.request(LATEST,["Accept: application/vnd.github+json","User-Agent: MOTERRAIN-Grand-Prix"]) != OK:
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
		"checking","verifying": return "Проверяем…"
		"scanning": return "Сравниваем…"
		"downloading": return "Загрузка   %d %%" % percent if download_bytes>0 else "Загружаем…"
		"building": return "Собираем…"
		"blocked","failed","offline","busy","limited","invalid","readonly","activation_failed": return "Повторить"
		_: return "Проверить обновления"

func _download_size() -> String:
	if download_bytes < 1000000: return "%d КБ" % ceili(download_bytes/1000.0)
	if download_bytes < 100000000: return ("%.1f МБ" % (download_bytes/1000000.0)).replace(".",",")
	return "%.0f МБ" % (download_bytes/1000000.0)

func description() -> String:
	if state == "local": return RenderProfile.device_label()
	match state:
		"checking": return "Проверяем обновления на сервере MOTERRAIN" if apex_channel else "Проверяем обновления на GitHub"
		"scanning": return "Сравниваем файлы с версией %s" % target
		"verifying": return "Проверяем целостность новой версии"
		"downloading":
			if download_bytes > 0: return "Загружаем %s в фоне. Можно играть" % _download_size()
			if changed_files > 0: return "Получаем изменения   ·   Файлов — %d" % changed_files
			return "Загружаем файлы в фоне. Можно играть"
		"building":
			if changed_files > 0: return "Собираем %s на Mac   ·   Изменено файлов — %d" % [target,changed_files]
			return "Готовим сборку %s. Можно играть" % target
		"available":
			if full_bytes > 0 and download_bytes == 0: return "Версия %s   ·   Файлы уже на диске" % target
			if full_bytes > 0 and download_bytes == full_bytes: return "Версия %s   ·   Полная загрузка %s" % [target,_download_size()]
			if download_bytes > 0: return "Версия %s   ·   Скачать %s" % [target,_download_size()]
			if changed_files > 0: return "Версия %s   ·   Изменено файлов — %d" % [target,changed_files]
			return "Доступна версия %s" % target
		"pending": return "Новая сборка ещё не опубликована" if apex_channel else "Windows-сборка для %s ещё не опубликована" % target
		"limited": return "Слишком много проверок. Повторите позже"
		"invalid": return "Файл не прошёл проверку. Обновление отменено"
		"readonly": return "Нет доступа к папке. Перенесите игру в папку пользователя"
		"activation_failed": return "Не удалось заменить EXE. Запущена предыдущая версия"
		"ready":
			if changed_files > 0: return "Версия %s готова   ·   Изменено файлов — %d" % [target,changed_files]
			return "Версия %s готова к запуску" % target
		"release": return "Доступен новый релиз %s" % target
		"blocked": return "Обновление остановлено. Проверьте правки и ветку main"
		"failed": return "Не удалось обновить игру. Установленная версия доступна"
		"offline": return "Сервер MOTERRAIN недоступен. Можно играть без сети" if apex_channel else "Нет связи с GitHub. Можно играть без сети"
		"busy": return "Уже идёт другая проверка. Повторите позже"
		"current":
			var stamp := Time.get_datetime_dict_from_unix_time(checked_at+int(Time.get_time_zone_from_system().bias)*60)
			var label := "Новых релизов нет" if directory.is_empty() else "Установлена последняя версия   ·   Автопроверка при запуске"
			return "%s   ·   %02d:%02d" % [label,stamp.hour,stamp.minute]
		_: return "Обновления MOTERRAIN" if apex_channel else "Проверка опубликованных релизов GitHub"
