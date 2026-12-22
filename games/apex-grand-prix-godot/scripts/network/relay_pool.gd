extends RefCounted
## Only the host chooses a venue by latency. A guest has to find the room.
## Probing both paths is safe: only ONE peer is ever allowed to send hello.
const ENDPOINTS := [
	"wss://moterrain.ru/ws",
	"wss://apex-grand-prix-ojc8.onrender.com/ws",
	"wss://apex.138-124-99-171.sslip.io/ws", # Previous address during DNS migration.
]
const SAMPLE_COUNT := 3
const COMPARE_MS := 650
const DIRECT_OPEN_MS := 6000
const OPEN_MS := 62000 # Allow a cold start when no warm route is available.
const PING_MS := 2100
const HELLO_MS := 3600
const PRIMARY_MARGIN := 9.0
const RACE_URL := "wss://moterrain.ru/online/race"

# Only on demand. A sleeping web service can return an HTTP error page
# instead of upgrading a WebSocket. One anonymous probe covers simultaneous
# connects and room searches. It never contains a room id or a pilot key.
const WARMING := 0
const AVAILABLE := 1
const UNAVAILABLE := -1
static var _probe_until := 0
static var _probe_result := WARMING
static var _request: HTTPRequest

static func backup_status() -> int:
	if Time.get_ticks_msec() < _probe_until:return _probe_result
	if is_instance_valid(_request):return WARMING
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:return AVAILABLE
	_request=HTTPRequest.new()
	_request.use_threads=true
	_request.max_redirects=0
	_request.body_size_limit=4096
	_request.timeout=48.
	_request.request_completed.connect(_probe_complete,CONNECT_ONE_SHOT)
	tree.root.add_child.call_deferred(_request)
	_request.request.call_deferred(ENDPOINTS[1].replace("wss://","https://").trim_suffix("/ws")+"/online/health")
	return WARMING

static func _probe_complete(result:int, code:int, _headers:PackedStringArray, body:PackedByteArray):
	if is_instance_valid(_request):_request.queue_free()
	_request=null
	_probe_result=UNAVAILABLE
	if result==HTTPRequest.RESULT_SUCCESS and code==200:
		var json:=JSON.new()
		if json.parse(body.get_string_from_utf8())==OK and json.data is Dictionary and json.data.get("ok")==true and json.data.get("protocol")=="apex-v1":
			_probe_result=AVAILABLE
	_probe_until=Time.get_ticks_msec()+(60000 if _probe_result==AVAILABLE else 6000)

class Route:
	var url: String
	var socket: WebSocketPeer
	var samples: Array[float] = []
	var sent_us := 0
	var key := 0
	var ready := false
	var authority := false
	var admitting := false
	var started_ms := 0

	func score() -> float:
		if authority:return -1000.
		var times := samples.duplicate()
		times.sort()
		return times[times.size()/2] + (times.back()-times.front()) * 0.25

var _routes: Array[Route] = []
var _hello: Dictionary
var _preferred: String
var _first_ready := -1
var _started := 0
var _missed := false
var _primary: String
var _client: bool

static func make_peer() -> WebSocketPeer:
	var peer := WebSocketPeer.new()
	peer.supported_protocols=PackedStringArray(["apex-v1"])
	peer.inbound_buffer_size=2097152
	peer.outbound_buffer_size=2097152
	return peer

func begin(urls: Array,hello: Dictionary,preferred: String) -> void:
	_hello=hello
	_preferred=preferred
	_client=hello.role=="client"
	_started=Time.get_ticks_msec()
	for endpoint in urls:
		var route:=Route.new()
		route.url=endpoint
		if _primary.is_empty():_primary=endpoint
		if endpoint==ENDPOINTS[1] and backup_status()!=AVAILABLE:
			_routes.append(route)
			continue
		route.socket=make_peer()
		if route.socket.connect_to_url(endpoint)==OK:
			_routes.append(route)

func _drop(route: Route) -> void:
	if route.socket:route.socket.close()
	_routes.erase(route)

func close() -> void:
	for route in _routes:
		if route.socket:route.socket.close()
	_routes.clear()
	_hello={}

func _probe(route: Route,now: int) -> void:
	route.socket.set_no_delay(true)
	route.key+=1
	route.started_ms=now
	route.sent_us=Time.get_ticks_usec()
	if route.socket.send_text(JSON.stringify({"t":"ping","k":route.key}))!=OK:
		_drop(route)

func _rejected(why: String) -> Dictionary:
	if _client and why=="no host":
		_missed=true
		return {}
	# A busy/full or rejected room is authoritative, never create a second one.
	return {"error":why}

func _advance(route: Route,now: int) -> Dictionary:
	if route.socket==null:
		match backup_status():
			WARMING:return {}
			UNAVAILABLE:
				_drop(route)
				return {}
		route.socket=make_peer()
		if route.socket.connect_to_url(route.url)!=OK:
			_drop(route)
			return {}
	var peer:=route.socket
	peer.poll()
	match peer.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			# Only the managed Render endpoint may have to wake from sleep.
			if route.url!=ENDPOINTS[1] and now-_started>DIRECT_OPEN_MS:_drop(route)
			return {}
		WebSocketPeer.STATE_OPEN:
			pass
		_:
			# A normal close can reach Godot in the same poll as the error
			# frame. The old relay sends an empty close reason on rejection.
			if route.admitting and peer.get_close_code()==1000:
				var reason:=peer.get_close_reason()
				_drop(route)
				if reason.is_empty():reason="no host" if _client else "room busy"
				return _rejected(reason)
			_drop(route)
			return {}
	if route.ready and not route.admitting:return {}
	if route.sent_us==0:
		_probe(route,now)
		return {}
	if now-route.started_ms>(HELLO_MS if route.admitting else PING_MS):
		_drop(route)
		return {}
	if peer.get_available_packet_count()==0:return {}
	var packet:=peer.get_packet()
	if packet.size()>8192:
		_drop(route)
		return {}
	var data=JSON.parse_string(packet.get_string_from_utf8())
	if not data is Dictionary:
		_drop(route)
		return {}
	if route.admitting:
		if data.get("t")=="welcome" and data.get("role")==_hello.role and data.get("room")==_hello.room:
			_routes.erase(route) # Transfer the live socket, including queued peer events.
			return {"socket":peer,"url":route.url,"welcome":data}
		_drop(route)
		if data.get("t")=="error":return _rejected(str(data.get("why","error")))
		return {}
	if data.get("t")!="pong" or data.get("k")!=route.key:
		_drop(route)
		return {}
	route.authority=_hello.has("authority") and data.get("authority")==1
	if route.authority and not _client and _preferred.is_empty() and data.get("busy",false):
		_drop(route)
		return {}
	route.samples.append(float(Time.get_ticks_usec()-route.sent_us)/1000.)
	if not _client and _preferred.is_empty() and route.samples.size()<SAMPLE_COUNT:
		_probe(route,now)
	else:
		route.ready=true
		if _first_ready<0:_first_ready=now
	return {}

func poll() -> Dictionary:
	var now:=Time.get_ticks_msec()
	for route in _routes.duplicate():
		var result:=_advance(route,now)
		if not result.is_empty():return result
	if _routes.is_empty() or now-_started>OPEN_MS:
		return {"error":"no host" if _missed else ""}
	var best: Route
	var pending:=false
	for route in _routes:
		if route.admitting:return {}
		if not route.ready:
			# Never delay a warm server just to wait for an HTTP wake-up.
			if route.socket!=null or route.url==_preferred:pending=true
			continue
		if route.url==_preferred:
			best=route
			break
		if best==null or route.score() + (0.0 if route.url==_primary else PRIMARY_MARGIN) < best.score() + (0.0 if best.url==_primary else PRIMARY_MARGIN):
			best=route
	if best==null:
		# Retry the warm path soon if a guest entered the code before the host.
		if _missed and now-_first_ready>2300:return {"error":"no host"}
		return {}
	# Rejoin the same relay first to retain the host lease and the terrain bank.
	if pending and best.url!=_preferred and now-_first_ready<COMPARE_MS:
		if not _client or not _preferred.is_empty():return {}
	best.admitting=true
	best.started_ms=now
	if best.socket.send_text(JSON.stringify(_hello))!=OK:_drop(best)
	return {}
