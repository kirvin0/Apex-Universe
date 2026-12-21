extends RefCounted
## Active time for this Windows user, shared by all pilots and launch paths.
## Only the game writes. The launcher can disappear or restart at any time.

const IDLE_MS := 300_000
const CHECKPOINT_MS := 15_000
const MAX_GAP_MS := 5_000
const MAX_TOTAL := 3_155_760_000_000

var _path: String
var _last := -1
var _activity: int
var _tracking := false
var _saved := 0
var _pending := 0
var _retry_at := 0

func _init(path := "user://playtime", now := Time.get_ticks_msec()) -> void:
	_path = path
	_activity = now
	_saved = maxi(_read(".0"), _read(".1"))

func input(event: InputEvent, now := Time.get_ticks_msec()) -> void:
	if event is InputEventJoypadMotion and absf(event.axis_value) < .25: return
	if event is InputEventMouseMotion and event.relative.is_zero_approx(): return
	if event is InputEventKey and event.echo: return
	_activity = now

func poll(app, now: int) -> void:
	if _last >= 0 and now - _last < 250: return
	var window = app.get_window()
	var active: bool = window.has_focus() and window.mode != Window.MODE_MINIMIZED and not app.get_tree().paused
	var moving := false
	if active and app.screen == "race":
		var view = app.race_view
		active = is_instance_valid(view) and not is_instance_valid(view.loading_card) \
			and not is_instance_valid(view.pause_panel) and view.sim != null and view.sim.state != "paused"
		moving = active and view.sim.player != null and view.sim.player.speed > 1.0 and not view.results_shown
	sample(now, active, moving)

func sample(now: int, active: bool, moving := false) -> void:
	# Monotonic time, independent of simulation speed and the system clock.
	# Never fill a gap from suspend or a long stall with invented play time.
	var elapsed := now - _last
	if _tracking and elapsed > 0 and elapsed <= MAX_GAP_MS:
		_pending += maxi(0, mini(now, _activity + IDLE_MS) - _last)
	_last = now
	if active and moving: _activity = now
	_tracking = active and now < _activity + IDLE_MS
	if _pending > 0 and now >= _retry_at and (not _tracking or _pending >= CHECKPOINT_MS or _saved % 60_000 + _pending >= 60_000):
		_save(now)

func stop() -> void:
	_retry_at = 0
	sample(Time.get_ticks_msec(), false)

# Alternate eight-byte little-endian millisecond totals. A crash or an
# interrupted write leaves the other checkpoint intact. No per-session logs.
func _read(suffix: String) -> int:
	var file := FileAccess.open(_path + suffix, FileAccess.READ)
	if not file or file.get_length() != 8: return 0
	var value := file.get_64()
	return value if value >= 0 and value <= MAX_TOTAL else 0

func _save(now: int) -> void:
	_retry_at = now + CHECKPOINT_MS
	var a := _read(".0")
	var b := _read(".1")
	var total := maxi(_saved, maxi(a, b)) + _pending
	var file := FileAccess.open(_path + (".0" if a <= b else ".1"), FileAccess.WRITE)
	if not file: return
	file.store_64(total)
	file.flush()
	if file.get_error() != OK: return
	file.close()
	_saved = total
	_pending = 0
	_retry_at = 0
