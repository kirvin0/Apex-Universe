extends RefCounted

const Transfer = preload("res://scripts/presentation/save_transfer.gd")
var root: String
var state := {"version":1,"active":"","players":{}}
var readable := true

func _init(directory: String = "user://") -> void:
	root = directory

func load_index() -> void:
	var index := root.path_join("accounts.json")
	readable = true
	for path in [index,index+".bak"]:
		if not FileAccess.file_exists(path): continue
		readable = false
		var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not raw is Dictionary or raw.get("version") != 1 or not raw.get("players") is Dictionary: continue
		var valid := true
		for id in raw.players:
			if not valid_id(id) or not valid_name(raw.players[id]): valid = false
		if not valid or (raw.get("active") != "" and not raw.players.has(raw.get("active"))): continue
		state = raw
		readable = true
		return

static func valid_id(id) -> bool:
	return id is String and id.length() == 32 and id.is_valid_hex_number(false) and id == id.to_lower() and not id.begins_with("-") and not id.begins_with("+")

static func valid_name(value) -> bool:
	if not value is String or value.strip_edges().is_empty() or value.length() > 28: return false
	for index in value.length():
		if value.unicode_at(index) < 32: return false
	return true

func display_name() -> String:
	return str(state.players.get(state.active,"Гость"))

func directory_for(id: String) -> String:
	return root if id.is_empty() else root.path_join("players").path_join(id)

func select(id: String) -> Dictionary:
	if not id.is_empty() and not state.players.has(id):
		return {"ok":false,"message":"Профиль не найден."}
	var next := state.duplicate(true)
	next.active = id
	return _commit(next,[])

func create_player(player_name: String, career: Dictionary, preferences: Dictionary, practice: Dictionary, restore_id: String = "", cloud_link: Dictionary = {}) -> Dictionary:
	player_name = player_name.strip_edges()
	if not valid_name(player_name): return {"ok":false,"message":"Введи имя пилота длиной до 28 символов."}
	var id := restore_id if not restore_id.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode()
	if not valid_id(id): return {"ok":false,"message":"Некорректный ID профиля."}
	if state.players.has(id) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory_for(id))):
		return {"ok":false,"message":"Этот профиль уже есть на устройстве."}
	for existing in state.players.values():
		if str(existing).nocasecmp_to(player_name) == 0: return {"ok":false,"message":"Пилот с таким именем уже есть."}
	var next := state.duplicate(true)
	next.players[id] = player_name
	next.active = id
	var directory := directory_for(id)
	var writes := [
		{"path":directory.path_join("profile.json"),"payload":JSON.stringify(career)},
		{"path":directory.path_join("settings.json"),"payload":JSON.stringify(preferences)},
		{"path":directory.path_join("practice-history.json"),"payload":JSON.stringify(practice)}]
	if not cloud_link.is_empty():
		writes.append({"path":directory.path_join("pilot-cloud.json"),"payload":JSON.stringify(cloud_link)})
	return _commit(next,writes)

func _commit(next: Dictionary, writes: Array) -> Dictionary:
	if not readable: return {"ok":false,"message":"Не удалось прочитать список профилей."}
	writes.append({"path":root.path_join("accounts.json"),"payload":JSON.stringify(next)})
	var result := Transfer.transact_files(writes)
	if result.ok: state = next
	return result
