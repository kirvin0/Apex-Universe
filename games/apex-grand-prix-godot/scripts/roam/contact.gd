extends RefCounted
## State of one actual wheel. Positives along car nose, right, and up.
const Ground = preload("res://scripts/roam/ground.gd")
# Baked from each GLB by tools/godot-assets/blackstone/footprints.py.
static var axles:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_axles.json"))
var patch := Ground.Patch.new()
var index: int
var front: bool
var arm: float
var x: float
var z: float
var width: float
var radius: float
var rest: float
var weight: float
var normal := 0.0 # normal force per unit vehicle mass in m/s²
var load_n := 0.0
var temperature := 65.
var pressure := 28.
var rubber := 1.
var mu := Vector2.ZERO
var resistance := 0.
var bearing := 0.
var contact_length := 0.
var support := 0.
var previous := Vector2.ZERO
var direction := Vector2.UP
var initialized := false
var previous_axis := Vector2.UP
var ends:=[Ground.Patch.new(),Ground.Patch.new(),Ground.Patch.new(),Ground.Patch.new()]
var contact_share:=1.
var edge_blend:=false
var shear_vector:=Vector2.ZERO
var elastic:=.0
var per_wheel_drag:=.0
var spinning := false
var rolling_speed := 0. # signed tread speed at effective rolling radius
var hub_speed := 0.
var sideways := 0.
var slip_speed := 0.
var kappa := 0.
var alpha := 0.
var fx := 0. # longitudinal, transverse contact force / total mass
var fy := 0.
var tyre_work := 0.
var ejected_m3:=0. # Observed share of the existing bank, never redeposited.
var deflection := 0.
var rut_loss := 0.
var sunk := 0.
var trench := 0.
var wedge := 0.
var shear := 0.
var water_film := 0.
var loose_film := 0.
var trail_kind := 0
var slip_m := 0.
var damping := 0.
var footprint_y:=0.
var reach:=0.
var terrain_tread:=false

# KT06 has a recessed sump guard and taller tyres. Keep the suspension
# adjusters relative to the stock ride height, including asymmetric rake.
static func tray_height(id:String,values:Dictionary)->float:
	return (values.rideF+values.rideR)*.0005+(.074 if id=="kerbside" else 0.)

func _init(i: int, vehicle) -> void:
	index=i
	terrain_tread=vehicle.spec.id=="kerbside"
	front=i<2
	var body: Dictionary=vehicle.spec.body
	var pair:Dictionary=axles.get(vehicle.spec.id,{})
	var dimensions:Dictionary=pair.get("front" if front else "rear",{})
	width=body.get("tyreWidth",dimensions.get("width",.258))
	radius=body.wheelR
	x=float(dimensions.get("track",body.track))*(-.5 if i%2==0 else .5)
	z=float(vehicle.phys.wb)*(.5 if front else -.5)
	arm=vehicle.lf if front else -vehicle.lr
	rest=9.81*.5*(vehicle.lr if front else vehicle.lf)/vehicle.phys.wb
	weight=rest

# Inner and outer fronts roll on different radii in a tight bend. Blend
# towards parallel steering at speed as lateral slip takes over. The same
# geometry orients the footprint samples and the force basis.
static func ackermann(speed:float)->float:
	return 1.-smoothstep(4.,15.,speed)

func locate(car, dt:float) -> void:
	var point:Vector3=car.pos+car.forward*z+car.right*x
	previous=patch.at
	car.track.sample(Vector2(point.x,point.z),patch)
	previous_axis=direction
	var speed:float=car.speed
	direction=Vector2(car.forward.x,car.forward.z)
	if front or car.rear_steer!=0.:
		var angle:float=car.steer if front else car.rear_steer
		var sine:=sin(angle)
		var cosine:float=cos(angle)*(1.-x*ackermann(speed)*(tan(car.steer)-tan(car.rear_steer))/car.phys.wb)
		direction=(direction*cosine+Vector2(car.right.x,car.right.z)*sine).normalized()
	if not initialized:previous_axis=direction
	_footprint(car.track)
	var span:=envelope(car.track.ruts,patch.at,patch.dh)
	footprint_y=patch.height+span.x-minf(elastic,maxf(0.,patch.height-patch.foundation))
	reach=span.y
	if not initialized:
		previous=patch.at
		initialized=true
	pressure=car.wheel_tyre_pressure[index]
	temperature=car.wheel_tyre_temp[index]
	var touch:=smoothstep(.0,.018,patch.water)
	var film:=maxf(touch,patch.wet*.65)
	# Free water leaves the tread with both time and rolling distance.
	water_film=lerpf(water_film,film,1.-exp(-dt*(9. if film>water_film else .18+.039*speed)))
	if patch.depth>.005:
		trail_kind=patch.ground
		loose_film=minf(1.,loose_film+dt*(absf(slip_speed)+speed)*(.12+patch.clay*.3))
	loose_film=maxf(0.,loose_film-dt*(.018+speed*.009+touch*1.9))

# Tensor-product quadrature on the loaded tread. The centre remains
# authoritative for elevation; grip, wetted fraction and wash integrate
# the whole patch. A wheel straddling a bank is not a submerged wheel.
func _footprint(world)->void:
	var across:=Vector2(direction.y,-direction.x)*width*.326
	var reach_axis:=direction*clampf(contact_length*.30,.024,.126)
	var cover:=.0
	var water:=.0
	var shoulder:=.0
	var yield_fraction:=.0
	var grip_mean:=Vector2.ZERO
	var rolling_mean:=.0
	var soft:Ground.Patch
	var thickness:=0.
	var wet_mean:=0.
	edge_blend=false
	for j in 4:
		var s:Ground.Patch=ends[j]
		var side:=1. if j&1 else -1.
		s.at=patch.at+across*side+reach_axis*(1. if j>1 else -1.)
		world.base_material(s.at,s)
		if s.water>0. or patch.water>0. or patch.pore_water>.01:
			world.ruts.read(s)
			if world.water_field:world.water_field.sample(s)
		cover+=smoothstep(.0005,.007,s.water)
		water+=s.water
		shoulder+=side*s.water
		rolling_mean+=s.rolling
		grip_mean+=s.grip
		wet_mean+=s.wet
		yield_fraction+=s.yielding
		thickness+=s.depth
		if s.depth>.001:soft=s
		if absf(s.yielding-patch.yielding)>.05 or s.ground!=patch.ground:edge_blend=true
	patch.coverage=.2*(cover+smoothstep(.0005,.007,patch.water))
	patch.lateral_wet=shoulder/maxf(.001,water)
	if patch.coverage<.999:patch.water=(water+patch.water)*.2
	patch.wet=(wet_mean+patch.wet)*.2
	patch.kind=Ground.WATER if patch.water>.012 else patch.ground
	contact_share=.2*(yield_fraction+patch.yielding)
	if not edge_blend:return
	patch.grip=(grip_mean+patch.grip)*.2
	patch.rolling=(rolling_mean+patch.rolling)*.2
	if patch.depth<.001 and soft:
		patch.kc=soft.kc
		patch.kphi=soft.kphi
		patch.janosi=soft.janosi
		patch.exponent=soft.exponent
		patch.cohesion=soft.cohesion
		patch.friction=soft.friction
		patch.clay=soft.clay*contact_share
		patch.sand=soft.sand*contact_share
		patch.slump=soft.slump
	patch.yielding=contact_share
	patch.depth=minf(maxf(patch.depth,.25*thickness),(thickness+patch.depth)*.2)

func envelope(ruts,centre:Vector2,depth:float)->Vector2:
	# A rolling circle can touch the lip before it reaches the centre of a
	# rut. Probe the longitudinal section of the *same* deformation field.
	# Heights here are relative to the local tangent, so a smooth ascent
	# cannot be mistaken for a notch. Allow a small deflection at the lip.
	var edge:=.0
	if depth<-.016:
		var arm:=radius*.305
		var elevated:=.0
		for i in 3:
			var r:=float(i+1)*arm
			var offset:=direction*r
			var rim:float=maxf(ruts.delta(centre+offset),ruts.delta(centre-offset))
			var rise:=radius-sqrt(radius*radius-r*r)
			var excess:=rim-depth-rise-.025*radius
			if excess>elevated:
				edge=r
				elevated=excess
		return Vector2(elevated,edge)
	return Vector2.ZERO

func diagnostics() -> Dictionary:
	return {"material":Ground.NAME[patch.kind],"bed":Ground.NAME[patch.ground],"point":patch.at,
		"height":patch.height,"support_height":footprint_y,"shoulder_m":reach,"normal":patch.normal,"moisture":patch.wet,"density":patch.density,
		"layer":patch.depth,"compaction":patch.packed,"churn":patch.churn,"rut":patch.rut,
		"sinkage":sunk,"water":patch.water,"mu_long":mu.x,"mu_lat":mu.y,"load_N":load_n,
		"pressure_psi":pressure,"kappa":kappa,"slip_mps":slip_speed,"slip_rad":alpha,"rpm":60.*rolling_speed/(TAU*radius),
		"rolling":resistance,"sand_berm":wedge,"shear_m":shear,"bearing_kPa":bearing,
		"ground_delta":patch.dh,"displaced":patch.displacement,"deflection":deflection}

# The hard-road case reduces to combined-slip tyre friction. On ground that
# yields, the pressure and shear equations below further limit the patch.
func capacity(mass: float, base_grip: float, flotation: float, speed: float, dt: float) -> void:
	load_n=normal*mass
	var aquaplane := smoothstep(.001,.036,patch.water)*smoothstep(10.,31.,speed)*.51
	var coating := (1.-.092*water_film-.044*loose_film)*(1.-aquaplane)
	mu=patch.grip*(base_grip*rubber*coating)
	resistance=patch.rolling
	# The pressurised footprint covers the central part of the tread.
	# Rounded shoulders and grooves leave roughly 84% effective width.
	# A 64 mm floor used to make 27 and 36 psi effectively identical.
	contact_length=clampf(load_n/(maxf(12.,pressure)*6894.76*width*.84),.038,.198)
	sunk=0.
	bearing=load_n*.001/(width*contact_length)
	if patch.depth>.0001 and normal>.01:
		_yielding_ground(flotation,speed,dt)
	else:
		trench=0.
		wedge=0.
		shear=0.
		shear_vector=Vector2.ZERO
		elastic=.0
	# Hydrodynamic drag scales with submerged frontal area times v².
	per_wheel_drag=0.
	if patch.water>0.:
		var ratio:=clampf(patch.water/radius,0.,1.5)
		per_wheel_drag=minf(1.7,500.*width*patch.water*(.36+.44*ratio)*pow(maxf(.0,speed-patch.flow.dot(direction)*signf(hub_speed)),2.)/maxf(200.,load_n))
		resistance+=per_wheel_drag

func _yielding_ground(flotation: float, speed: float, dt: float) -> void:
	var talus:=patch.sand*smoothstep(.04,.31,1.-patch.normal.y)*(1.-patch.saturated)
	var broken:=smoothstep(.0,.038,patch.rut)*patch.crust
	patch.slump=clampf(patch.slump+.26*talus+.28*broken,.01,1.)
	patch.kphi*=1.-.21*talus-.24*broken
	patch.janosi*=1.+.13*talus+.15*broken
	var stiffness := (patch.kc/width+patch.kphi)*(1.+patch.packed*1.35-patch.churn*.42)
	stiffness/=maxf(.045,patch.yielding)
	stiffness*=clampf(1.+(.5-patch.wet)*.47,.56,1.3)*(.83+.31*flotation)
	var contact0:=contact_length
	# Flexible shoulders lengthen the patch on a yielding bed. A dense
	# substrate, high pressure or a tyre unloaded in the air cannot float.
	var shoulder:=0.
	if terrain_tread:
		shoulder=patch.yielding*smoothstep(.012,.097,patch.depth)*(1.-.55*patch.packed)
		shoulder*=lerpf(1.12,.64,smoothstep(19.,37.,pressure))
		contact0+=minf(.072,contact0*.52)*shoulder
	var dynamic := 1./(1.+.037*speed+.0014*speed*speed)
	var residual:=maxf(0.,patch.depth-patch.rut)
	# Pressure and contact area depend on each other. A short damped iteration
	# uses the loaded footprint plus the arc pressing against the material.
	var sink:=minf(residual,.046)
	for iteration in 4:
		contact_length=contact0+(1.06+.35*shoulder)*sqrt(maxf(0.,sink*(2.*radius-sink)))
		bearing=load_n*.001/(width*contact_length)
		var equilibrium:=minf(residual,pow(bearing*dynamic/stiffness,1./patch.exponent))
		sink=lerpf(sink,equilibrium,.66)
	var slip_total:=sqrt(slip_speed*slip_speed+sideways*sideways)
	var disturbance:=clampf(slip_total*.20,0.,1.)
	# Soil under a rolling tyre is continually renewed. At standstill the
	# deformation approaches equilibrium progressively, without any stop rule.
	var swept:=previous.distance_to(patch.at)
	var response:=1.-exp(-dt*(4.1+8.*disturbance)-swept/maxf(.1,contact_length))
	trench=lerpf(trench,sink,response)
	trench=minf(trench,residual)
	var digging:=minf(residual,slip_total*dt*(.008+.017*patch.clay+.009*patch.sand)*dynamic)
	sunk=minf(patch.depth,maxf(patch.rut,trench+patch.rut*.32)+digging)
	# Only the recoverable fraction acts below the current surface.
	# rut is already in patch.height, never subtract it again.
	elastic=minf(.007,.065*maxf(0.,trench-patch.rut))
	var soft := patch.yielding*smoothstep(.001,.029,patch.depth)
	var disturbed:=1.-.36*patch.churn+.18*patch.packed
	var limit:=(patch.cohesion/maxf(bearing,.1)+patch.friction)*disturbed*(.87+.28*flotation)
	if terrain_tread:
		# Open transverse blocks carry soil against the rear face of the lug.
		# The lateral edges are shorter. Churned slurry and flooding reduce
		# purchase; contact work and the friction ellipse are still solved once.
		var engagement:=shoulder*smoothstep(.002,.026,trench+patch.rut)
		var release:=1.-.44*patch.churn-.24*smoothstep(.025,.20,patch.water)
		var bite:=engagement*release*(.062+.131*patch.clay+.041*patch.sand)
		limit+=bite
		mu+=Vector2(bite,.52*bite)*rubber*coating_factor()
	# Reach the harder foundation when the soft layer has been squeezed out.
	limit+=.14*smoothstep(.72,1.,patch.rut/patch.depth)*(1.-patch.clay)
	mu.x=lerpf(mu.x,minf(mu.x,limit*rubber*coating_factor()),soft)
	mu.y=lerpf(mu.y,minf(mu.y,limit*rubber*(.89-.16*patch.clay)),soft)
	# Work spent crushing fresh material plus passive earth pressure against
	# the tyre face. Sand piles against a steered wheel, clay shears viscously.
	var fresh:=1.-.78*clampf(patch.rut/maxf(.008,trench),0.,1.)
	var bulldoze:=fresh*trench/(contact_length*(1.+patch.exponent))
	var wall:=patch.density*9.81*width*sunk*sunk/maxf(180.,load_n)
	var attack:=minf(1.,absf(sideways)/maxf(1.,speed))
	wedge=lerpf(wedge,patch.sand*trench*(.63+attack+disturbance*.62)*smoothstep(.0,.65,speed+slip_total),1.-exp(-dt*5.4))
	resistance+=bulldoze*(.41+.36*patch.clay+.18*patch.sand)+wall*(.73+attack)*(.48+.52*fresh)
	resistance+=wedge*(.44+attack*1.9)/radius+patch.clay*(.16+.63*smoothstep(0.,2.8,speed)+.038*speed)*sunk
	resistance*=1.-.31*patch.packed

func coating_factor() -> float:
	return 1.-minf(.30,water_film*.13+patch.clay*.10)
