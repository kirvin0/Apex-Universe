extends SceneTree

const PAD := 7
var app: Node
var folder: String
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1

func axis(id: int, index: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = index
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func key(index: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = index
	event.physical_keycode = index
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func button(id: int, index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = index
	event.pressed = pressed
	return event

func ready() -> bool:
	for i in 550:
		await process_frame
		if is_instance_valid(app.race_view) and app.race_view.sim != null and not is_instance_valid(app.race_view.loading_card):
			app.race_view.set_process(false)
			return true
	return false

func done() -> void:
	# ready() and the simulated drive can finish within the same long frame.
	# Its delta can consume an entire SceneTreeTimer before queue_free runs.
	var receiver: WeakRef = weakref(app.radio)
	app.queue_free()
	await process_frame
	var deadline := Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<deadline: await process_frame
	check(receiver.get_ref()==null,"Receiver released with the race")
	print("CONTROLLER FLOW ",checks," checks, ",failures," failures")
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)

func run() -> void:
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	folder = "user://tests/controller-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(folder)
	app.profile.path = folder.path_join("profile.json")
	app.settings_path = folder.path_join("settings.json")
	app.practice_history_path = folder.path_join("practice.json")
	check(app.profile.import_legacy(app.catalog.default_profile.duplicate(true)),"Isolated guest profile")
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.settings.camera = "chase"
	app.show_screen("settings")
	app._controls()
	var binding := false
	for item: Label in app.popup.find_children("*","Label",true,false):
		binding = binding or item.text.contains("LB / RB")
	check(binding,"Controls guide documents paddles")
	app._close_dialog()
	app.track_id = "drag-strip"
	app.opponents = 1
	app._start_race()
	check(await ready() and app.race_view.sim.player.manual,"Drag Strip is a real manual-transmission race")
	if not is_instance_valid(app.race_view):
		await done()
		return
	var view: Node = app.race_view
	check(view.has_method("_driving_input") and view.has_method("_queue_gamepad_shift"),"Race exposes device-specific driving controls and shift path")
	if not view.has_method("_driving_input") or not view.has_method("_queue_gamepad_shift"):
		await done()
		return
	view.active_pad = PAD
	app.radio.select(1)
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_RIGHT,true))
	check(app.radio.station==2,"Right selects next radio station")
	var song: String = app.radio.title()
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_UP,true))
	check(app.radio.title()!=song,"Up selects next radio track")
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_LEFT,true))
	check(app.radio.station==1,"Left selects previous station")
	axis(0,JOY_AXIS_LEFT_X,-0.97)
	axis(PAD,JOY_AXIS_LEFT_X,0.07)
	check(is_zero_approx(view._driving_input(PAD).steer),"Small stick drift is ignored, including when a different device holds its stick")
	axis(PAD,JOY_AXIS_LEFT_X,0.64)
	check(view._driving_input(PAD).steer > 0.5 and view._driving_input(PAD).steer < 0.64,"The actual assigned device has proportional steering")
	key(KEY_A,true)
	check(view._driving_input(PAD).steer == -1.0,"Keyboard still steers with a controller attached")
	key(KEY_A,false)
	axis(PAD,JOY_AXIS_TRIGGER_RIGHT,0.66)
	axis(PAD,JOY_AXIS_TRIGGER_LEFT,0.61)
	var input_now: Dictionary = view._driving_input(PAD)
	check(is_equal_approx(input_now.throttle,0.66) and is_equal_approx(input_now.brake,0.61) and not input_now.reverse,"Independent triggers never select reverse")
	check(is_zero_approx(view._driving_input(-1).throttle) and is_zero_approx(view._driving_input(-1).steer),"Disconnected input falls back to keyboard/touch")
	Input.parse_input_event(button(PAD,JOY_BUTTON_X,true))
	Input.flush_buffered_events()
	check(view._driving_input(PAD).handbrake,"Mapped face button activates handbrake")
	Input.parse_input_event(button(PAD,JOY_BUTTON_X,false))
	Input.flush_buffered_events()

	axis(PAD,JOY_AXIS_TRIGGER_LEFT,0.)
	axis(PAD,JOY_AXIS_TRIGGER_RIGHT,0.)
	axis(PAD,JOY_AXIS_LEFT_X,0.)
	view.sim.begin_racing()
	view._queue_gamepad_shift(button(PAD,JOY_BUTTON_X,true),PAD)
	view._process(1./60.)
	view._process(1./60.)
	check(view.sim.player.parking,"A short press parks the stopped car")
	view._queue_gamepad_shift(button(PAD,JOY_BUTTON_X,true),PAD)
	view._process(1./60.)
	view._process(1./60.)
	check(not view.sim.player.handbrake,"A second short press releases the parked car")
	var gear: int = view.sim.player.gear_sel
	var up := button(PAD,JOY_BUTTON_RIGHT_SHOULDER,true)
	var down := button(PAD,JOY_BUTTON_LEFT_SHOULDER,true)
	check(not view._queue_gamepad_shift(up,0) and not view._queue_gamepad_shift(button(PAD,JOY_BUTTON_RIGHT_SHOULDER,false),PAD),"Other devices and button releases do not shift")
	view._pause()
	check(not view._queue_gamepad_shift(up,PAD) and view.pulses.is_empty(),"A paused race cannot queue gear changes")
	view._resume()
	check(view._queue_gamepad_shift(up,PAD),"Right paddle queues an upshift")
	view._process(1.0/60.0)
	check(view.sim.player.gear_sel == gear+1,"The real drag car shifts to second")
	view._process(1.0/60.0)
	check(view.sim.player.gear_sel == gear+1,"A single press does not shift again on the next frame")
	check(view.sim.player.gear == gear and view.sim.player.shift_flash>0,"A selector request does not instantly engage the new ratio")
	check(view._queue_gamepad_shift(down,PAD),"Opposite paddle received during clutch release")
	view._process(1.0/60.0)
	check(view.sim.player.gear_sel == gear+1,"An in-flight shift cannot be reversed by button chatter")
	for frame in 16: view._process(1.0/60.0)
	check(view.sim.player.gear==gear+1 and view.sim.player.shift_flash==0,"Second engages before the next request")
	check(view._queue_gamepad_shift(down,PAD),"Left paddle queues a downshift")
	view._process(1.0/60.0)
	check(view.sim.player.gear_sel == gear,"The real drag car selects first")
	for frame in 16: view._process(1.0/60.0)
	check(view.sim.player.gear==gear and view.sim.player.shift_flash==0,"The real drag car returns to first")
	check(view._queue_gamepad_shift(button(PAD,JOY_BUTTON_DPAD_DOWN,true),PAD),"D-pad selects neutral")
	view._process(1./60.)
	check(view.sim.player.selector==0,"Neutral in actual drag session")
	view._queue_gamepad_shift(down,PAD)
	view._process(1./60.)
	check(view.sim.player.selector==-1,"Left paddle selects reverse from N")
	view._queue_gamepad_shift(button(PAD,JOY_BUTTON_LEFT_STICK,true),PAD)
	view._process(1./60.)
	check(not view.sim.player.engine_running,"L3 stops motor")
	key(KEY_E,true)
	key(KEY_E,false)
	view._process(1./60.)
	check(view.sim.player.crank_left>0,"E starts the engine")
	for frame in 50:view._process(1./60.)
	check(view.sim.player.engine_running,"Engine running after starter")
	await done()
