extends RefCounted
## A single sprung mass. Forces here are divided by total mass (m/s²).
## Positive tilt = nose down, positive lean = right side down. Body motion
## has no second path to tyre loads through the visual suspension.
const G:=9.81
const Sweep=preload("res://scripts/driving/physics/sweep.gd")
const Circuit=preload("res://scripts/driving/physics/circuit_surface.gd")
const Wheel=preload("res://scripts/roam/contact.gd")

static func sense(c:NativeVehicle,d:NativeVehicle.Dynamics,dt:float)->void:
	var v:Dictionary=c.setup.values
	var f:=Vector2(c.forward.x,c.forward.z)
	var r:=Vector2(-f.y,f.x)
	var centre:=Vector2(c.pos.x,c.pos.z)
	var support:float=c.powertrain.effects.get("damperSupport",1.)*c.thermal.damperFactor
	d.clearance=c.clearance if d.free_drive else .0005*(v.rideF+v.rideR)
	d.ground=c.track.height(centre) if d.free_drive else c.surface.y
	var ax:=0.
	var az:=0.
	if d.free_drive:
		c.immersion=0.
		c.displacement_kg=0.
		c._roughness=0.
	for w:Wheel in d.wheels:
		# Terrain and rut footprint in free drive belongs to Wheel.locate.
		# A ribbon supplies only height/width. Sample its shoulders per tyre.
		if not d.free_drive:
			var p:=centre+f*w.z+r*w.x
			w.patch.at=p
			w.footprint_y=c.track.project_height(p.x,p.y,c.surface.index)
			w.patch.height=w.footprint_y
			var across:float=c.surface.lateral
			if "rx" in c.track:
				var j:int=c.surface.index
				across+=(p-centre).dot(Vector2(c.track.rx[j],c.track.rz[j]))
			var station:float=c.surface.s
			if c.track is NativeTrack and absf(across)>c.track.half_width-w.width:
				var j:int=c.surface.index
				station=fposmod(station+(p-centre).dot(Vector2(c.track.tx[j],c.track.tz[j])),c.track.length)
			Circuit.sample(w.patch,c.track,c.surface.index,station,across,w.width,c.phys.offroad)
			w.pressure=c.wheel_tyre_pressure[w.index]
		elif d.solids:
			w.footprint_y=Sweep.kerb(c.track,w.patch.at,w.footprint_y,w.radius)
		ax-=signf(w.x)*w.footprint_y/(4.*absf(w.x))
		az-=w.footprint_y*signf(w.z)*.5/d.shell.wheelbase
		var point:=Vector3(w.patch.at.x,w.footprint_y,w.patch.at.y)
		d.support_velocity[w.index]=c.track.support_velocity(point) if d.moving else Vector3.ZERO
	var plane:Vector3=(Vector3.UP+c.right*ax+c.forward*az).normalized()
	var down:float=c.phys.down*c.forward_speed*c.forward_speed*(1.+(c.wing_angle-10.)*.035)
	var balance:float=v.get("aeroBalance",45.)*.01
	var vertical:float=-G*(1.+down)
	var pitch:float=G*down*(c.lf*balance-c.lr*(1.-balance))
	var roll:=0.
	var ca:=cos(d.lean)
	var sa:=sin(d.lean)
	var sp:=sin(d.tilt)
	var dz:float=d.shell.cg*(1.-ca*cos(d.tilt))
	var base:float=d.height+dz
	for w:Wheel in d.wheels:
		if not d.free_drive:w.patch.normal=plane
		# Use the actual spring lever about the CG, not distances from the
		# centre of the model. The two origins differ on every class.
		var droop:float=base-w.arm*sp-w.x*sa-w.footprint_y
		var previous:=w.deflection
		w.deflection=clampf(-droop,-.078,.135)
		var rate:=clampf((w.deflection-previous)/dt,-4.,4.)
		d.stroke_rate[w.index]=rate
		w.damping=lerpf(w.damping,rate,1.-exp(-dt*47.))
		if d.free_drive and w.patch.water>.003:
			var draft:=maxf(0.,w.patch.water+w.patch.height-w.footprint_y-droop-d.clearance)
			var displaced:float=250.*c.spec.body.L*c.spec.body.W*minf(1.05,draft)*(.168 if c.powertrain.electric else .145)
			var lift:float=G*displaced/d.mass
			c.immersion+=draft*.25
			c.displacement_kg+=displaced
			vertical+=lift
			pitch-=lift*w.arm
			roll-=lift*w.x
	var normal_sum:=0.
	var road_normal:=Vector3.ZERO
	for w:Wheel in d.wheels:
		var spring:float=v.springF if w.front else v.springR
		var bump:float=v.bumpF if w.front else v.bumpR
		var rebound:float=v.reboundF if w.front else v.reboundR
		var arb:float=v.arbF if w.front else v.arbR
		var condition:=support
		if c.service:condition*=c.service.front_support if w.front else c.service.rear_support
		var damp:float=(bump if w.damping>0. else rebound)*condition
		# Spring N/mm, damping kN s/m, arb N/mm. Static sag is implicit
		# in the preload (w.rest). At full droop there is no tensile force.
		var other:Wheel=d.wheels[w.index^1]
		var bar:=.5*arb*(w.deflection-other.deflection)
		var stop:=maxf(0.,w.deflection-.067)
		var strut:float=w.rest+(spring*w.deflection+bar+damp*w.damping+1250.*stop*stop)*1000./d.mass
		var lift:=clampf(strut,0.,w.rest*6.)*smoothstep(-.078,-.060,w.deflection)*smoothstep(.42,.75,ca)
		w.weight=lift
		w.normal=lift*maxf(0.,w.patch.normal.y)
		road_normal+=w.patch.normal*lift
		vertical+=lift
		pitch-=lift*w.arm
		roll-=lift*w.x
		normal_sum+=lift
		if d.free_drive:c._roughness+=absf(lift-w.rest)*.034
	# Roll couples enter the angular equation ONCE. Do not shift the spring
	# reactions by a second, algebraic axle-load estimate.
	if normal_sum>0.:
		pitch-=c.load_transfer_accel*d.shell.cg
		roll-=c.last_lat_accel*G*d.shell.cg
		road_normal=road_normal.normalized()
	else:road_normal=plane
	d.slope=Vector2(road_normal.dot(c.forward),road_normal.dot(c.right))*G
	d.tyre_support=normal_sum
	d.floor_load=0.
	d.floor_drag=.48
	var plate:=centre
	# Wheel and tray points share the same CG-relative pitch origin.
	var bed:float=d.ground-d.shell.offset*sp
	var arm:float=-d.shell.offset
	if d.free_drive:
		for s:float in [-.73,.73]:
			var sample:=centre+f*s
			var candidate:float=c.track.height(sample)+(s-d.shell.offset)*sp
			if candidate>bed:
				plate=sample
				bed=candidate
				arm=s-d.shell.offset
		# A broad support must not alternate the entire reaction between
		# the two tips of the tray at every tiny reversal of pitch.
		if bed>base+d.clearance:
			var weighted:=0.
			var weight:=0.
			for s:float in [-.73,0.,.73]:
				var y:float=c.track.height(centre+f*s)+(s-d.shell.offset)*sp
				var contact:=smoothstep(bed-.025,bed,y)
				weighted+=s*contact
				weight+=contact
			arm=weighted/maxf(weight,.0001)-d.shell.offset
		c.plate_point=plate
		vertical-=d.vertical*minf(6.,c.immersion*14.)
	var grade_rate:float=-(az*c.forward_speed+ax*c.lateral_speed)
	# Retain the hull through impact and rebound, even if the car has
	# already rotated back onto its wheels. A steady downhill run has
	# vertical velocity but no closing speed relative to the grade.
	if d.free_drive:
		d.landing_time=maxf(0.,d.landing_time-dt)
		if ((d.airborne or normal_sum<.1) and grade_rate-d.vertical>2.) or d.height<d.ground-.32:
			d.landing_time=.35
	var intrusion:float=bed-base-d.clearance
	if intrusion>0. and ca>.7:
		var closing:float=grade_rate+arm*d.pitch_rate-d.vertical
		if intrusion>.14:
			d.height+=intrusion-.14
			d.vertical+=maxf(0.,closing)
			closing=minf(0.,closing)
		# Clearance is already the distance to the tray. Resolve support
		# from first contact, without a second 12 mm of free travel.
		var lift:=maxf(0.,minf(intrusion,.14)*63.+closing*smoothstep(0.,.034,intrusion)*13.)
		vertical+=lift
		pitch-=lift*arm
		d.floor_load=lift
		if d.free_drive:
			c.track.base_material(plate,c._undertray)
			var lube:float=c._undertray.clay*c._undertray.wet
			d.floor_drag=.48-.32*lube+.20*lube*smoothstep(0.,3.2,c.speed)
	if d.free_drive:
		c.intrusion_force=d.floor_load
		c.plate_drag=d.floor_drag
		c.belly=lerpf(c.belly,minf(.94,d.floor_load/G),1.-exp(-dt*17.))
	d.vertical=clampf(d.vertical+vertical*dt,-65.,42.)
	d.pitch_rate+=pitch*dt*d.mass/d.pitch_inertia
	d.roll_rate+=roll*dt*d.mass/d.roll_inertia
	d.height+=d.vertical*dt
	d.tilt=clampf(d.tilt+d.pitch_rate*dt,-1.25,1.25)
	d.lean=wrapf(d.lean+d.roll_rate*dt,-PI,PI)
	if d.free_drive:
		if absf(d.tilt)>=1.25 and d.tilt*d.pitch_rate>0.:d.pitch_rate=0.
		if d.shell.tipped(d.tilt,d.lean):d.landing_time=.35
		if d.landing_time>0.:terrain_support(c,d,dt)
	elif absf(d.lean)>.25:side_and_roof(c,d,dt)
	d.airborne=normal_sum<.1 and d.floor_load<.1
	d.low=d.clearance
	d.high=d.shell.roof
	if absf(d.lean)>.25:
		var high:float=d.shell.roof-d.shell.cg
		var low:float=d.clearance-d.shell.cg
		var reach:float=d.shell.width*absf(sa)
		d.low=d.shell.cg+minf(low*ca,high*ca)-reach
		d.high=d.shell.cg+maxf(low*ca,high*ca)+reach
	if d.free_drive:
		c.ride_y=d.height
		c.ride_velocity=d.vertical
		c.pitch_rate=d.pitch_rate
		c.roll_rate=d.roll_rate
		c.airborne=d.airborne

static func terrain_support(c:NativeVehicle,d:NativeVehicle.Dynamics,dt:float)->void:
	var shell=d.shell
	var pose:Transform3D=shell.body_pose(Vector3(c.pos.x,d.height,c.pos.z),c.yaw,d.tilt,d.lean)
	var depth:float=shell.terrain_depth(c.track,pose,true)
	if depth<0.:return
	# Split position correction from impact response. Even an already
	# buried pose is recovered without converting its depth into velocity.
	d.height+=depth
	var ip:float=d.mass/d.pitch_inertia
	var ir:float=d.mass/d.roll_inertia
	var total:=0.
	# The same normal impulse acts on heave, pitch and roll. Bound the
	# accumulated impulse at each point, so a later roof contact can
	# redistribute the load without bouncing off the first corner.
	for iteration in 5:
		for i in shell.reactions.size():
			var contact:Vector4=shell.reactions[i]
			if depth-contact.x>.006:continue
			var a:=contact.y
			var b:=contact.z
			var closing:float=-(d.vertical+d.pitch_rate*a+d.roll_rate*b)
			var j:=maxf(-contact.w,closing/(1.+a*a*ip+b*b*ir))
			if is_zero_approx(j):continue
			contact.w+=j
			shell.reactions[i]=contact
			d.vertical+=j
			d.pitch_rate+=j*a*ip
			d.roll_rate+=j*b*ir
			total+=j
	d.pitch_rate=move_toward(d.pitch_rate,0.,.023*total)
	d.roll_rate=move_toward(d.roll_rate,0.,.023*total)
	d.floor_load+=total/dt
	d.floor_drag=.34
	if total>0.:d.airborne=false

static func side_and_roof(c:NativeVehicle,d:NativeVehicle.Dynamics,dt:float)->void:
	# Solve the lowest corner of the rotated sill / shoulder / roof. The
	# normal impulse also acts on roll. A centred roof can rest inverted.
	var shell=d.shell
	var sn:=sin(d.lean)
	var cs:=cos(d.lean)
	var s:=signf(sn)
	var min_y:=INF
	var arm:=0.
	for pt in [Vector2(shell.width,d.clearance),Vector2(shell.width,.48*shell.roof),Vector2(shell.top,shell.roof)]:
		var h:float=pt.y-shell.cg
		var y:float=d.height+shell.cg+h*cs-pt.x*absf(sn)
		if y<min_y:
			min_y=y
			arm=pt.x*s*cs+h*sn
	if min_y>d.ground:return
	d.height+=d.ground-min_y
	if absf(sn)<.008 and cs<0. and absf(d.roll_rate)<.14:
		arm=0.
		d.roll_rate=0.
	var j:=maxf(0.,(arm*d.roll_rate-d.vertical)/(1.+d.mass*arm*arm/d.roll_inertia))
	d.vertical+=j
	d.roll_rate-=j*arm*d.mass/d.roll_inertia
	d.floor_load+=j/dt
	d.floor_drag=.34
	# Dissipate rolling at the contact, without a target upright pose.
	d.roll_rate=move_toward(d.roll_rate,0.,.023*j)
