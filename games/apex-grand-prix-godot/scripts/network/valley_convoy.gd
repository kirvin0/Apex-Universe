extends RefCounted
## Invitation-only free driving. Each driver owns only their car. The leader
## owns the seat list and meeting point. No received packet can relocate the
## local driver, spend fuel, complete a mission or change a save.
const Link=preload("res://scripts/network/native_net_link.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Motion=preload("res://scripts/network/valley_motion.gd")
const LIMIT:=4
const TITLE:="Blackstone Valley"
signal status_changed(value:String)
signal roster_changed(value:Dictionary)
var link
var role:String
var ids:Dictionary={}
var sites:Dictionary={}
var location:="factory"
var launched:=false
var roster:Dictionary={}
var pilots:Dictionary={}
var sources:Dictionary={}
var feeds:Dictionary={}
var you:=0
var me:Dictionary
var now:=0.
var _due:=0.
var _next_hello:=0.
var _sequence:=0
var _awaiting:=true
var _closing:=false
var _last_car:=""
var _last_change:Dictionary={}
var _last_received:Dictionary={}

func _init(channel,catalog:Dictionary,config:Dictionary):
	link=channel
	role=link.role
	for car in catalog.cars:ids[car.id]=true
	for item in Map.survey().launch:sites[item.id]=true
	if config.get("site","") in sites:location=config.site
	me={"i":1,"c":config.car_id,"k":"l","n":link.name}
	_last_car=me.c
	link.welcome_received.connect(_welcome)
	link.msg_received.connect(_receive)
	link.peer_changed.connect(_peer)
	link.host_gone.connect(_host_lost)
	link.closed.connect(_lost)

func _welcome(message:Dictionary):
	_awaiting=false
	feeds.clear()
	_last_received.clear()
	if role=="host":
		you=1
		me.i=you
		pilots={1:me}
		sources.clear()
		_publish()
		status_changed.emit("racing" if launched else "waiting")
	elif message.get("title","")==TITLE:
		you=0
		_hello()
	else:
		status_changed.emit("wrong-version")
		link.close()

func _hello():
	_next_hello=now+1.6
	link.send({"k":"valley","v":1,"n":me.n,"c":me.c},"host")

func _host_lost():
	_lost({})
	status_changed.emit("host-gone")

func _lost(_info:Dictionary):
	_awaiting=true
	feeds.clear()
	sources.clear()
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
	pilots.erase(slot)
	feeds.erase(slot)
	_last_change.erase(slot)
	_last_received.erase(slot)
	_publish()

func _publish():
	roster={"k":"valley-list","s":pilots.values(),"go":launched,"site":location}
	for connection in sources:
		var message:=roster.duplicate()
		message.you=sources[connection]
		link.send(message,connection)
	roster_changed.emit(roster)

func _claim(data:Dictionary,source:int):
	if data.get("v")!=1 or not ids.has(data.get("c")) or source<=0:return
	if sources.has(source):
		_publish()
		return
	if pilots.size()>=LIMIT:
		link.send({"k":"valley-full"},source)
		return
	var slot:=2
	while pilots.has(slot):slot+=1
	var title:=str(data.get("n","")).strip_edges().left(14).replace("\n"," ").replace("\r"," ")
	sources[source]=slot
	pilots[slot]={"i":slot,"k":"r","c":data.c,"n":title if title!="" else "Пилот %d"%slot}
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
		accepted[slot]={"i":slot,"n":pilot.n.left(14).replace("\n"," ").replace("\r"," "),"c":pilot.c,"k":"r"}
	if not accepted.has(1) or not accepted.has(int(data.you)):return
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

func _receive(data:Dictionary,source:int):
	var k=data.get("k")
	if role=="host":
		if k=="valley":
			_claim(data,source)
			return
		if not sources.has(source):return
		if k=="valley-leave":
			_peer({"id":source,"ev":"leave"})
			return
		var slot:int=sources[source]
		if k=="valley-car" and ids.has(data.get("c")) and data.c!=pilots[slot].c:
			if now-_last_change.get(slot,-3.)<1.:
				link.send({"k":"valley-retry"},source)
				return
			_last_change[slot]=now
			pilots[slot].c=data.c
			feeds.erase(slot)
			_publish()
			return
		if k=="valley-pose" and launched and _accept(slot,data):
			# Do not relay any unvalidated fields or a guest-supplied identity.
			if sources.size()>1:
				link.send({"k":"valley-pose","i":slot,"q":data.q,"p":data.p})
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
	if not feeds[slot].push(int(data.q),now,data.p):return false
	_last_received[slot]=now
	return true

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
	if role=="client" and not you and now>_next_hello:_hello()

func offer(car,parked:bool):
	if not launched or not link.online or _awaiting or not you or now<_due:return
	if car.spec.id!=_last_car:
		_last_car=car.spec.id
		me.c=_last_car
		if role=="host":_publish()
		else:link.send({"k":"valley-car","c":_last_car},"host")
	# Skip a superseded pose if TCP is already busy. Never replay a
	# backlog of stale inputs after a stall.
	var period:=.20 if parked else .04
	_due=now+period if now>_due+period else _due+period
	if role=="host" and sources.is_empty():return
	if link.socket and link.socket.get_current_outbound_buffered_amount()>3500:return
	_sequence+=1
	link.send({"k":"valley-pose","i":you,"q":_sequence,"p":Motion.pack(car,parked)},"all" if role=="host" else "host")

func stop():
	_closing=true
	if link.online and role=="client":link.send({"k":"valley-leave"},"host")
	link.close()
	feeds.clear()
