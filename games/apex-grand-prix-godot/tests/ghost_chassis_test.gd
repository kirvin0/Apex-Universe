extends SceneTree
## CPU-only presentation inputs; never instantiate or mutate a network session.
const Chassis=preload("res://scripts/presentation/visual_chassis.gd")
const SPEC={"body":{"L":4.1},"phys":{"mass":1.0,"down":0.0}}
const GEOMETRY={"wheelbase":2.5,"track":1.6,"suspension_jounce":.065,"suspension_rebound":.055}
var checks:=0
var failures:=0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)

func vehicle(heading: float=0.0) -> Dictionary:
	return {"ghost":true,"remote":false,"pos":Vector3.ZERO,"yaw":heading,"vx":0.0,"vz":20.0,"a_long":0.0,"last_lat_accel":0.0,"forward_speed":20.0}

func trace(heading: float,side: float,fps: int,ghost: bool=true) -> Dictionary:
	var state:=Chassis.create(SPEC)
	var car:=vehicle(heading);car.ghost=ghost
	# These are independently specified world accelerations for NativeVehicle's
	# forward=(-sin(yaw),cos(yaw)), driver-right=(-cos(yaw),-sin(yaw)).
	var world:=Vector2(-7.848*side,4.0) if is_zero_approx(heading) else Vector2(-4.0,-7.848*side)
	if not ghost:car.a_long=4.0;car.last_lat_accel=.8*side
	Chassis.update(state,car,1.0/float(fps),GEOMETRY)
	var largest_pair_delta:=0.0
	var unchanged:=true
	for frame in fps*3:
		# Real incoming poses may repeat at 120Hz rendering over 60Hz updates.
		if frame%maxi(1,fps/60)==0:
			car.vx+=world.x/60.0;car.vz+=world.y/60.0
		var before: Dictionary=car.duplicate(true)
		var previous: Vector3=state.q
		Chassis.update(state,car,1.0/float(fps),GEOMETRY)
		if frame>fps*2:largest_pair_delta=maxf(largest_pair_delta,previous.distance_to(state.q))
		unchanged=unchanged and car==before
	check(unchanged,"Inferring a visual ghost load never writes vehicle or network state")
	return {"state":state,"car":car,"pair_delta":largest_pair_delta}

func run() -> void:
	for heading in [0.0,PI*.5]:
		for side in [-1.0,1.0]:
			var inferred:=trace(heading,side,60)
			var measured:=trace(heading,side,60,false)
			check(inferred.state.q.y*side<-.01 and inferred.state.q.x<-.001,"Ghost velocity changes give outward roll and acceleration pitch at either heading")
			check(inferred.state.q.distance_to(measured.state.q)<.0002,"A ghost follows the same sprung-body modes as matching measured loads")
	var normal:=trace(0.0,1.0,60)
	var repeated:=trace(0.0,1.0,120)
	check(normal.state.q.distance_to(repeated.state.q)<.0002,"Repeated 60Hz velocities at 120Hz rendering use elapsed time between changed samples")
	check(repeated.pair_delta<.0001,"Identical received velocities do not create alternating body kicks")
	var sampler:=Chassis.create(SPEC);var sampled:=vehicle()
	Chassis._ghost_load(sampler,sampled,1.0/120.0,true)
	Chassis._ghost_load(sampler,sampled,1.0/120.0,false)
	sampled.vx=-.1308;sampled.vz=20.0666666667
	var changed:Vector2=Chassis._ghost_load(sampler,sampled,1.0/120.0,false)
	var held:Vector2=Chassis._ghost_load(sampler,sampled,1.0/120.0,false)
	check(held.x>changed.x and held.y>changed.y,"A duplicate frame continues smoothing toward the accepted load instead of dropping it")
	for frame in 20:held=Chassis._ghost_load(sampler,sampled,1.0/120.0,false)
	check(held.x>3.5 and held.x<4.01 and held.y>.70 and held.y<.81,"Held inference uses the full accepted sample interval and reports lateral load in g")
	for frame in 120:held=Chassis._ghost_load(sampler,sampled,1.0/120.0,false)
	check(held.length()<.0001,"The held acceleration estimate decays after no received changes for 0.2 seconds")
	var remote:=vehicle();remote.ghost=false;remote.remote=true;remote.a_long=4.0;remote.last_lat_accel=.8
	var authoritative:=Chassis.create(SPEC)
	for frame in 180:
		remote.vx+=.5;remote.vz-=.5
		Chassis.update(authoritative,remote,1.0/60.0,GEOMETRY)
	check(authoritative.q.distance_to(normal.state.q)<.0002,"Host remote cars retain measured loads even when their velocity derivative disagrees")
	var stale: Dictionary=normal.car
	var stale_state: Dictionary=normal.state
	for frame in 90:Chassis.update(stale_state,stale,1.0/60.0,GEOMETRY)
	check(stale_state.q.length()<.0001,"An unchanged ghost velocity releases its inferred load after the short hold")
	var frozen:=trace(0.0,1.0,60)
	var frozen_q:Vector3=frozen.state.q;var frozen_velocity:Vector3=frozen.state.velocity
	frozen.car.vx=100.0
	Chassis.update(frozen.state,frozen.car,0.0,GEOMETRY)
	check(frozen.state.q==frozen_q and frozen.state.velocity==frozen_velocity,"Pausing reseeds the estimate while preserving the existing frozen sprung-body pose")
	var resumed:=Chassis.create(SPEC);var paused:=vehicle()
	Chassis.update(resumed,paused,1.0/60.0,GEOMETRY)
	paused.vx=-100.0;paused.vz=100.0
	Chassis.update(resumed,paused,0.0,GEOMETRY)
	paused.vx=-200.0;paused.vz=200.0
	Chassis.update(resumed,paused,1.0/60.0,GEOMETRY)
	check(resumed.q==Vector3.ZERO and resumed.velocity==Vector3.ZERO,"Pause discards the ghost velocity baseline before the next accepted frame")
	var jumping:=trace(0.0,1.0,60)
	jumping.car.pos=Vector3(100,0,0);jumping.car.vx=100.0;jumping.car.vz=-100.0
	Chassis.update(jumping.state,jumping.car,1.0/60.0,GEOMETRY)
	check(jumping.state.q==Vector3.ZERO and jumping.state.velocity==Vector3.ZERO,"Teleport clears ghost load and spring energy without an inferred impulse")
	jumping.state.initialized=false;jumping.car.vx=-200.0
	Chassis.update(jumping.state,jumping.car,1.0/60.0,GEOMETRY)
	check(jumping.state.q==Vector3.ZERO and jumping.state.velocity==Vector3.ZERO,"Explicit visual reset also discards the ghost velocity estimator")
	var constant:=Chassis.create(SPEC);var steady:=vehicle()
	steady.a_long=20.0;steady.last_lat_accel=-3.0
	for frame in 120:Chassis.update(constant,steady,1.0/60.0,GEOMETRY)
	check(constant.q==Vector3.ZERO,"A ghost ignores unreceived force defaults and cannot invent load at constant speed")
	print("GHOST_CHASSIS_TEST ",checks," checks, ",failures," failures")
	quit(failures)

func _initialize() -> void:call_deferred("run")
