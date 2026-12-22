extends SceneTree
const View=preload("res://scripts/presentation/race_view.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Motion=preload("res://scripts/presentation/race_camera_motion.gd")
class RecoveryApp extends RefCounted:
	var popup
var failures:=0
var checks:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")

func check_manual_recovery(catalog:Dictionary,key:InputEventKey) -> void:
	var button:=InputEventJoypadButton.new()
	button.button_index=JOY_BUTTON_B
	button.pressed=true
	for track in [catalog.tracks[0],catalog.tracks.filter(func(t):return t.mode=="drag")[0]]:
		var screen:=View.new()
		root.add_child(screen)
		screen.set_process(false)
		screen.app=RecoveryApp.new()
		var race=preload("res://scripts/driving/native_race.gd").create(catalog.cars[0],track,{"opponents":0,"skip_countdown":true})
		screen.sim=race
		screen._unhandled_key_input(key)
		screen._unhandled_input(button)
		check(not screen.pulses.get("reset",false) and screen.reset_hold<0.,"No keyboard or gamepad recovery in "+track.mode)
		var before:Vector3=race.player.pos
		race.step(1./120.,{"reset":true})
		race.step(1./120.,{})
		check(race.session_stats.resets==0 and race.player.pos.distance_to(before)<.1,"No delayed manual teleport in "+track.mode)
		screen.app=null
		screen.free()
	var world:=preload("res://scripts/roam/blackstone.gd").new()
	check(world.open(false),"Open Blackstone Valley")
	var drive:=preload("res://scripts/roam/drive.gd").new()
	drive.open(world,catalog.cars[0],world.spawn("strip"))
	var valley:=preload("res://scripts/roam/free_drive_view.gd").new()
	root.add_child(valley)
	valley.set_process(false)
	# This input-only fixture skips start(), which normally parents the air mesh to the camera.
	valley.add_child(valley.atmosphere)
	valley.sim=drive
	valley.app=RecoveryApp.new()
	valley.cabin_ready=true
	valley._unhandled_key_input(key)
	valley._unhandled_input(button)
	check(valley.pulses.get("reset",false) and valley.reset_hold==0.,"Valley accepts keyboard and gamepad recovery")
	drive.step(1./120.,valley.pulses)
	drive.step(1./120.,{})
	check(drive.resets==1,"Valley applies a single recovery across two render frames")
	valley.app=null
	valley.free()

# Measure the direction on screen. Orbit distance alone cannot detect an
# inverted turn, and world X changes meaning as the car changes heading.
func check_chase_look() -> void:
	for yaw in [0.0, PI/2, -2.35]:
		var car:=Transform3D(Basis(Vector3.UP,yaw),Vector3(10,1,7))
		var chase:=Motion.new().sample("chase",car,car,Vector3.ZERO,Vector3.ZERO,0.,0.,true)
		var ahead:Vector3=chase.position.direction_to(chase.target)
		var right:=ahead.cross(Vector3.UP).normalized()
		for device in ["mouse","stick"]:
			for direction:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
				var rig:=preload("res://scripts/presentation/race_look.gd").new()
				var stick:=Vector2.ZERO
				if device=="mouse":
					var press:=InputEventMouseButton.new()
					press.button_index=MOUSE_BUTTON_RIGHT
					press.pressed=true
					rig.mouse(press,false)
					var motion:=InputEventMouseMotion.new()
					motion.relative=direction*80.
					rig.mouse(motion,false)
				else:
					stick=direction
				var frame:=chase.duplicate()
				rig.orbit(frame,car.origin,.1,stick,false)
				var sight:Vector3=frame.position.direction_to(frame.target)
				var movement:=Vector2(sight.dot(right),ahead.y-sight.y)
				check(movement.dot(direction)>.03,"%s looks towards %s at yaw %.2f"%[device,direction,yaw])
				rig.cancel()

func check_view_memory() -> void:
	for hz:int in [30,60,120]:
		var rig:=preload("res://scripts/presentation/race_look.gd").new()
		var dt:=1./hz
		var chase:={"position":Vector3(0,2,6),"target":Vector3.ZERO}
		for i in hz/3:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2(.6,-.15),false)
		var held:=rig.aim
		for i in hz*2:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,false,24.)
		check(held.length()>.5 and held.distance_to(rig.angle)<.001,"Stick survives acceleration %d"%hz)
		for i in hz/2:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,true,24.)
		check(absf(rig.angle.x)>3.1,"Rear glance %d"%hz)
		for i in hz:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,false,24.)
		check(held.distance_to(rig.angle)<.001,"Restore stick angle %d"%hz)
		rig.recenter()
		for i in hz:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.RIGHT,false,24.)
		check(rig.angle==Vector2.ZERO,"R3 ignores accidental deflection %d"%hz)
		rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,false)
		rig.move_view(Vector2(.8,.3))
		rig.release()
		for i in hz*2:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,false,.07)
		check(rig.angle.x>.79,"Mouse holds while parked %d"%hz)
		for i in hz:rig.orbit(chase.duplicate(),Vector3.ZERO,dt,Vector2.ZERO,false,-2.)
		check(rig.angle==Vector2.ZERO,"Mouse returns when backing away %d"%hz)
		rig.cancel()
		for i in hz:rig.cabin_view(dt,Vector2.LEFT,0.,false)
		for i in hz:rig.cabin_view(dt,Vector2.ZERO,18.,false)
		check(rig.angle.x>1.3,"Cabin stick holds %d"%hz)
		rig.recenter()
		for i in hz:rig.cabin_view(dt,Vector2.ZERO,18.,false)
		check(rig.angle==Vector2.ZERO,"Cabin R3 %d"%hz)
		rig.cabin_mouse(Vector2(130.,20.))
		for i in hz:rig.cabin_view(dt,Vector2.ZERO,0.,false)
		check(rig.angle.x<-.38,"Cabin mouse holds %d"%hz)
		for i in hz:rig.cabin_view(dt,Vector2.ZERO,3.,false)
		check(rig.angle==Vector2.ZERO,"Cabin mouse returns %d"%hz)

func check_subticks() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars.filter(func(c):return c.id=="volt")[0]
	var view:=View.new()
	root.add_child(view)
	view.set_process(false)
	view.sim=NativeRace.create(spec,catalog.tracks[0],{"opponents":0,"skip_countdown":true})
	view.source_car=spec
	view.camera=Camera3D.new()
	view.add_child(view.camera)
	var carrier:=Node3D.new()
	view.add_child(carrier)
	var model:=Node3D.new()
	carrier.add_child(model)
	view.car_nodes=[carrier]
	view.wheel_nodes=[Geometry.bind(model,spec)]
	var car=view.sim.player
	# Constant motion on a 60 Hz simulation. At 105 Hz some pairs of frames
	# have no physics step, and at 50 Hz some frames have two.
	car.vx=0.
	car.vz=42.
	car.omega=0.
	car.yaw=0.
	car.pos=Vector3.ZERO
	car.refresh_frames()
	for timings in [[1./105.],[.020],[.016,.019,.016,.018,.020,.013,.024]]:
		var elapsed:=0.
		var max_gap:=0.
		var max_drift:=0.
		var changed:=false
		view.did_position_camera=false
		for i in 200:
			var dt:float=timings[i%timings.size()]
			elapsed+=dt
			var steps:=floori(elapsed/NativeRace.FIXED_STEP+1.e-9)
			view.sim.accumulator=elapsed-steps*NativeRace.FIXED_STEP
			var physical:=Vector3(0,0,42.*steps*NativeRace.FIXED_STEP)
			car.pos=physical
			view._update_visuals(dt)
			max_gap=maxf(max_gap,absf(carrier.position.z-42.*elapsed))
			max_drift=maxf(max_drift,absf(view.camera_motion.anchor.z-carrier.position.z))
			changed=changed or car.pos!=physical
		check(max_gap<.001 and max_drift<.001 and not changed,"Body and chase share one sub-tick position without touching physics "+str(timings))
	view.camera_mode="hood"
	view._update_visuals(.016)
	check(carrier.position.z==car.pos.z,"Hood restores the unprojected carrier")
	view.queue_free()

func run() -> void:
	check_chase_look()
	check_view_memory()
	check_subticks()
	for rate in [30,60,120]:
		var view:=View.new();root.add_child(view);view.set_process(false)
		var carrier:=Node3D.new();view.add_child(carrier)
		var model:=Node3D.new();carrier.add_child(model)
		var spec:={"id":"aurora","body":{"L":4.115,"wheelR":.33,"track":1.545},"phys":{"wb":2.5,"steer":49},"cockpit":{"eye":{"x":.35,"y":1.15,"z":-.32}}}
		var car:={"pos":Vector3.ZERO,"yaw":0.0,"g_pitch":0.0,"g_roll":0.0,"pitch":0.0,"roll":0.0,"body_drop":0.0,"steer":0.0,"forward_speed":200.0/3.6,"speed_kmh":200.0,"vx":0.0,"vz":200.0/3.6}
		view.source_car=spec;view.camera=Camera3D.new();view.add_child(view.camera)
		view.car_nodes=[carrier];view.wheel_nodes=[Geometry.bind(model,spec)]
		view.sim={"cars":[car],"player":car,"track":null,"state":"racing"}
		for frame in rate*3:
			car.pos.z+=car.forward_speed/rate
			view._update_visuals(1.0/rate)
		var distance: float=car.pos.z-view.camera.position.z
		check(distance<=9.0,"Chase camera must not retreat to "+str(distance)+" metres at 200km/h / "+str(rate)+"FPS")
		check(view.camera.fov>64.0 and view.camera.fov<=74.0,"Speed FOV stays subtle and bounded")
		check(is_equal_approx(view.camera.near,.32),"Chase lens preserves distant depth precision")
		view.camera_mode="cockpit"
		view._update_visuals(0.0)
		check(is_equal_approx(view.camera.near,.06),"Entering the cabin restores close clipping for instruments")
		view.queue_free()
		await process_frame
	var motion:=Motion.new()
	var carrier:=Transform3D(Basis(Vector3.UP,PI/2),Vector3(5,2,3))
	var body:=carrier*Transform3D(Basis.from_euler(Vector3(.025,0,-.04)),Vector3.ZERO)
	var eye:=Vector3(.35,1.15,-.32)
	var inside: Dictionary=motion.sample("cockpit",carrier,body,eye,Vector3.ZERO,0,.1,true)
	check(inside.position.distance_to(body*eye)<.00001,"Cockpit eye stays at its actual body-local source hardpoint")
	check(inside.up.distance_to(body.basis.y)<.00001,"Cockpit shares the sprung-body orientation before user look")
	var chase: Dictionary=motion.sample("chase",carrier,body,eye,Vector3.ZERO,200.0/3.6,.1,true)
	var steady: Dictionary=motion.sample("chase",carrier,carrier,eye,Vector3.ZERO,200.0/3.6,.1,true)
	check(chase.position.distance_to(steady.position)<.00001,"Chase framing does not inherit sprung-body pitch/roll")
	var paused: Dictionary=motion.sample("chase",carrier,carrier,eye,Vector3.ZERO,200.0/3.6,0)
	check(is_equal_approx(paused.fov,steady.fov),"Pause freezes speed FOV easing")
	carrier.origin+=Vector3(100,0,0)
	var reset: Dictionary=motion.sample("chase",carrier,carrier,eye,Vector3.ZERO,0,.016)
	check(reset.reset and reset.position.distance_to(carrier.origin)<10,"Teleport resets chase instead of sweeping through the map")
	var reset_view:=View.new();root.add_child(reset_view);reset_view.set_process(false)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var race=preload("res://scripts/driving/native_race.gd").create(catalog.cars[0],catalog.tracks[0],{"opponents":1,"laps":10,"skip_countdown":true,"seed":42})
	reset_view.sim=race;reset_view.source_car=catalog.cars[0]
	reset_view.camera=Camera3D.new();reset_view.add_child(reset_view.camera)
	for car in race.cars:
		var root_car:=Node3D.new();reset_view.add_child(root_car)
		var model:=Node3D.new();root_car.add_child(model)
		reset_view.car_nodes.append(root_car);reset_view.wheel_nodes.append(Geometry.bind(model,catalog.cars[0]))
	reset_view._update_visuals(0.0)
	for binding: Dictionary in reset_view.wheel_nodes:
		binding.chassis.q=Vector3(.02,-.03,.01);binding.chassis.velocity=Vector3(.1,.1,.1);binding.chassis.initialized=true
	var previous: Vector3=race.player.pos
	var key:=InputEventKey.new();key.keycode=KEY_R;key.pressed=true
	check_manual_recovery(catalog,key)
	race.settings.session_kind="qualifying"
	reset_view._unhandled_key_input(key)
	check(reset_view.pulses.get("reset",false),"Qualifying retains recovery with the normal invalid lap penalty")
	reset_view.pulses.clear()
	race.settings.session_kind="practice"
	reset_view._unhandled_key_input(key)
	check(reset_view.pulses.get("reset",false),"Practice retains manual recovery")
	race.step(1.0/120.0,reset_view.pulses);reset_view.pulses.clear();reset_view._update_visuals(1.0/120.0)
	check(race.player.pos.distance_to(previous)<.00001,"First120Hz render precedes the actual60Hz reset tick")
	race.step(1.0/120.0,{});reset_view._update_visuals(1.0/120.0)
	check(race.player.pos.distance_to(previous)>2 and race.player.pos.distance_to(previous)<8,"Actual simulation applies the short ordinary respawn")
	check(reset_view.camera_motion.anchor.distance_to(reset_view.car_nodes[0].global_position)<.001,"Camera reseeds when short respawn is applied, not when R is pressed")
	check(reset_view.wheel_nodes[0].chassis.q.length()<.001,"Applied respawn discards the player's old suspension energy")
	check(reset_view.wheel_nodes[1].chassis.q.length()>.001,"Player R leaves the opponent's suspension energy intact")
	race.restart();reset_view._reset_visual_motion()
	check(reset_view.wheel_nodes.all(func(binding):return binding.chassis.q==Vector3.ZERO)and not reset_view.did_position_camera,"Restart explicitly clears fleet pose and camera")
	reset_view.queue_free()
	print("RACE_CAMERA_MOTION_TEST ",checks," checks, ",failures," failures")
	quit(failures)
