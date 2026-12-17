extends "res://scripts/driving/native_vehicle.gd"
## Same engine, setup, gearbox, tyre temperatures, fuel, wear, controls and
## driver panel as NativeVehicle. Independent wheel forces and Cartesian terrain.
const Wheel = preload("res://scripts/roam/contact.gd")
const Ground=preload("res://scripts/roam/ground.gd")
var wheels:Array[Wheel]=[]
var film:=preload("res://scripts/roam/coating.gd").new()
var ride_y:=0.
var ride_velocity:=0.
var pitch_rate:=0.
var roll_rate:=0.
var clearance:=.10
var belly:=0.
var plate_drag:=.48
var intrusion_force:=.0
var plate_point:=Vector2.ZERO
var _undertray:=Ground.Patch.new()
var immersion:=0.
var displacement_kg:=0.
var airborne:=false
var _ready_wheels:=false
var _backing:=false
var _total_mass:=0.
var _roughness:=0.

func place_at(x:float,z:float,heading:float) -> void:
	track.prepare(INF)
	super(x,z,heading)
	wheels.clear()
	_total_mass=powertrain.mass
	for i in 4:
		var w:=Wheel.new(i,self)
		w.locate(self,0.)
		wheels.append(w)
	ride_y=(wheels[0].footprint_y+wheels[1].footprint_y+wheels[2].footprint_y+wheels[3].footprint_y)*.25
	g_pitch=clampf((wheels[2].footprint_y+wheels[3].footprint_y-wheels[0].footprint_y-wheels[1].footprint_y)*.5/phys.wb,-.8,.8)
	g_roll=clampf((wheels[0].footprint_y+wheels[2].footprint_y-wheels[1].footprint_y-wheels[3].footprint_y)*.5/spec.body.track,-.8,.8)
	pos.y=ride_y
	ride_velocity=0.
	pitch_rate=0.
	roll_rate=0.
	belly=0.
	plate_drag=.48
	immersion=0.
	displacement_kg=0.
	airborne=false
	_backing=false
	_ready_wheels=false

func step(dt:float,input:Dictionary) -> void:
	if dt<=0 or not is_finite(dt) or wheels.is_empty():return
	# A held brake acts as reverse once the car has stopped, even as the
	# reversing speed rises above the keyboard handover threshold.
	var stop:=float(input.get("brake",0.))
	var power:=float(input.get("throttle",0.))
	var controls:=input
	if stop<.1 or power>.05:_backing=false
	if input.get("reverse",false) and forward_speed<.56 and power<.05:_backing=true
	if _backing:
		controls=input.duplicate()
		controls.brake=0.
		controls.reverse=true
		controls.throttle=0.
	elif forward_speed<-.65 and power>.1:
		controls=input.duplicate()
		controls.brake=power
		controls.throttle=0.
		controls.reverse=false
	elif input.get("reverse",false) and forward_speed>=.56:
		controls=input.duplicate()
		controls.reverse=false
	_total_mass=powertrain.mass
	track.prepare(ride_y)
	for w in wheels:
		w.locate(self,dt)
		if not _ready_wheels:w.rolling_speed=forward_speed
	_ready_wheels=true
	_supports(dt)
	super(dt,controls)
	track.ruts.pass_wheels(wheels,dt,track)
	if intrusion_force>.05 and _undertray.depth>.005:
		track.ruts.skid(plate_point,intrusion_force,dt,_undertray)
	track.advance_water(self,dt)
	film.advance(wheels,speed,clearance,dt)
	pos.y=ride_y

func _supports(dt:float) -> void:
	# A sprung heave/pitch/roll plane rests on four compression-only struts.
	# Travel, loss of contact over a crest, weight transfer and load on the
	# floor all feed the same normal force used for traction and sinkage.
	var v:Dictionary=setup.values
	clearance=(v.rideF+v.rideR)*.0005
	var centre:=Vector2(pos.x,pos.z)
	var fore:=Vector2(forward.x,forward.z)*.73
	var plate:=centre
	var plate_arm:=0.
	var bed:float=track.height(centre)
	var nose:float=track.height(centre+fore)+g_pitch*.73
	var aft:float=track.height(centre-fore)-g_pitch*.73
	if nose>bed:
		bed=nose
		plate=centre+fore
		plate_arm=.73
	if aft>bed:
		bed=aft
		plate=centre-fore
		plate_arm=-.73
	var intrusion:float=bed-ride_y-clearance
	var down:float=phys.down*forward_speed*forward_speed
	var vertical:=0.
	var pitching:=0.
	var rolling:=0.
	var sum_normal:=0.
	_roughness=0.
	immersion=0.
	displacement_kg=0.
	for w in wheels:
		var h:=w.footprint_y
		var deviation:=h-(ride_y-w.z*g_pitch-w.x*g_roll)
		if w.patch.water>.003:
			# Waterline above the undertray in this corner. A vented vehicle
			# displaces only a fraction of its box volume. Independent float
			# forces trim the body as each axle enters a channel.
			# Both depth and elevation already include the tyre cut.
			# Subtracting its depth again would lift a car in its own rut.
			var draft:=maxf(0.,w.patch.water+w.patch.height-h+deviation-clearance)
			var volume:float=.25*spec.body.L*spec.body.W*minf(1.05,draft)*(.168 if powertrain.electric else .145)
			var displaced:=volume*1000.
			var buoyancy:=G*displaced/_total_mass
			immersion+=draft*.25
			displacement_kg+=displaced
			vertical+=buoyancy
			pitching-=buoyancy*w.z
			rolling-=buoyancy*w.x
		var prev:=w.deflection
		w.deflection=clampf(deviation,-.12,.14)
		var support:float=float(powertrain.effects.get("damperSupport",1.0))*thermal.damperFactor
		if service:support*=service.front_support if w.front else service.rear_support
		var spring:float=v.springF if w.front else v.springR
		var bump:float=v.bumpF if w.front else v.bumpR
		var rebound:float=v.reboundF if w.front else v.reboundR
		var rate:=clampf((w.deflection-prev)/dt,-3.,3.)
		w.damping=lerpf(w.damping,rate,1.-exp(-dt*34.))
		var damping:=bump if w.damping>0. else rebound
		var offset:float=(spring*w.deflection+damping*w.damping*support)*1000./_total_mass
		var max_delta:=w.rest*(1.+down)
		offset=clampf(offset,-max_delta,4.*max_delta)
		if deviation<-.072:offset=-max_delta
		vertical+=offset
		pitching-=offset*w.z
		rolling-=offset*w.x
		var load:=axle_load(w.front,load_transfer_accel,down)
		var roll_share:float=((v.springF+v.arbF) if w.front else (v.springR+v.arbR))/(v.springF+v.springR+v.arbF+v.arbR)
		var transfer:=clampf(last_lat_accel*G*(CG_H+clearance-.1)*roll_share/(2.*absf(w.x)),-load*.46,load*.46)
		w.weight=load*.5-signf(w.x)*transfer
		w.normal=maxf(0.,w.weight+offset)*maxf(.64,w.patch.normal.y) if deviation>=-.072 else 0.
		sum_normal+=w.normal
		_roughness+=absf(offset)*.034
	if immersion>.0:
		vertical-=ride_velocity*minf(6.,immersion*14.)
	# Do not multiply by (1 - belly) here. Strut extension already unloads
	# this wheel. Support at the plate is a separate vertical impulse.
	# A high centre or a belly landing supports the sprung mass even if
	# the wheels droop. Soil below the undertray yields more than rock.
	# Resolve hard landings with the velocity relative to the contact plane.
	# Deep penetration is a position error; converting it to spring energy
	# launches a vehicle emerging from an undercut or landing on a ledge.
	var grade_rate:float=-(g_pitch*forward_speed+g_roll*lateral_speed)
	var contact_rate:=ride_velocity-grade_rate-plate_arm*pitch_rate
	if intrusion>.14:
		ride_y+=intrusion-.14
		if contact_rate<.0:
			ride_velocity=grade_rate+plate_arm*pitch_rate-contact_rate*.061
			contact_rate*=-.061
	var cushion:=clampf(intrusion-.012,.0,.14)
	var lift:=maxf(.0,cushion*63.-contact_rate*smoothstep(.0,.034,intrusion)*13.)
	intrusion_force=lift
	plate_point=plate
	vertical+=lift
	pitching-=lift*plate_arm
	belly=lerpf(belly,minf(.94,lift/G),1.-exp(-dt*17.))
	if intrusion>0.:
		# A wet clay film shears more readily along a flat underbody than a
		# dry bank. Pressure on the advancing edge rises with travel speed.
		track.base_material(plate,_undertray)
		var lubricant:=_undertray.clay*_undertray.wet
		plate_drag=.48-.32*lubricant+.20*lubricant*smoothstep(0.,3.2,speed)
	airborne=sum_normal<.32 and belly<.02 and displacement_kg<_total_mass*.2
	ride_velocity=clampf(ride_velocity+vertical*dt,-65.,42.)
	ride_y+=ride_velocity*dt
	pitch_rate=clampf(pitch_rate+pitching*dt/(.30*phys.wb*phys.wb),-1.6,1.6)*exp(-1.3*dt)
	roll_rate=clampf(roll_rate+rolling*dt/(.26*spec.body.track*spec.body.track),-1.8,1.8)*exp(-1.65*dt)
	g_pitch=clampf(g_pitch+pitch_rate*dt,-.84,.84)
	g_roll=clampf(g_roll+roll_rate*dt,-.86,.86)

func _update_axle_tyres(axle:int,dt:float,speed_abs:float,_vf:float,_aero:float,compound:Dictionary) -> float:
	var v:Dictionary=setup.values
	var set_psi:float=v.pressureF if axle==0 else v.pressureR
	var toe:=deg_to_rad(absf(v.toeF if axle==0 else v.toeR))
	var camber:=absf(v.camberF if axle==0 else v.camberR)
	var grip:=0.
	for i in range(axle*2,axle*2+2):
		var w:=wheels[i]
		var ratio:=w.normal/w.rest
		wheel_load_ratio[i]=ratio
		w.rubber=_update_wheel_tyre(i,dt,speed_abs,set_psi,ratio,w.tyre_work,toe,compound)
		w.rubber*=1.-camber*.006+minf(1.,absf(last_lat_accel))*camber*.014
		w.capacity(_total_mass,phys.grip*2.3/G,phys.offroad,speed_abs,dt)
		if w.patch.water>.003:
			wheel_tyre_temp[i]=lerpf(wheel_tyre_temp[i],float(thermal_input.ambient),1.-exp(-dt*minf(.25,w.patch.water*1.6)))
		grip+=w.rubber*.5
	return grip

func _resolve_wall(dt:float) -> void:
	impact*=exp(-6.*dt)
	track.collide(self,dt)
	if service and consuming and wall_impact>.25:
		var side:Vector3=(wall_contact-pos).normalized()
		service.contact(minf(1.,wall_impact/18.),side.dot(forward),side.dot(right))
	surface=track.project(pos.x,pos.z)

func _update_road_pose() -> void:
	# Kept for the rig's look-ahead, gauges, dust and thermal history.
	off_track=0.
	for w in wheels:
		off_track+=.25*smoothstep(.002,.06,w.patch.depth)

func diagnostics() -> Array:
	var result:=[]
	for w in wheels:result.append(w.diagnostics())
	return result

# Four combined-slip patches, with their own rotation rates. Use the local
# tangent stiffness as an implicit term at low speeds: explicit integration
# of a light wheel through a stiff patch otherwise oscillates at walking pace.
func step_tyres(sd:float,s:Dictionary,t:Dictionary) -> void:
	var long:float=s.v_long
	var lat:float=s.v_lat
	var turn:float=s.omega
	var fx:=0.
	var fy:=0.
	var yaw_force:=0.
	var brake_return:=0.
	var weight_sum:=0.
	var v:Dictionary=driver_panel.values if driver_panel else setup.values
	var lock_fraction:=lerpf(v.coastLock,v.powerLock,drive_pedal)*.01
	var limit:=float(t.axleLimit) if not electric.is_empty() else INF
	# Flooded air path / traction protection. This follows the actual water
	# level, chassis pose and clearance; there is no geographical depth switch.
	var inlet:float=spec.body.H*(1.29 if powertrain.electric else 1.06)
	var margin:=1.-smoothstep(inlet*.63,inlet,immersion)
	var net_drive:float=t.drive*margin-t.engineDrag
	if reverse:net_drive*=1.-smoothstep(6.6,9.,-long)
	var drive_front:=clampf(net_drive*t.frontSplit,-limit,limit)
	var drive_rear:=clampf(net_drive*(1.-t.frontSplit),-limit,limit)
	var wheelbase:float=phys.wb
	var c:=cos(steer)
	var sn:=sin(steer)
	var cs:=Vector2(c,sn)
	var limit_yaw:=0.
	brake_modulation=0.
	front_force=Vector2.ZERO
	rear_force=Vector2.ZERO
	var diff_f:=wheels[1].rolling_speed-wheels[0].rolling_speed
	var diff_r:=wheels[3].rolling_speed-wheels[2].rolling_speed
	for w in wheels:
		var front:=w.front
		var tap:=cs if front else Vector2.RIGHT
		var hub:=Vector2(long-turn*w.x,lat+turn*w.arm)
		var roll:=hub.dot(tap)
		var transverse:=tap.cross(hub)
		w.hub_speed=roll
		w.sideways=transverse
		var denominator:=maxf(1.7,absf(roll))
		var difference:=w.rolling_speed-roll
		var slip_ratio:=difference/denominator
		var softness:=w.patch.yielding*smoothstep(.001,.036,w.patch.depth)
		var angle:float=-atan2(transverse,denominator)
		var relax:float=t.relaxF if front else t.relaxR
		w.alpha=lerpf(w.alpha,angle,1.-exp(-sd/clampf(relax/denominator,.012,.115)))
		var axle_drive:=drive_front if front else drive_rear
		var demand:=axle_drive*.5
		if absf(axle_drive)>.005:
			# Equal torque at an open diff. The clutch transfers torque away
			# from the faster wheel, bounded by the chosen locking percentage.
			var diff_speed:=(diff_f if front else diff_r)*(-1. if w.index%2 else 1.)
			demand+=clampf(diff_speed*.64,-absf(demand),absf(demand))*lock_fraction
			var spin:=maxf(0.,slip_ratio*signf(axle_drive)-lerpf(.09,.17,softness))
			var tc:float=t.tc*(1.-smoothstep(.11,.35,absf(w.alpha))*.85)*(1.-drift_state)
			demand/=1.+tc*spin*lerpf(4.3,2.95,softness)
		var braking:float=t.brake*.5*(t.brakeBias if front else 1.-t.brakeBias)
		if braking>.0001 and not reverse:
			var hold:=1.
			if t.absMode!=2 and absf(roll)>1.5:
				hold=1./(1.+maxf(0.,-slip_ratio*signf(roll)-.118)*(11. if t.absMode==0 else 4.))
			brake_modulation+=(1.-hold)*.25
			braking*=hold
			brake_return+=braking
		else: braking=0.
		if not front:braking+=drift_state*8.6
		var peak:=w.mu*w.normal
		# Integrate shear displacement j; remove soil convected past the patch.
		# Janosi-Hanamoto supplies mobilisation of the finite shear strength.
		if softness>0.:
			w.shear_vector=(w.shear_vector+Vector2(difference,-transverse)*sd)/(1.+sd*(absf(roll)+.45)/maxf(.07,w.contact_length))
			w.shear_vector=w.shear_vector.limit_length(.55)
			w.shear=w.shear_vector.length()
			var mobilised:=1.-exp(-w.shear/w.patch.janosi)
			peak*=lerpf(1.,.34+.66*mobilised,softness)
		var slope_k:=float(t.kf if front else t.kr)
		var shape:=float(t.sf if front else t.sr)
		var knee:=lerpf(.12,.20,softness)
		var force:=patch_force(1.,slope_k,shape,w.alpha,slip_ratio,knee)*peak
		var stiffness:=peak.x*tan(PI/(2.*shape))*shape/knee
		stiffness/=1.+2.8*pow(slip_ratio/knee,2)+2.*pow(w.alpha/.16,2)
		# Unsprung rotating mass equivalent, plus reflected driveline inertia.
		var inertia:float= .0115 + .023*(t.frontSplit if front else 1.-t.frontSplit)
		var previous:=w.rolling_speed
		var increment:=(demand-force.x)*sd/(inertia+stiffness*sd/denominator)
		var braking_step:=braking*sd/(inertia+stiffness*sd/denominator)
		w.rolling_speed=move_toward(previous+increment,0.,braking_step)
		w.rolling_speed=clampf(w.rolling_speed,-maxf(11.,-roll+2.),maxf(52.,absf(roll)+23.))
		w.slip_speed=w.rolling_speed-roll
		w.kappa=clampf(w.slip_speed/denominator,-6.,12.)
		w.spinning=absf(w.kappa)>.21
		force.x+=stiffness*(w.rolling_speed-previous)/denominator
		force.x=clampf(force.x,-peak.x,peak.x)
		if softness>.001:
			var utilization:=Vector2(force.x/maxf(peak.x,.00001),force.y/maxf(peak.y,.00001)).length()
			if utilization>1.:force/=utilization
		w.fx=force.x
		w.fy=force.y
		w.tyre_work=_total_mass*(absf(w.fx*w.slip_speed)+absf(w.fy*transverse))
		if front:front_force+=force
		else:rear_force+=force
		# Resolve ploughing and rolling in the direction of local motion.
		# The resulting moment includes longitudinal forces at a lateral arm.
		var resistance:=w.normal*w.resistance
		var local:=Vector2(tap.x*force.x-tap.y*force.y,tap.y*force.x+tap.x*force.y)
		var moving:=hub+local*sd*4.
		local-=moving.limit_length(4.*sd*resistance)/(4.*sd)
		# Short ridges and rut shoulders deflect a wheel even before the
		# chassis plane has pitched. Long grades already contribute below.
		var grade:=Vector2(w.patch.normal.dot(forward)-g_pitch,w.patch.normal.dot(right)-g_roll)
		local+=grade.limit_length(.28)*w.normal*lerpf(.18,.49,softness)
		fx+=local.x
		fy+=local.y
		yaw_force+=w.arm*local.y-w.x*local.x
		weight_sum+=w.normal
		limit_yaw+=peak.y
	var support:=minf(1.,weight_sum/G+belly)
	var accel:float=fx-t.coast+t.slopeLong*support
	var lateral:float=fy+t.slopeLat*support-t.lateralDrag*lat
	var momentum:=Vector2(long+accel*sd,lat+lateral*sd)
	if immersion>.0:
		# Quadratic water drag on the projected body area in addition to
		# each wheel's spray loss. Implicit integration keeps plunges stable.
		var q:=500.*minf(1.,immersion)*sd/_total_mass
		momentum.x/=1.+q*float(spec.body.W)*.94*absf(momentum.x)
		momentum.y/=1.+q*float(spec.body.L)*1.12*absf(momentum.y)
		yaw_force-=turn*absf(turn)*minf(5.2,immersion*5.)
	# Sliding on the floor unloads the driven wheels. Static friction is an
	# impulse bound, not a velocity override or a terrain/elapsed-time flag.
	momentum=momentum.move_toward(Vector2.ZERO,belly*G*plate_drag*sd)
	s.v_long=clampf(momentum.x,-16.,150.)
	s.v_lat=clampf(momentum.y,-70.,70.)
	if not electric.is_empty() and (not service or consuming):
		Thermal.step_electric(electric,_total_mass,t.drive,minf(t.regen,brake_return),front_force.x,rear_force.x,long,s.v_long,sd)
	kap_f=(wheels[0].kappa+wheels[1].kappa)*.5
	kap_r=(wheels[2].kappa+wheels[3].kappa)*.5
	af_rel=(wheels[0].alpha+wheels[1].alpha)*.5
	ar_rel=(wheels[2].alpha+wheels[3].alpha)*.5
	slip_rear=ar_rel
	var moment:float=yaw_force/(.344*wheelbase*wheelbase)
	var scrub:float=t.yawDamp*minf(1.,limit_yaw/G)+belly*2.
	s.omega=clampf(turn+(moment-scrub*turn)*sd,-4.5,4.5)
	load_transfer_accel=lerpf(load_transfer_accel,fx,1.-exp(-sd*16.))
	a_long=accel
	last_lat_accel=fy/G
	drifting=clampf(maxf((absf(ar_rel)-.11)/.28,(absf(kap_r)-.12)/.51),0.,1.)

func shaft_speed(_vf:float,driven_front:float) -> float:
	var f:=(wheels[0].rolling_speed+wheels[1].rolling_speed)*.5
	var r:=(wheels[2].rolling_speed+wheels[3].rolling_speed)*.5
	return lerpf(absf(r),absf(f),driven_front)

func patch_slip(i:int) -> Vector2:
	return Vector2(wheels[i].kappa,wheels[i].alpha)

func rolling_height(index:int,point:Vector2)->float:
	# Presentation evaluates the just-finished pose, potentially a metre
	# ahead of the point sampled at the beginning of a fast physics tick.
	var h:float=track.height(point)
	if wheels[index].patch.depth<.002:return h
	var cut:float=track.ruts.delta(point)
	return h+wheels[index].envelope(track.ruts,point,cut).x

func rolling_at(i:int) -> float:
	return wheels[i].rolling_speed
