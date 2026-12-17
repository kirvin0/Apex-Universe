extends Node3D
## Wheel-local contact sources. The tyre model owns the forces, slip and heat.
## Only births reach the CPU. The four bounded batches evolve in world space.

const Road = preload("res://scripts/presentation/rendered_road.gd")
const Park = preload("res://scripts/presentation/track_visual_polish.gd")
const CLOUD = preload("res://scripts/presentation/tyre_plume.gdshader")
const LIGHT = preload("res://scripts/presentation/tyre_plume_light.gdshader")
const CHIPS = preload("res://scripts/presentation/tyre_fragments.gdshader")
const TAGS := ["fl", "fr", "rl", "rr"]
enum Ground { TARMAC, KERB, TURF, GRAVEL, DIRT, CONCRETE }
# Colours in display space, converted for renderers with linear shading.
const HAZE := [Color("c9d2dd"), Color("c9d2dd"), Color("b5a47f"), Color("d5bd98"), Color("ce9b66"), Color("afa9a4")]
const STONES := [Color("484848"), Color("4a4741"), Color("758346"), Color("938371"), Color("836344"), Color("726d65")]
# A normal eight-car grid spans 105 m. Keep cars we are following at
# full density, then thin distant wakes smoothly towards the horizon.
const RANGE := [60., 80., 108., 136.]
const RIVAL_SLOTS := 7
const HORIZON := Vector2(1.22, .7)
const DENSITY := [.42, .65, .86, 1.]
const CAP := [72, 112, 160, 208]
const REACTION := [1., .86, .7, .52]
static var turbulence: ImageTexture3D

class Batch extends MultiMeshInstance3D:
	var cursor := 0
	var last_expiry := 0.
	var requested_rate := 0.
	var allowance := 1.

	func _init(title: String, finish: ShaderMaterial, capacity: int, shape: Mesh) -> void:
		name = title
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.use_colors = true
		multimesh.mesh = shape
		material_override = finish
		multimesh.instance_count = capacity
		clear()

	func clear() -> void:
		hide()
		multimesh.visible_instance_count = 0
		last_expiry = 0.
		requested_rate = 0.
		allowance = 1.
		cursor = 0

	# Use the last frame's aggregate demand, not the order of the grid.
	# Constrain births before the ring overwrites still-opaque particles.
	func budget(dt: float, horizon: float) -> void:
		var limit := float(multimesh.instance_count) / horizon
		var share := limit / maxf(limit,requested_rate)
		allowance = minf(share, allowance+dt*1.6)
		requested_rate = 0.

	func rate(requested: float, vehicle_share: float) -> float:
		requested_rate += requested
		return requested*minf(allowance,vehicle_share)

	func emit(at: Vector3, velocity: Vector3, birth: float, life: float, width: float, tint: Color, extra: float) -> void:
		# Use the full precision transform diagonal even on Compatibility.
		# Each view reconstructs its own volume or fragment from the same stamp.
		var stamp := Basis.from_scale(Vector3(birth, life, width))
		multimesh.set_instance_transform(cursor, Transform3D(stamp, at))
		multimesh.set_instance_color(cursor, tint)
		multimesh.set_instance_custom_data(cursor, Color(velocity.x,velocity.y,velocity.z,extra))
		cursor = (cursor+1) % multimesh.instance_count
		if multimesh.visible_instance_count < multimesh.instance_count:
			multimesh.visible_instance_count += 1
		last_expiry = maxf(last_expiry, birth+life)
		if not visible: show()


class Patch:
	var previous := Vector3.ZERO
	var ground := -1
	var vapor := 0.
	var fragments := 0.
	var pickup := 0.
	var soil := Ground.DIRT
	var intensity := 0.


class Source:
	var patches: Array[Patch] = [Patch.new(), Patch.new(), Patch.new(), Patch.new()]
	var impact := 0.
	# An isolated rival must get the same cap as the driver, even if the
	# rest of the pack is idle. Both rates use the same per-car horizon.
	var demand := Vector2.ZERO
	var share := Vector2.ONE

	func budget(dt: float, capacity: float) -> void:
		var limit := Vector2.ONE*capacity/HORIZON
		share = (limit / demand.max(limit)).min(share + Vector2.ONE*(dt*1.6))
		demand = Vector2.ZERO


var track: NativeTrack
var sources: Dictionary = {}
var clouds := ShaderMaterial.new()
var debris := ShaderMaterial.new()
var batches: Array[Batch] = []
var rng := RandomNumberGenerator.new()
var clock := 1.
var tier := -1
var density := 1.
var reach := 60.
var linear := false


# Circumscribed octagon covers the silhouette of a unit sphere. The fragment
# shader integrates the actual ray chord rather than texturing this hull.
static func _cloud_hull() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var triangles := PackedInt32Array()
	for i in 8:
		var theta := (i+.5)*TAU/8.
		vertices.append(Vector3(cos(theta),sin(theta),0.) / cos(PI/8.))
		if i>=2: triangles.append_array(PackedInt32Array([0,i-1,i]))
	var surfaces := []
	surfaces.resize(Mesh.ARRAY_MAX)
	surfaces[Mesh.ARRAY_VERTEX] = vertices
	surfaces[Mesh.ARRAY_INDEX] = triangles
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surfaces)
	return hull


# A closed, faceted chip. The same eight triangles fold into a blade or
# project the hot trail through UVs, keeping a single draw for all fragments.
static func _chip_hull() -> ArrayMesh:
	var surfaces := []
	surfaces.resize(Mesh.ARRAY_MAX)
	surfaces[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-.54,-.22,.04),Vector3(-.31,.45,-.08),Vector3(.51,.28,0.),
		Vector3(.36,-.46,.06),Vector3(.1,-.03,.39),Vector3(-.06,.14,-.34)])
	surfaces[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(.5,.5),Vector2(.5,.5)])
	surfaces[Mesh.ARRAY_INDEX] = PackedInt32Array([
		0,1,4,1,2,4,2,3,4,3,0,4,1,0,5,2,1,5,3,2,5,0,3,5])
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surfaces)
	return hull


func _init(venue: NativeTrack, sun: DirectionalLight3D = null) -> void:
	name = "WheelSpray"
	track = venue
	linear = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	if not turbulence and DisplayServer.get_name() != "headless":
		var noise := FastNoiseLite.new()
		noise.seed = 7543
		# One tile for all venues and all cars. Created during grid loading.
		const SIDE := 64
		noise.frequency = 5.1/SIDE
		noise.fractal_octaves = 4
		var volume := noise.get_seamless_image_3d(SIDE,SIDE,SIDE,false,false,.2)
		turbulence = ImageTexture3D.new()
		turbulence.create(Image.FORMAT_L8,SIDE,SIDE,SIDE,false,volume)
	debris.shader = CHIPS
	clouds.shader = CLOUD
	# Ground decals and the contact shadow belong below the wake.
	clouds.render_priority = 1
	debris.render_priority = 2
	clouds.set_shader_parameter("eddies", turbulence)
	if sun:
		debris.set_shader_parameter("sun_vector", sun.basis.z.normalized())
		clouds.set_shader_parameter("sun_vector", sun.basis.z.normalized())
		clouds.set_shader_parameter("sun_tint", sun.light_color)
	# Keep player slots separate so a crowded start cannot evict local plumes.
	# Every shader-displaced vertex stays inside the circuit plus its wake margin.
	var bounds := AABB()
	for i in track.n:
		bounds = bounds.expand(Vector3(track.px[i],track.py[i],track.pz[i]))
	bounds = bounds.grow(track.apron+40.)
	var cloud_hull := _cloud_hull()
	var chip_hull := _chip_hull()
	for title: String in ["PlayerMist","PlayerChips","RivalMist","RivalChips"]:
		var mist := title.ends_with("Mist")
		var batch := Batch.new(title, clouds if mist else debris, CAP.back(), cloud_hull if mist else chip_hull)
		batch.custom_aabb = bounds
		batches.append(batch)
		add_child(batch)
	configure("cinematic")
	reset_session()


func configure(quality: String) -> void:
	var next := clampi(["low","medium","high","cinematic"].find(quality), 0, 3)
	if next == tier: return
	tier = next
	clouds.shader = CLOUD if tier >= 2 else LIGHT
	# One reserve per participant on the standard grid. Larger custom grids
	# still share two fixed buffers and the same aggregate rate limiter.
	for i in batches.size():
		var batch := batches[i]
		batch.clear()
		batch.multimesh.instance_count = CAP[tier] * (RIVAL_SLOTS if i >= 2 else 1)
		batch.multimesh.visible_instance_count = 0
	density = DENSITY[tier]
	reach = RANGE[tier]


func reset_session() -> void:
	sources.clear()
	for batch in batches: batch.clear()
	rng.seed = 624178
	clock = 1.
	_set_clock()


func _set_clock() -> void:
	clouds.set_shader_parameter("sim_clock", clock)
	debris.set_shader_parameter("sim_clock", clock)


# Render both layouts during the existing tyre-mark warmup frame.
func prime(camera: Camera3D) -> void:
	var at := camera.global_transform * Vector3(0,0,-2.)
	for i in 2:
		batches[i].emit(at, Vector3.ZERO, clock-.02, .25, .16, Color.WHITE, .52)


func advance(delta: float, pressure := 0) -> void:
	if delta <= 0.: return
	var factor: float = REACTION[clampi(pressure,0,3)]
	density = DENSITY[tier] * factor
	reach = RANGE[tier] * sqrt(factor)
	var active := false
	var next := clock + delta
	for i in batches.size():
		var batch := batches[i]
		batch.budget(delta,HORIZON[i%2])
		if not batch.visible: continue
		if next >= batch.last_expiry: batch.clear()
		else: active = true
	# Keep time values small for long races. No material updates on clean laps.
	if not active and clock == 1.: return
	clock = next if active else 1.
	_set_clock()


func _ground(road: Dictionary) -> int:
	match road.surface_kind:
		&"asphalt": return Ground.TARMAC
		&"kerb": return Ground.KERB
	# The verges are dressed on top of the exported apron. A generic
	# off_track value would miss a single wheel and confuse paint with gravel.
	if absf(road.lateral) <= track.half_width: return Ground.TARMAC
	match track.id:
		"apex-park": return Ground.GRAVEL if Park.on_gravel(road.s, road.lateral) else Ground.TURF
		"port-aurora": return Ground.CONCRETE
		"sierra-alta":
			var lateral := absf(road.lateral)
			return Ground.TURF if lateral >= 7.8 and lateral < 12.3 and road.y < 80. else Ground.GRAVEL
		"drag-strip": return Ground.DIRT
	return Ground.TURF if track.theme == "park" else Ground.GRAVEL


# Slip is measured by the force solver per axle. Heat, normal load, support
# and material are sampled at each individual tyre, including split surfaces.
static func scrub(kappa: float, angle: float, speed: float, throttle: float) -> float:
	# On power, wheelspin builds before a full lock. Keep ABS braking
	# below the smoke threshold, and pick up loaded cornering scrub.
	var spin := smoothstep(.105,.29,kappa) if kappa > 0. else smoothstep(.14,.36,-kappa)
	var slide := smoothstep(.083,.267,absf(angle))
	var moving := smoothstep(1.3,9.,speed)
	# At launch the tyre can be turning while the hub is nearly stationary.
	var burnout := smoothstep(.23,.82,kappa)*throttle
	return maxf(maxf(spin,slide)*moving,burnout)


func sample_car(car: NativeVehicle, wheels: Dictionary, player: NativeVehicle, delta: float) -> void:
	if delta <= 0.: return
	var id := car.get_instance_id()
	var local := car == player
	var distance := 0. if local else car.pos.distance_to(player.pos)
	if (car.ghost and (not car.remote or car.remote_parked)) or wheels.get("placement_changed",false) or distance >= reach:
		sources.erase(id)
		return
	var dt := minf(delta,.10)
	var speed := car.speed
	var front := scrub(car.kap_f,car.af_rel,speed,car.throttle)
	var rear := scrub(car.kap_r,car.ar_rel,speed,car.throttle)
	var edge := absf(car.surface.lateral) > track.half_width-2.7
	var state: Source = sources.get(id)
	if not state:
		if maxf(front,rear) == 0. and car.wall_impact < .16:
			if not edge or speed < 1.6: return
			var index := int(car.surface.index)
			var sideways := absf(car.forward.x*track.rx[index]+car.forward.z*track.rz[index])
			var extent := .5*float(wheels.geometry.get("track",2.))+maxf(car.lf,car.lr)*sideways
			if absf(car.surface.lateral)+extent < track.half_width-.32: return
		state = Source.new()
		sources[id] = state
	state.budget(dt,CAP[tier])
	var base := 0 if local else 2
	var lod := 1.-smoothstep(reach*.55,reach,distance)
	if car.wall_impact > .16 and car.wall_impact > state.impact+.065 and edge:
		_scrape(car, batches[base+1],lod)
	state.impact = car.wall_impact
	var idle := state.impact < .05
	var radius := float(wheels.geometry.wheel_radius)
	for i in 4:
		var patch := state.patches[i]
		var slip:=car.patch_slip(i)
		var grip_loss:=scrub(slip.x,slip.y,speed,car.throttle)
		var load_ratio := car.wheel_load_ratio[i]*float(car.contact[i/2])
		if load_ratio < .12 or car.contact[i/2] < .16 or (grip_loss == 0. and (speed < 1.6 or (not edge and patch.pickup <= .01))):
			patch.ground = -1
			patch.intensity = 0.
			continue
		var corner: Dictionary = wheels.corners[TAGS[i]]
		var hub: Node3D = corner.pivot
		if not is_instance_valid(hub): continue
		var center := hub.global_position
		if edge and grip_loss == 0. and patch.pickup <= .01:
			var j := int(car.surface.index)
			var lateral := float(car.surface.lateral)+(center.x-car.pos.x)*track.rx[j]+(center.z-car.pos.z)*track.rz[j]
			if absf(lateral) < track.half_width-.32:
				patch.ground = -1
				patch.intensity = 0.
				continue
		var kind: int = Ground.TARMAC
		var height: float
		if edge:
			var road := Road.sample(track,center.x,center.z,car.surface.index)
			kind = _ground(road)
			height = road.y
		else:
			height = Road.height(track,center.x,center.z,car.surface.index,corner.road_cache)
		if center.y-radius > height+.055:
			patch.ground = -1
			patch.intensity = 0.
			continue
		var at := Vector3(center.x,height,center.z)
		var load_factor := minf(1.3,sqrt(load_ratio))
		var heat := smoothstep(45.,137.,car.wheel_tyre_temp[i])
		var smoke := grip_loss*(.78+.38*heat)
		var speed_mix := smoothstep(1.6,27.,speed)
		var loose := kind in [Ground.TURF, Ground.DIRT, Ground.GRAVEL]
		var mix := smoke
		if loose:
			mix = .14*smoothstep(1.6,8.,speed) + .58*speed_mix + .42*grip_loss
			patch.pickup = minf(1.,patch.pickup+dt*mix*3.4)
			patch.soil = kind
		else:
			patch.pickup *= exp(-dt*(3.7+.058*speed))
			if kind == Ground.KERB: mix *= .53
			if kind == Ground.CONCRETE and mix < .24: mix = .24*speed_mix
			elif patch.pickup*.52*speed_mix > mix:
				mix = patch.pickup*.52*speed_mix
				kind = patch.soil
			else: kind = Ground.TARMAC
		var strength := minf(1.,mix*load_factor)
		patch.intensity = strength
		if strength < .025:
			patch.ground = -1
			continue
		idle = false
		_emit_patch(state,car,i,base,kind,at,strength,speed,lod,dt)
	if idle: sources.erase(id)


func _emit_patch(state: Source, car: NativeVehicle, i: int, base: int, kind: int, at: Vector3, strength: float, speed: float, lod: float, dt: float) -> void:
	var p := state.patches[i]
	var scale := density*lod
	var rubber := kind == Ground.TARMAC
	var grass := kind == Ground.TURF
	var outward := car.right*(-1. if i%2 == 0 else 1.)
	var velocity := Vector3(car.vx,0.,car.vz)
	var axis := velocity.normalized() if speed > .8 else car.forward
	var mist_scale := sqrt(density)*lod
	var mist_rate := (13.+minf(speed,55.)*1.08)*sqrt(strength)*mist_scale
	state.demand.x += mist_rate
	var rate := batches[base].rate(mist_rate,state.share.x)
	# Fractional births and interpolation avoid gaps at low fps. A reset or
	# surface change starts a fresh segment, never a bridge across the road.
	if kind != p.ground or at.distance_squared_to(p.previous) > pow(speed*dt*1.65+.95,2):
		p.previous = at
		p.ground = kind
		p.vapor = rng.randf_range(.5,.98)
		p.fragments = rng.randf_range(.38,.93)
	p.vapor += dt*rate
	var num := mini(6,int(p.vapor))
	p.vapor -= num
	var mist: Color = HAZE[kind]
	if track.theme == "mountain" and kind == Ground.GRAVEL: mist = Color("b7afa4")
	if linear: mist = mist.srgb_to_linear()
	for index in num:
		var back := minf(dt,(index+p.vapor)/rate)
		var start := at.lerp(p.previous,back/dt)
		# A broad suspended wake interleaved with shorter, denser ground wisps.
		var low := rng.randf() < (.24 if rubber else .39)*scale
		var strength_scale := lerpf(.76,1.28,strength)
		var size := rng.randf_range(.97,1.46)*strength_scale*lerpf(1.34,1.,mist_scale)*(.73 if low else 1.)
		var life := rng.randf_range(1.05,1.63) if rubber else rng.randf_range(.86,1.48)
		var drift := velocity*rng.randf_range(.11,.29) + outward*rng.randf_range(-.62,2.38)
		drift.y = rng.randf_range(.78,1.86)*strength_scale
		if low:
			drift.y *= .43
			life *= .57
		if not rubber:
			drift -= axis*rng.randf_range(1.2,3.8)
			drift += outward*lerpf(.5,1.7,strength)
			if not low: drift.y *= 1.26
		if grass: life *= .79
		if kind == Ground.CONCRETE: life *= .71
		mist.a = (.115+strength*.345)*(.64 if grass else 1.)
		# Pack the layer in the integer part and keep the seed clear of half-float boundaries.
		var layer := (0 if rubber else 2) + int(low)
		batches[base].emit(start,drift,clock-back,life,size,mist,layer+rng.randf_range(.01,.99))
	if not rubber and kind != Ground.CONCRETE:
		var chip_rate := (12.+minf(speed,55.)*1.32)*strength*scale
		state.demand.y += chip_rate
		var grit := batches[base+1].rate(chip_rate,state.share.y)
		p.fragments += dt*grit
		num = mini(8,int(p.fragments))
		p.fragments -= num
		var j := int(car.surface.index)
		var grade := (track.py[(j+1)%track.n]-track.py[posmod(j-1,track.n)])/(2.*track.ds)
		for index in num:
			var back := minf(dt,(index+p.fragments)/grit)
			var start := at.lerp(p.previous,back/dt)
			var fling := outward*rng.randf_range(-1.65,4.3)-axis*rng.randf_range(.45,4.4)
			fling.y = rng.randf_range(1.1,3.5)*(.5+.65*strength)
			var blade := grass and rng.randf()<.74
			var pebble := kind == Ground.GRAVEL
			var bit: Color = STONES[kind] if blade or pebble else STONES[Ground.DIRT]
			bit *= rng.randf_range(.62,1.35)
			if linear: bit = bit.srgb_to_linear()
			# Alpha tags the shape without an extra property or draw call.
			bit.a = .15 if blade else .66 if pebble else .41
			var width := lerpf(.014,.059 if pebble else .042,pow(rng.randf(),1.33))
			# The same size/throw relationship as the valley. Large gravel
			# tumbles against the verge while fines follow the slipstream.
			if not blade:
				fling*=1.-.38*smoothstep(.014,.059,width)
				fling+=velocity*(.095*(1.-smoothstep(.012,.036,width)))
			var height_rate := grade*(fling.x*track.tx[j]+fling.z*track.tz[j])
			batches[base+1].emit(start,fling,clock-back,.9 if pebble else .74,width,bit,height_rate)
	p.previous = at


func _impact_origin(car: NativeVehicle, inward: Vector3) -> Vector3:
	var contact := car.wall_contact
	# The force model clamps the centre, so a wide shell can report a
	# contact behind the barrier. Release sparks just inside its face.
	var lateral := absf(car.surface.lateral) - inward.dot(contact-car.pos)
	contact += inward*maxf(0.,lateral-track.apron+.075)
	contact.y = car.surface.y
	return contact


func _scrape(car: NativeVehicle, batch: Batch, lod: float) -> void:
	var j := int(car.surface.index)
	var inward := -signf(car.surface.lateral)*Vector3(track.rx[j],0.,track.rz[j])
	var tangent := Vector3(track.tx[j],0.,track.tz[j])
	var along := tangent.dot(Vector3(car.vx,0.,car.vz))
	var contact := _impact_origin(car,inward)
	var grade := (track.py[(j+1)%track.n]-track.py[posmod(j-1,track.n)])/(2.*track.ds)
	var energy := car.wall_impact
	for i in roundi((7.+energy*28.)*density*lod):
		var origin := contact - tangent*signf(along)*rng.randf_range(0.,.61)
		var spray := inward*rng.randf_range(.5,4.25) + tangent*along*rng.randf_range(-.12,.56)
		spray.y = rng.randf_range(-1.05,3.65)*(.51+energy)
		batch.emit(origin,spray,clock,rng.randf_range(.24,.56),rng.randf_range(.013,.027),Color(1.,.51,.1,1.),grade*tangent.dot(spray))
