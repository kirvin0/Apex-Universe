extends SceneTree
## Loopback only, behind the site's TLS proxy. Every driver (including the
## organiser) is remote to the single authoritative NativeRace for the room.
const Race=preload("res://scripts/driving/native_race.gd")
const Field=preload("res://scripts/driving/rival_field.gd")
const Net=preload("res://scripts/network/native_net_race.gd")
const MAX_SOCKETS=40
const MAX_ROOMS=4
const MAX_CARS=24
const GRACE=18.
var server:=TCPServer.new()
var clients:Dictionary={}
var rooms:Dictionary={}
var catalog:Dictionary
var serial:=0
var clock:=0.
var code_pattern:=RegEx.new()
var lease_pattern:=RegEx.new()
var ticket_pattern:=RegEx.new()
var grant_key:=PackedByteArray()

func verify_traccia(token,nonce:String)->int:
	if grant_key.size()!=32 or not token is String or token.length()!=77 or not ticket_pattern.search(token):return 0
	var parts=token.split(".")
	var now=Time.get_unix_time_from_system()
	if int(parts[1])<now or int(parts[1])>now+185:return 0
	var claim=("traccia.v1."+parts[0]+"."+parts[1]+"."+nonce).to_utf8_buffer()
	var crypto=Crypto.new()
	var proof=crypto.hmac_digest(HashingContext.HASH_SHA256,grant_key,claim)
	return int(parts[0]) if crypto.constant_time_compare(proof,parts[2].hex_decode()) else 0


class Peer:
	var socket:=WebSocketPeer.new()
	var id:int
	var code:=""
	var key:=""
	var last:float
	var tokens:=80.
	var metadata_at:=0.
	var radio_at:=0.
	var ready:=false
	var spectator:=false
	var owner:=0
	var left:=false
	func write(packet:Dictionary,replaceable:=false):
		if socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:return
		if replaceable and socket.get_current_outbound_buffered_amount()>32768:return
		if socket.send_text(JSON.stringify(packet))!=OK:socket.close(1013,"slow reader")
	func reject(reason:String):
		write({"t":"error","why":reason})
		socket.close(1000,reason)

class Room:
	# NativeNetRace link adapter. Nothing from a player is broadcast directly.
	signal msg_received(data:Dictionary,from:int)
	signal welcome_received(data:Dictionary)
	signal peer_changed(data:Dictionary)
	signal host_gone
	var online:=true
	var members:Dictionary={}
	var net
	var leader:=""
	var watcher:=""
	var abandon:=0.
	var next_start:=0.
	var reserve:Dictionary={}
	func pending()->int:
		var count:=0
		for p in members.values():
			if not p.spectator and not p.ready:count+=1
		return count
	func poll(_dt:float):pass
	func close():online=false
	func send(data:Dictionary,to="all")->bool:
		var wire:={"t":"recv","from":0,"d":data}
		for p in members.values():
			if (not to is int or to==p.id) and p.ready:
				p.write(wire,data.k=="snap")
		return true
	func watch(_roster:Dictionary):
		for p in members.values():
			if p.spectator and p.ready:
				var msg:Dictionary=net.roster_message()
				msg.you=0
				send(msg,p.id)
	func count():
		send({"k":"participants","count":members.size()})
	func dispose():
		net.stop()
		net=null
		members.clear()

func _initialize():
	Engine.max_fps=120
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	code_pattern.compile("^[A-Z0-9-]{4,8}$")
	ticket_pattern.compile("^[12][.][0-9]{10}[.][0-9a-f]{64}$")
	var folder=OS.get_environment("CREDENTIALS_DIRECTORY")
	if folder!="" and FileAccess.file_exists(folder.path_join("traccia.key")):
		grant_key=FileAccess.get_file_as_bytes(folder.path_join("traccia.key"))
	lease_pattern.compile("^[0-9a-f]{48}$")
	var port:=int(OS.get_environment("RACE_PORT")) if OS.has_environment("RACE_PORT") else 18753
	if server.listen(port,"127.0.0.1")!=OK:
		quit(1)
		return
	print("MOTERRAIN authority ready ",port)

func capacity()->int:
	var free:=MAX_CARS
	for r in rooms.values():free-=r.net.race.cars.size()+r.reserve.size()+r.pending()
	return free

func find_item(entries:Array,id)->Dictionary:
	if not id is String:return {}
	for row in entries:
		if row.id==id:return row
	return {}

func create(p:Peer,msg:Dictionary)->Room:
	if rooms.size()>=MAX_ROOMS or not msg.get("race") is Dictionary:return null
	var opt:Dictionary=msg.race
	var car:=find_item(catalog.cars,opt.get("car"))
	if opt.get("car")=="traccia" and p.owner>0:car=preload("res://traccia/spec.gd").build()
	var track:=find_item(catalog.tracks,opt.get("track"))
	if car.is_empty() or track.is_empty():return null
	var tier=opt.get("tier")
	if tier not in ["easy","normal","hard","insane"]:tier="normal"
	var bots:=0 if track.mode=="drag" else int(Net._input_scalar(opt,"bots",0,7))
	if capacity()<bots+1:return null
	var settings:={"mode":track.mode,"difficulty":tier,"laps":maxi(1,int(Net._input_scalar(opt,"laps",1,100))),
		"transmission":"manual" if opt.get("manual")==true else "auto","opponents":bots,
		"pilot_paint":int(Net._input_scalar(opt,"paint",0,9))}
	if bots:settings.opponent_specs=Field.roster(catalog,car,track,{},true)
	var room:=Room.new()
	room.leader=p.key
	if opt.get("play")==false:room.watcher=p.key
	room.net=Net.new(Race.create(car,track,settings),room,catalog,{"role":"host","host_plays":false,"sync_grid":true})
	room.net.roster_changed.connect(room.watch)
	return room

func hello(p:Peer,msg:Dictionary):
	var code=msg.get("room")
	var key=msg.get("resume")
	var role=msg.get("role")
	if not p.code.is_empty() or msg.get("authority")!=1 or msg.get("handoff")!=1 or role not in ["client","host"] or not code is String or not code_pattern.search(code) or code.begins_with("V-") or not key is String or not lease_pattern.search(key):
		p.reject("update required")
		return
	p.owner=verify_traccia(msg.get("traccia"),key)
	if not p.owner and (msg.has("traccia") or (msg.get("race") is Dictionary and msg.race.get("car")=="traccia")):
		p.reject("traccia denied")
		return
	p.key=key
	var r:Room=rooms.get(code)
	if r==null:
		if role!="host" or msg.get("rejoining")==true:
			p.reject("no host")
			return
		r=create(p,msg)
		if r==null:
			p.reject("room full")
			return
		rooms[code]=r
	elif role=="host" and r.leader!=key:
		p.reject("leadership transferred" if r.reserve.has(key) else "room busy")
		return
	for other in r.members.values():
		if other.key==key:
			other.socket.close(1000,"replaced")
			drop(other)
			break
	p.spectator=r.watcher==key
	var limit:=2 if r.net.race.settings.mode=="drag" else 8
	if not p.spectator and not r.reserve.has(key) and (capacity()<=0 or r.net.seats.size()+r.reserve.size()+r.pending()>=limit):
		p.reject("room full")
		return
	p.code=code
	r.members[p.id]=p
	r.reserve.erase(key)
	if r.members.size()==1:r.leader=key
	r.abandon=0.
	p.write({"t":"welcome","id":p.id,"room":code,"role":role,"authority":1,"traccia":p.owner,"handoff":1,"radio":1,"server":int(Time.get_unix_time_from_system()*1000.),"participants":r.members.size()})
	if (role=="host")!=(r.leader==key):
		p.write({"t":"leader","room":code,"role":"host" if r.leader==key else "client"})

func drop(p:Peer):
	clients.erase(p.id)
	if not rooms.has(p.code):return
	var r:Room=rooms[p.code]
	r.members.erase(p.id)
	if not p.left and not p.spectator and p.ready:r.reserve[p.key]=clock+GRACE
	var previous:String=r.net.race.state
	r.net.release(p.id)
	# The last disconnected driver can return to an otherwise empty grid.
	if not p.left and r.members.is_empty() and r.net.race.cars.is_empty() and previous in ["racing","paused"]:
		r.net.race._set_state(previous)
	if r.members.is_empty():
		if p.left:
			r.dispose()
			rooms.erase(p.code)
		else:r.abandon=clock+GRACE
		return
	if p.key==r.leader:
		var next:Peer=r.members.values()[0]
		r.leader=next.key
		next.write({"t":"leader","room":p.code,"role":"host"})
		if r.net.race.state=="paused":r.net.resume()
	r.count()

func dispatch(p:Peer,msg:Dictionary):
	if not msg.get("t") is String:return
	match msg.get("t"):
		"ping":
			if msg.get("k") is float or msg.get("k") is int:
				p.write({"t":"pong","k":msg.k,"s":int(Time.get_unix_time_from_system()*1000.),"authority":1,"busy":rooms.size()>=MAX_ROOMS or capacity()<1})
		"rooms":
			# Public connections join by invitation, as on both legacy relays.
			p.write({"t":"roomlist","rooms":[]})
		"hello":hello(p,msg)
		"leave":
			p.left=true
			p.socket.close(1000,"leave")
		"send":
			if not rooms.has(p.code) or not msg.get("d") is Dictionary:return
			var r:Room=rooms[p.code]
			var data:Dictionary=msg.d
			if not data.get("k") is String:return
			for key in data:
				if not key is String:return
				var v=data[key]
				if v is float and is_finite(v) and absf(v)<2147483648.:continue
				if v is bool or (v is String and v.length()<=64 and key in ["k","action","c","n","re","relief"]):continue
				return
			match data.get("k"):
				"hey":
					if p.ready:return
					if data.get("fv")!=Net.WHEEL_PHYSICS_VERSION:
						p.reject("update required")
						return
					if data.get("c")=="traccia" and not p.owner:
						p.reject("traccia denied")
						return
					data.owner=p.owner
					p.ready=true
					if p.spectator:
						r.watch({})
						r.send(r.net.snapshot_message(),p.id)
					else:
						data.re=p.key.sha256_text().left(32)
						r.net.receive(data,p.id)
					r.count()
				# Compatibility with pre-2.2.29 drivers only. New receivers use UTC.
				"radio-ask":
					if not p.ready or p.key==r.leader or clock<p.radio_at:return
					p.radio_at=clock+1.
					for host in r.members.values():
						if host.key==r.leader and host.ready:
							host.write({"t":"recv","from":p.id,"d":{"k":"radio-ask"}})
				"radio":
					if not p.ready or p.key!=r.leader or clock<p.radio_at:return
					var state:={"k":"radio"}
					var limits:={"s":3,"i":4,"p":180000,"r":1000}
					for key in limits:
						var n=data.get(key)
						if not n is float or n!=floor(n) or n<0 or n>limits[key]:return
						state[key]=int(n)
					p.radio_at=clock+.04
					for guest in r.members.values():
						if guest.ready and guest.id!=p.id:
							guest.write({"t":"recv","from":0,"d":state},true)
				"manage":
					if p.key!=r.leader or not p.ready:return
					match data.get("action"):
						"start":
							if clock>=r.next_start and not r.net.race.cars.is_empty():
								r.next_start=clock+2.
								r.net.start()
						"pause":r.net.pause()
						"resume":r.net.resume()
				"in","ready","meta":
					if not p.ready or p.spectator:return
					if data.k=="meta":
						if clock<p.metadata_at:return
						p.metadata_at=clock+.12
					if data.k=="in":
						if not (data.get("p",0) is float or data.get("p",0) is int):return
						data.fs=r.net.race.state=="countdown" and Net._input_scalar(data,"t",0.,1000.)>180.
					r.net.receive(data,p.id)

func _process(dt:float)->bool:
	clock+=dt
	if server.is_connection_available():
		var stream:=server.take_connection()
		if clients.size()<MAX_SOCKETS:
			var p:=Peer.new()
			p.socket.supported_protocols=PackedStringArray(["apex-v1"])
			p.socket.inbound_buffer_size=32768
			p.socket.outbound_buffer_size=131072
			stream.set_no_delay(true)
			if p.socket.accept_stream(stream)==OK:
				serial+=1
				p.id=serial
				p.last=clock
				clients[serial]=p
	for p in clients.values():
		p.socket.poll()
		if p.socket.get_ready_state()==WebSocketPeer.STATE_CLOSED or clock-p.last>(12. if p.ready else 5.):
			drop(p)
			continue
		p.tokens=minf(80.,p.tokens+dt*90.)
		for i in mini(12,p.socket.get_available_packet_count()):
			var bytes:PackedByteArray=p.socket.get_packet()
			p.tokens-=1.
			if p.tokens<0 or bytes.size()>2048 or not p.socket.was_string_packet():
				p.socket.close(1008,"limit")
				break
			var json:=JSON.new()
			if json.parse(bytes.get_string_from_utf8())!=OK or not json.data is Dictionary:
				p.socket.close(1008,"bad message")
				break
			p.last=clock
			dispatch(p,json.data)
			if p.socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:break
		if p.left:drop(p)
	for code in rooms.keys():
		var room:Room=rooms[code]
		if room.abandon>0 and clock>room.abandon:
			room.dispose()
			rooms.erase(code)
			continue
		for key in room.reserve.keys():
			if clock>room.reserve[key]:room.reserve.erase(key)
		if not room.members.is_empty() and not room.net.race.cars.is_empty():room.net.step(dt)
	return false
