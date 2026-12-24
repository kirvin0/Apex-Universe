extends RefCounted
## UTC on this connection, advanced by monotonic ticks even through pauses
## and reconnects. A wall clock is only a provisional fallback for old servers.
var _peer: WebSocketPeer
var _sent := -1
var _deadline := 0
var _retry_at := 0

var _offset := roundi(Time.get_unix_time_from_system()*1000.) - Time.get_ticks_msec()
var _best_rtt := INF
var _last_sample := -1
var revision := 0

func at(ticks_ms: int) -> int:
	return ticks_ms + _offset

# Called only from relay control frames. Never accept peer-supplied time.
func observe(stamp, rtt_ms := -1, now := Time.get_ticks_msec()) -> void:
	if not (stamp is int or stamp is float) or not is_finite(stamp): return
	if stamp < 1704067200000 or stamp >= 4102444800000: return
	if rtt_ms < 0:
		# Welcome messages lack a round-trip measurement. Don't throw away
		# a calibrated clock if a new socket takes over the same session.
		if revision > 0: return
		_offset = int(stamp) - now
	else:
		if rtt_ms > 2000: return
		if _last_sample >= 0 and now - _last_sample > 8000: _best_rtt = INF
		if rtt_ms > _best_rtt + 45.: return
		var candidate := int(stamp) + roundi(rtt_ms * .5) - now
		var error := candidate - _offset
		if is_inf(_best_rtt) or absi(error) > 160:
			_offset = candidate
		else:
			_offset += roundi(error * .22)
		_best_rtt = minf(_best_rtt + .75, rtt_ms)
		_last_sample = now
	revision += 1
	cancel_probe()

# The original production race authority has no UTC fields. Take a single
# anonymous time sample from its co-located relay. Never join a second room.
func cancel_probe() -> void:
	if _peer:
		_peer.close()
		_peer = null

func poll_fallback(url: String, now: int) -> void:
	if revision: return
	if not _peer:
		if now < _retry_at: return
		_retry_at = now + 15000
		_deadline = now + 6000
		_sent = -1
		_peer = WebSocketPeer.new()
		_peer.supported_protocols = PackedStringArray(["apex-v1"])
		if _peer.connect_to_url(url) != OK:
			cancel_probe()
			return
	_peer.poll()
	if now >= _deadline or _peer.get_ready_state() >= WebSocketPeer.STATE_CLOSING:
		cancel_probe()
	elif _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if _sent < 0:
			_sent = now
			if _peer.send_text('{"t":"ping","k":1}') != OK: cancel_probe()
		elif _peer.get_available_packet_count():
			var data = JSON.parse_string(_peer.get_packet().get_string_from_utf8())
			if data is Dictionary and data.get("t") == "pong" and data.get("k") == 1:
				observe(data.get("s"), now - _sent, now)
			cancel_probe()
