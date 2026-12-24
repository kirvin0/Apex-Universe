extends Node
## A local dial over three continuous UTC programmes. No room leader owns
## a station. Only the tuned file is decoded, even after a late join.
signal track_changed
signal check_playhead

const Link = preload("res://scripts/network/native_net_link.gd")
# Per-file lengths in ms. The audio test verifies all fifteen Oggs.
const LENGTHS := [
	[137483,135340,156619,139470,153940],
	[151919,162268,164911,169131,148032],
	[155179,155634,148032,156619,163052]
]

var link: Link
var station := 0
var track := 0
var _start_ms := 0
var _end_ms := 0
var _next_check := 0
var _revision := -1

func _init(connection: Link, channel: int) -> void:
	link = connection
	tune(channel)

# Resolve any point directly. Untuned stations need no timers, packets or
# saved playheads. Integer remainders avoid accumulated drift over long runs.
static func programme(channel: int, utc_ms: int) -> Vector2i:
	if channel < 1 or channel > LENGTHS.size(): return Vector2i.ZERO
	var lengths: Array = LENGTHS[channel-1]
	var cycle := 0
	for duration: int in lengths: cycle += duration
	var cursor := posmod(utc_ms,cycle)
	for index in lengths.size():
		if cursor < lengths[index]: return Vector2i(index,cursor)
		cursor -= lengths[index]
	return Vector2i.ZERO

func tune(channel: int) -> void:
	if channel < 0 or channel > LENGTHS.size(): return
	station = channel
	track = 0
	set_process(station != 0)
	if station: _resolve(Time.get_ticks_msec())
	else: link.server_time.cancel_probe()

func _exit_tree() -> void:
	link.server_time.cancel_probe()

func _resolve(now: int) -> void:
	var slot := programme(station,link.server_time.at(now))
	_revision = link.server_time.revision
	track = slot.x
	_start_ms = now - slot.y
	_end_ms = _start_ms + int(LENGTHS[station-1][track])

func position() -> float:
	if not station: return 0.
	return clampi(Time.get_ticks_msec()-_start_ms,0,_end_ms-_start_ms-1)*.001

func _process(_delta: float) -> void:
	if not station: return
	var now := Time.get_ticks_msec()
	if link.authoritative and link.url == Link.Pool.RACE_URL and not link.server_time.revision:
		link.server_time.poll_fallback(Link.Pool.ENDPOINTS[0],now)
	if now >= _end_ms or _revision != link.server_time.revision:
		var old := track
		_resolve(now)
		if track != old:
			track_changed.emit()
			_next_check = now + 250
	if now >= _next_check:
		_next_check = now + 250
		check_playhead.emit()
