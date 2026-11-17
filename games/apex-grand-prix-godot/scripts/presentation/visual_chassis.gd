extends RefCounted
## Three bounded sprung-body modes. This never changes native force/network state.
## Setup wheel rates N/mm -> N/m; damping kN.s/m -> N.s/m; mass is kilograms.

static func create(spec:Dictionary)->Dictionary:
	return {"spec":spec,"q":Vector3.ZERO,"velocity":Vector3.ZERO,"initialized":false,"road_velocity":0.0}

static func number(object,key:String,fallback:float=0.0)->float:
	var value=object.get(key)
	return float(value) if (value is float or value is int) and is_finite(float(value)) else fallback

static func _integrate(q:float,velocity:float,target:float,stiffness:float,damping:float,inertia:float,dt:float,limit:float)->Vector2:
	velocity+=(stiffness*(target-q)-damping*velocity)/inertia*dt
	q+=velocity*dt
	if absf(q)>limit:
		q=clampf(q,-limit,limit)
		if velocity*q>0.0:velocity=0.0
	return Vector2(q,velocity)

static func _ghost_load(motion:Dictionary,vehicle,dt:float,reset:bool)->Vector2:
	# Client ghosts receive world velocities, without the host's force telemetry.
	# Measure time between changed samples so repeated render frames do not double
	# the derivative. The held, filtered estimate expires when changes stop.
	var current:=Vector2(number(vehicle,"vx"),number(vehicle,"vz"))
	if reset or dt<=0.0 or not bool(motion.get("ghost_initialized",false)):
		motion.ghost_initialized=dt>0.0
		motion.ghost_velocity=current
		motion.ghost_elapsed=0.0
		motion.ghost_target_acceleration=Vector2.ZERO
		motion.ghost_acceleration=Vector2.ZERO
		return Vector2.ZERO
	motion.ghost_elapsed=float(motion.ghost_elapsed)+dt
	var previous:Vector2=motion.ghost_velocity
	if current.distance_squared_to(previous)>0.00000001:
		motion.ghost_target_acceleration=(current-previous)/float(motion.ghost_elapsed)
		motion.ghost_velocity=current
		motion.ghost_elapsed=0.0
	elif float(motion.ghost_elapsed)>.2:
		motion.ghost_target_acceleration=Vector2.ZERO
	var acceleration:Vector2=motion.ghost_acceleration
	acceleration=acceleration.lerp(motion.ghost_target_acceleration,1.0-exp(-18.0*dt))
	motion.ghost_acceleration=acceleration
	var yaw:=number(vehicle,"yaw")
	var forward:=Vector2(-sin(yaw),cos(yaw))
	var right:=Vector2(-cos(yaw),-sin(yaw))
	return Vector2(acceleration.dot(forward),acceleration.dot(right)/9.81)

static func update(motion:Dictionary,vehicle,delta:float,geometry:Dictionary)->Dictionary:
	var ax=vehicle.get("a_long")
	var ay=vehicle.get("last_lat_accel")
	var ghost:bool=vehicle.get("ghost")==true
	if not ghost and (not (ax is float or ax is int) or not (ay is float or ay is int)):
		# Controlled workshop/tests explicitly prescribe pose without force telemetry.
		return {"pitch":number(vehicle,"pitch"),"roll":-number(vehicle,"roll")*0.9,"drop":number(vehicle,"body_drop")}
	var dt:=clampf(delta,0.0,0.1)
	var position=vehicle.get("pos")
	var teleported:bool=position is Vector3 and motion.has("position") and position.distance_to(motion.position)>8.0
	var reset:bool=not bool(motion.initialized) or teleported
	if reset:
		motion.q=Vector3.ZERO
		motion.velocity=Vector3.ZERO
		motion.road_velocity=float(motion.get("road_speed",0.0))
		motion.initialized=true
		if motion.has("support_height"):motion.last_support_height=motion.support_height
	if position is Vector3:motion.position=position
	var load:=Vector2(number(vehicle,"a_long"),number(vehicle,"last_lat_accel"))
	if ghost:load=_ghost_load(motion,vehicle,dt,reset)
	else:motion.ghost_initialized=false
	var q:Vector3=motion.q
	var velocity:Vector3=motion.velocity
	if dt<=0.0:return {"pitch":q.x,"roll":q.y,"drop":q.z}
	var spec:Dictionary=motion.spec
	var setup=vehicle.get("setup")
	var values:Dictionary=setup.get("values",{}) if setup is Dictionary else {}
	var drivetrain=vehicle.get("powertrain")
	var mass:=maxf(250.0,float(drivetrain.get("mass",1180.0)) if drivetrain is Dictionary else float(spec.get("phys",{}).get("mass",1.0))*1180.0)
	var wb:=float(geometry.wheelbase)
	var width:=float(geometry.track)
	var cg:=clampf(0.45+((float(values.get("rideF",100.0))+float(values.get("rideR",100.0)))*0.5-100.0)/1000.0,0.25,0.75)
	var kf:=float(values.get("springF",70.0))*1000.0
	var kr:=float(values.get("springR",70.0))*1000.0
	# The UI's ARB rates are treated as equivalent opposing-wheel rates.
	var kp:=(kf+kr)*wb*wb*0.5
	var kl:=(kf+kr+float(values.get("arbF",25.0))*1000.0+float(values.get("arbR",25.0))*1000.0)*width*width*0.5
	var kh:=2.0*(kf+kr)
	var ip:=mass*(pow(float(spec.get("body",{}).get("L",wb+1.0)),2.0)/12.0+cg*cg)
	var il:=mass*(width*width/12.0+cg*cg)
	var road_accel:=0.0
	if motion.has("support_height"):
		var road_velocity:=clampf(float(motion.road_speed) if motion.has("road_speed") else (float(motion.support_height)-float(motion.get("last_support_height",motion.support_height)))/dt,-12.0,12.0)
		road_accel=clampf((road_velocity-float(motion.road_velocity))/dt,-25.0,25.0)
		motion.road_velocity=road_velocity
		motion.last_support_height=motion.support_height
	var speed:=number(vehicle,"forward_speed")
	var aero:=float(spec.get("phys",{}).get("down",0.0))*speed*speed*9.81
	var target:=Vector3(-mass*clampf(load.x,-30.0,30.0)*cg/maxf(1.0,kp),-mass*clampf(load.y,-4.0,4.0)*9.81*cg/maxf(1.0,kl),mass*(aero+road_accel)/maxf(1.0,kh))
	var travel:=maxf(float(geometry.suspension_jounce),float(geometry.suspension_rebound))
	var limits:=Vector3(minf(0.10,travel*1.8/wb),minf(0.10,travel*1.8/width),travel)
	var steps:=maxi(1,int(ceil(dt*240.0)))
	var h:=dt/float(steps)
	for step in steps:
		var front_rate:float=velocity.z+velocity.x*wb*0.5
		var rear_rate:float=velocity.z-velocity.x*wb*0.5
		var cf:=float(values.get("bumpF" if front_rate>=0.0 else "reboundF",4.0 if front_rate>=0.0 else 6.0))*1000.0
		var cr:=float(values.get("bumpR" if rear_rate>=0.0 else "reboundR",4.0 if rear_rate>=0.0 else 6.0))*1000.0
		var pitch:=_integrate(q.x,velocity.x,target.x,kp,(cf+cr)*wb*wb*0.5,ip,h,limits.x)
		var lean:=_integrate(q.y,velocity.y,target.y,kl,(cf+cr)*width*width*0.5,il,h,limits.y)
		var heave:=_integrate(q.z,velocity.z,target.z,kh,2.0*(cf+cr),mass,h,limits.z)
		q=Vector3(pitch.x,lean.x,heave.x)
		velocity=Vector3(pitch.y,lean.y,heave.y)
	motion.q=q
	motion.velocity=velocity
	return {"pitch":q.x,"roll":q.y,"drop":q.z}
