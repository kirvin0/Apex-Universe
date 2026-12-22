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

func tap(index:JoyButton):
	for pressed in [true,false]:
		Input.parse_input_event(button(PAD,index,pressed))
		Input.flush_buffered_events()

func check_feedback(player):
	var output:=preload("res://scripts/presentation/dual_sense.gd").new()
	check(output.feedback(player,0,0)==PackedByteArray([0,0,0,0]),"Disabled triggers send no resistance")
	var car:=preload("res://scripts/driving/native_vehicle.gd").new(player.spec,player.track)
	car.dynamics.wheels.clear()
	car.powertrain={"drive":"RWD"}
	car.throttle=.6
	car.vz=12.
	var tyre:=preload("res://scripts/roam/contact.gd").new(0,player)
	tyre.normal=2.
	tyre.hub_speed=12.
	tyre.rolling_speed=17.
	tyre.front=true
	car.dynamics.wheels.append(tyre)
	check(output.feedback(car,2,100)[2]==0,"An undriven tyre cannot pulse R2")
	tyre.front=false
	check(output.feedback(car,2,150)[2]==14,"R2 follows actual powered-wheel slip")
	tyre.rolling_speed=12.
	check(output.feedback(car,2,350)[2]==0,"R2 quiet after grip returns")
	car.selector=-1
	tyre.rolling_speed=-17.
	tyre.hub_speed=-12.
	check(output.feedback(car,2,400)[2]==14,"Reverse slip sign")
	car.selector=0
	car.brake=.8
	car.brake_pressure=.78
	car.brake_modulation=.36
	check(output.feedback(car,2,450)==PackedByteArray([0,2,0,21]),"Neutral disables throttle resistance, ABS pulses L2")
	car.brake_modulation=0.
	check(output.feedback(car,2,700)==PackedByteArray([0,4,0,0]),"Braking pressure returns after modulation")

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
	if OS.get_name()=="Windows":
		var strength=app.popup.find_child("TriggerStrength",true,false)
		var original=app.settings.get("trigger_strength",2)
		for i in 4:
			strength.pressed.emit()
			check(app.settings.trigger_strength==(int(original)+i+1)%4,"DualSense strength cycle %d"%i)
		check(app._flush_settings() and JSON.parse_string(FileAccess.get_file_as_string(app.settings_path)).trigger_strength==original,"Strength persists")
	app._close_dialog()
	app.track_id = "drag-strip"
	app.opponents = 1
	app._start_race()
	check(await ready() and app.race_view.sim.player.manual,"Drag Strip is a real manual-transmission race")
	if not is_instance_valid(app.race_view):
		await done()
		return
	var view: Node = app.race_view
	check_feedback(view.sim.player)
	var switches=view.cockpit_presentation.switches
	var headlamps:bool=switches.lights
	tap(JOY_BUTTON_DPAD_LEFT)
	check(switches.lights!=headlamps,"D-pad headlights in chase view")
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(switches.wipers==1,"D-pad wipers")
	tap(JOY_BUTTON_A)
	check(is_instance_valid(view.cockpit_presentation.horn),"Cross sounds the horn")
	tap(JOY_BUTTON_TOUCHPAD)
	check(switches.hazards,"Circuit touchpad toggles hazards")
	tap(JOY_BUTTON_Y)
	check(view.camera_mode=="cockpit","Triangle cycles to cockpit")
	axis(PAD,JOY_AXIS_RIGHT_X,.8)
	view._update_visuals(.08)
	axis(PAD,JOY_AXIS_RIGHT_X,0.)
	check(view.orbit.stick_view and view.orbit.aim.x<-.1,"Right stick turns cockpit")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(not view.orbit.stick_view and view.orbit.aim==Vector2.ZERO,"R3 returns to center")
	for i in 3:tap(JOY_BUTTON_Y)
	check(view.camera_mode=="chase","Triangle cycles all cameras")
	check(view.has_method("_driving_input") and view.has_method("_queue_gamepad_shift"),"Race exposes device-specific driving controls and shift path")
	if not view.has_method("_driving_input") or not view.has_method("_queue_gamepad_shift"):
		await done()
		return
	view.active_pad = PAD
	app.radio.select(1)
	var previous_lights:bool=switches.lights
	var previous_wipers:int=switches.wipers
	axis(PAD,JOY_AXIS_RIGHT_X,.8)
	view._update_visuals(.08)
	axis(PAD,JOY_AXIS_RIGHT_X,0.)
	var previous_angle:Vector2=view.orbit.aim
	view._unhandled_input(button(PAD,JOY_BUTTON_RIGHT_STICK,true))
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_RIGHT,true))
	check(app.radio.station==2,"Right selects next radio station")
	var song: String = app.radio.title()
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_UP,true))
	check(app.radio.title()!=song,"Up selects next radio track")
	view._unhandled_input(button(PAD,JOY_BUTTON_DPAD_LEFT,true))
	check(app.radio.station==1,"Left selects previous station")
	view._input(button(PAD,JOY_BUTTON_DPAD_UP,false))
	view._input(button(PAD,JOY_BUTTON_RIGHT_STICK,false))
	check(switches.lights==previous_lights and switches.wipers==previous_wipers,"Radio shortcuts do not toggle driving controls")
	check(view.orbit.aim==previous_angle and view.radio_up_pad<0,"Radio chord leaves camera alone")
	tap(JOY_BUTTON_RIGHT_STICK)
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
	for i in 2:
		view._queue_gamepad_shift(up,PAD)
		view._process(1./60.)
	axis(PAD,JOY_AXIS_TRIGGER_RIGHT,.85)
	for frame in 100:view.sim.step(1./60.,view._driving_input(PAD))
	axis(PAD,JOY_AXIS_TRIGGER_RIGHT,0.)
	check(view.sim.player.forward_speed>3.,"Driving forward on the right trigger")
	view._queue_gamepad_shift(button(PAD,JOY_BUTTON_DPAD_DOWN,true),PAD)
	view._process(1./60.)
	view._queue_gamepad_shift(down,PAD)
	view._process(1./60.)
	check(view.sim.player.selector==-1 and view.sim.player.forward_speed>0.,"D-pad and left paddle select R on the move")
	check(view.sim.player.service.loss.reversePair>0.,"Controller triggers reverse wear")
	check(app.toast.text.contains("Износ") and app.toast.position.x+app.toast.size.x<1440.,"Wear notice leaves the fuel gauge clear")
	app.radio_notice(true,true)
	var dial=view.hud.get_node("RadioDial")
	var notice:Label=app.toast
	check(dial.visible and not Rect2(dial.position-Vector2(0,104),Vector2(dial.size.x*dial.scale.x,206)).intersects(notice.get_rect()),"Radio hints clear the wear notice")
	check(notice.position.x<120 and notice.get_theme_constant("outline_size")>0 and notice.get_theme_stylebox("normal") is StyleBoxEmpty,"Floating, outlined wear message at the left edge")
	check(notice.get_global_rect().end.y<view.minimap.get_global_rect().position.y,"Wear clears the circuit map")
	app.notify("Не удалось сохранить расход и износ. Проверь место на диске.")
	check(app.toast.get_global_rect().end.x<630 and app.toast.get_line_count()>1,"Long messages wrap in the left safe area")
	view._pause()
	check(not app.toast.is_visible_in_tree(),"A driving notice cannot float over pause")
	view._resume()
	await done()
