extends SceneTree

class FakeLink extends RefCounted:
	signal msg_received(data: Dictionary,from: int)
	signal welcome_received(data: Dictionary)
	signal peer_changed(data: Dictionary)
	signal host_gone
	var online := true
	var name := "Review"
	func send(_data: Dictionary,_to = "all") -> bool: return true
	func poll(_dt: float) -> void: pass
	func close() -> void: online = false

class SettingsApp extends RefCounted:
	var settings: Dictionary = {"quality":"low","map":true,"hud":"full","camera":"chase","transmission":"auto","hud_scale":1.0}

var failures := 0

func check(value: bool,message: String) -> void:
	print("REVIEW ","PASS " if value else "FAIL ",message)
	if not value: failures += 1

func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var Race = preload("res://scripts/driving/native_race.gd")
	var Network = preload("res://scripts/network/native_net_race.gd")
	var Transfer = preload("res://scripts/presentation/save_transfer.gd")
	var View = preload("res://scripts/presentation/race_view.gd")
	var race = Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0,"transmission":"manual"})
	var network = Network.new(race,FakeLink.new(),catalog,{"role":"host"})
	race.session_stats.distance_meters = 123.0
	race.session_stats.collisions = 2
	network.start()
	check(race.session_stats.distance_meters==0.0 and race.session_stats.collisions==0,"Online restart clears previous race statistics")
	check(Transfer._settings_valid({"track_id":"drag-strip"},catalog),"Native drag preparation is accepted by its save importer")
	var client_race = Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0,"transmission":"manual"})
	client_race.network_role = "client"
	var view = View.new()
	view.app = SettingsApp.new()
	view.sim = client_race
	view.network_session = {"role":"client"}
	view.apply_settings()
	check(client_race.player.manual and client_race.settings.transmission=="manual","Client presentation preserves host transmission rule")
	view.free()
	print("REVIEW_REMAINING: ",failures," failures")
	quit(failures)
