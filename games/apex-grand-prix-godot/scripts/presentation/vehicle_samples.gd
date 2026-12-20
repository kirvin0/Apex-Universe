extends RefCounted
## Owned by one binding, never by a shared mesh. Read after the collision
## solver, without retaining a reference to the car or its contact arrays.
class Sample:
	var pos:=Vector3.ZERO
	var velocity:=Vector3.ZERO
	var yaw:=0.
	var pitch:=0.
	var lean:=0.
	var steer:=0.
	var acceleration:=Vector3.ZERO
	var angular:=PackedFloat64Array([0.,0.,0.,0.])
	var stroke:=Vector4.ZERO
	var load:=Vector4.ZERO
	var camber:=Vector2.ZERO
	var road:=0.
	var airborne:=false
	var shock:=Vector3.ZERO
	var twist:=0.

	func blend(a:Sample,b:Sample,t:float):
		pos=a.pos.lerp(b.pos,t)
		velocity=a.velocity.lerp(b.velocity,t)
		yaw=lerp_angle(a.yaw,b.yaw,t)
		pitch=lerp_angle(a.pitch,b.pitch,t)
		lean=lerp_angle(a.lean,b.lean,t)
		steer=lerpf(a.steer,b.steer,t)
		acceleration=a.acceleration.lerp(b.acceleration,t)
		stroke=a.stroke.lerp(b.stroke,t)
		load=a.load.lerp(b.load,t)
		camber=a.camber.lerp(b.camber,t)
		road=lerpf(a.road,b.road,t)
		shock=a.shock.lerp(b.shock,t)
		twist=lerpf(a.twist,b.twist,t)
		airborne=b.airborne if t>.5 else a.airborne
		for i in 4:angular[i]=lerpf(a.angular[i],b.angular[i],t)

var a:=Sample.new()
var b:=Sample.new()
var interpolated:=Sample.new()
var revision:=-1
var owner:=0
var step:=-1
var fresh:=true
var snapped:=false
var period:=1./60.
var bump:=0.
var previous_vertical:=0.
var previous_ground:=0.
var flight:=0.

func capture(c,dt:float)->bool:
	var d=c.dynamics
	if c.ghost or (c.remote and d.free_drive) or not d.ready or c.network_stock or d.wheels.size()!=4:
		step=-1
		return false
	var placement:=int(c.get_meta(&"visual_placement",0))
	if step==d.tick and revision==placement and owner==c.get_instance_id():return false
	fresh=step<0 or revision!=placement or step+1!=d.tick or owner!=c.get_instance_id() or b.pos.distance_squared_to(c.pos)>36.
	snapped=snapped or fresh
	owner=c.get_instance_id()
	revision=placement
	step=d.tick
	period=dt
	var swap:=a
	a=b
	b=swap
	b.pos=c.pos
	b.velocity=Vector3(c.vx,0.,c.vz)
	b.yaw=c.yaw
	b.pitch=c.g_pitch
	b.lean=c.g_roll
	b.steer=c.steer
	b.airborne=d.airborne
	b.camber=Vector2(c.setup.values.camberF,c.setup.values.camberR)*PI/180.
	var vertical:float=0. if fresh else d.vertical-previous_vertical
	# Load returns before a progressive damper has arrested the chassis.
	# Capture the approach velocity relative to the grade at first touch.
	# Ignore one-tick support chatter while sliding on a side or the roof.
	var approach:float=(d.ground-previous_ground)/maxf(dt,.0001)-previous_vertical
	bump=0.
	if not fresh and a.airborne and not b.airborne and flight>=.032:
		bump=clampf(maxf(vertical,approach)-.75,0.,7.)
	flight=minf(4.,(0. if fresh else flight)+dt) if b.airborne else 0.
	previous_vertical=d.vertical
	previous_ground=d.ground
	# Wheel forces already exclude gravity on the lateral axis.
	var moving:=smoothstep(.02,.85,b.velocity.length())
	b.acceleration=Vector3(c.last_lat_accel,clampf(vertical/(dt*9.81),-2.,2.),(c.a_long-d.slope.x)/9.81).clamp(Vector3.ONE*-2.,Vector3.ONE*2.)*moving
	b.road=0.
	b.shock=Vector3.ZERO
	b.twist=0.
	for i in 4:
		var w=d.wheels[i]
		var radians:float=c.rolling_at(i)*dt/maxf(.05,w.radius)
		b.angular[i]=0. if fresh else a.angular[i]-radians
		b.stroke[i]=w.deflection
		b.load[i]=clampf(w.load_n/(d.mass*2.4525)*28./maxf(w.pressure,12.),0.,2.15) if not b.airborne else 0.
		b.road+=clampf(d.stroke_rate[i],-2.,2.)*.25*moving
	if not fresh:
		for e in d.begins:
			var j:=Vector3(e.impulse_xz.x,0.,e.impulse_xz.y)/maxf(1.,d.mass)
			var sideways:=float(j.dot(c.right))
			var longitudinal:=float(j.dot(c.forward))
			b.shock+=Vector3(sideways,-.12*j.length(),-longitudinal)
			b.twist+=clampf((sideways*e.local.z-longitudinal*e.local.x)*.062,-1.,1.)
		b.shock.y-=bump
		b.shock=b.shock.limit_length(12.)
		b.twist=clampf(b.twist,-1.,1.)
	if fresh:a.blend(b,b,0.)
	return true

func at_phase(c,phase:float)->Sample:
	if step<0 or step!=c.dynamics.tick or revision!=int(c.get_meta(&"visual_placement",0)) or owner!=c.get_instance_id() or b.pos.distance_squared_to(c.pos)>4.:return null
	interpolated.blend(a,b,clampf(phase/period,0.,1.))
	return interpolated
