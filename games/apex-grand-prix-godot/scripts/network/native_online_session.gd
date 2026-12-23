class_name NativeOnlineSession
extends RefCounted

const Link = preload("res://scripts/network/native_net_link.gd")
const Convoy=preload("res://scripts/network/valley_convoy.gd")
var valley:=false
var entitlement
const NetRace = preload("res://scripts/network/native_net_race.gd")
const RivalField = preload("res://scripts/driving/rival_field.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const Pool = preload("res://scripts/network/relay_pool.gd")
const DEFAULT_URL := "" # No explicit URL = automatic relay selection.
var relays: Array = Pool.ENDPOINTS.duplicate()
signal status_changed(status: String)
signal roster_changed(roster: Dictionary)
signal rooms_changed(rooms: Array)
signal race_ready
signal leader_changed(is_leader:bool)
var catalog: Dictionary = {}
var race
var link
var net
var _browsers: Array = []
var _browse_ok := false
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
	get: return not valley and net!=null and ((role=="host" and not net.dedicated) or not net.roster.is_empty())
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

func _use_traccia():
	link.use_traccia(entitlement)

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
	var special:bool=config.get("car_id")=="traccia"
	if special and (not entitlement or not entitlement.available() or not config.get("server_url","").is_empty()):
		role=""
		_status("owner-required")
		return false
	var car_spec := _car(str(config.get("car_id","aurora")))
	if special:car_spec=preload("res://traccia/spec.gd").build()
	var track_data := _track(str(config.get("track_id","apex-park")))
	if car_spec.is_empty() or track_data.is_empty():
		_status("missing-catalog")
		return false
	if valley:
		config.car_id=car_spec.id
		link=Link.new({"url":config.get("server_url",DEFAULT_URL),"role":role,"room":room,"name":config.get("name","Пилот"),"title":Convoy.TITLE,"relays":relays,"handoff":true,"terrain":true,"pongTimeout":12000})
		if special:
			_use_traccia()
			config.owner=entitlement.seat
		net=Convoy.new(link,catalog,config)
		net.status_changed.connect(_status)
		net.roster_changed.connect(_roster_changed)
		link.leadership_changed.connect(_leadership)
		link.closed.connect(_closed)
		_status("connecting")
		return link.open()
	var race_settings := {"mode":config.get("mode",track_data.get("mode","circuit")),"laps":config.get("laps",3),"opponents":config.get("opponents",0),
		"difficulty":config.get("difficulty","normal"),"transmission":config.get("transmission","auto"),"player_name":config.get("name","игрок")}
	if role=="host" and int(race_settings.opponents)>0:
		race_settings.pilot_paint=config.get("paint",0)
		race_settings.opponent_specs=RivalField.roster(catalog,car_spec,track_data,{},true)
	race=Race.create(car_spec,track_data,race_settings)
	var routes:=relays.duplicate()
	if routes==Pool.ENDPOINTS:routes.push_front(Pool.RACE_URL)
	var offer:={"track":track_data.id,"car":car_spec.id,"laps":race_settings.laps,"bots":race_settings.opponents,
		"tier":race_settings.difficulty,"manual":race_settings.transmission=="manual","paint":config.get("paint",0),
		"play":config.get("host_plays",true)}
	link=Link.new({"url":config.get("server_url",DEFAULT_URL),"role":role,"room":room,"name":config.get("name","игрок"),"title":config.get("title","MOTERRAIN"),"relays":routes,"handoff":true,"race_offer":offer})
	if special:_use_traccia()
	net=NetRace.new(race,link,catalog,{"role":role,"sync_grid":config.get("sync_grid",false),"car":car_spec.id,"paint":config.get("paint",0),"style":config.get("style",0),"host_plays":config.get("host_plays",true)})
	net.status_changed.connect(_status)
	net.roster_changed.connect(_roster_changed)
	link.leadership_changed.connect(_leadership)
	link.welcome_received.connect(_welcome)
	link.closed.connect(_closed)
	race.state_changed.connect(_race_state_changed)
	_announced_race=false
	_status("connecting")
	return link.open()

func last_participant() -> bool:
	# Spectators count. AI cars and empty grid positions do not.
	if role!="host" or not connected or net==null:return false
	if not valley and net.dedicated:return net.participants==1
	return net.sources.is_empty() if valley else net.seats.is_empty()

func _leadership(message: Dictionary) -> void:
	role=message.role
	if not valley and net.dedicated:
		# Only start/rematch permissions move. Physics never changes hands.
		leader_changed.emit(role=="host")
		_status("waiting" if race.state=="idle" else race.state)
		return
	if role=="host":
		config.host_plays=true
		net.take_over(message.get("peers",[]))
		_status(("racing" if net.launched else "waiting") if valley else ("waiting" if race.state=="idle" else race.state))
	else:
		net.follow_leader(message.get("returning",false))
	if not message.get("resumed",false):leader_changed.emit(role=="host")

func _welcome(_message: Dictionary) -> void:
	if net.dedicated:
		_status("joining")
		return
	_status((race.state if race.state in ["racing","countdown","paused"] else "waiting") if role=="host" else "joining")
	if role=="host": _roster_changed(net.roster_message())

func _closed(info: Dictionary) -> void:
	error_text=str(info.get("why",""))
	_status(str(info.get("reason","closed")))

func _roster_changed(value: Dictionary) -> void:
	roster=value
	roster_changed.emit(value)
	if not valley and (role=="client" or net.dedicated): _status("waiting" if race.state=="idle" else race.state)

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
	if not _browsers.is_empty():
		_browse_elapsed+=dt
		for browser in _browsers.duplicate():
			browser.poll(dt)
		if _browse_elapsed>55.0 and not _browsers.is_empty():
			_stop_browsing()
			if not _browse_ok and net==null:_status("browse-timeout")

func _stop_browsing() -> void:
	for browser in _browsers:browser.close()
	_browsers.clear()

func refresh_rooms(server_url: String = DEFAULT_URL) -> void:
	_stop_browsing()
	_browse_ok=false
	_browse_elapsed=0.
	var addresses: Array = relays.duplicate() if server_url.is_empty() else [server_url]
	if addresses==Pool.ENDPOINTS:addresses.push_front(Pool.RACE_URL)
	for endpoint in addresses:
		var browser:=Link.new({"url":endpoint,"browse":true,"autoReconnect":false})
		_browsers.append(browser)
		browser.opened.connect(browser.request_rooms)
		browser.rooms_received.connect(_rooms_received.bind(endpoint))
		browser.closed.connect(_browse_closed.bind(endpoint))
	for browser in _browsers.duplicate():browser.open()

func _finish_browser(endpoint: String) -> void:
	for browser in _browsers:
		if browser.url==endpoint:
			browser.close()
			_browsers.erase(browser)
			return

func _rooms_received(values: Array,_meta: Dictionary,endpoint: String) -> void:
	_finish_browser(endpoint)
	if not _browse_ok:rooms=[]
	_browse_ok=true
	for entry in values:
		if entry is Dictionary and not rooms.has(entry):rooms.append(entry.duplicate(true))
	rooms_changed.emit(rooms)

func _browse_closed(_info: Dictionary,endpoint: String) -> void:
	_finish_browser(endpoint)
	if net==null and _browsers.is_empty() and not _browse_ok:_status("browse-failed")

func update_paint(value:int,style:int=0)->void:
	if not net or valley:return
	config.paint=clampi(value,0,9)
	config.style=style
	net.set_paint(config.paint,style)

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
	_stop_browsing()
	net=null
	valley=false
	link=null
	race=null
	roster={}
	role=""
	room=""
	_announced_race=false
	_status("off")
