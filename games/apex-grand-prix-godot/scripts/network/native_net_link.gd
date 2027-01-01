class_name NativeNetLink
extends RefCounted

# WebSocketPeer speaks the existing Python relay directly. No WebView, browser
# process, JavaScript bridge or replacement relay is needed for native play.
const Pool = preload("res://scripts/network/relay_pool.gd")
const FuelMarket = preload("res://scripts/engineering/fuel_market.gd")
const BACKOFF := [0.4,0.9,1.8,3.2,5.0,6.0,6.0]
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
signal opened
signal welcome_received(data: Dictionary)
signal terrain_received(data: Dictionary)
signal valley_packet(data:Dictionary)
signal msg_received(data: Dictionary,from: int)
signal peer_changed(data: Dictionary)
signal rooms_received(rooms: Array,meta: Dictionary)
signal closed(info: Dictionary)
signal host_gone
signal leadership_changed(message:Dictionary)
var url := ""
var relays: Array = []
var _pool: Pool
var _standby: Pool
var _follow:=""
var _search_at:=0
var _preferred := ""
var entitlement
var relay_changes := 0
var role := "client"
var room := ""
var name := "игрок"
var title := "MOTERRAIN"
var browse := false
var auto_reconnect := true
var state := "off"
var id := 0
var rtt := 0.0
var rtt_max := 0.0
var loss := 0.0
var attempt := 0
var welcome: Dictionary = {}
var server_time := preload("res://scripts/network/relay_time.gd").new()
var host_retry_until:=-1.
# The private lease is sent only to the relay, never to another pilot.
var handoff:=false
var _resume:=""
var terrain_enabled:=false
var race_offer:Dictionary={}
var authoritative:=false
var status: Dictionary = {}
var refusal := ""
var refusal_why := ""
var socket: WebSocketPeer
var elapsed := 0.0
var last_in := 0.0
var up_since := 0.0
var next_ping := 0.0
var retry_at := -1.0
var ping_every := 1.0
var pong_timeout := 4.0
var closed_by_us := false
var sequence := 0
var sent_pings := 0
var got_pongs := 0
var probes: Dictionary = {}
var pings: Array[float] = []
var online: bool:
	get: return state=="up"

func _init(options: Dictionary = {}) -> void:
	url=str(options.get("url",""))
	if url.is_empty() and not options.get("browse",false):
		relays=options.get("relays",[]).duplicate()
	role=str(options.get("role","client"))
	handoff=options.get("handoff",false)
	if role=="host" or handoff:_resume=Crypto.new().generate_random_bytes(24).hex_encode()
	room=str(options.get("room","")).to_upper().left(8)
	name=str(options.get("name",name)).left(14)
	title=str(options.get("title",title)).left(48)
	browse=bool(options.get("browse",false))
	terrain_enabled=bool(options.get("terrain",false))
	race_offer=options.get("race_offer",{})
	auto_reconnect=bool(options.get("autoReconnect",options.get("auto_reconnect",true)))
	ping_every=maxf(0.2,float(options.get("pingEvery",1000.0))/1000.0)
	pong_timeout=maxf(1.0,float(options.get("pongTimeout",4000.0))/1000.0)

static func room_code(length_value: int = 8) -> String:
	var bytes := Crypto.new().generate_random_bytes(clampi(length_value,1,8))
	var output := ""
	for byte in bytes: output+=ALPHABET[byte%ALPHABET.length()]
	return output

func use_traccia(grant):
	entitlement=grant
	_resume=grant.nonce
	# Do not disclose a ticket to custom servers, probes or failover relays.
	relays=[Pool.ENDPOINTS[0] if terrain_enabled else Pool.RACE_URL]

func _hello() -> Dictionary:
	var hello:={"t":"hello","role":role,"room":room,"name":name,"title":title}
	if not _resume.is_empty():hello.resume=_resume
	if entitlement:hello.traccia=entitlement.ticket if entitlement.available() else ""
	if handoff:hello.handoff=1
	if terrain_enabled:
		hello.terrain=1
		hello.drive=1
		hello.civil=1
	if not race_offer.is_empty():
		hello.authority=1
		if role=="host":hello.race=race_offer
		if authoritative:hello.rejoining=true
	return hello

func _cancel_follow() -> void:
	_follow=""
	if _standby:
		_standby.close()
		_standby=null

# A broken host route can leave all guests connected to a healthy relay.
# Keep that live socket until either its election or a verified welcome on
# the other endpoint. No input is sent to the candidate connection.
func _check_follow() -> void:
	var now:=Time.get_ticks_msec()
	if now<_search_at:return
	if _standby==null:
		var candidates:=relays.duplicate()
		candidates.erase(url)
		if candidates.is_empty():
			_cancel_follow()
			return
		var hello:=_hello()
		hello.follow=_follow
		_standby=Pool.new()
		_standby.begin(candidates,hello,"")
	var result:=_standby.poll()
	if result.is_empty():return
	_standby.close()
	_standby=null
	if result.has("error") or result.welcome.get("follow")!=true:
		if result.has("socket"):result.socket.close()
		_search_at=now+350
		return
	_down({"code":1001})
	retry_at=-1.
	welcome={}
	pings.clear()
	sent_pings=0
	got_pongs=0
	loss=0.
	rtt=0.
	rtt_max=0.
	_use_route(result)

func _cancel_pool() -> void:
	_cancel_follow()
	if _pool!=null:
		_pool.close()
		_pool=null

func open() -> bool:
	_cancel_pool()
	if relays.is_empty() and not url.begins_with("ws://") and not url.begins_with("wss://"):
		state="dead"
		closed.emit({"reason":"bad-url","why":"Укажите адрес ws:// или wss://"})
		return false
	if socket!=null: socket.close()
	welcome={}
	probes.clear()
	pings.clear()
	sent_pings=0
	got_pongs=0
	loss=0.
	rtt=0.
	rtt_max=0.
	socket=null
	state="opening"
	closed_by_us=false
	retry_at=-1.0
	last_in=elapsed
	if not relays.is_empty():
		_pool=Pool.new()
		_pool.begin(relays,_hello(),_preferred)
		return true
	if browse and url==Pool.ENDPOINTS[1]:
		match Pool.backup_status():
			Pool.WARMING:
				retry_at=elapsed+.15
				return true
			Pool.UNAVAILABLE:
				_down({"code":1006})
				return false
	socket=Pool.make_peer()
	var error := socket.connect_to_url(url)
	if error!=OK:
		state="dead"
		closed.emit({"reason":"bad-url","why":error_string(error)})
		return false
	return true

func _poll_pool() -> void:
	var result:=_pool.poll()
	if result.is_empty():return
	_cancel_pool()
	if result.has("error"):
		if not str(result.error).is_empty():accept_message({"t":"error","why":result.error})
		_down({"code":1006,"why":"Игровые серверы не отвечают"})
		return
	_use_route(result)

func _use_route(result:Dictionary) -> void:
	socket=result.socket
	url=result.url
	if not _preferred.is_empty() and url!=_preferred:relay_changes+=1
	_preferred=url
	state="up"
	up_since=elapsed
	last_in=elapsed
	next_ping=elapsed+ping_every
	opened.emit()
	if socket!=null:accept_message(result.welcome)

func poll(dt: float) -> void:
	if not is_finite(dt) or dt<0.0: return
	elapsed+=dt
	if retry_at>=0.0 and elapsed>=retry_at:
		retry_at=-1.0
		open()
	if _pool!=null:_poll_pool()
	if socket==null: return
	socket.poll()
	var ready := socket.get_ready_state()
	if ready==WebSocketPeer.STATE_OPEN:
		if state!="up":
			# Timely input and pose packets are more important than coalescing
			# the small WebSocket writes into a larger TCP segment.
			socket.set_no_delay(true)
			state="up"
			up_since=elapsed
			last_in=elapsed
			next_ping=elapsed+ping_every
			if not browse:raw(_hello())
			opened.emit()
		while socket!=null and socket.get_available_packet_count()>0:
			var packet := socket.get_packet()
			if packet.size()>1048576: continue
			var message=JSON.parse_string(packet.get_string_from_utf8())
			if message is Dictionary: accept_message(message)
			# Some WebSocket gateways leave a rejected connection open. Once
			# hello is refused, there is no session on this socket to resume.
			if socket!=null and not refusal.is_empty() and welcome.is_empty():
				_down({"code":1008})
				return
		if not socket:return
		if not _follow.is_empty():_check_follow()
		if elapsed-last_in>pong_timeout:
			_down({"code":1006,"why":"Сервер перестал отвечать"})
			return
		if elapsed>=next_ping:
			next_ping=elapsed+ping_every
			sequence+=1
			probes[sequence]=[elapsed, Time.get_ticks_msec()]
			sent_pings+=1
			raw({"t":"ping","k":sequence})
			while probes.size()>6: probes.erase(probes.keys()[0])
	elif ready==WebSocketPeer.STATE_CONNECTING and elapsed-last_in>65.:
		_down({"code":1006,"why":"Сервер не ответил при подключении"})
	elif ready==WebSocketPeer.STATE_CLOSING and elapsed-last_in>1.5:
		_down({"code":1001})
	elif ready==WebSocketPeer.STATE_CLOSED:
		if state!="off" and state!="down" and state!="dead":
			var reason:=socket.get_close_reason()
			if welcome.is_empty() and reason in ["leadership transferred","update required","room busy","no host","room full"]:
				accept_message({"t":"error","why":reason})
			_down({"code":socket.get_close_code()})

func accept_message(message: Dictionary) -> void:
	last_in=elapsed
	match str(message.get("t","")):
		"welcome":
			if entitlement and (not entitlement.available() or message.get("traccia")!=entitlement.seat or (terrain_enabled and message.get("drive")!=1) or (not terrain_enabled and message.get("authority")!=1)):
				close()
				closed.emit({"reason":"refused","why":"traccia denied"})
				return
			authoritative=message.get("authority")==1 and not race_offer.is_empty()
			# A live server owns this race. A reconnect must never fork it
			# into a second simulation on a different relay.
			if authoritative and not relays.is_empty():relays=[url]
			id=int(message.get("id",0))
			FuelMarket.sync_clock(message.get("server"))
			server_time.observe(message.get("server"))
			welcome=message
			host_retry_until=-1.
			attempt=0
			welcome_received.emit(message)
		"leader_wait":
			if role=="client" and welcome.get("handoff")==1 and message.get("room")==room and not relays.is_empty():
				_follow=str(message.get("follow",""))
				_search_at=Time.get_ticks_msec()+500
		"leader":
			if role!="client" or welcome.get("handoff")!=1 or message.get("room")!=room:return
			if message.get("role") not in ["host","client"]:return
			_cancel_follow()
			role=message.role
			welcome.role=role
			leadership_changed.emit(message)
		"terrain":
			if terrain_enabled:terrain_received.emit(message)
		"valley-frame","valley-contact":
			# Peer envelopes ('recv') cannot enter this channel.
			if terrain_enabled and welcome.get("drive")==1:valley_packet.emit(message)
		"roomlist":
			FuelMarket.sync_clock(message.get("server"))
			rooms_received.emit(message.get("rooms",[]),message)
		"peer": peer_changed.emit(message)
		"hostgone":
			host_gone.emit()
			# The relay already removed the room. A quiet or half-open
			# socket cannot carry new poses while we wait for its close.
			if role=="client" and socket!=null and not closed_by_us:
				_down({"code":1001,"why":"Ведущий отключился"})
		"recv":
			var payload=message.get("d",{})
			if payload is Dictionary: msg_received.emit(payload,int(message.get("from",0)))
		"pong":
			var key := int(message.get("k",0))
			got_pongs+=1
			if probes.has(key):
				var probe: Array = probes[key]
				var now := Time.get_ticks_msec()
				server_time.observe(message.get("s"), now - int(probe[1]), now)
				pings.append((elapsed-float(probe[0]))*1000.0)
				FuelMarket.sync_clock(message.get("s"),pings.back())
				probes.erase(key)
				if pings.size()>12: pings.pop_front()
				rtt=0.0
				rtt_max=0.0
				for value in pings:
					rtt+=value/pings.size()
					rtt_max=maxf(rtt_max,value)
				loss=clampf(1.0-float(got_pongs)/maxi(1,sent_pings),0.0,1.0)
		"error":
			refusal=str(message.get("why","error"))
			refusal_why=str({"room busy":"Комната уже занята","no host":"В этой комнате пока нет хоста","room full":"В комнате максимум игроков","update required":"Обновите игру через MOTERRAIN Launcher, чтобы войти в комнату."}.get(refusal,"Сервер отклонил подключение"))
		"status": status=message

func _down(info: Dictionary) -> void:
	_cancel_follow()
	if socket!=null: socket.close()
	socket=null
	state="down"
	probes.clear()
	if not welcome.is_empty() and elapsed-up_since>3.0: attempt=0
	# A dropped host connection can remain registered briefly. A brand
	# new room still refuses occupied codes immediately.
	if role=="host" and not welcome.is_empty() and host_retry_until<0.:host_retry_until=elapsed+18.
	if refusal=="leadership transferred" and role=="host" and handoff:
		# The old leader cannot take the room back after the reconnect window.
		role="client"
		host_retry_until=-1.
		refusal=""
		refusal_why=""
		leadership_changed.emit({"role":"client","returning":true})
	var waiting_for_host := refusal=="no host" and role=="client"
	var stale_host:=refusal=="room busy" and role=="host" and elapsed<host_retry_until
	if closed_by_us or (not refusal.is_empty() and not waiting_for_host and not stale_host) or not auto_reconnect:
		info.reason="refused" if not refusal.is_empty() else "closed"
		info.why=refusal_why if not refusal_why.is_empty() else info.get("why","")
		closed.emit(info)
	else:
		var wait: float=BACKOFF[mini(attempt,BACKOFF.size()-1)]
		attempt=mini(attempt+1,BACKOFF.size()-1)
		retry_at=elapsed+wait
		info.merge({"reason":"waiting" if waiting_for_host else "retry","waitingForHost":waiting_for_host,"retryIn":wait,"attempt":attempt,"why":refusal_why if not refusal_why.is_empty() else info.get("why","")},true)
		closed.emit(info)
	refusal=""
	refusal_why=""

func raw(data: Dictionary) -> bool:
	if socket==null or socket.get_ready_state()!=WebSocketPeer.STATE_OPEN: return false
	return socket.send_text(JSON.stringify(data))==OK

func send(data: Dictionary,to = "all") -> bool:
	return raw({"t":"send","to":to,"d":data})

func request_rooms() -> void:
	raw({"t":"rooms"})

func close() -> void:
	_cancel_pool()
	closed_by_us=true
	retry_at=-1.0
	if socket!=null:
		if online and welcome.get("handoff")==1:
			raw({"t":"leave"})
			socket.close(1000,"leave")
		else:socket.close()
	socket=null
	state="off"
