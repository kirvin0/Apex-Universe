extends SceneTree
## Regression: real Input events -> production RaceView -> native vehicle motion.
const RaceView=preload("res://scripts/presentation/race_view.gd")
const Benchmark=preload("res://tests/vehicle_race_benchmark.gd")
var checks := 0
var failures := 0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void: call_deferred("run")

func track_fixture() -> Dictionary:
	var result: Dictionary={"id":"controls-fixture","name":"Controls fixture","ds":TAU*10000.0/1024.0,"halfWidth":8.0,"apron":1000.0,"gates":10,"px":[],"pz":[]}
	for index in 1024:
		result.px.append(10000*cos(TAU*index/1024.0))
		result.pz.append(10000*sin(TAU*index/1024.0))
	return result

func key(code: int,pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func reset(view,heading: float) -> void:
	for code in [KEY_A,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_W,KEY_UP,KEY_S,KEY_DOWN,KEY_SPACE]:key(code,false)
	view.touch_input={"throttle":0.0,"brake":0.0,"steer":0.0,"handbrake":false}
	view.sim.player.place_at(10000.0,0.0,heading)
	view.sim.player.vx=view.sim.player.forward.x*10.0
	view.sim.player.vz=view.sim.player.forward.z*10.0
	view.sim.player.speed=10.0
	view.sim.player.forward_speed=10.0
	view.sim.player.state.v_long=10.0
	view.sim.state="racing"
	view.did_position_camera=false
	view._update_visuals(0.0)

func movement(view,right_vector: Vector3) -> float:
	var before: Vector3=view.sim.player.pos
	for frame in 30:view._process(1.0/60.0)
	return (view.sim.player.pos-before).dot(right_vector)

func run() -> void:
	Input.use_accumulated_input=false
	var app=Benchmark.BenchmarkApp.new()
	app.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	app.career=load("res://scripts/domain/native_career.gd").new(app.catalog,app.catalog.default_profile.duplicate(true))
	app.settings.touch=true
	root.add_child(app)
	app.canvas=Control.new()
	app.canvas.theme=preload("res://scripts/presentation/ui.gd").theme()
	app.canvas.size=Vector2(1920,1080)
	app.add_child(app.canvas)
	var view=RaceView.new()
	root.add_child(view)
	view.start(app,app.car("aurora"),track_fixture(),{"mode":"practice","opponents":0,"laps":100,"seed":123,"skip_countdown":true})
	view.set_process(false)
	for heading in [0.0,PI/2]:
		var driver_right := Vector3(-1,0,0) if heading==0.0 else Vector3(0,0,-1)
		for item in [[KEY_A,-1.0],[KEY_LEFT,-1.0],[KEY_D,1.0],[KEY_RIGHT,1.0]]:
			reset(view,heading)
			key(item[0],true)
			check(Input.is_physical_key_pressed(item[0]),"Injected physical key reaches the real Input state")
			var side := movement(view,driver_right)
			check(side*item[1]>.005,"Physical key %s moves towards its driver's screen side at heading %.2f; lateral=%.5f"%[OS.get_keycode_string(item[0]),heading,side])
			key(item[0],false)
	for arrow in ["←","→"]:
		reset(view,0.0)
		var button=view.touch_panel.find_children("*","Button",true,false).filter(func(node):return node.text==arrow)[0]
		button.button_down.emit()
		var side := movement(view,Vector3(-1,0,0))
		check(side*(-1.0 if arrow=="←" else 1.0)>.005,"Actual touch button "+arrow+" drives towards the displayed arrow")
		button.button_up.emit()
	var wheel=preload("res://scripts/presentation/touch_wheel.gd").new()
	wheel.size=Vector2(200,200)
	view.overlay.add_child(wheel)
	wheel.steered.connect(func(value):view._touch("steer",value))
	for x in [50.0,150.0]:
		reset(view,0.0)
		var press:=InputEventMouseButton.new()
		press.button_index=MOUSE_BUTTON_LEFT
		press.pressed=true
		wheel._gui_input(press)
		var drag:=InputEventMouseMotion.new()
		drag.position=Vector2(x,50)
		wheel._gui_input(drag)
		var side:=movement(view,Vector3(-1,0,0))
		check(side*(-1.0 if x<100 else 1.0)>.005,"Touch wheel direction matches the actual driver's turn")
		wheel._release()
	reset(view,0.0)
	key(KEY_W,true)
	view._process(1.0/60)
	check(view.controls.throttle==1.0 and view.controls.brake==0.0,"Throttle keeps its existing physical-key mapping")
	key(KEY_W,false)
	key(KEY_S,true)
	view._process(1.0/60)
	check(view.controls.brake==1.0 and not view.controls.reverse,"Braking at speed does not engage reverse")
	view.sim.player.place_at(10000,0,0)
	view._process(1.0/60)
	check(not view.controls.reverse and not view.sim.player.reverse,"Brake at rest does not select reverse")
	key(KEY_S,false)
	for direction in [-.25,.25]:
		reset(view,0.0)
		view.sim.player.steer=direction
		preload("res://scripts/presentation/vehicle_geometry.gd").apply(view.wheel_nodes[0],view.sim.player,0.0)
		var steering: Node3D=view.wheel_nodes[0].steering
		var top: Vector3=(steering.basis*Vector3.UP)-Vector3.UP
		check(top.dot(Vector3(-1,0,0))*direction>0,"Cockpit wheel top moves screen-right for right steer and screen-left for left steer")
	wheel.free()
	await process_frame
	await process_frame
	# Drain pending audio and camera work before disposing the test viewport.
	view.queue_free()
	await process_frame
	app.queue_free()
	await process_frame
	# In headless mode two frames may elapse before a single audio mix.
	# Let the mixer detach the race streams before the test shuts down.
	await create_timer(.25).timeout
	print("DRIVER_CONTROLS_TEST ",checks," checks, ",failures," failures")
	quit(failures)
