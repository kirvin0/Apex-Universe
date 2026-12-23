extends "res://scripts/driving/physics/history.gd"
## Per-vehicle working set. Retains no strong references to car or scene.
const Wheel=preload("res://scripts/roam/contact.gd")
const Sweep=preload("res://scripts/driving/physics/sweep.gd")
const Suspension=preload("res://scripts/driving/physics/suspension.gd")
const Patches=preload("res://scripts/driving/physics/patches.gd")
var shell:=preload("res://scripts/driving/physics/shell.gd").new()
var trace:=preload("res://scripts/driving/physics/trace.gd").new()
var mass:=1.
var pitch_inertia:=1.
var roll_inertia:=1.
var yaw_inertia:=1.
var start:=Vector2.ZERO
var heading:=0.
var started:=false
var consumed:=0.
var dt:=0.
var wheels:Array[Wheel]=[]
var axis:Array[Vector2]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var side:Array[Vector2]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var belt:Array[Vector2]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var velocity_offset:Array[Vector2]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var stroke_rate:Array[float]=[0.,0.,0.,0.]
var support_velocity:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var slope:=Vector2.ZERO
var height:=0.
var ground:=0.
var clearance:=.1
var low:=.1
var high:=1.3
var tilt:=0.
var lean:=0.
var vertical:=0.
var roll_rate:=0.
var pitch_rate:=0.
var tyre_support:=9.81
var floor_load:=0.
var floor_drag:=.48
var landing_time:=0.
var airborne:=false
var solids:=false
var banks:=false
var moving:=false
var ready:=false

func dimensions(c)->void:
	shell.configure(c)
	mass=maxf(1.,c.powertrain.mass)
	# Body-local diagonal estimate in kg m². Wheel spin inertia belongs
	# exclusively to the patch integrator. Catalogue phys.mass is a ratio.
	yaw_inertia=mass*(.285*shell.wheelbase*shell.wheelbase+.32*shell.width*shell.width)
	roll_inertia=mass*(.36*shell.width*shell.width+.085*shell.roof*shell.roof)
	pitch_inertia=mass*(.265*shell.wheelbase*shell.wheelbase+.072*shell.roof*shell.roof)
	if c.spec.get("id")=="traccia":yaw_inertia=1530.
	high=shell.roof

func reset(c)->void:
	reset_history()
	trace.reset()
	dimensions(c)
	free_drive=c.track is NativeTrack and c.track.mode=="roam" and "wheels" in c
	solids=free_drive and "obstacles" in c.track
	banks=free_drive and c.track.has_method("field_height")
	moving=c.track.has_method("support_velocity")
	if free_drive:
		wheels=c.wheels
	else:
		wheels.clear()
		for i in 4:wheels.append(Wheel.new(i,c))
	ready=false
	started=false
	height=c.pos.y
	ground=height
	low=.10
	tilt=0.
	lean=0.
	vertical=0.
	pitch_rate=0.
	roll_rate=0.
	floor_load=0.
	landing_time=0.
	tyre_support=9.81
	airborne=false
	slope=Vector2.ZERO
	c.front_force=Vector2.ZERO
	c.rear_force=Vector2.ZERO
	c.last_lat_accel=0.

func begin(c,delta:float)->void:
	started=true
	consumed=0.
	next_frame(delta)
	dt=delta
	start=Vector2(c.pos.x,c.pos.z)
	heading=c.yaw
	c.impact*=exp(-6.*dt)
	c.wall_impact=0. if free_drive else c.wall_impact*exp(-6.*dt)

func prepare(c)->void:
	if free_drive:
		height=c.ride_y
		vertical=c.ride_velocity
		roll_rate=c.roll_rate
		pitch_rate=c.pitch_rate
		tilt=c.g_pitch
		lean=c.g_roll
	if not ready:
		if not free_drive:
			var a:float=c.phys.wb*.5
			var nose:float=c.track.project_height(c.pos.x+c.forward.x*a,c.pos.z+c.forward.z*a,c.surface.index)
			var tail:float=c.track.project_height(c.pos.x-c.forward.x*a,c.pos.z-c.forward.z*a,c.surface.index)
			tilt=-atan2(nose-tail,c.phys.wb)
			height=(nose+tail)*.5-sin(tilt)*shell.offset
	Suspension.sense(c,self,dt)
	Patches.prepare(c,self)
	if not ready:
		# Initially rolling relative to the road, including a moving deck.
		for w in wheels:
			var hub:=Vector2(c.forward_speed-c.omega*w.x,c.lateral_speed+c.omega*w.arm)
			w.rolling_speed=hub.dot(axis[w.index])+velocity_offset[w.index].x
		ready=true

func tyre_pair(c,axle:int,speed:float,compound:Dictionary)->float:
	var v:Dictionary=c.setup.values
	var target:float=v.pressureF if axle==0 else v.pressureR
	var toe:=deg_to_rad(absf(v.toeF if axle==0 else v.toeR))
	var camber:=absf(v.camberF if axle==0 else v.camberR)
	var grip:=0.
	for i in range(2*axle,2*axle+2):
		var w:=wheels[i]
		var ratio:=w.normal/w.rest
		c.wheel_load_ratio[i]=ratio
		w.rubber=c._update_wheel_tyre(i,dt,speed,target,ratio,w.tyre_work,toe,compound)
		w.rubber*=1.-camber*.006+minf(1.,absf(c.last_lat_accel))*camber*.014
		c.wheel_grips[i]=w.rubber
		w.pressure=c.wheel_tyre_pressure[i]
		w.capacity(mass,c.phys.grip*2.3/9.81,c.phys.offroad,speed,dt)
		if w.patch.water>.003:
			c.wheel_tyre_temp[i]=lerpf(c.wheel_tyre_temp[i],float(c.thermal_input.ambient),1.-exp(-dt*minf(.25,w.patch.water*1.6)))
		grip+=w.rubber*.5
	return grip

func steer(current:float,target:float,speed:float,lateral:float)->float:
	# Return and countersteer start on the very next physics tick. Analogue
	# and digital demand pass through the same bounded steering rack.
	var remaining:=dt
	if current*target<0.:
		# Use the fast unwind only up to centre. Exponential return leaves
		# tiny signed angles even on a straight. Giving those a full tick
		# of fast opposite lock made identical taps depend on the last bend.
		var to_centre:=maxf(absf(current)/6.8,.041*log(1.+absf(current)/absf(target)))
		if to_centre>=dt:
			return move_toward(current,lerpf(current,target,1.-exp(-dt/.041)),dt*6.8)
		remaining-=to_centre
		current=0.
	var releasing:=absf(target)<absf(current)
	var rate:=5.2
	# Limit only the rate of applying large lock at speed. A small stick
	# correction, releasing the rack or steering into a slide stays quick.
	if not releasing:
		var correcting:=smoothstep(.4,2.,lateral*signf(target))
		var road_rate:=clampf(42./maxf(1.,speed)-.5,.85,4.7)
		rate=lerpf(road_rate,4.7,correcting)
	var tau:=.062 if releasing else .083
	return move_toward(current,lerpf(current,target,1.-exp(-remaining/tau)),remaining*rate)

func integrate(c,v_long:float,v_lat:float,t:Dictionary)->void:
	# Static service brake balances the grade only on supported wheels.
	# In particular, it cannot stop the chassis in flight or on its roof.
	var supported:=tyre_support>2. and absf(lean)<.8 and (not moving or support_velocity[0].is_zero_approx())
	if supported and absf(v_long)<.18 and absf(v_lat)<.18 and absf(c.omega)<.17:
		var available:=0.
		for w in wheels:available+=w.normal*minf(w.mu.x,w.mu.y)
		var hold:float=minf(available,t.brake)
		if c.parking:
			var rear_hold:=0.
			for i in [2,3]:
				var w=wheels[i]
				rear_hold+=w.normal*minf(w.mu.x,w.mu.y)
			hold=minf(available,hold+minf(rear_hold,1.24*c.phys.brake))
		if hold>absf(t.drive)+slope.length() or (slope.length()<.025 and absf(t.drive)<.001 and absf(v_long)<.025 and absf(v_lat)<.025):
			v_long=0.
			v_lat=0.
			c.omega=0.
			for w in wheels:
				if w.normal>.0:w.rolling_speed=0.
	c.vx=c.forward.x*v_long+c.right.x*v_lat
	c.vz=c.forward.z*v_long+c.right.z*v_lat
	Sweep.advance(c,dt)
	c.pos.y=height
	c._resolve_wall(dt)
	# The sweep can move the car uphill or turn it onto a bank after
	# the spring and impact step. Keep the final render / send pose safe.
	if landing_time>0. and (start!=Vector2(c.pos.x,c.pos.z) or heading!=c.yaw):
		Suspension.terrain_support(c,self,dt)
		c.pos.y=height
		c.ride_y=height
		c.ride_velocity=vertical
		c.airborne=airborne
	c.g_pitch=tilt
	c.g_roll=lean
	c.pitch=0.
	c.roll=0.
	c.body_drop=0.
	if free_drive:
		c.pitch_rate=pitch_rate
		c.roll_rate=roll_rate
		c._update_road_pose()
	c.engine_load=clampf(c.throttle*.85+c.rev_frac*.35,0.,1.)
	var heat:=clampf((c.brake+c.drift_state*.7)*clampf(c.speed/24.,0.,1.),0.,1.4)
	c.disc_glow=lerpf(c.disc_glow,heat,1.-exp(-(5. if heat>c.disc_glow else .5)*dt))

func finish(c)->void:
	finish_contacts()
	trace.capture(c,self)
	started=false
