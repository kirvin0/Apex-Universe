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
const WHEEL_PHYSICS_VERSION := 2
var wheel_physics := false
var last_wheel_sync := -1.0
var host_plays := true
var seats: Dictionary = {}
var roster: Dictionary = {}
var feeds: Dictionary = {}
var you := 0
var elapsed := 0.0
var last_snap := -1.0
var host_down := false
var snapshots := 0
var sent := 0
var bytes_sent := 0
var rate := 30.0
var input_rate := 30.0
var lag := 100.0
var auto_lag := true
var jitter := 0.0
var last_gap := 50.0
var send_accumulator := 0.0
var input_accumulator := 0.0
var pending_pulses := 0
var prediction=preload("res://scripts/network/native_prediction.gd").new()
var acknowledgments:Dictionary={}
var wants_ack:=false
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
	link.msg_received.connect(receive)
	link.peer_changed.connect(_peer_changed)
	link.welcome_received.connect(_welcome)
	link.host_gone.connect(_host_gone)
	if link.has_signal("closed"): link.closed.connect(_link_closed)
	for i in range(race.cars.size()):
		var car=race.cars[i]
		car.network_stock=not wheel_physics
		car.nid=1 if car.is_player else 99+i
	if role=="host":
		if not host_plays and race.player!=null:
			race.cars.erase(race.player)
			race.player=race.cars[0] if not race.cars.is_empty() else null
		race._set_state("idle")
	else:
		race._set_state("idle")
		if link.online: send_hello()

func _welcome(_message: Dictionary) -> void:
	if role=="client": send_hello()
	else: status_changed.emit("waiting")

func _link_closed(info: Dictionary) -> void:
	status_changed.emit(str(info.get("reason","closed")))
	if role=="client": host_down=true

func _host_gone() -> void:
	host_down=true
	status_changed.emit("host-gone")

func _peer_changed(message: Dictionary) -> void:
	if role=="host" and message.get("ev","")=="leave": release(int(message.get("id",0)))

func send_hello() -> void:
	link.send({"k":"hey","fv":WHEEL_PHYSICS_VERSION,"n":link.name,"c":options.get("car",race.player.spec.id),"p":int(options.get("paint",0))},"host")

func _spec_by_id(id_value: String) -> Dictionary:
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
		publish()
		return seats[connection_id]
	var capacity := 1 if race.settings.mode=="drag" else 8
	if seats.size()>=capacity:
		link.send({"k":"full","why":"drag-duel" if capacity==1 else "room-full"},connection_id)
		return {}
	var spec := _spec_by_id(str(meta.get("car","veloce")))
	if spec.is_empty(): return {}
	var seat := {"id":connection_id,"nid":Codec.seat_nid(connection_id),"name":str(meta.get("name","игрок")).left(14),"car":spec.id,"paint":clampi(int(meta.get("paint",0)),0,9)}
	seat.wheel_physics=meta.get("fv",1)==WHEEL_PHYSICS_VERSION
	seats[connection_id]=seat
	if not seat.wheel_physics: _set_wheel_physics(false)
	var car=Vehicle.new(spec,race.track)
	car.num=race.cars.size()+1
	car.nid=seat.nid
	car.driver_name=seat.name
	car.remote=true
	car.paint_index=seat.paint
	car.network_stock=not wheel_physics
	car.manual=not car.powertrain.electric and race.settings.get("transmission","auto")=="manual"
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

func release(connection_id: int) -> void:
	if not seats.has(connection_id): return
	var seat: Dictionary=seats[connection_id]
	var car=race.car_by_nid(seat.nid)
	if car!=null: race.cars.erase(car)
	if race.player==car:
		race.player=race.cars[0] if not race.cars.is_empty() else null
		if race.player==null: race._set_state("idle")
	acknowledgments.erase(str(seat.nid))
	seats.erase(connection_id)
	event({"e":"leave","n":seat.name})
	publish()

func roster_message(to_connection: int = 0) -> Dictionary:
	var entries: Array=[]
	for car in race.grid_cars():
		entries.append({"i":car.nid,"k":"r" if car.remote else "l" if car.is_player else "a","n":car.driver_name,"c":car.spec.id,"p":car.paint_index})
	return {"k":"ros","s":entries,"g":{"ack":1,"fv":WHEEL_PHYSICS_VERSION if wheel_physics else 1,"lp":race.laps,"cd":race.settings.get("difficulty","normal"),"tr":race.settings.get("transmission","auto"),"md":race.settings.mode,"tk":race.track.id,"dm":race.drag_distance_m},"you":null if to_connection<=0 else Codec.seat_nid(to_connection)}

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
	if role!="host" or race.cars.is_empty(): return
	var compatible := true
	for seat in seats.values():
		if not seat.wheel_physics: compatible=false
	if compatible!=wheel_physics:
		_set_wheel_physics(compatible)
		publish()
	last_wheel_sync=-1.0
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
	command("grid")
	race._set_state("countdown")
	if skip_countdown: race.begin_racing()
	broadcast()

func pause() -> void:
	if role=="host":
		race.pause()
		command("pause")
		broadcast()

func resume() -> void:
	if role=="host":
		race.resume()
		command("resume")
		broadcast()

func menu() -> void:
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
			var seat := claim(from,{"fv":data.get("fv",1),"name":data.get("n","игрок"),"car":data.get("c","veloce"),"paint":data.get("p",0)})
			if not seat.is_empty():
				link.send(roster_message(from),from)
				link.send(snapshot_message(),from)
		"ask": link.send(roster_message(from),from)
		"in":
			if not seats.has(from): return
			var car=race.car_by_nid(seats[from].nid)
			if car==null: return
			var ticket:=int(_input_scalar(data,"seq",0.,2147483647.))
			var key:=str(car.nid)
			if ticket>0:
				if ticket<=int(acknowledgments.get(key,0)):return
				acknowledgments[key]=ticket
			car.remote_input={"throttle":_input_scalar(data,"t",0.0,1000.0)/1000.0,"brake":_input_scalar(data,"b",0.0,1000.0)/1000.0,
				"steer":_input_scalar(data,"q",-1000.0,1000.0)/1000.0,"handbrake":bool(data.get("h",false)),"reverse":bool(data.get("r",false))}
			car.remote_age=0.0
			car.remote_parked=false
			if bool(data.get("fs",false)) and race.settings.mode=="drag" and not car.false_start:
				car.false_start=true
				car.drag_penalty_ms=1000
			var pulses := int(data.get("p",0))&15
			var fresh: int=pulses&(~car.remote_pulses)
			if fresh&1: race.respawn(car)
			if fresh&2: car.shift_up()
			if fresh&4: car.shift_down()
			if fresh&8: event({"e":"horn","i":car.nid})
			car.remote_pulses=pulses
		"meta":
			if seats.has(from) and data.has("n"):
				seats[from].name=str(data.n).left(14)
				var car=race.car_by_nid(seats[from].nid)
				if car!=null: car.driver_name=seats[from].name
				publish()

static func _input_scalar(data: Dictionary,key: String,minimum: float,maximum: float) -> float:
	var value=data.get(key,0.0)
	if not (value is float or value is int) or not is_finite(float(value)): return 0.0
	return clampf(value,minimum,maximum)

func _receive_client(data: Dictionary) -> void:
	match str(data.get("k","")):
		"ros": _accept_roster(data)
		"snap": _accept_snapshot(data)
		"ev": event_received.emit(data)
		"c":
			match str(data.get("c","")):
				"menu":
					feeds.clear()
					race._set_state("idle")
				"grid":
					prediction.reset()
					feeds.clear()
					last_host_tick=-1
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
	var identical: bool = incoming_you==you and not roster.is_empty() and roster.get("s",[])==data.s and roster.get("g",{})==config
	roster=data.duplicate(true)
	you=incoming_you
	wants_ack=config.get("ack")==1
	host_down=false
	if identical:
		roster_changed.emit(roster)
		return
	wheel_physics=config.get("fv",1)==WHEEL_PHYSICS_VERSION
	prediction.reset()
	var previous_state: String=race.state
	race.settings.merge({"mode":config.get("md","circuit"),"laps":int(config.get("lp",3)),"difficulty":config.get("cd","normal"),"transmission":config.get("tr","auto"),"careerEventId":""},true)
	race.track=Track.new(track_data)
	race.laps=int(config.get("lp",3))
	race.drag_distance_m=float(config.get("dm",402.336))
	race.cars.clear()
	race.ai.clear()
	feeds.clear()
	race.player=null
	for entry in data.s:
		if not entry is Dictionary: continue
		var car_spec := _spec_by_id(str(entry.get("c","aurora")))
		var car=Vehicle.new(car_spec,race.track)
		car.nid=int(entry.get("i",0))
		car.num=race.cars.size()+1
		car.driver_name=str(entry.get("n","игрок")).left(14)
		car.paint_index=clampi(int(entry.get("p",0)),0,9)
		car.is_player=car.nid==you
		car.ghost=not car.is_player
		car.remote=car.ghost
		car.remote_parked=car.ghost
		car.network_stock=not wheel_physics
		car.manual=car.is_player and not car.powertrain.electric and race.settings.transmission=="manual"
		race.cars.append(car)
		if car.is_player: race.player=car
	if race.player==null: race.player=race.cars[0]
	race.place_on_grid()
	race._set_state(previous_state)
	roster_changed.emit(roster)
	status_changed.emit("waiting" if previous_state=="idle" else previous_state)

func snapshot_message(include_wheels: bool = true) -> Dictionary:
	var encoded: Array=[]
	for car in race.cars: encoded.append(Codec.encode_car(car,car.nid))
	var message := {"k":"snap","t":roundi(race.clock*100.0),"st":Codec.STATES.find(race.state),"li":race.lights,"rc":roundi(race.race_clock*1000.0),"dg":roundi(race.drag_go_at*1000.0),"lp":race.laps,"q":encoded}

	if not acknowledgments.is_empty():message.a=acknowledgments.duplicate()
	if wheel_physics:
		var contact: Array=[]
		for car in race.cars: contact.append(Codec.encode_contact(car))
		message.fx=contact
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
	var now := elapsed*1000.0
	var gap := now-last_snap if last_snap>=0.0 else 50.0
	jitter=lerpf(jitter,absf(gap-last_gap),1.0-exp(-0.25))
	last_gap=gap
	last_snap=now
	host_down=false
	snapshots+=1
	if auto_lag: lag=clampf(42.0+jitter*1.6,42.0,130.0)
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
		Codec.apply_book(car,value,race.track,race.settings.mode)
		if car.is_player and wants_ack and message.get("a") is Dictionary and new_state=="racing":
			var ticket:=int(_input_scalar(message.a,str(car.nid),0.,2147483647.))
			prediction.acknowledge(car,ticket,value)
		if not feeds.has(car.nid): feeds[car.nid]=Codec.Feed.new()
		feeds[car.nid].push(now,value,fx[i] if with_contact and car.ghost else null)
	if wheel_physics and message.get("ty",null) is Array and message.ty.size()<=race.cars.size():
		for sample in message.ty: Codec.apply_wheel_sample(race,sample)
	if new_state=="finished" and not was_finished: race.race_finished.emit(race.results())

func _pose_cars(dt: float) -> void:
	for nid in feeds:
		var car=race.car_by_nid(nid)
		if car==null: continue
		var posed: Array=feeds[nid].sample(elapsed*1000.0,lag)
		if posed.is_empty(): continue
		if car.is_player and wants_ack and race.state=="racing" and not car.finished and (prediction.supported or prediction.serial<30):
			prediction.correct(car,dt)
			continue
		if car.is_player:
			Codec.reconcile(car,posed,dt)
			car.gear=clampi(int(posed[10]),1,int(car.powertrain.gears))
			car.gear_sel=car.gear
		else:
			Codec.apply_pose(car,posed)
			# No repeated spray from frozen poses during a connection loss.
			car.remote_parked=elapsed*1000.-feeds[nid].buffer[-1].at>maxf(lag+120.,300.)
		Codec.apply_book(car,posed,race.track,race.settings.mode)
	if race.player!=null: race.lap_clock=maxf(0.0,(race.race_clock-race.player.lap_start)*1000.0)

func step(dt: float,controls: Dictionary = {}) -> void:
	if not is_finite(dt) or dt<=0.0: return
	elapsed+=dt
	link.poll(dt)
	if role=="host":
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
		if last_snap>=0.0 and elapsed*1000.0-last_snap>1500.0 and not host_down:
			host_down=true
			status_changed.emit("waiting-for-host")
		for key in Codec.PULSE:
			if bool(controls.get(key,false)): pending_pulses|=Codec.PULSE[key]
		var predicted_input: Dictionary={"brake":1.0} if host_down else controls
		_pose_cars(dt)
		if not roster.is_empty(): race.step(dt,predicted_input)
		if roster.is_empty(): return
		input_accumulator+=dt
		var buttons:=(1 if controls.get("handbrake",false) else 0)|(2 if float(controls.get("brake",0))>.05 else 0)|(4 if float(controls.get("throttle",0))>.05 else 0)|(8 if float(controls.get("steer",0))<-.04 else 0)|(16 if float(controls.get("steer",0))>.04 else 0)
		if input_accumulator>=1.0/input_rate or pending_pulses!=0 or buttons!=last_controls:
			last_controls=buttons
			input_accumulator=clampf(input_accumulator-1.0/input_rate,0.,1.0/input_rate)
			var seq:int=prediction.record(race.player) if wants_ack and race.player!=null else 0
			link.send({"k":"in","seq":seq,"q":roundi(_input_scalar(controls,"steer",-1.0,1.0)*1000.0),"t":roundi(_input_scalar(controls,"throttle",0.0,1.0)*1000.0),
				"b":roundi(_input_scalar(controls,"brake",0.0,1.0)*1000.0),"h":1 if controls.get("handbrake",false) else 0,"r":1 if controls.get("reverse",false) else 0,
				"p":pending_pulses,"fs":1 if race.settings.mode=="drag" and race.state=="countdown" and float(controls.get("throttle",0.0))>0.18 else 0},"host")
			pending_pulses=0

func stop() -> void:
	link.close()
	race.network_role=""
	for car in race.cars: car.network_stock=false
