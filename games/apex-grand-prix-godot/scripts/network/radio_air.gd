extends Node
## A room shares a playhead, never an audio stream. The clock keeps running
## while the decoder is unloaded (mute, loss of focus or a slow disk).
signal tuned
signal check_playhead

const Link = preload("res://scripts/network/native_net_link.gd")
# Exact decoded durations rounded to milliseconds. Checked against all 15 Oggs.
const LENGTHS := [
	[137483,135340,156619,139470,153940],
	[151919,162268,164911,169131,148032],
	[155179,155634,148032,156619,163052]
]

var link: Link
var station := 0
var tracks: Array
var start_ms := 0
var locked := false
var automatic := false
var _next_check := 0
var _next_packet := 0
var _last_packet := -1500
var _leader := false
var _online := false
var _calibrated := false

func _init(connection: Link, prefs: Dictionary) -> void:
	link = connection
	tracks = prefs.radio_tracks.duplicate()
	station = prefs.radio_station if link.role=="host" else 0
	start_ms = Time.get_ticks_msec()

func _ready() -> void:
	link.msg_received.connect(_receive)
	_sync_role(Time.get_ticks_msec())

func _exit_tree() -> void:
	link.msg_received.disconnect(_receive)

func can_tune() -> bool:
	return link.role=="host" and not automatic

func position() -> float:
	return (Time.get_ticks_msec()-start_ms)*.001 if station else 0.

func tune(channel: int, skip: bool) -> void:
	if not can_tune(): return
	station = channel
	if skip and station:
		tracks[station-1] = (tracks[station-1]+1)%5
	start_ms = Time.get_ticks_msec()
	locked = true
	_send(start_ms)
	tuned.emit()

func _sync_role(now: int) -> void:
	_online = link.online and not link.welcome.is_empty()
	_leader = link.role=="host"
	_next_packet = 0
	_calibrated = false
	if not _online: return
	# A fresh room can start before the first normal WebSocket ping.
	if link.rtt<=0. and link.probes.is_empty(): link.next_ping = link.elapsed
	automatic = link.authoritative and link.welcome.get("radio")!=1
	if automatic:
		# Older race servers cannot forward tuning messages. Keep a common
		# room programme for clients with synchronised system clocks.
		station = 1+link.room.hash()%3
		var lengths: Array = LENGTHS[station-1]
		var total := int(lengths.reduce(func(a,b):return a+b))
		tracks[station-1] = 0
		start_ms = now-int(Time.get_unix_time_from_system()*1000.)%total
		_advance(now)
		locked = true
	elif _leader:
		if not locked: start_ms = now
		locked = true
		_send(now)
	else:
		# Ask once on join. Periodic beacons repair missed packets on reconnect.
		link.send({"k":"radio-ask"},"host")
	tuned.emit()

func _send(now: int) -> void:
	if not _online or not can_tune(): return
	# A join often arrives in the same frame as the initial beacon. Queue
	# the latest state at the rate limit instead of losing that request.
	if now-_last_packet<80:
		_next_packet = _last_packet+80
		return
	_last_packet = now
	_calibrated = link.rtt>0.
	_next_packet = now+1500
	link.send({"k":"radio","s":station,"i":tracks[station-1] if station else 0,
		"p":maxi(0,now-start_ms) if station else 0,"r":clampi(roundi(link.rtt),0,1000)})

func _receive(data: Dictionary, from: int) -> void:
	if automatic: return
	var now := Time.get_ticks_msec()
	if link.role=="host":
		if data.get("k")=="radio-ask" and from>0:
			_send(now)
		return
	if from!=0 or data.get("k")!="radio": return
	for key in ["s","i","p","r"]:
		var x = data.get(key)
		if not (x is int or x is float) or not is_finite(x) or x<0 or x>180000 or x!=floor(x): return
	var channel := int(data.s)
	var index := int(data.i)
	if channel>3 or index>4 or data.r>1000: return
	if channel and data.p>=LENGTHS[channel-1][index]: return
	var changed: bool = not locked or channel!=station or (channel>0 and tracks[channel-1]!=index)
	station = channel
	if channel: tracks[channel-1] = index
	# Both peers measure their own round trip to the same relay in ms.
	var measured: bool = link.rtt>0. and data.r>0
	# Until both samples arrive, use the known round trip for both legs.
	var rtt := (link.rtt+float(data.r))*.5 if measured else maxf(link.rtt,data.r)
	var delay := clampi(roundi(rtt),0,450)
	var estimate := now-int(data.p)-delay
	# Replace the provisional clock immediately instead of smoothing a
	# missing latency sample into the next several seconds of playback.
	if changed or (measured and not _calibrated) or absi(estimate-start_ms)>180:
		start_ms = estimate
	else:
		start_ms += roundi((estimate-start_ms)*.2)
	_calibrated = measured
	locked = true
	if changed: tuned.emit()

func _advance(now: int) -> bool:
	if not station: return false
	var slot := station-1
	var lengths: Array = LENGTHS[slot]
	var before := start_ms
	while now-start_ms>=lengths[tracks[slot]]:
		start_ms += lengths[tracks[slot]]
		tracks[slot] = (tracks[slot]+1)%5
	return start_ms!=before

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _leader!=(link.role=="host") or _online!=(link.online and not link.welcome.is_empty()):
		_sync_role(now)
	if locked and _advance(now):
		tuned.emit()
		_next_packet = 0
	if _online and can_tune() and (now>=_next_packet or (not _calibrated and link.rtt>0.)):
		_send(now)
	if locked and now>=_next_check:
		_next_check = now+250
		check_playhead.emit()
