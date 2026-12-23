extends RefCounted
const Wheel=preload("res://scripts/roam/contact.gd")
const Thermal=preload("res://scripts/driving/native_thermal.gd")
const G:=9.81

# Tyre basis shares the material normal and the moving support velocity.
# Contact vectors use world units. The 2D coefficients stay constant across
# wheel substeps while longitudinal/lateral/yaw velocities evolve.
static func prepare(car:NativeVehicle,d:NativeVehicle.Dynamics)->void:
	var f:Vector3=car.forward
	var r:Vector3=car.right
	var sine:=sin(car.steer)
	var cosine:=cos(car.steer)
	var sr:=sin(car.rear_steer)
	var cr:=cos(car.rear_steer)
	var rack:float=Wheel.ackermann(car.speed)*(sine-cosine*sr/cr)/car.phys.wb
	var rotation:Vector3=f*(-d.pitch_rate*d.shell.cg)+r*(-d.roll_rate*d.shell.cg)
	for w:Wheel in d.wheels:
		var i:=w.index
		var normal:=w.patch.normal
		var line:Vector3=f*(cosine-w.x*rack)+r*sine if w.front else (f*(cr-w.x*rack*cr/cosine)+r*sr if sr!=0. else f)
		var axis:Vector3=line.slide(normal).normalized()
		var lateral:=axis.cross(normal).normalized()
		var point_v:=rotation
		point_v.y=d.vertical-w.arm*d.pitch_rate-w.x*d.roll_rate+d.stroke_rate[i]
		var support:Vector3=d.support_velocity[i]
		point_v-=support
		d.belt[i]=Vector2(support.dot(f),support.dot(r))
		d.velocity_offset[i]=Vector2(axis.dot(point_v),lateral.dot(point_v))
		d.axis[i]=Vector2(f.dot(axis),r.dot(axis))
		d.side[i]=Vector2(f.dot(lateral),r.dot(lateral))
		w.direction=Vector2(axis.x,axis.z).normalized()

# Predict lateral use from the same curve as patch_force. Actual fy
# falls during wheelspin, so using it alone would release the limiter.
# The remaining longitudinal fraction is sqrt(1 - sin(phase)^2).
static func longitudinal_reserve(w:Wheel,k:float,shape:float)->float:
	var phase:=minf(PI*.5,shape*atan(k*absf(w.alpha)/shape))
	var capacity:=w.normal*w.mu.x
	if w.patch.yielding>0. and w.patch.depth>.001:
		# Predict the shear that a rolling patch can sustain at the TC
		# target. Using instantaneous shear alone would prevent the very
		# first application of torque to fresh ground.
		var soft:=w.patch.yielding*smoothstep(.001,.036,w.patch.depth)
		var target:=lerpf(.09,.17,soft)
		var travel:=maxf(w.shear,target*w.contact_length)
		capacity*=1.-soft*.66*exp(-travel/w.patch.janosi)
	# The controller may still request a small amount of torque at the
	# limit. Combined slip below enforces the full ellipse in all cases.
	return capacity*maxf(.14,cos(phase))

static func corner_drive(demand:float,a:Wheel,b:Wheel,k:float,shape:float,assist:float)->float:
	if demand<=0. or assist<=0.:return demand
	var angle:=maxf(absf(a.alpha),absf(b.alpha))
	if angle<.012:return demand
	# The speed gate in solve leaves digging out and slow climbs alone.
	# At speed, a loose surface still has a finite lateral budget.
	var gain:=assist*smoothstep(.012,.065,angle)
	# Front slip angle also includes the driver's rack angle. Preserve
	# tractive effort at full lock and let wheel-speed feedback handle spin.
	if a.front:gain*=.45
	if gain<=0.:return demand
	var reserve:=longitudinal_reserve(a,k,shape)+longitudinal_reserve(b,k,shape)
	# Limit requested torque before the differential. Never allocate new
	# grip, redirect a wheel force or turn the chassis towards the road.
	return lerpf(demand,minf(demand,reserve),gain)

# Four combined-slip patches, with their own rotation rates. Use the local
# tangent stiffness as an implicit term at low speeds: explicit integration
# of a light wheel through a stiff patch otherwise oscillates at walking pace.
static func solve(car:NativeVehicle,d:NativeVehicle.Dynamics,sd:float,s:Dictionary,t:Dictionary) -> void:
	var long:float=s.v_long
	var lat:float=s.v_lat
	var turn:float=s.omega
	var fx:=0.
	var fy:=0.
	var yaw_force:=0.
	var brake_return:=0.
	var weight_sum:=0.
	var drive:float=t.frontSplit
	var tc_strength:float=t.tc
	var drift:float=car.drift_state
	var electric:bool=not car.electric.is_empty()
	var limit:=float(t.axleLimit) if electric else INF
	var lock_fraction:float=t.lock_fraction
	var net_drive:float=t.drive*t.intake_limit-t.engineDrag
	var drive_front:float=clampf(net_drive*drive,-limit,limit)
	var drive_rear:float=clampf(net_drive*(1.-drive),-limit,limit)
	# Parking brake interlock for an electric driveline. Rear axle is
	# disconnected first, then front torque ramps out under the held lever.
	if electric:
		drive_rear*=1.-drift
		drive_front*=1.-smoothstep(.42,.98,drift)
	var wheels:=d.wheels
	var at_speed:=smoothstep(3.,10.,long)
	var assist:=tc_strength*(2.-tc_strength)*(1.-drift)*at_speed
	if drive_front>0.:drive_front=corner_drive(drive_front,wheels[0],wheels[1],t.kf,t.sf,assist)
	if drive_rear>0.:drive_rear=corner_drive(drive_rear,wheels[2],wheels[3],t.kr,t.sr,assist)
	var axes:=d.axis
	var sides:=d.side
	var offsets:=d.velocity_offset
	var belts:=d.belt
	var mass:float=d.mass
	var in_water:float=car.immersion if d.free_drive else 0.
	var floor_load:float=d.floor_load
	var slope:Vector2=d.slope
	var limit_yaw:=0.
	car.brake_modulation=0.
	car.front_force=Vector2.ZERO
	car.rear_force=Vector2.ZERO
	var diff_f:float=wheels[1].rolling_speed-wheels[0].rolling_speed
	var diff_r:float=wheels[3].rolling_speed-wheels[2].rolling_speed
	var old_slips:=Vector4(wheels[0].kappa,wheels[1].kappa,wheels[2].kappa,wheels[3].kappa)
	# Preserve the original stability aid through the outside front brake.
	# Only the part of yaw beyond the available turn rate can request it.
	# No prescribed rotation and no braking across a released, unloaded tyre.
	var budget:float=t.grip_budget
	var limit_rate:=budget/maxf(absf(long),7.)
	var demand_rate:float=clampf(long*(tan(car.steer)-tan(car.rear_steer))*signf(turn)/car.phys.wb,0.,limit_rate)
	var over:float=absf(turn)-demand_rate
	var beta:float=-signf(turn)*lat/maxf(absf(long),3.)
	var brake_yaw:float=smoothstep(.035,.65,over)*smoothstep(.055,.24,beta)
	brake_yaw*=smoothstep(4.,10.,long)*(1.-drift)*minf(1.,tc_strength*1.25)
	var requested:float=t.steer_request
	# A yaw excursion on split friction can continue even after the
	# faster tyre runs out of the wet shoulder. Ease propulsion until the
	# sideslip declines. A deliberate steer or lever pull takes priority.
	var ease:float=tc_strength*(1.-requested)*(1.-drift)*smoothstep(2.,6.,long)
	ease*=smoothstep(.05,.46,over)*smoothstep(.015,.14,beta)
	if net_drive>0.:
		drive_front*=1.-ease
		drive_rear*=1.-ease
	for w:Wheel in wheels:
		var front:=w.front
		var i:=w.index
		var axis:Vector2=axes[i]
		var side:Vector2=sides[i]
		var hub:=Vector2(long-turn*w.x,lat+turn*w.arm)
		var roll:float=hub.dot(axis)+offsets[i].x
		var transverse:float=hub.dot(side)+offsets[i].y
		w.hub_speed=roll
		w.sideways=transverse
		var denominator:=maxf(1.7,absf(roll))
		var difference:=w.rolling_speed-roll
		var slip_ratio:=difference/denominator
		var softness:=w.patch.yielding*smoothstep(.001,.036,w.patch.depth)
		var angle:float=-atan2(transverse,denominator) if w.normal>0. else 0.
		var relax:float=t.relaxF if front else t.relaxR
		# A fixed relaxation length near standstill keeps the old force
		# through a reversal. Bound the carcass response at walking pace.
		var max_time:=lerpf(.016,.115,smoothstep(2.,15.,denominator))
		w.alpha=lerpf(w.alpha,angle,1.-exp(-sd/clampf(relax/denominator,.012,max_time))) if w.normal>0. else 0.
		var axle_drive:float=drive_front if front else drive_rear
		var demand:=axle_drive*.5
		if absf(axle_drive)>.005:
			# Equal torque at an open diff. The clutch transfers torque away
			# from the faster wheel, bounded by the chosen locking percentage.
			var diff_speed:=(diff_f if front else diff_r)*(-1. if w.index%2 else 1.)
			demand+=clampf(diff_speed*.64,-absf(demand),absf(demand))*lock_fraction
			var spin:=maxf(0.,slip_ratio*signf(axle_drive)-lerpf(.09,.17,softness))
			# Retain a common driveline cut on asymmetric wheelspin. An
			# open diff cannot independently supply full torque to the dry
			# tyre. Steering alone is not a request to disable traction control.
			var tc:float=tc_strength*(1.-drift)
			var mate:=maxf(0.,old_slips[i^1]*signf(axle_drive)-.12)
			var common:=mate*(1.-lock_fraction)*(1.-softness*(1.-at_speed))
			demand/=1.+tc*maxf(spin,common)*lerpf(4.3,2.95,softness)
		var braking:float=t.brake*.5*(t.brakeBias if front else 1.-t.brakeBias)
		if front and w.x*turn<0.:
			braking+=brake_yaw*minf(5.,w.normal*w.mu.x)
		if braking>.0001:
			var hold:=1.
			if t.absMode!=2 and absf(roll)>1.5:
				var slip:=-slip_ratio*signf(roll)
				hold=1./(1.+maxf(0.,slip-.118)*(11. if t.absMode==0 else 4.))
				# A proportional valve alone leaves residual pressure even at
				# full lock. Dump it beyond the tyre peak and relieve overrun
				# torque on the driven wheels during a service stop. The
				# independent lever is applied after this controller.
				if t.absMode==0:
					var release:=smoothstep(.20+.05*softness,.51+.08*softness,slip)
					hold*=1.-release
					if demand*roll<0.:demand*=1.-release
				# During trail braking leave lateral authority at the unloaded
				# rear. This releases hydraulic pressure, never adds grip.
				if not front:
					var cornering:=smoothstep(.055,.20,absf(w.alpha))
					hold*=1.-cornering*(.68 if t.absMode==0 else .30)
					# Account for the engine already braking this rear tyre.
					# Only reduce service pressure, never the handbrake.
					if roll>0. and absf(w.alpha)>.025:
						var room:=longitudinal_reserve(w,t.kr,t.sr)+minf(0.,demand)
						var modulation:=smoothstep(.025,.10,absf(w.alpha))*(1.-softness*(1.-at_speed))
						if t.absMode!=0:modulation*=.35
						hold=lerpf(hold,clampf(room/braking,0.,hold),modulation)
			car.brake_modulation+=(1.-hold)*.25
			braking*=hold
			brake_return+=braking
		else: braking=0.
		if not front:
			# Cable / hydraulic lever drives two rear calipers, not two
			# complete braking systems. Pressure dumps on lever release.
			var pressure:float=t.lever_pressure
			var hand:float=pressure*.62*car.phys.brake
			if absf(roll)>2. and t.absMode==0:
				# Momentary lever application allows a controlled partial lock.
				# Holding the lever through the ramp still locks both tyres.
				var control:=1.-smoothstep(.955,.999,drift)
				hand/=1.+control*maxf(0.,-slip_ratio*signf(roll)-.28)*5.
			braking+=hand
		var peak:=w.mu*w.normal
		# Integrate shear displacement j; remove soil convected past the patch.
		# Janosi-Hanamoto supplies mobilisation of the finite shear strength.
		if softness>0. and w.normal>0.:
			w.shear_vector=(w.shear_vector+Vector2(difference,-transverse)*sd)/(1.+sd*(absf(roll)+.45)/maxf(.07,w.contact_length))
			w.shear_vector=w.shear_vector.limit_length(.55)
			w.shear=w.shear_vector.length()
			var mobilised:=1.-exp(-w.shear/w.patch.janosi)
			peak*=lerpf(1.,.34+.66*mobilised,softness)
		var slope_k:=float(t.kf if front else t.kr)
		var shape:=float(t.sf if front else t.sr)
		var knee:=lerpf(.12,.20,softness)
		var force:Vector2=NativeVehicle.patch_force(1.,slope_k,shape,w.alpha,slip_ratio,knee)*peak
		var stiffness:=peak.x*tan(PI/(2.*shape))*shape/knee
		stiffness/=1.+2.8*pow(slip_ratio/knee,2)+2.*pow(w.alpha/.16,2)
		# Unsprung rotating mass equivalent, plus reflected driveline inertia.
		var inertia:float=.0115+.023*(drive if front else 1.-drive)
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
		# The implicit longitudinal correction must not spend grip already
		# committed to cornering, even on dry asphalt.
		var utilization:=Vector2(force.x/maxf(peak.x,.00001),force.y/maxf(peak.y,.00001)).length()
		if utilization>1.:force/=utilization
		w.fx=force.x
		w.fy=force.y
		w.tyre_work=mass*maxf(0.,w.fx*w.slip_speed-w.fy*transverse)
		if front:car.front_force+=force
		else:car.rear_force+=force
		# Resolve ploughing and rolling in the direction of local motion.
		# The resulting moment includes longitudinal forces at a lateral arm.
		var resistance:=w.normal*w.resistance
		var local:Vector2=axis*force.x+side*force.y
		var moving:Vector2=hub-belts[i]+local*sd*4.
		local-=moving.limit_length(4.*sd*resistance)/(4.*sd)
		# Short ridges and rut shoulders deflect a wheel even before the
		# chassis plane has pitched. Long grades already contribute below.
		var grade:=Vector2(w.patch.normal.dot(car.forward),w.patch.normal.dot(car.right))-slope/G
		local+=grade.limit_length(.28)*w.normal*lerpf(.18,.49,softness)
		fx+=local.x
		fy+=local.y
		yaw_force+=w.arm*local.y-w.x*local.x
		weight_sum+=w.normal
		limit_yaw+=peak.y
	var support:=minf(1.,(weight_sum+floor_load)/G)
	var rolling:float=car.powertrain.rolling/mass
	var air_drag:float=t.coast-rolling*signf(car.forward_speed)
	var coast:float=air_drag+clampf(long/sd,-rolling,rolling)*minf(1.,weight_sum/G)
	var accel:float=fx-coast+slope.x*support
	var lateral:float=fy+slope.y*support-t.lateralDrag*lat
	var momentum:=Vector2(long+accel*sd,lat+lateral*sd)
	if in_water>.0:
		# Quadratic water drag on the projected body area in addition to
		# each wheel's spray loss. Implicit integration keeps plunges stable.
		var q:=500.*minf(1.,in_water)*sd/mass
		momentum.x/=1.+q*float(car.spec.body.W)*.94*absf(momentum.x)
		momentum.y/=1.+q*float(car.spec.body.L)*1.12*absf(momentum.y)
		yaw_force-=turn*absf(turn)*minf(5.2,in_water*5.)
	# Sliding on the floor unloads the driven wheels. Static friction is an
	# impulse bound, not a velocity override or a terrain/elapsed-time flag.
	momentum=momentum.move_toward(Vector2.ZERO,floor_load*d.floor_drag*sd)
	# A spin can put the existing world velocity behind the car. Reverse
	# gear limits torque above its road speed, not inertial motion.
	s.v_long=momentum.x
	s.v_lat=momentum.y
	if electric and (not car.service or car.consuming):
		if car.engine_running:Thermal.step_electric(car.electric,mass,t.drive,minf(t.regen,brake_return),car.front_force.x,car.rear_force.x,long,s.v_long,sd)
	# Public axle fields have a wire limit of 3200 millislip. Raw contact
	# states retain the complete signal, including low-speed wheelspin.
	car.kap_f=clampf((wheels[0].kappa+wheels[1].kappa)*.5,-3.2,3.2)
	car.kap_r=clampf((wheels[2].kappa+wheels[3].kappa)*.5,-3.2,3.2)
	car.af_rel=(wheels[0].alpha+wheels[1].alpha)*.5
	car.ar_rel=(wheels[2].alpha+wheels[3].alpha)*.5
	car.slip_rear=car.ar_rel
	var moment:float=yaw_force*mass/d.yaw_inertia
	var scrub:float=t.yawDamp*minf(1.,limit_yaw/G)+minf(2.,floor_load*.2)
	s.omega=(turn+moment*sd)/(1.+scrub*sd)
	car.load_transfer_accel=lerpf(car.load_transfer_accel,fx,1.-exp(-sd*16.))
	car.a_long=accel
	car.last_lat_accel=fy/G
	car.drifting=clampf(maxf((absf(car.ar_rel)-.11)/.28,(absf(car.kap_r)-.12)/.51),0.,1.)
