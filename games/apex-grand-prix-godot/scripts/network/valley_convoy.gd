extends RefCounted
## Drivers predict their own wheels and powertrain. The room validates motion
## and resolves vehicle contacts. The organiser handles invitations and events.
const Link=preload("res://scripts/network/native_net_link.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Motion=preload("res://scripts/network/valley_motion.gd")
const Film=preload("res://scripts/roam/coating.gd")
const LIMIT:=4
const TITLE:="Blackstone Valley"
signal status_changed(value:String)
signal roster_changed(value:Dictionary)
var link
var meet:=preload("res://scripts/network/valley_round.gd").new()
var soil:=preload("res://scripts/network/valley_terrain.gd").new()
var civil:=preload("res://scripts/roam/civil_net.gd").new()
var role:String
var ids:Dictionary={}
var sites:Dictionary={}
var location:="factory"
var launched:=false
var roster:Dictionary={}
var pilots:Dictionary={}
var sources:Dictionary={}
# Private, in-memory client handles are never placed in the public roster.
var _rejoin:Dictionary={}
var _handle:=""
# Distinguish the same convoy moving between relays from a reused invitation.
var _trip:=""
var _terrain_welcome:Dictionary={}
var feeds:Dictionary={}
var server_motion:=false
var server_tick:=0
var last_ack:=0
var last_hit:=0
var contacts:=0
var _peers:Dictionary={}
var _hits:Array[Dictionary]=[]
var you:=0
var me:Dictionary
var now:=0.
var _due:=0.
var _next_hello:=0.
var _sequence:=0
var _awaiting:=true
var _closing:=false
var _last_car:=""
var _sent_coat:="?"
var _sent_windows:=0
var _coat_due:=0.
const Livery=preload("res://scripts/presentation/livery.gd")
var _last_paint:=-1
var _last_change:Dictionary={}
var _last_received:Dictionary={}

func _init(channel,catalog:Dictionary,config:Dictionary):
	link=channel
	role=link.role
	if role=="client":_handle=Crypto.new().generate_random_bytes(16).hex_encode()
	else:_trip=Crypto.new().generate_random_bytes(16).hex_encode()
	for car in catalog.cars:ids[car.id]=true
	ids["traccia"]=true
	for item in Map.survey().launch:sites[item.id]=true
	if config.get("site","") in sites:location=config.site
	_last_paint=_paint(config.get("paint"))
	me={"i":1,"c":config.car_id,"k":"l","n":link.name,"p":_last_paint,"style":Livery.valid(config.get("style"))}
	if me.c=="traccia":
		me.owner=config.get("owner",0)
		me.relief=preload("res://traccia/signature.gd").pack_curve(me.owner)
	_last_car=me.c
	link.welcome_received.connect(_welcome)
	link.terrain_received.connect(soil.receive)
	link.valley_packet.connect(_server_packet)
	link.msg_received.connect(_receive)
	link.peer_changed.connect(_peer)
	link.host_gone.connect(_host_lost)
	link.closed.connect(_lost)

func take_over(peers:Array):
	civil.change_leader(true)
	_sent_coat="?"
	_coat_due=0.
	meet.reset()
	role="host"
	you=1
	me.i=1
	feeds.clear()
	_last_received.clear()
	_last_change.clear()
	_rejoin.clear()
	sources.clear()
	var next:={1:me}
	for row in peers:
		if not row is Array or row.size()!=2:continue
		var slot:=int(row[1])
		if slot<=1 or not pilots.has(slot):continue
		sources[int(row[0])]=slot
		next[slot]=pilots[slot]
	pilots=next
	_publish()

func follow_leader(returning:bool):
	civil.change_leader(false)
	_sent_coat="?"
	_coat_due=0.
	meet.reset()
	role="client"
	feeds.clear()
	_last_received.clear()
	if returning:
		_handle=Crypto.new().generate_random_bytes(16).hex_encode()
		me.i=0
		you=0
	else:_hello()

func _welcome(message:Dictionary):
	civil.change_leader(false)
	_sent_coat="?"
	_coat_due=0.
	if me.c=="traccia":me.owner=message.get("traccia",0)
	server_motion=message.get("drive")==1
	server_tick=0
	last_ack=0
	last_hit=0
	_hits.clear()
	_peers.clear()
	_due=0.
	if role=="host":soil.welcome(message,_trip)
	else:_terrain_welcome=message
	_awaiting=false
	feeds.clear()
	_last_received.clear()
	if role=="host":
		you=1
		me.i=you
		pilots={1:me}
		sources.clear()
		_rejoin.clear()
		_publish()
		status_changed.emit("racing" if launched else "waiting")
	elif message.get("title","")==TITLE:
		you=0
		_hello()
	else:
		status_changed.emit("wrong-version")
		link.close()

static func _paint(index)->int:
	# The wire carries a palette slot only. The texture and colour table
	# always come from our installation. Older drivers use factory paint.
	return int(index) if _integer(index,9) else 0

func _hello():
	_next_hello=now+1.6
	link.send({"k":"valley","relief":me.get("relief",""),"v":1,"re":_handle,"slot":me.i,"n":me.n,"c":me.c,"p":me.p,"style":me.style},"host")

func _host_lost():
	_lost({})
	status_changed.emit("host-gone")

func _lost(_info:Dictionary):
	server_motion=false
	_hits.clear()
	meet.reset()
	soil.disconnected()
	_awaiting=true
	feeds.clear()
	sources.clear()
	_rejoin.clear()
	pilots.clear()
	roster={}
	_last_change.clear()
	if role=="client":you=0
	roster_changed.emit({})

func _peer(event:Dictionary):
	if role!="host" or event.get("ev")!="leave":return
	var source:=int(event.get("id",0))
	if not sources.has(source):return
	var slot:int=sources[source]
	sources.erase(source)
	meet.depart(self,slot)
	meet._last_packet.erase(source)
	_rejoin.erase(source)
	pilots.erase(slot)
	feeds.erase(slot)
	_last_change.erase(slot)
	_last_received.erase(slot)
	_publish()

func _publish():
	civil._next_full=0.
	roster={"k":"valley-list","trip":_trip,"s":pilots.values(),"go":launched,"site":location}
	for connection in sources:
		var message:=roster.duplicate()
		message.you=sources[connection]
		link.send(message,connection)
	roster_changed.emit(roster)

func _claim(data:Dictionary,source:int):
	if data.get("v")!=1 or not ids.has(data.get("c")) or source<=0:return
	if sources.has(source):
		var recovered=data.get("re")
		if not _rejoin.has(source) and recovered is String and recovered.length()==32 and recovered.is_valid_hex_number(false):
			_rejoin[source]=recovered
		_publish()
		return
	# The relay can deliver the new hello before the old leave. Rebind the
	# seat first, even in a full room. A late leave for the old ID is inert.
	var handle=data.get("re")
	var slot:=0
	if handle is String and handle.length()==32 and handle.is_valid_hex_number(false):
		var prior=_rejoin.find_key(handle)
		if prior!=null:
			slot=sources[prior]
			sources.erase(prior)
			_rejoin.erase(prior)
			feeds.erase(slot)
			_last_change.erase(slot)
			_last_received.erase(slot)
		if slot>0 or pilots.size()<LIMIT:_rejoin[source]=handle
	if slot==0:
		if pilots.size()>=LIMIT:
			link.send({"k":"valley-full"},source)
			return
		var preferred:=int(data.slot) if _integer(data.get("slot"),LIMIT) else 0
		slot=preferred if preferred>=2 and not pilots.has(preferred) else 2
		while pilots.has(slot):slot+=1
	var title:=str(data.get("n","")).strip_edges().left(14).replace("\n"," ").replace("\r"," ")
	sources[source]=slot
	if data.c=="traccia" and not (data.get("owner")==1 or data.get("owner")==2):return
	pilots[slot]={"i":slot,"k":"r","c":data.c,"p":_paint(data.get("p")),"style":Livery.valid(data.get("style")),"n":title if title!="" else "Пилот %d"%slot}
	if data.c=="traccia":
		pilots[slot].owner=data.owner
		if preload("res://traccia/signature.gd").valid_curve(data.get("relief")):pilots[slot].relief=data.relief
	_publish()

static func _integer(number,limit:int)->bool:
	return (number is int or number is float) and is_finite(number) and number>0 and number<=limit and floorf(number)==number

func _list(data:Dictionary):
	var members=data.get("s")
	if not members is Array or members.is_empty() or members.size()>LIMIT:return
	if not _integer(data.get("you"),LIMIT) or not sites.has(data.get("site")):return
	var accepted:={}
	for pilot in members:
		if not pilot is Dictionary or not _integer(pilot.get("i"),LIMIT) or not ids.has(pilot.get("c")):return
		var slot:=int(pilot.i)
		if accepted.has(slot) or not pilot.get("n") is String:return
		accepted[slot]={"i":slot,"n":pilot.n.left(14).replace("\n"," ").replace("\r"," "),"c":pilot.c,"p":_paint(pilot.get("p")),"style":Livery.valid(pilot.get("style")),"k":"r"}
		if Film.valid_snapshot(pilot.get("coat")):accepted[slot].coat=pilot.coat
		if pilot.c=="traccia":
			accepted[slot].windows=_windows(pilot)
			if not (pilot.get("owner")==1 or pilot.get("owner")==2):return
			accepted[slot].owner=pilot.owner
			if preload("res://traccia/signature.gd").valid_curve(pilot.get("relief")):accepted[slot].relief=pilot.relief
	if not accepted.has(1) or not accepted.has(int(data.you)):return
	if not _terrain_welcome.is_empty():
		var trip=data.get("trip","")
		if not trip is String or trip.length()!=32 or not trip.is_valid_hex_number(false):trip=""
		_trip=trip
		soil.welcome(_terrain_welcome,trip)
		_terrain_welcome={}
	you=int(data.you)
	me.i=you
	for slot in feeds.keys():
		if slot not in accepted or slot==you or accepted[slot].c!=pilots[slot].c:
			feeds.erase(slot)
	pilots=accepted
	location=data.site
	launched=launched or data.get("go")==true
	roster={"s":pilots.values(),"site":location}
	roster_changed.emit(roster)
	status_changed.emit("racing" if launched else "waiting")

static func _windows(packet:Dictionary)->int:
	var code=packet.get("windows")
	return int(code) if packet.get("c")=="traccia" and _integer(code,65535) else 0

# Appearance is a separate, optional message. Old builds keep their 54-field
# motion packet and a late join gets the current film in the normal roster.
func _offer_coat(car,windows:int):
	if now<_coat_due:return
	_coat_due=now+.16
	var coat:String=car.film.snapshot()
	if coat==_sent_coat and windows==_sent_windows:return
	var packet:={"k":"valley-film","i":you,"c":car.spec.id,"coat":coat}
	if car.spec.id=="traccia":packet.windows=windows
	if role=="host":
		if not sources.is_empty() and not link.send(packet):return
	elif not link.send(packet,"host"):return
	me.coat=coat
	if car.spec.id=="traccia":me.windows=windows
	_sent_coat=coat
	_sent_windows=windows

func _receive_coat(data:Dictionary,source:int):
	if _awaiting or not launched:return
	var slot:int
	if role=="host":
		if not sources.has(source):return
		slot=sources[source]
	else:
		if not _integer(data.get("i"),LIMIT):return
		slot=int(data.i)
	if slot==you or not pilots.has(slot) or pilots[slot].c!=data.get("c"):return
	var coat=data.get("coat")
	if not Film.valid_snapshot(coat):return
	var windows:=_windows(data)
	if pilots[slot].get("coat","")==coat and pilots[slot].get("windows",0)==windows:return
	if data.c=="traccia":pilots[slot].windows=windows
	pilots[slot].coat=coat
	# Only forward the room-assigned slot, never a sender-supplied identity.
	if role=="host" and sources.size()>1:
		link.send({"k":"valley-film","i":slot,"c":pilots[slot].c,"coat":coat,"windows":windows})

func _receive(data:Dictionary,source:int):
	var k=data.get("k")
	if k in [civil.CHANNEL,civil.CONTACT,civil.INFO]:
		if launched and not _awaiting:civil.receive(self,data,source)
		return
	if k=="valley-film":
		_receive_coat(data,source)
		return
	if server_motion and k=="valley-pose":return
	if k==meet.CHANNEL:
		if launched and not _awaiting:meet.receive(self,data,source)
		return
	if role=="host":
		if k=="valley":
			_claim(data,source)
			return
		if not sources.has(source):return
		if k=="valley-leave":
			_peer({"id":source,"ev":"leave"})
			return
		var slot:int=sources[source]
		if k=="valley-car" and ids.has(data.get("c")):
			var paint:=_paint(data.get("p"))
			var style:=Livery.valid(data.get("style"))
			if data.c==pilots[slot].c and paint==pilots[slot].p and style==pilots[slot].style:return
			if now-_last_change.get(slot,-3.)<1.:
				link.send({"k":"valley-retry"},source)
				return
			_last_change[slot]=now
			if pilots[slot].c!=data.c:
				feeds.erase(slot)
				pilots[slot].erase("coat")
				pilots[slot].erase("windows")
			if data.c=="traccia" and not (data.get("owner")==1 or data.get("owner")==2):return
			if data.c=="traccia":pilots[slot].owner=data.owner
			pilots[slot].c=data.c
			pilots[slot].p=paint
			pilots[slot].style=style
			_publish()
			return
		if k=="valley-pose" and launched and _accept(slot,data):
			# Do not relay any unvalidated fields or a guest-supplied identity.
			if sources.size()>1:
				link.send({"k":"valley-pose","i":slot,"q":data.q,"p":data.p,"ms":feeds[slot].source_ms})
	elif k=="valley-list":_list(data)
	elif k=="valley-full":
		status_changed.emit("convoy-full")
		link.close()
	elif k=="valley-retry":_last_car=""
	elif k=="valley-pose" and launched and _integer(data.get("i"),LIMIT):
		_accept(int(data.i),data)

func _accept(slot:int,data:Dictionary)->bool:
	if slot==you or slot not in pilots or not _integer(data.get("q"),2147483647):return false
	if not Motion.valid(data.get("p")):return false
	if not feeds.has(slot):feeds[slot]=Motion.new()
	var stamp:=int(data.ms) if _integer(data.get("ms"),2147483647) else 0
	if not feeds[slot].push(int(data.q),now,data.p,stamp):return false
	_last_received[slot]=now
	return true

func _server_packet(data:Dictionary):
	if not server_motion or _awaiting or not launched or not you:return
	if data.t=="valley-contact":
		if not _integer(data.get("event"),2147483647) or data.event<=last_hit:return
		var npc:bool=link.welcome.get("civil")==1 and _integer(data.get("other"),1999) and data.other>=1001
		if npc and not civil.valid_hit(data):return
		if not (npc or _integer(data.get("other"),LIMIT)) or not _integer(data.get("q"),_sequence):return
		var values=data.get("v")
		if not values is Array or values.size()!=10:return
		for v in values:
			if not (v is float or v is int) or not is_finite(v) or absf(v)>100000000.:return
		if _hits.size()<8 and _sequence-int(data.q)<=10:
			_hits.append(data)
		return
	if not _integer(data.get("seq"),2147483647) or data.seq<=server_tick:return
	if not _integer(data.get("ms"),2147483647) or not data.get("rows") is Array or data.rows.size()>LIMIT:return
	server_tick=int(data.seq)
	var bodies=data.get("b",[])
	for index in data.rows.size():
		var row=data.rows[index]
		if not row is Array or row.size()!=5 or not _integer(row[0],LIMIT):continue
		var slot:=int(row[0])
		if not pilots.has(slot) or pilots[slot].c!=row[2]:continue
		if slot==you:
			if row[1]==link.id and _integer(row[3],_sequence):last_ack=maxi(last_ack,int(row[3]))
			continue
		if row[1]==link.id:continue
		if _peers.get(slot)!=row[1]:
			feeds.erase(slot)
			_peers[slot]=row[1]
		if _accept(slot,{"q":server_tick,"ms":data.ms,"p":row[4]}):
			feeds[slot].server_clock=true
			civil.observe(self,row,bodies[index] if bodies is Array and index<bodies.size() else null)

func _apply_contacts(car,parked:bool,protected_drive:=false):
	for hit in _hits:
		if hit.event<=last_hit:continue
		last_hit=int(hit.event)
		if protected_drive and hit.other>=1001:continue
		if parked or car.spec.id!=hit.get("c") or hit.get("placement")!=car.get_meta("visual_placement",0):continue
		if car.accept_contact(hit):
			contacts+=1
			_due=now
	_hits.clear()

func start():
	if role!="host" or not link.online or not pilots.has(1):return
	launched=true
	_publish()
	status_changed.emit("racing")

func step(dt:float,_controls:Dictionary={}):
	if _closing:return
	now+=maxf(0.,dt)
	link.poll(dt)
	if _awaiting or not link.online:return
	if launched:meet.tick(self)
	if role=="client" and not you and now>_next_hello:_hello()

func offer(car,parked:bool,trial:=false,windows:=0,protected_drive:=false):
	if not launched or not link.online or _awaiting or not you:return
	soil.bind(car.track)
	if server_motion and not _hits.is_empty():_apply_contacts(car,parked or trial,protected_drive)
	if now<_due:
		soil.flush(link,now)
		return
	if car.spec.id!=_last_car or car.paint_index!=_last_paint or car.style_index!=me.style:
		if _last_car!=car.spec.id:
			me.erase("coat")
			me.erase("windows")
			_sent_coat="?"
			_coat_due=0.
		_last_car=car.spec.id
		_last_paint=_paint(car.paint_index)
		me.c=_last_car
		me.p=_last_paint
		me.style=Livery.valid(car.style_index)
		if role=="host":_publish()
		else:link.send({"k":"valley-car","c":_last_car,"p":me.p,"style":me.style},"host")
	# Skip a superseded pose if TCP is already busy. Never replay a
	# backlog of stale inputs after a stall.
	var period:=.20 if parked else (1./30. if server_motion else .04)
	_due=now+period if now>_due+period else _due+period
	if link.socket and link.socket.get_current_outbound_buffered_amount()>3500:return
	_offer_coat(car,windows)
	if role=="host" and sources.is_empty() and not soil.grid.shared:return
	_sequence+=1
	var pose:=Motion.pack(car,parked)
	# The pose was produced on a physics tick, not in this render frame.
	# During a pause that clock stops, so keep parked heartbeats on wall time.
	var stamp:=roundi((now if parked else car.track.seconds)*1000.)
	var sent:bool
	if server_motion:
		sent=link.raw({"t":"drive","q":_sequence,"ms":stamp,"c":car.spec.id,
			"w":roundi(car.omega*1000.),"kg":roundi(car.dynamics.mass),"ack":last_hit,"trial":int(trial),
			"safe":int(protected_drive),"p":pose})
	else:
		sent=link.send({"k":"valley-pose","i":you,"q":_sequence,"ms":stamp,"p":pose},"all" if role=="host" else "host")
	if sent:
		if soil.grid.shared:
			soil.anchor(pose)
			soil.flush(link,now)

func stop():
	_closing=true
	if link.online and not _awaiting and you:soil.flush(link,now,true)
	if link.online and role=="client":link.send({"k":"valley-leave"},"host")
	link.close()
	feeds.clear()
