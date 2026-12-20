extends RefCounted
## One physical contact, sampled after the solver in SI units. No writes to
## the tyre, vehicle, soil or water models. The same signal drives rubber marks.
var at:=Vector3.ZERO
var normal:=Vector3.UP
var axis:=Vector3.FORWARD
var side:=Vector3.RIGHT
var hub:=Vector2.ZERO
var force:=Vector2.ZERO
var slip_v:=Vector2.ZERO
var load_n:=0.
var radius:=0.
var rpm_rad:=0.
var temperature:=0.
var pressure:=0.
var wear:=0.
var watts:=0.
var joules:=0.
var surface_heat:=0.
var signal_time:=0.
var sustained:=0.
var scuff:=0.
var plume:=0.
var hard:=1.
var film:=0.
var ejected:=0.
var rubber:=0.
var rubbing:=false
var shear:=0.
var material:=-1
var old_axis:=Vector3.ZERO
var throw_vector:=Vector3.ZERO
var emitted:=0
var mark:=0.

# Positive kappa means tread faster than hub. Positive slip angle is opposite
# the lateral velocity of rubber. Road force is in the positive solver axes.
func integrate(dt:float,k:float,alpha:float,grip:float,estimate:bool,body_slip:=0.) -> void:
	var v:=slip_v.length()
	if load_n<=1. or v<.045:
		watts=0.
		force=Vector2.ZERO
	elif estimate:
		# No forces travel over the network. Combined-slip saturation
		# bounds the estimate, including a free wheel sliding sideways.
		force=-slip_v/v*(load_n*clampf(grip,.12,1.65)*minf(1.,v/maxf(.42,.112*absf(hub.x))))
		watts=-force.dot(slip_v)
	else:
		watts=maxf(0.,-force.dot(slip_v))
	joules+=watts*dt
	var work:=watts*hard
	var severity:=maxf(absf(alpha)/.205,absf(k)/(.29 if k>=0. else .34))
	var moving:=smoothstep(.19,1.08,v)
	var breakaway:=smoothstep(.41,.99,severity)*moving
	var gain:=clampf(1.+(temperature-66.)*.0034,.79,1.28)
	var low:=lerpf(210.,2200.,smoothstep(.1,10.,absf(hub.x)))
	if rubbing:
		rubbing=breakaway>.015 and work>low*.39
	else:
		rubbing=breakaway>.057 and work>low*.78
	# Bounded thermal reservoir in joules. This heat belongs only to the
	# visual surface layer. It cannot change pressure, grip or tyre wear.
	surface_heat=minf(8700.,surface_heat*exp(-dt/.43)+work*breakaway*dt)
	var warmth:=.45+.55*smoothstep(12.,2550.,surface_heat*gain)
	var energy:=1.-exp(-work/lerpf(1940.,13100.,smoothstep(.4,12.,absf(hub.x))))
	var target:=breakaway*energy*gain*warmth*hard if rubbing else 0.
	# A tyre can leave a mark well before it starts smoking. Keep that
	# signal independent of the visible plume and of the particle budget.
	scuff=lerpf(scuff,target,1.-exp(-dt/(.027 if target>scuff else .067))) if rubbing else 0.
	scuff=clampf(scuff,0.,1.)
	shear=breakaway
	mark=clampf((.32*breakaway+.68*sqrt(scuff))*hard,0.,1.) if watts>0. else 0.
	sustained=minf(2.,sustained+dt) if rubbing else maxf(0.,sustained-4.*dt)
	# Rapid changes in steering can scrub the front contact at high power
	# for a few ticks with very little chassis slip. Only sustained scrub
	# produces a light haze. A spinning or locked tread responds directly.
	throw_vector=axis*slip_v.x+side*slip_v.y
	if not rubbing:
		rubber=0.
		if plume>0.:plume*=exp(-dt/.54)
		return
	var spin:=smoothstep(.124,.30,absf(k))*smoothstep(.32,1.42,absf(slip_v.x))
	var lateral:=smoothstep(.45,2.1,absf(slip_v.y))*smoothstep(.075,.195,absf(alpha))
	var settled:=smoothstep(.18,.52,sustained)
	var slide:=lateral*smoothstep(.075,lerpf(.235,.16,settled),body_slip)
	var scrub:=.42*settled
	var release_rate:=maxf(spin,maxf(slide,scrub))
	# Store only the history of energy dissipated during actual breakaway.
	# A brief transition preserves hot rubber but cannot emit across grip.
	var overspeed:=absf(hub.x-slip_v.x)-absf(hub.x)
	var heavy:=maxf(slide,spin*smoothstep(.36,2.4,overspeed))
	var drive:=heavy*smoothstep(1500.,11500.,work)*hard
	plume=lerpf(plume,drive,1.-exp(-dt/(.39 if drive>plume else .54)))
	var yield_ratio:=release_rate*lerpf(1.,1.32,plume)
	rubber=minf(1.,scuff*yield_ratio)
	signal_time+=dt*rubber

func road(car:NativeVehicle,i:int,point:Vector3,n:Vector3,r:float,support:float,loss:Vector2,dt:float) -> void:
	at=point
	normal=n
	var front:=i<2
	var a:=car.steer if front else 0.
	var wheel_forward:=car.forward*cos(a)+car.right*sin(a)
	axis=wheel_forward.slide(n).normalized()
	side=axis.cross(n).normalized()
	radius=r
	var axle:=car.lf if front else -car.lr
	var off:=float(car.spec.body.track)*(-.5 if i%2==0 else .5)
	var velocity:=Vector2(car.forward_speed-car.omega*off,car.lateral_speed+car.omega*axle)
	hub=velocity.rotated(-a)
	var delta:=loss.x*maxf(1.4,absf(hub.x))
	if absf(hub.x)<.12 and loss.x<0. and not car.reverse:delta=0.
	rpm_rad=(hub.x+delta)/maxf(r,.08)
	slip_v=Vector2(-delta,hub.y)
	var mass:float=car.powertrain.mass
	load_n=maxf(0.,support)*mass*9.81*.5*(car.lr if front else car.lf)/maxf(.1,car.lf+car.lr)
	var other:float=car.wheel_load_ratio[i^1]*car.wheel_grips[i^1]
	var own:float=car.wheel_load_ratio[i]*car.wheel_grips[i]
	force=(car.front_force if front else car.rear_force)*(mass*own/maxf(.001,own+other))
	temperature=car.wheel_tyre_temp[i]
	pressure=car.wheel_tyre_pressure[i]
	wear=car.wheel_tyre_wear[i]
	var estimated:=car.ghost or car.remote or force.length_squared()<.0001
	if estimated and absf(loss.y)>.01 and absf(hub.y)<.03:
		slip_v.y=-tan(clampf(loss.y,-1.3,1.3))*maxf(1.4,absf(hub.x))
	integrate(dt,loss.x,loss.y,car.wheel_grips[i],estimated,absf(car.lateral_speed)/maxf(2.5,absf(car.forward_speed)))

func valley(car:NativeVehicle,w,dt:float) -> void:
	var m=w.patch
	at=Vector3(m.at.x,m.height,m.at.y)
	normal=m.normal
	axis=Vector3(w.direction.x,0.,w.direction.y).slide(normal).normalized()
	side=axis.cross(normal).normalized()
	load_n=w.load_n if w.normal>0. else 0.
	radius=w.radius
	rpm_rad=w.rolling_speed/maxf(radius,.08)
	hub=Vector2(w.hub_speed,w.sideways)
	slip_v=Vector2(-w.slip_speed,w.sideways)
	temperature=w.temperature
	pressure=w.pressure
	wear=car.wheel_tyre_wear[w.index]
	force=Vector2(w.fx,w.fy)*float(car.powertrain.mass)
	film=maxf(smoothstep(.001,.036,m.water)*sqrt(m.coverage),w.water_film)
	var solid:=float(m.ground<=2)
	if m.primary!=m.secondary and (m.primary<=2)!=(m.secondary<=2):
		solid=lerpf(float(m.primary<=2),float(m.secondary<=2),clampf(m.mix,0.,1.))
	hard=solid*(1.-.94*maxf(m.wet,film))
	ejected=w.ejected_m3
	material=m.kind
	integrate(dt,w.kappa,w.alpha,w.rubber,car.remote or car.ghost,absf(car.lateral_speed)/maxf(2.5,absf(car.forward_speed)))
func release(dt:float):
	sustained=maxf(0.,sustained-4.*dt)
	scuff=0.
	plume*=exp(-dt/.54)
	watts=0.
	rubbing=false
	surface_heat*=exp(-dt/.43)
	rubber=0.
	mark=0.
