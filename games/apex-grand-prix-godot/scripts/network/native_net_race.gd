class_name NativeNetRace
extends RefCounted

const Codec = preload("res://scripts/network/native_net_codec.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const Track = preload("res://scripts/driving/native_track.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
signal roster_changed(roster: Dictionary)
signal event_received(event: Dictionary)
signal status_changed(status: String)
var race
var link
var catalog: Dictionary = {}
var options: Dictionary = {}
var role := "host"
# Prediction must use the same rack, tyre and ABS equations at both ends.
const WHEEL_PHYSICS_VERSION := 3
var wheel_physics := false
var last_wheel_sync := -1.0
var host_plays := true
var dedicated:=false
var participants:=0
var seats: Dictionary = {}
var roster: Dictionary = {}
var feeds: Dictionary = {}
var you := 0
var elapsed := 0.0
var last_snap := -1.0
var suspended_seconds:=0.
var host_down := false
var snapshots := 0
var sent := 0
var bytes_sent := 0
var rate := 30.0
var input_rate := 30.0
var lag := 100.0
var auto_lag := true
var jitter := 0.0
var last_stamp := -1
var send_accumulator := 0.0
var input_accumulator := 0.0
var pending_pulses := 0
var prediction=preload("res://scripts/network/native_prediction.gd").new()
var acknowledgments:Dictionary={}
var wants_ack:=false
var hit_serial:=0
var last_hit:=0
# One random handle per play session, sent only to the host. A relay
# connection number changes on a retry and must not identify a driver.
const RETURN_SECONDS:=18.
var return_id:=""
var parked_seats:Dictionary={}
var awaiting_pose:=false
# A synchronized grid is opt-in. Previous builds and dedicated clients which
# never construct a RaceView participate without blocking the new countdown.
const GRID_LIMIT:=45.
var grid_round:=0
var grid_waiters:Dictionary={}
var grid_elapsed:=0.
var ready_request:=0
var waiting_count:=0
var last_controls:=0
var last_host_tick := -1
var active: bool:
	get: return link!=null and link.online and (role=="host" or not roster.is_empty())

func _init(native_race,net_link,data_catalog: Dictionary,opts: Dictionary = {}) -> void:
	race=native_race
	link=net_link
	catalog=data_catalog
	options=opts.duplicate(true)
	role=str(options.get("role","host"))
	host_plays=bool(options.get("host_plays",options.get("hostPlays",true)))
	rate=clampf(float(options.get("rate",30.0)),5.0,60.0)
	input_rate=clampf(float(options.get("inputRate",30.0)),5.0,60.0)
	auto_lag=not options.has("lag")
	lag=clampf(float(options.get("lag",100.0)),0.0,200.0)
	wheel_physics=role=="host"
	race.network_role=role
	race.remote_contact.connect(_send_hit)
	link.msg_received.connect(receive)
	link.peer_changed.connect(_peer_changed)
	link.welcome_received.connect(_welcome)
	link.host_gone.connect(_host_gone)
	if link.has_signal("closed"): link.closed.connect(_link_closed)
	for i in range(race.cars.size()):
		var car=race.cars[i]
		car.network_stock=not wheel_physics
		if car.is_player:
			car.online_driver=true
			car.paint_index=int(_input_scalar(options,"paint",0.,9.))
			car.style_index=Livery.valid(options.get("style"))
		car.nid=1 if car.is_player else 99+i
	if role=="host":
		if not host_plays and race.player!=null:
			race.cars.erase(race.player)
			race.player=race.cars[0] if not race.cars.is_empty() else null
		race._set_state("idle")
	else:
		race._set_state("idle")
		return_id=Crypto.new().generate_random_bytes(16).hex_encode()
		if link.online: send_hello()

func take_over(peers:Array) -> void:
	# Promote the existing simulation. Keep the driver's car, race clock,
	# order, tyres and lap history. Only the departed host loses a car.
	role="host"
	_reset_hits()
	race.network_role=role
	options.role=role
	host_plays=true
	host_down=false
	awaiting_pose=false
	ready_request=0
	waiting_count=0
	grid_waiters.clear()
	seats.clear()
	acknowledgments.clear()
	prediction.reset()
	pending_pulses=0
	race.clock=maxf(race.clock,last_host_tick*.01)
	var connections:Dictionary={}
	for row in peers:
		if row is Array and row.size()==2:connections[int(row[1])]=int(row[0])
	for car in race.cars.duplicate():
		if car==race.player:continue
		if car.online_driver and not connections.has(car.nid):
			race.cars.erase(car)
			continue
		if feeds.has(car.nid):
			var state:Array=feeds[car.nid].buffer.back().value
			if not state.is_empty():
				Codec.apply_pose(car,state)
				Codec.apply_book(car,state,race.track,race.settings.mode)
		car.ghost=false
		car.remote_parked=false
		car.remote=car.online_driver
		if car.remote:
			var id:int=connections[car.nid]
			seats[id]={"id":id,"nid":car.nid,"name":car.driver_name,"car":car.spec.id,"paint":car.paint_index,"style":car.style_index,
				"re":"","sync_grid":false,"wheel_physics":wheel_physics}
			car.remote_age=0.
			car.remote_input={"brake":1.}
			car.manual=not car.powertrain.electric and race.settings.transmission=="manual"
		else:
			car.driver=Driver.new(car,race.track,{"tier":race.settings.difficulty,"seed":car.nid})
			race.ai.append(car.driver)
	feeds.clear()
	for i in race.cars.size():race.cars[i].num=i+1
	if race.state=="paused":race.resume()
	race.resort_standings()
	last_wheel_sync=-1.
	publish()
	broadcast()

func follow_leader(returning:bool) -> void:
	role="client"
	_reset_hits()
	race.network_role=role
	options.role=role
	last_host_tick=-1
	last_snap=-1.
	pending_pulses=0
	ready_request=0
	waiting_count=0
	host_down=true
	feeds.clear()
	prediction.reset()
	if returning:
		return_id=Crypto.new().generate_random_bytes(16).hex_encode()
		parked_seats.clear()
		roster.clear()
		awaiting_pose=true
	else:send_hello()

func _welcome(_message: Dictionary) -> void:
	if _message.get("authority")==1:
		dedicated=true
		role="client"
		race.network_role="client"
		participants=int(_message.get("participants",1))
		if return_id.is_empty():return_id=Crypto.new().generate_random_bytes(16).hex_encode()
	if role=="client": send_hello()
	else: status_changed.emit("waiting")

func _link_closed(info: Dictionary) -> void:
	_reset_hits()
	if role=="client":
		host_down=true
		ready_request=0
		pending_pulses=0
		last_host_tick=-1
		feeds.clear()
		prediction.reset()
		awaiting_pose=true
	else:
		# Peers reconnect with new IDs after a host transport recovery.
		for id in seats.keys():release(id,false)
		publish()
	status_changed.emit(str(info.get("reason","closed")))

func _host_gone() -> void:
	host_down=true
	status_changed.emit("host-gone")

func _peer_changed(message: Dictionary) -> void:
	if role=="host" and message.get("ev","")=="leave": release(int(message.get("id",0)))

func send_hello() -> void:
	var fallback:String=race.player.spec.id if race.player!=null else "aurora"
	var marks=""
	if options.get("car")=="traccia" and link.get("entitlement"):
		marks=preload("res://traccia/signature.gd").pack_curve(link.entitlement.seat)
	link.send({"k":"hey","relief":marks,"re":return_id,"fv":WHEEL_PHYSICS_VERSION,"gr":1 if options.get("sync_grid",false) else 0,"n":link.name,"c":options.get("car",fallback),"p":int(options.get("paint",0)),"style":options.get("style",0)},"host")

const Livery=preload("res://scripts/presentation/livery.gd")

func set_paint(value:int,style:int=0):
	options.style=Livery.valid(style)
	options.paint=clampi(value,0,9)
	if role=="client":
		if link.online:link.send({"k":"meta","p":options.paint,"style":options.style},"host")
	elif race.player and race.player.is_player and (race.player.paint_index!=options.paint or race.player.style_index!=options.style):
		race.player.style_index=options.style
		race.player.paint_index=options.paint
		publish()

func _spec_by_id(id_value: String) -> Dictionary:
	if id_value=="traccia":return preload("res://traccia/spec.gd").build()
	for spec in catalog.get("cars",[]):
		if spec.id==id_value: return spec
	return catalog.cars[0] if not catalog.get("cars",[]).is_empty() else {}

func _track_by_id(id_value: String) -> Dictionary:
	for track_data in catalog.get("tracks",[]):
		if track_data.id==id_value: return track_data
	return catalog.tracks[0] if not catalog.get("tracks",[]).is_empty() else {}

func claim(connection_id: int,meta: Dictionary = {}) -> Dictionary:
	if connection_id<=0: return {}
	if seats.has(connection_id):
		var assigned:Dictionary=seats[connection_id]
		var recovered=meta.get("re")
		if assigned.re.is_empty() and recovered is String and recovered.length()==32 and recovered.is_valid_hex_number(false):
			assigned.re=recovered
			assigned.sync_grid=meta.get("gr",0)==1
			assigned.wheel_physics=meta.get("fv",1)==WHEEL_PHYSICS_VERSION
		publish()
		return seats[connection_id]
	var token=meta.get("re")
	var handle:String=token if token is String and token.length()==32 and token.is_valid_hex_number(false) else ""
	if not handle.is_empty():
		for old in seats.keys():
			if seats[old].re==handle:
				release(old,false)
				break
	var capacity := (1 if host_plays else 2) if race.settings.mode=="drag" else 8
	if seats.size()>=capacity:
		link.send({"k":"full","why":"drag-duel" if capacity==1 else "room-full"},connection_id)
		return {}
	var spec := _spec_by_id(str(meta.get("car","veloce")))
	if spec.is_empty(): return {}
	var seat := {"id":connection_id,"nid":Codec.seat_nid(connection_id),"name":str(meta.get("name","игрок")).left(14),"car":spec.id,"paint":int(_input_scalar(meta,"paint",0.,9.)),"style":Livery.valid(meta.get("style"))}
	# Old clients use the modulo-900 suggestion. A second assignment
	# with the same residue must never replace a currently active pilot.
	while race.car_by_nid(seat.nid)!=null:seat.nid=1000+(int(seat.nid)+1-1000)%900
	seat.re=handle
	seat.sync_grid=meta.get("gr",0)==1
	seat.wheel_physics=meta.get("fv",1)==WHEEL_PHYSICS_VERSION
	seats[connection_id]=seat
	if not seat.wheel_physics: _set_wheel_physics(false)
	var away:Dictionary=parked_seats.get(seat.re,{})
	var recovering:bool=not away.is_empty() and elapsed<away.until and away.car.spec.id==seat.car
	var car=away.car if recovering else Vehicle.new(spec,race.track)
	parked_seats.erase(seat.re)
	if recovering:
		car.remote_age=0.
		car.remote_input={"brake":1.}
		car.remote_pulses=0
		car.remote_parked=false
		if not wheel_physics:car.reset_tyres()
	car.num=race.cars.size()+1
	if car.has_rack:
		car.set_meta("traccia_seat",int(meta.get("owner",0)))
		if preload("res://traccia/signature.gd").valid_curve(meta.get("relief")):car.set_meta("relief",meta.relief)
		car.driver_panel=preload("res://scripts/driving/driver_panel.gd").new(car.spec,car.setup)
	car.nid=seat.nid
	car.driver_name=seat.name
	car.remote=true
	car.online_driver=true
	car.paint_index=seat.paint
	car.style_index=seat.style
	car.network_stock=not wheel_physics
	car.manual=not car.powertrain.electric and race.settings.get("transmission","auto")=="manual"
	if not recovering:
		var frame: Dictionary=race.track.at(race.track.length-36.0-race.cars.size()*15.0)
		var lateral := -3.4 if race.cars.size()%2==0 else 3.4
		if race.settings.mode=="drag":
			frame=race.track.at(race.track.drag_start_s)
			lateral=2.6
		car.place_at(frame.x+frame.rx*lateral,frame.z+frame.rz*lateral,atan2(-frame.tx,frame.tz))
		car.progress=car.surface.s-race.track.length
		if race.settings.mode=="drag" and race.state=="racing": car.started=true
	race.cars.append(car)
	if race.player==null: race.player=car
	publish()
	event({"e":"join","n":seat.name})
	return seat

func _set_wheel_physics(enabled: bool) -> void:
	if wheel_physics==enabled: return
	wheel_physics=enabled
	last_wheel_sync=-1.0
	for car in race.cars:
		car.network_stock=not enabled
		if not enabled: car.reset_tyres()

func release(connection_id: int,notify:bool=true) -> void:
	if not seats.has(connection_id): return
	var seat: Dictionary=seats[connection_id]
	var car=race.car_by_nid(seat.nid)
	if car!=null:
		if not seat.re.is_empty() and race.state in ["racing","paused"] and not car.finished:
			if parked_seats.size()>=8:parked_seats.erase(parked_seats.keys()[0])
			parked_seats[seat.re]={"car":car,"until":elapsed+RETURN_SECONDS}
		race.cars.erase(car)
	if race.player==car:
		race.player=race.cars[0] if not race.cars.is_empty() else null
		if race.player==null: race._set_state("idle")
	acknowledgments.erase(str(seat.nid))
	grid_waiters.erase(connection_id)
	waiting_count=grid_waiters.size()
	seats.erase(connection_id)
	if notify:
		event({"e":"leave","n":seat.name})
		publish()

func roster_message(to_connection: int = 0) -> Dictionary:
	var entries: Array=[]
	for car in race.grid_cars():
		entries.append({"i":car.nid,"k":"r" if car.remote else "l" if car.is_player else "a","n":car.driver_name,"c":car.spec.id,"p":car.paint_index,"style":car.style_index})
		if car.has_rack:
			entries.back().owner=car.get_meta("traccia_seat",0)
			entries.back().relief=car.get_meta("relief","")
	return {"k":"ros","s":entries,"g":{"ack":1,"hits":int(wheel_physics),"fv":WHEEL_PHYSICS_VERSION if wheel_physics else 1,"lp":race.laps,"cd":race.settings.get("difficulty","normal"),"tr":race.settings.get("transmission","auto"),"md":race.settings.mode,"tk":race.track.id,"dm":race.drag_distance_m},"you":null if to_connection<=0 else seats.get(to_connection,{}).get("nid",Codec.seat_nid(to_connection))}

func publish() -> void:
	for connection_id in seats: link.send(roster_message(connection_id),connection_id)
	roster_changed.emit(roster_message())

func event(data: Dictionary) -> void:
	var payload := data.duplicate()
	payload.k="ev"
	link.send(payload)
	event_received.emit(payload)

func command(command_value: String,extra: Dictionary = {}) -> void:
	var payload := extra.duplicate()
	payload.merge({"k":"c","c":command_value},true)
	link.send(payload)

func start(skip_countdown: bool = false) -> void:
	if dedicated:
		if link.role=="host" and not roster.is_empty():link.send({"k":"manage","action":"start"},"host")
		return
	if role!="host" or race.cars.is_empty(): return
	var compatible := true
	for seat in seats.values():
		if not seat.wheel_physics: compatible=false
	if compatible!=wheel_physics:
		_set_wheel_physics(compatible)
		publish()
	last_wheel_sync=-1.0
	parked_seats.clear()
	acknowledgments.clear()
	race.clock=0.0
	race.race_clock=0.0
	race.accumulator=0.0
	race.lap_clock=0.0
	race.drag_go_at=0.0
	race.session_stats={"distance_meters":0.0,"off_track_seconds":0.0,"drift_seconds":0.0,"top_speed_kmh":0.0,"resets":0,"collisions":0,"last_collision_clock":-10.0}
	race.telemetry.clear()
	race.thermal_frames.clear()
	race.telemetry_clock=0.0
	race.lights=0
	race.light_timer=0.0
	race.lights_out=false
	race.place_on_grid()
	grid_round+=1
	grid_waiters.clear()
	grid_elapsed=0.
	if not skip_countdown and options.get("sync_grid",false):
		for peer in seats:
			if seats[peer].sync_grid:grid_waiters[peer]=true
	waiting_count=grid_waiters.size()
	command("grid",{"rd":grid_round if waiting_count else 0})
	race._set_state("countdown")
	if skip_countdown: race.begin_racing()
	broadcast()

func ready_to_drive()->void:
	# Called only by a running, fully built view, also on a rematch.
	if role=="client" and ready_request>0 and link.online:
		if link.send({"k":"ready","rd":ready_request},"host"):ready_request=0

func pause() -> void:
	if dedicated:
		if link.role=="host":link.send({"k":"manage","action":"pause"},"host")
		return
	if role=="host" and race.state=="racing":
		race.pause()
		command("pause")
		broadcast()

func resume() -> void:
	if dedicated:
		if link.role=="host":link.send({"k":"manage","action":"resume"},"host")
		return
	if role=="host" and race.state=="paused":
		race.resume()
		command("resume")
		broadcast()

func menu() -> void:
	parked_seats.clear()
	grid_waiters.clear()
	waiting_count=0
	if role=="host":
		race._set_state("idle")
		command("menu")
		broadcast()

func receive(data: Dictionary,from: int = 0) -> void:
	if role=="host": _receive_host(data,from)
	else: _receive_client(data)

func _receive_host(data: Dictionary,from: int) -> void:
	match str(data.get("k","")):
		"hey":
			var seat := claim(from,{"re":data.get("re"),"fv":data.get("fv",1),"gr":data.get("gr",0),"name":data.get("n","игрок"),"car":data.get("c","veloce"),"owner":data.get("owner",0),"relief":data.get("relief",""),"paint":data.get("p",0),"style":data.get("style",0)})
			if not seat.is_empty():
				link.send(roster_message(from),from)
				link.send(snapshot_message(),from)
		"ask": link.send(roster_message(from),from)
		"ready":
			if data.get("rd")==grid_round and grid_waiters.has(from):
				grid_waiters.erase(from)
				waiting_count=grid_waiters.size()
				broadcast()
		"in":
			if not seats.has(from) or waiting_count>0: return
			var car=race.car_by_nid(seats[from].nid)
			if car==null: return
			var ticket:=int(_input_scalar(data,"seq",0.,2147483647.))
			var key:=str(car.nid)
			if ticket>0:
				if ticket<=int(acknowledgments.get(key,0)):return
				acknowledgments[key]=ticket
			if car.has_rack and car.driver_panel:
				car.driver_panel.values.rearPhase=roundi(_input_scalar(data,"rack",-2.,2.))
			car.remote_input={"throttle":_input_scalar(data,"t",0.0,1000.0)/1000.0,"brake":_input_scalar(data,"b",0.0,1000.0)/1000.0,
				"steer":_input_scalar(data,"q",-1000.0,1000.0)/1000.0,"handbrake":bool(data.get("h",false)),"reverse":bool(data.get("r",false))}
			car.remote_age=0.0
			car.remote_parked=false
			if bool(data.get("fs",false)) and race.settings.mode=="drag" and not car.false_start:
				car.false_start=true
				car.drag_penalty_ms=1000
			var pulses := int(data.get("p",0))&Codec.PULSE_MASK
			var fresh: int=pulses if ticket>0 else pulses&(~car.remote_pulses)
			if fresh&Codec.PULSE.ignition:car.toggle_ignition()
			if fresh&Codec.PULSE.neutral:car.select_range(0)
			elif fresh&2:car.driver_shift(true)
			elif fresh&4:car.driver_shift(false)
			if fresh&Codec.PULSE.lever_press:car.lever_tap=true
			if fresh&8: event({"e":"horn","i":car.nid})
			car.remote_pulses=pulses
		"meta":
			if not seats.has(from):return
			var seat:Dictionary=seats[from]
			var car=race.car_by_nid(seat.nid)
			if car==null:return
			if data.has("n"):car.driver_name=str(data.n).left(14)
			if data.has("p"):car.paint_index=int(_input_scalar(data,"p",0.,9.))
			if data.has("style"):car.style_index=Livery.valid(data.style)
			if seat.name!=car.driver_name or seat.paint!=car.paint_index or seat.style!=car.style_index:
				seat.style=car.style_index
				seat.name=car.driver_name
				seat.paint=car.paint_index
				publish()

static func _input_scalar(data: Dictionary,key: String,minimum: float,maximum: float) -> float:
	var value=data.get(key,0.0)
	if not (value is float or value is int) or not is_finite(float(value)): return 0.0
	return clampf(value,minimum,maximum)

func _reset_hits()->void:
	# Keep stale ghosts non-solid until the replacement host negotiates.
	if role!="client":race.host_contacts=false
	race.confirmed_contacts.clear()
	last_hit=0

func _send_hit(e:Dictionary)->void:
	if role!="host" or not wheel_physics or not link.online:return
	for id in seats:
		if seats[id].nid!=e.a:continue
		hit_serial+=1
		# Unlike replaceable snapshots, a begin event must survive TCP batching.
		link.send({"k":"hit","i":e.a,"n":hit_serial,"v":Codec.encode_hit(e)},id)
		return

func _receive_hit(data:Dictionary)->void:
	if not race.host_contacts or race.player==null or data.get("i")!=you:return
	var serial:=int(_input_scalar(data,"n",0.,2147483647.))
	if serial<=last_hit or race.confirmed_contacts.size()>=32:return
	var hit:=Codec.decode_hit(data.get("v"))
	if hit.is_empty() or hit.b==you or race.car_by_nid(hit.b)==null:return
	last_hit=serial
	race.confirmed_contacts.append(hit)
	prediction.contact_time=.26

func _receive_client(data: Dictionary) -> void:
	match str(data.get("k","")):
		"participants":
			if dedicated:participants=int(data.get("count",1))
		"ros": _accept_roster(data)
		"snap": _accept_snapshot(data)
		"hit": _receive_hit(data)
		"ev": event_received.emit(data)
		"c":
			match str(data.get("c","")):
				"menu":
					race.confirmed_contacts.clear()
					ready_request=0
					waiting_count=0
					feeds.clear()
					race._set_state("idle")
				"grid":
					race.confirmed_contacts.clear()
					ready_request=int(_input_scalar(data,"rd",0.,2147483647.))
					waiting_count=1 if ready_request>0 else 0
					prediction.reset()
					feeds.clear()
					last_host_tick=-1
					last_snap=-1.
					race.place_on_grid()
					# place_on_grid resets authoritative finished flags before the new countdown.
					race._set_state("countdown")
				"pause": race._set_state("paused")
				"resume": race._set_state("racing")
		"full": status_changed.emit("drag-duel" if data.get("why","")=="drag-duel" else "room-full")

func _accept_roster(data: Dictionary) -> void:
	if not data.get("s",[]) is Array or data.s.is_empty(): return
	var config: Dictionary=data.get("g",{})
	var track_data := _track_by_id(str(config.get("tk",race.track.id)))
	if track_data.is_empty(): return
	var incoming_you := int(data.get("you",you))
	# A room organiser cannot put the local driver into a restricted car.
	for entrant in data.s:
		if entrant is Dictionary and entrant.get("c")=="traccia":
			if not dedicated or not (entrant.get("owner")==1 or entrant.get("owner")==2):return
			if entrant.get("i")==incoming_you and options.get("car")!="traccia":return
	var identical: bool = incoming_you==you and not roster.is_empty() and roster.get("s",[])==data.s and roster.get("g",{})==config
	var running:bool=incoming_you==you and not roster.is_empty() and race.player!=null and race.state in ["countdown","racing","paused","finished"] and race.track.id==track_data.id and race.settings.mode==config.get("md","circuit")
	roster=data.duplicate(true)
	you=incoming_you
	wants_ack=config.get("ack")==1
	race.host_contacts=wants_ack and config.get("hits")==1 and config.get("fv")==WHEEL_PHYSICS_VERSION
	if not race.host_contacts or not running:race.confirmed_contacts.clear()
	host_down=false
	if identical:
		roster_changed.emit(roster)
		return
	var reuse:Dictionary={}
	if running:
		# Updating the seat list is not a new grid. In particular keep the
		# local driver's pose, gear, tyre state and unacknowledged commands.
		for previous in race.cars:reuse[previous.nid]=previous
		_set_wheel_physics(config.get("fv",1)==WHEEL_PHYSICS_VERSION)
	else:
		wheel_physics=config.get("fv",1)==WHEEL_PHYSICS_VERSION
		prediction.reset()
	var previous_state: String=race.state
	race.settings.merge({"mode":config.get("md","circuit"),"laps":int(config.get("lp",3)),"difficulty":config.get("cd","normal"),"transmission":config.get("tr","auto"),"careerEventId":""},true)
	if not running:race.track=Track.new(track_data)
	race.laps=int(config.get("lp",3))
	race.drag_distance_m=float(config.get("dm",402.336))
	race.cars.clear()
	race.ai.clear()
	if not running:
		feeds.clear()
		# A seat claimed mid-race is placed by the host independently of
		# grid order. The first local input must use that exact transform.
		awaiting_pose=true
	race.player=null
	for entry in data.s:
		if not entry is Dictionary: continue
		var car_spec := _spec_by_id(str(entry.get("c","aurora")))
		var nid:=int(entry.get("i",0))
		var car=reuse.get(nid)
		if car==null or car.spec.id!=car_spec.id:
			car=Vehicle.new(car_spec,race.track)
			feeds.erase(nid)
			if running:
				var lane:= -2.6 if race.cars.size()%2==0 else 2.6
				var sample:Dictionary=race.track.at(race.track.drag_start_s if race.settings.mode=="drag" else race.track.length-36.-race.cars.size()*15.)
				car.place_at(sample.x+sample.rx*lane,sample.z+sample.rz*lane,atan2(-sample.tx,sample.tz))
				if nid==you:prediction.reset()
		reuse.erase(nid)
		car.nid=nid
		car.num=race.cars.size()+1
		car.driver_name=str(entry.get("n","игрок")).left(14)
		car.online_driver=entry.get("k","a") in ["r","l"]
		car.paint_index=int(_input_scalar(entry,"p",0.,9.))
		car.style_index=Livery.valid(entry.get("style"))
		car.is_player=car.nid==you
		if car.has_rack:
			if preload("res://traccia/signature.gd").valid_curve(entry.get("relief")):car.set_meta("relief",entry.relief)
			if (entry.get("owner")==1 or entry.get("owner")==2):car.set_meta("traccia_seat",int(entry.owner))
			if car.is_player and not car.driver_panel:car.enable_driver_panel()
		car.ghost=not car.is_player
		car.remote=car.ghost
		car.remote_parked=car.ghost
		car.network_stock=not wheel_physics
		car.manual=car.is_player and not car.powertrain.electric and race.settings.transmission=="manual"
		race.cars.append(car)
		if car.is_player: race.player=car
	for departed in reuse:feeds.erase(departed)
	if race.player==null: race.player=race.cars[0]
	if not running:race.place_on_grid()
	race._set_state(previous_state)
	roster_changed.emit(roster)
	status_changed.emit("waiting" if previous_state=="idle" else previous_state)

func snapshot_message(include_wheels: bool = true) -> Dictionary:
	var encoded: Array=[]
	for car in race.cars: encoded.append(Codec.encode_car(car,car.nid))
	var message := {"k":"snap","ms":roundi(race.clock*1000.),"t":roundi(race.clock*100.0),"st":Codec.STATES.find(race.state),"li":race.lights,"rc":roundi(race.race_clock*1000.0),"dg":roundi(race.drag_go_at*1000.0),"lp":race.laps,"q":encoded}

	if waiting_count>0:message.wg=waiting_count
	if not acknowledgments.is_empty():message.a=acknowledgments.duplicate()
	if wheel_physics:
		var contact: Array=[]
		for car in race.cars: contact.append(Codec.encode_contact(car))
		message.fx=contact
		var spin:Dictionary={}
		for car in race.cars:
			if car.remote:spin[str(car.nid)]=roundi(car.omega*1000.)
		if not spin.is_empty():message.spin=spin
	if wheel_physics and include_wheels:
		var tyres: Array=[]
		for car in race.cars:
			tyres.append(Codec.encode_wheels(car))
		message.ty=tyres
	return message

func broadcast() -> void:
	if not link.online or seats.is_empty(): return
	var with_wheels := wheel_physics and (last_wheel_sync<0.0 or elapsed-last_wheel_sync>=0.2)
	var message := snapshot_message(with_wheels)
	if link.send(message):
		if with_wheels: last_wheel_sync=elapsed
		sent+=1
		bytes_sent+=JSON.stringify(message).length()

func _accept_snapshot(message: Dictionary) -> void:
	if roster.is_empty() or not message.get("q",[]) is Array: return
	var host_tick := int(message.get("t",0))
	if host_tick<last_host_tick and race.state!="idle" and race.state!="countdown": return
	last_host_tick=host_tick
	waiting_count=int(_input_scalar(message,"wg",0.,8.))
	var now := elapsed*1000.0
	var stamp:=int(_input_scalar(message,"ms",0.,2147483647.)) if message.has("ms") else host_tick*10
	if last_snap<0. or last_stamp<0 or stamp<last_stamp or now-last_snap>650.:
		jitter=0.
	elif stamp>last_stamp:
		var variation:=absf((now-last_snap)-(stamp-last_stamp))
		jitter=lerpf(jitter,minf(variation,150.),.12)
	last_stamp=stamp
	last_snap=now
	host_down=false
	snapshots+=1
	# On a steady link project at most part of a send interval instead
	# of keeping every displayed opponent several metres behind.
	if auto_lag:lag=clampf(13.+jitter*1.35,13.,130.)
	race.race_clock=float(message.get("rc",0))/1000.0
	race.drag_go_at=float(message.get("dg",0))/1000.0
	race.laps=int(message.get("lp",race.laps))
	var new_state: String=Codec.STATES[clampi(int(message.get("st",0)),0,Codec.STATES.size()-1)]
	race.lights=int(message.get("li",0))
	race.lights_out=new_state=="racing" or new_state=="finished"
	var was_finished: bool=race.state=="finished"
	race._set_state(new_state)
	var fx = message.get("fx")
	var with_contact: bool=wheel_physics and fx is Array and fx.size()==message.q.size()
	for i in message.q.size():
		var value = message.q[i]
		if not Codec.valid_car(value): continue
		var car=race.car_by_nid(int(value[0]))
		if car==null: continue
		if car.is_player and awaiting_pose:
			# Recover once from the host, before applying new local input.
			car.place_at(value[1]*.01,value[2]*.01,value[3]*.001)
			Codec.apply_pose(car,value)
			awaiting_pose=false
			prediction.reset()
		Codec.apply_book(car,value,race.track,race.settings.mode)
		if car.is_player and wants_ack and message.get("a") is Dictionary and new_state=="racing":
			var ticket:=int(_input_scalar(message.a,str(car.nid),0.,2147483647.))
			var spin:Variant=message.get("spin")
			var omega:=_input_scalar(spin,str(car.nid),-20000.,20000.)*.001 if spin is Dictionary and spin.has(str(car.nid)) else INF
			prediction.acknowledge(car,ticket,value,omega)
		if not feeds.has(car.nid): feeds[car.nid]=Codec.Feed.new()
		feeds[car.nid].push(now-suspended_seconds*1000.,value,fx[i] if with_contact and car.ghost else null,stamp)
	if wheel_physics and message.get("ty",null) is Array and message.ty.size()<=race.cars.size():
		for sample in message.ty: Codec.apply_wheel_sample(race,sample)
	if new_state=="finished" and not was_finished: race.race_finished.emit(race.results())

func _pose_cars(dt: float) -> void:
	if race.state=="paused":return
	var now:=(elapsed-suspended_seconds)*1000.
	for nid in feeds:
		var car=race.car_by_nid(nid)
		if car==null: continue
		var posed: Array=feeds[nid].sample(now,lag)
		if posed.is_empty(): continue
		if car.is_player and wants_ack and race.state=="racing" and not car.finished and (prediction.supported or prediction.serial-prediction.confirmed<30):
			prediction.correct(car,dt)
			continue
		if car.is_player:
			Codec.reconcile(car,posed,dt)
			car.gear=clampi(int(posed[10]),1,int(car.powertrain.gears))
			car.gear_sel=car.gear
		else:
			Codec.apply_pose(car,posed)
			# No repeated spray from frozen poses during a connection loss.
			car.remote_parked=now-feeds[nid].received>maxf(lag+120.,300.)
		Codec.apply_book(car,posed,race.track,race.settings.mode)
	if race.player!=null: race.lap_clock=maxf(0.0,(race.race_clock-race.player.lap_start)*1000.0)

func step(dt: float,controls: Dictionary = {}) -> void:
	if not is_finite(dt) or dt<=0.0: return
	elapsed+=dt
	# Socket timeouts still use real time. Rendering and prediction cannot
	# consume three seconds of movement while the host is on pause.
	if role=="client" and (race.state=="paused" or waiting_count>0):suspended_seconds+=dt
	link.poll(dt)
	if role=="host":
		if not parked_seats.is_empty():
			for token in parked_seats.keys():
				if parked_seats[token].until<=elapsed:parked_seats.erase(token)
		if waiting_count>0 and race.state=="countdown":
			grid_elapsed+=dt
			if grid_elapsed<GRID_LIMIT:
				send_accumulator+=dt
				if send_accumulator>=.25:
					send_accumulator=0.
					broadcast()
				return
			grid_waiters.clear()
			waiting_count=0
			broadcast()
		for car in race.cars:
			if not car.remote: continue
			car.remote_age+=dt
			if car.remote_age>1.4:
				car.remote_input={"brake":1.0}
				car.remote_parked=true
		race.step(dt,controls)
		send_accumulator+=dt
		if send_accumulator>=1.0/rate:
			send_accumulator=minf(send_accumulator-1.0/rate,1.0/rate)
			broadcast()
	else:
		if race.state=="paused" or (waiting_count>0 and race.state=="countdown"):
			pending_pulses=0
			_pose_cars(dt)
			return
		if last_snap>=0.0 and elapsed*1000.0-last_snap>1500.0 and not host_down:
			host_down=true
			status_changed.emit("waiting-for-host")
		for key in Codec.PULSE:
			if bool(controls.get(key,false)): pending_pulses|=Codec.PULSE[key]
		var predicted_input: Dictionary={"brake":1.0} if host_down else controls
		_pose_cars(dt)
		if not roster.is_empty(): race.step(dt,predicted_input)
		if roster.is_empty() or (dedicated and you==0): return
		input_accumulator+=dt
		var buttons:=(1 if controls.get("handbrake",false) else 0)|(2 if float(controls.get("brake",0))>.05 else 0)|(4 if float(controls.get("throttle",0))>.05 else 0)|(8 if float(controls.get("steer",0))<-.04 else 0)|(16 if float(controls.get("steer",0))>.04 else 0)
		if input_accumulator>=1.0/input_rate or pending_pulses!=0 or buttons!=last_controls:
			last_controls=buttons
			input_accumulator=clampf(input_accumulator-1.0/input_rate,0.,1.0/input_rate)
			var seq:int=prediction.record(race.player) if wants_ack and race.player!=null else 0
			var rack=0
			if race.player and race.player.has_rack and race.player.driver_panel:rack=race.player.driver_panel.values.rearPhase
			link.send({"k":"in","rack":rack,"seq":seq,"q":roundi(_input_scalar(controls,"steer",-1.0,1.0)*1000.0),"t":roundi(_input_scalar(controls,"throttle",0.0,1.0)*1000.0),
				"b":roundi(_input_scalar(controls,"brake",0.0,1.0)*1000.0),"h":1 if controls.get("handbrake",false) else 0,"r":1 if controls.get("reverse",false) else 0,
				"p":pending_pulses,"fs":1 if race.settings.mode=="drag" and race.state=="countdown" and float(controls.get("throttle",0.0))>0.18 else 0},"host")
			pending_pulses=0

func stop() -> void:
	_reset_hits()
	race.host_contacts=false
	if race.remote_contact.is_connected(_send_hit):race.remote_contact.disconnect(_send_hit)
	link.close()
	race.network_role=""
	for car in race.cars: car.network_stock=false
