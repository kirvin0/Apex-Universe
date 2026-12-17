class_name NativeOnlineSession
extends RefCounted

const Link = preload("res://scripts/network/native_net_link.gd")
const Convoy=preload("res://scripts/network/valley_convoy.gd")
var valley:=false
const NetRace = preload("res://scripts/network/native_net_race.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const DEFAULT_URL := "wss://apex-grand-prix-ojc8.onrender.com/ws"
signal status_changed(status: String)
signal roster_changed(roster: Dictionary)
signal rooms_changed(rooms: Array)
signal race_ready
var catalog: Dictionary = {}
var race
var link
var net
var browser_link
var role := ""
var room := ""
var status := "off"
var error_text := ""
var config: Dictionary = {}
var rooms: Array = []
var roster: Dictionary = {}
var _announced_race := false
var _browse_elapsed := 0.0
var ready: bool:
	get: return not valley and net!=null and (role=="host" or not net.roster.is_empty())
var connected: bool:
	get: return link!=null and link.online and not link.welcome.is_empty()

func _init(data_catalog: Dictionary = {}) -> void:
	catalog=data_catalog

func _status(value: String) -> void:
	status=value
	status_changed.emit(value)

func _car(id_value: String) -> Dictionary:
	for spec in catalog.get("cars",[]):
		if spec.id==id_value: return spec
	return catalog.cars[0] if not catalog.get("cars",[]).is_empty() else {}

func _track(id_value: String) -> Dictionary:
	for entry in catalog.get("tracks",[]):
		if entry.id==id_value: return entry
	return catalog.tracks[0] if not catalog.get("tracks",[]).is_empty() else {}

func selected_car() -> Dictionary:
	return race.player.spec if race!=null and race.player!=null else _car(str(config.get("car_id","aurora")))

func selected_track() -> Dictionary:
	return _track(race.track.id if race!=null else str(config.get("track_id","apex-park")))

func host(options: Dictionary = {}) -> bool:
	return _connect("host",options)

func join(options: Dictionary = {}) -> bool:
	return _connect("client",options)

func _connect(role_value: String,options: Dictionary) -> bool:
	leave()
	config=options.duplicate(true)
	error_text=""
	role=role_value
	room=str(config.get("room","")).strip_edges().to_upper().left(8)
	valley=config.get("mode")=="roam" if role=="host" else room.begins_with("V-")
	if role=="host" and room.is_empty():room="V-"+Link.room_code(6) if valley else Link.room_code()
	if room.length()<4:
		_status("invalid-room")
		return false
	var car_spec := _car(str(config.get("car_id","aurora")))
	var track_data := _track(str(config.get("track_id","apex-park")))
	if car_spec.is_empty() or track_data.is_empty():
		_status("missing-catalog")
		return false
	if valley:
		config.car_id=car_spec.id
		link=Link.new({"url":config.get("server_url",DEFAULT_URL),"role":role,"room":room,"name":config.get("name","Пилот"),"title":Convoy.TITLE,"terrain":true,"pongTimeout":12000})
		net=Convoy.new(link,catalog,config)
		net.status_changed.connect(_status)
		net.roster_changed.connect(_roster_changed)
		link.closed.connect(_closed)
		_status("connecting")
		return link.open()
	var race_settings := {"mode":config.get("mode",track_data.get("mode","circuit")),"laps":config.get("laps",3),"opponents":config.get("opponents",0),
		"difficulty":config.get("difficulty","normal"),"transmission":config.get("transmission","auto"),"player_name":config.get("name","игрок"),"opponent_specs":catalog.get("cars",[])}
	race=Race.create(car_spec,track_data,race_settings)
	link=Link.new({"url":config.get("server_url",DEFAULT_URL),"role":role,"room":room,"name":config.get("name","игрок"),"title":config.get("title","APEX Grand Prix")})
	net=NetRace.new(race,link,catalog,{"role":role,"sync_grid":config.get("sync_grid",false),"car":car_spec.id,"paint":config.get("paint",0),"host_plays":config.get("host_plays",true)})
	net.status_changed.connect(_status)
	net.roster_changed.connect(_roster_changed)
	link.welcome_received.connect(_welcome)
	link.closed.connect(_closed)
	race.state_changed.connect(_race_state_changed)
	_announced_race=false
	_status("connecting")
	return link.open()

func _welcome(_message: Dictionary) -> void:
	_status("waiting" if role=="host" else "joining")
	if role=="host": _roster_changed(net.roster_message())

func _closed(info: Dictionary) -> void:
	error_text=str(info.get("why",""))
	_status(str(info.get("reason","closed")))

func _roster_changed(value: Dictionary) -> void:
	roster=value
	roster_changed.emit(value)
	if role=="client" and not valley: _status("waiting" if race.state=="idle" else race.state)

func _race_state_changed(value: String) -> void:
	if value=="countdown" or value=="racing":
		_status(value)
		if not _announced_race:
			_announced_race=true
			race_ready.emit()
	elif value=="idle":
		_announced_race=false
		_status("waiting")
	elif value=="paused" or value=="finished": _status(value)

func step(dt: float,controls: Dictionary = {}) -> void:
	if net!=null: net.step(dt,controls)
	if browser_link!=null:
		browser_link.poll(dt)
		_browse_elapsed+=dt
		if browser_link!=null and _browse_elapsed>55.0:
			browser_link.close()
			browser_link=null
			if net==null: _status("browse-timeout")

func refresh_rooms(server_url: String = DEFAULT_URL) -> void:
	if browser_link!=null: browser_link.close()
	browser_link=Link.new({"url":server_url,"browse":true,"autoReconnect":false})
	browser_link.opened.connect(_browse_opened)
	browser_link.rooms_received.connect(_rooms_received)
	browser_link.closed.connect(_browse_closed)
	_browse_elapsed=0.0
	browser_link.open()

func _browse_opened() -> void:
	if browser_link!=null: browser_link.request_rooms()

func _rooms_received(values: Array,_meta: Dictionary) -> void:
	rooms=values.duplicate(true)
	rooms_changed.emit(rooms)
	if browser_link!=null:
		browser_link.close()
		browser_link=null

func _browse_closed(_info: Dictionary) -> void:
	if net==null: _status("browse-failed")

func update_paint(value:int)->void:
	if not net or valley:return
	config.paint=clampi(value,0,9)
	net.set_paint(config.paint)

func start() -> void:
	if role=="host" and connected and net!=null: net.start()

func pause() -> void:
	if not valley and net!=null: net.pause()

func resume() -> void:
	if not valley and net!=null: net.resume()

func restart() -> void:
	if net!=null and role=="host": net.start()

func leave() -> void:
	if net!=null: net.stop()
	elif link!=null: link.close()
	if browser_link!=null: browser_link.close()
	net=null
	valley=false
	link=null
	race=null
	browser_link=null
	roster={}
	role=""
	room=""
	_announced_race=false
	_status("off")
