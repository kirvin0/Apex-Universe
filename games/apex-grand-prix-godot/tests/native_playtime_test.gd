extends SceneTree

const Clock = preload("res://scripts/domain/native_playtime.gd")

class Session:
	var mode := Window.MODE_WINDOWED
	var foreground := true
	var screen := "home"
	var paused := false
	var race_view
	func get_window(): return self
	func get_tree(): return self
	func has_focus(): return foreground

class Race:
	var loading_card
	var pause_panel
	var sim := {"state":"racing", "player":{"speed":0.0}}
	var results_shown := false

var path := "user://test-clock-%s" % OS.get_process_id()
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func _initialize() -> void:
	for ext in [".0", ".1"]:
		if FileAccess.file_exists(path + ext): DirAccess.remove_absolute(path + ext)
	var session := Session.new()
	var clock := Clock.new(path, 0)
	check(clock._saved == 0, "A new counter starts empty")
	for i in 121: clock.poll(session, i * 250)
	check(Clock.new(path)._saved == 30_000, "Live checkpoints in the garage")
	session.foreground = false
	clock.poll(session, 30_250)
	clock.poll(session, 32_000)
	session.foreground = true
	session.mode = Window.MODE_MINIMIZED
	clock.poll(session, 34_000)
	session.mode = Window.MODE_WINDOWED
	session.screen = "race"
	session.race_view = Race.new()
	session.race_view.loading_card = RefCounted.new()
	clock.poll(session, 36_000)
	session.race_view.loading_card = null
	session.race_view.pause_panel = RefCounted.new()
	clock.poll(session, 38_000)
	session.race_view.pause_panel = null
	session.race_view.sim.state = "paused"
	clock.poll(session, 40_000)
	check(clock._saved == 30_250 and clock._pending == 0, "Focus, minimise, loading, pause and pause overlay")
	session.race_view.sim.state = "racing"
	clock.poll(session, 41_000)
	clock.poll(session, 45_000)
	clock.poll(session, 1_000_000)
	clock.sample(1_000_500, false)
	check(Clock.new(path)._saved == 34_250, "Exclude system sleep, save remainder on exit")
	clock = Clock.new(path, 0)
	for i in 104: clock.sample(i * 250, true)
	check(Clock.new(path)._saved == 60_000, "Seconds survive relaunch and flush at a minute boundary")
	for i in range(104, 1300): clock.sample(i * 250, true)
	check(clock._saved == 334_250 and clock._pending == 0, "An abandoned menu stops at five minutes")
	var drift := InputEventJoypadMotion.new()
	drift.axis_value = .05
	clock.input(drift, 325_000)
	clock.sample(325_000, true)
	clock.sample(326_000, false)
	check(clock._saved == 334_250, "Stick drift does not wake the clock")
	clock.input(InputEventKey.new(), 327_000)
	clock.sample(327_000, true)
	clock.sample(327_975, false)
	check(Clock.new(path)._saved == 335_225, "Input resumes counting without the idle interval")
	session.race_view.sim.player.speed = 48.0
	for i in 331: clock.poll(session, 330_000 + i * 1000)
	clock.sample(660_000, false)
	check(Clock.new(path)._saved == 665_225, "Sustained driving stays active")
	var recent := ".0" if clock._read(".0") > clock._read(".1") else ".1"
	var broken := FileAccess.open(path + recent, FileAccess.WRITE)
	broken.store_16(23)
	broken.close()
	var recovered := Clock.new(path)._saved
	check(recovered < 665_225 and recovered >= 650_225, "Partial write preserves the previous checkpoint")
	for ext in [".0", ".1"]: DirAccess.remove_absolute(path + ext)
	print("PLAYTIME ", checks, " checks, ", errors, " failures")
	quit(1 if errors else 0)
