extends Node3D
## Wheel-local contact sources. The tyre model owns the forces, slip and heat.
## CPU parcels carry optical mass. Per-view shading and fine fragments run on the GPU.

const Road = preload("res://scripts/presentation/rendered_road.gd")
const Park = preload("res://scripts/presentation/track_visual_polish.gd")
const Profile=preload("res://scripts/presentation/render_profile.gd")
const CLUSTERED=preload("res://scripts/presentation/tyre_plume_clustered.gdshader")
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
const SMOKE_MIN := .025
const DENSITY := [.42, .65, .86, 1.]
const CAP := [72, 112, 160, 208]
const REACTION := [1., .86, .7, .52]
static var turbulence: ImageTexture3D

const Batch=preload("res://scripts/presentation/plume_batch.gd")
const Air=preload("res://scripts/presentation/wake_field.gd")
const Contact=preload("res://scripts/presentation/tyre_source.gd")
var air:Air
var fixed_sampling:=false
var profile:=false
var tick_us:=PackedInt64Array([0,0,0,0,0])
var peak_drawn:=0
var steps:=0
var emitted_total:=0.
var diagnostics:=false
var no_transport:=false
var no_shading:=false
var no_lighting:=false
var no_blockers:=false
var hidden_batches:=false
var overlay:Label
var probes:Array[Vector3]=[]
var debug_rows:Array=[]
var observer:=Vector3.ZERO
var screen_load:=1.

class Patch:
	var input:=Contact.new()
	var runoff:=0.
	var jets:=0.
	var drops:=0.
	var old_dir:=Vector3.ZERO
	var last_lip:=Vector3.ZERO
	var last_launch:=Vector3.ZERO
	var last_birth:=-1.
	var previous := Vector3.ZERO
	var ground := -1
	var vapor := 0.
	var fragments := 0.
	var pickup := 0.
	var soil := Ground.DIRT
	var intensity := 0.


class Source:
	var loose:Array[Patch]=[Patch.new(),Patch.new(),Patch.new(),Patch.new()]
	var seen:=0
	var placement:=-1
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
var sky_key:DirectionalLight3D
var normal_sun:=1.
var last_sun:=-1.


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
	air=Air.new(track)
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
		sky_key=sun
		normal_sun=maxf(.01,sun.light_energy)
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
	last_sun=-1.
	var lamps:=Profile.forward() and not Profile.matched() and Profile.enabled("scatter",true)
	clouds.shader = (CLUSTERED if lamps else CLOUD) if tier >= 2 else LIGHT
	# One reserve per participant on the standard grid. Larger custom grids
	# still share two fixed buffers and the same aggregate rate limiter.
	for i in batches.size():
		var batch := batches[i]
		batch.detail=tier>=2
		batch.budget_scale=float(CAP[tier])/CAP.back()
		if batch.multimesh.instance_count<CAP.back()* (RIVAL_SLOTS if i>=2 else 1):
			batch.multimesh.instance_count=CAP.back()*RIVAL_SLOTS
			batch.multimesh.visible_instance_count=0
	density = DENSITY[tier]
	reach = RANGE[tier]


func reset_session() -> void:
	sources.clear()
	air.reset()
	peak_drawn=0
	steps=0
	emitted_total=0.
	tick_us.fill(0)
	screen_load=1.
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


func continuity(car:NativeVehicle,state:Source)->Source:
	var revision:=int(car.get_meta("visual_placement",0))
	if state.placement!=-1 and state.placement!=revision:
		for p in state.patches+state.loose:
			p.ground=-1
			p.old_dir=Vector3.ZERO
			p.input=Contact.new()
	state.placement=revision
	state.seen=steps
	return state

func fixed_tick(dt:float,cars:Array,rigs:Array,player:NativeVehicle,pressure:int):
	if dt<=0.:return
	fixed_sampling=true
	observer=player.pos
	steps+=1
	var stamp:=Time.get_ticks_usec() if profile else 0
	air.begin(dt)
	for car in cars:
		if car.remote_parked or (car.ghost and not car.remote):continue
		if car.pos.distance_squared_to(observer)<(reach+18.)*(reach+18.):air.register(car)
	if profile:
		tick_us[1]+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec()
	advance(dt,pressure)
	if profile:
		tick_us[2]+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec()
	for i in mini(cars.size(),rigs.size()):
		sample_car(cars[i],rigs[i],player,dt)
		rigs[i].contact_fx=sources.get(cars[i].get_instance_id())
	if profile:tick_us[0]+=Time.get_ticks_usec()-stamp
	if steps%30==0:
		for id in sources.keys():
			if steps-sources[id].seen>=30:sources.erase(id)
	if diagnostics and steps%6==0:inspect_sources(player)
	fixed_sampling=false

func inspect_sources(player):
	debug_rows.clear()
	var src:Source=sources.get(player.get_instance_id())
	if src:
		for i in 4:
			var p:Contact=src.patches[i].input
			debug_rows.append([TAGS[i],p.load_n,p.slip_v.x,p.slip_v.y,p.material,p.watts,p.rubber,p.emitted])
	var counts:={}
	for b in batches:counts[b.name]=b.count
	debug_rows.append(counts)
	if not is_instance_valid(overlay):return
	var road_names:=["Асфальт","Поребрик","Трава","Гравий","Грунт","Бетон"]
	var out:=PackedStringArray(["  ШИНА    Н      СКОЛЬЖЕНИЕ X/Y м/с        кВт       ДЫМ     ПОКРЫТИЕ"])
	for row in debug_rows:
		if row is Dictionary:break
		var names:Array=preload("res://scripts/roam/ground.gd").NAME if track.mode=="roam" else road_names
		out.append("  %s    %4d         %+5.1f / %+5.1f           %5.1f       %3d%%     %s"%[row[0].to_upper(),row[1],row[2],row[3],row[5]*.001,row[6]*100,names[row[4]] if row[4]>=0 else "—"])
	var totals:=PackedStringArray()
	for key in counts:totals.append(str(key)+" "+str(counts[key]))
	out.append("  "+"    ".join(totals))
	if probes.is_empty():
		for i in 3:probes.append(player.pos+player.right*3.*float(i-1)+Vector3.UP*.65)
	for i in probes.size():
		var flow:=air.velocity(probes[i])
		out.append("  %s    X %+4.1f   Y %+4.1f   Z %+4.1f      %.1f м/с"%[["A","B","C"][i],flow.x,flow.y,flow.z,flow.length()])
	overlay.text="\n".join(out)

func debug_view(parent:Node,enable:bool):
	diagnostics=enable
	if enable and not is_instance_valid(overlay):
		overlay=Label.new()
		overlay.position=Vector2(22,144)
		overlay.add_theme_font_size_override("font_size",14)
		overlay.add_theme_constant_override("outline_size",3)
		var box:=StyleBoxFlat.new()
		box.bg_color=Color(.012,.024,.044,.83)
		box.set_content_margin_all(9.)
		overlay.add_theme_stylebox_override("normal",box)
		overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
		parent.add_child(overlay)
	probes.clear()
	if is_instance_valid(overlay):overlay.visible=enable

func present(player:NativeVehicle,cabin:bool,phase:float):
	if no_shading!=hidden_batches:
		hidden_batches=no_shading
		for b in batches:b.set_layer_mask_value(1,not no_shading)
	if clock==1. and not batches[0].visible and not batches[2].visible:return
	var t:=clock+clampf(phase,0.,1./60.)
	clouds.set_shader_parameter("sim_clock",t)
	clouds.set_shader_parameter("air_velocity",air.background)
	# The calibrated solar term is one at normal venue lighting. Let local
	# beams carry the visible scattering if the key is dimmed or switched off.
	if clouds.shader==CLUSTERED and is_instance_valid(sky_key):
		var ratio:=clampf(sky_key.light_energy/normal_sun,0.,1.5) if sky_key.visible else 0.
		if not is_equal_approx(ratio,last_sun):
			last_sun=ratio
			clouds.set_shader_parameter("daylight_gain",ratio)
	var width:=float(player.spec.body.get("W",player.spec.body.track+.23))
	clouds.set_shader_parameter("cabin",Vector4(player.pos.x,player.pos.y,player.pos.z,width*.46 if cabin else 0.))
	clouds.set_shader_parameter("nose",player.forward)
	clouds.set_shader_parameter("direct_light",not no_lighting)

func advance(delta: float, pressure := 0) -> void:
	if delta <= 0.:return
	if not fixed_sampling:air.begin(delta)
	var factor:float=REACTION[clampi(pressure,0,3)]
	density=DENSITY[tier]*factor
	reach=RANGE[tier]*sqrt(factor)
	var occupied:=0
	var projected:=0.
	clock+=delta
	for i in batches.size():
		var b:=batches[i]
		b.budget(delta,HORIZON[i%2])
		b.observer=observer
		b.profile=profile
		b.occlusion=not no_blockers
		if not b.visible:continue
		if not no_transport:b.advance(air,clock)
		else:
			if clock>=b.last_expiry:b.clear()
		occupied+=b.count
		if b.mist:
			# Sparse solid-angle estimate limits new overlapping layers.
			for j in range(0,b.count,7):
				var x:=b.pool[j]
				projected+=7.*x.radius*x.radius/maxf(6.,x.pos.distance_squared_to(observer))
		if profile:tick_us[3]+=b.collision_us
	peak_drawn=maxi(peak_drawn,occupied)
	screen_load=lerpf(screen_load,1.-.49*smoothstep(2.4,8.,projected),1.-exp(-delta*5.2))
	if occupied==0:
		if clock<1.01:return
		clock=1.
	_set_clock()

func weighted_center()->Vector4:
	var sum:=Vector4.ZERO
	for b in batches:
		if not b.mist:continue
		for i in b.count:
			var x:=b.pool[i]
			var a:=clampf((clock-x.birth)/x.life,0.,1.)
			var mass:=x.tint.a*x.radius*x.radius*(1.-smoothstep(.15,1.,a))
			sum+=Vector4(x.pos.x,x.pos.y,x.pos.z,1.)*mass
	if sum.w>.00001:return Vector4(sum.x/sum.w,sum.y/sum.w,sum.z/sum.w,sum.w)
	return sum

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
	var burnout := smoothstep(.21,.82,kappa)*(.45+.55*throttle)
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
		if maxf(front,rear) == 0. and car.wall_impact < .16 and not (local and diagnostics):
			if not edge or speed < 1.6: return
			var index := int(car.surface.index)
			var sideways := absf(car.forward.x*track.rx[index]+car.forward.z*track.rz[index])
			var extent := .5*float(wheels.geometry.get("track",2.))+maxf(car.lf,car.lr)*sideways
			if absf(car.surface.lateral)+extent < track.half_width-.32: return
		state = Source.new()
		sources[id] = state
	state=continuity(car,state)
	state.budget(dt,CAP[tier])
	var base := 0 if local else 2
	var lod := 1.-smoothstep(reach*.55,reach,distance)
	if car.network_stock and car.wall_impact > .16 and car.wall_impact > state.impact+.065 and edge:
		_scrape(car, batches[base+1],lod)
	state.impact = car.wall_impact
	var idle := state.impact < .05
	var radius := float(wheels.geometry.wheel_radius)
	for i in 4:
		var patch := state.patches[i]
		var slip:=car.patch_slip(i)
		var grip_loss:=scrub(slip.x,slip.y,speed,car.throttle)
		var load_ratio := car.wheel_load_ratio[i]*float(car.contact[i/2])
		if load_ratio<=.001 or car.contact[i/2]<=.001 or (not local and grip_loss == 0. and (speed < 1.6 or (not edge and patch.pickup <= .01))):
			patch.input.release(dt)
			patch.input.load_n=0.
			patch.ground = -1
			patch.intensity = 0.
			continue
		var corner: Dictionary = wheels.corners[TAGS[i]]
		var hub: Node3D = corner.pivot
		if not is_instance_valid(hub): continue
		var center := hub.global_position
		if fixed_sampling:
			center=car.pos+car.forward*float(wheels.geometry.axles_z[i/2])+car.right*(float(wheels.geometry.track)*(.5 if i%2 else -.5))
		if not local and edge and grip_loss == 0. and patch.pickup <= .01:
			var j := int(car.surface.index)
			var lateral := float(car.surface.lateral)+(center.x-car.pos.x)*track.rx[j]+(center.z-car.pos.z)*track.rz[j]
			if absf(lateral) < track.half_width-.32:
				patch.input.release(dt)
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
		if not fixed_sampling and center.y-radius > height+.055:
			patch.input.release(dt)
			patch.ground = -1
			patch.intensity = 0.
			continue
		var at := Vector3(center.x,height,center.z)
		var load_factor := minf(1.3,sqrt(load_ratio))
		var obs:=patch.input
		obs.material=kind
		obs.hard=0. if kind in [Ground.TURF,Ground.DIRT,Ground.GRAVEL] else 1.
		var n:Vector3=(Vector3.UP-car.forward*car.g_pitch-car.right*car.g_roll).normalized()
		obs.road(car,i,at,n,radius,load_ratio,slip,dt)
		emitted_total+=obs.rubber*dt
		var smoke:=obs.rubber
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
			if kind == Ground.CONCRETE and mix < .24: mix = speed_mix*(.034+.206*exp(-patch.runoff*3.1))
			if kind == Ground.CONCRETE:patch.runoff+=dt
			elif patch.pickup*.52*speed_mix > mix:
				mix = patch.pickup*.52*speed_mix
				kind = patch.soil
			else: kind = Ground.TARMAC
		var strength := minf(1.,mix*(load_factor if loose or kind!=Ground.TARMAC else 1.))
		patch.intensity = strength
		if strength < SMOKE_MIN:
			patch.ground = -1
			continue
		idle = false
		_emit_patch(state,car,i,base,kind,at,strength,speed,lod,dt)
	if idle and not (local and diagnostics) and state.patches.all(func(p):return p.input.surface_heat<1. and p.pickup<=.01):sources.erase(id)


func _emit_patch(state: Source, car: NativeVehicle, i: int, base: int, kind: int, at: Vector3, strength: float, speed: float, lod: float, dt: float) -> void:
	var p := state.patches[i]
	var scale := density*lod
	var rubber := kind == Ground.TARMAC
	var grass := kind == Ground.TURF
	var outward := car.right*(-1. if i%2 == 0 else 1.)
	var velocity := Vector3(car.vx,0.,car.vz)
	var axis := velocity.normalized() if speed > .8 else car.forward
	var mist_scale := sqrt(density*screen_load)*lod
	# On a moving tyre, lower work should thin the trail, not turn off
	# alternate metres of it. Keep the time term for burnouts at rest.
	var distance_rate := minf(speed,55.)*1.08
	var work := sqrt(strength)
	var original_rate := (13.+distance_rate)*work
	var coverage_rate := 13.*work+distance_rate*lerpf(.78,1.,work) if rubber else original_rate
	var mist_rate := coverage_rate*mist_scale
	# Account for the longer residence of hot smoke in both budgets.
	# Keep short lock-ups and dust at the original rate. Reserve room for
	# the tail instead of overwriting recent deposits during a long slide.
	var hot := smoothstep(.10,.86,p.input.plume) if rubber else 0.
	var residence := 1.+1.92*hot
	state.demand.x += mist_rate*residence
	var rate := batches[base].rate(mist_rate,state.share.x,residence)
	# Fractional births and interpolation avoid gaps at low fps. A reset or
	# surface change starts a fresh segment, never a bridge across the road.
	var restart := kind != p.ground or at.distance_squared_to(p.previous) > pow(speed*dt*1.65+.95,2)
	if restart:
		p.previous = at
		p.ground = kind
		p.last_birth = -1.
		p.old_dir = Vector3.ZERO
		p.vapor = 0. if rubber else rng.randf_range(.5,.98)
		p.fragments = rng.randf_range(.38,.93)
	# There is no sweep before first contact, even if dt spans several
	# emission intervals. Start once at the wheel and integrate from here.
	if rubber and restart:
		p.vapor = 1. if rate>0. else 0.
	else:
		p.vapor += dt*rate
	var num := mini(6,int(p.vapor))
	p.vapor -= num
	var mist: Color = HAZE[kind]
	if track.theme == "mountain" and kind == Ground.GRAVEL: mist = Color("b7afa4")
	if linear: mist = mist.srgb_to_linear()
	# Store adjacent samples in increasing simulation time, even at low FPS.
	for j in num:
		var index := num-1-j if rubber else j
		var back := minf(dt,(index+p.vapor)/maxf(.001,rate))
		var start := at.lerp(p.previous,back/dt)
		# A broad suspended wake interleaved with shorter, denser ground wisps.
		var low := rng.randf() < (.24 if rubber else .39)*scale
		var strength_scale := lerpf(.76,1.28,strength)
		var size := (rng.randf_range(1.10,1.33) if rubber else rng.randf_range(.97,1.46))*strength_scale*lerpf(1.34,1.,mist_scale)
		var life := rng.randf_range(.86,1.48)
		if rubber:
			# Short, cold scrubs disperse quickly. The hot part of a sustained
			# slide keeps billowing even after the contact has regained grip.
			life=lerpf(.85,1.72,strength)+2.82*hot+(life-1.17)*(.78+hot)
		var sweep:=p.input.throw_vector
		if p.old_dir!=Vector3.ZERO:sweep=sweep.lerp(p.old_dir,back/dt)
		var drift := velocity*rng.randf_range(.045,.15)+outward*rng.randf_range(.61,1.77)
		if rubber:
			var rolling:=p.input.axis*signf(p.input.rpm_rad)
			# The arch redirects an inward jet out through the trailing lip.
			var lip:=maxf(.0,-sweep.dot(outward))
			var outflow:=outward*(.081+.033*minf(4.,lip))-rolling*.092
			start+=outflow+p.input.normal*.038
			drift+=sweep.limit_length(19.)*.27-rolling*(.44+minf(2.1,lip*.24))
			drift+=outward*maxf(0.,.48-drift.dot(outward))
			p.input.emitted+=1
		drift.y = rng.randf_range(.78,1.86)*strength_scale
		if low and not rubber:
			size *= .73
			drift.y *= .43
			life *= .57
		if not rubber:
			drift -= axis*rng.randf_range(1.2,3.8)
			drift += outward*lerpf(.5,1.7,strength)
			if not low: drift.y *= 1.26
		if grass: life *= .79
		if kind == Ground.CONCRETE: life *= .71
		var span := Vector3.ZERO
		if rubber:
			# One deposited segment per wheel. Subtract the displacement of
			# the previous parcel so an accelerating car leaves a continuous
			# trail without imparting its road speed to the released smoke.
			var born := clock-back
			var elapsed := born-p.last_birth
			if p.last_birth>=0. and elapsed>0. and elapsed<.19:
				drift=p.last_launch.lerp(drift,1.-exp(-elapsed/.093))
				span=(start-p.last_lip-p.last_launch*elapsed).limit_length(1.65)
			p.last_lip=start
			p.last_launch=drift
			p.last_birth=born
			start-=span*.24
			# A low wisp still carries part of the continuous stream.
			# Its shape must not collapse for a single random sample.
			if low:life*=lerpf(.81,.52,hot)
			var share:=minf(state.share.x,batches[base].allowance)
			mist.a=minf(.96,(.145+strength*.47)*(1.+.18*hot)*minf(2.15,1./maxf(.24,mist_scale*share))*lod)
			mist.a*=original_rate/coverage_rate
		else:
			mist.a=minf(.96,(.145+strength*.47)*(.64 if grass else 1.)*minf(1.83,1./maxf(.24,mist_scale*state.share.x*batches[base].allowance))*lod)
		# Pack the layer in the integer part and keep the seed clear of half-float boundaries.
		var layer := (0 if rubber else 2) + int(low)
		batches[base].emit(start,drift,clock-back,life,size,mist,layer+rng.randf_range(.01,.99),span)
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
			var back := minf(dt,(index+p.fragments)/maxf(.001,grit))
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
	p.old_dir=p.input.throw_vector


func contact_chips(car:NativeVehicle,e:Dictionary,n:int,local:bool):
	if batches.is_empty():return
	var batch:Batch=batches[1 if local or batches.size()<4 else 3]
	var normal:=Vector3(e.normal_xz.x,0.,e.normal_xz.y)
	var travel:=Vector3(car.vx,0.,car.vz)
	travel-=normal*travel.dot(normal)
	for k in n:
		var v:=normal*rng.randf_range(.47,1.86)+travel*rng.randf_range(-.18,.21)
		v.y=rng.randf_range(-.37,2.52)
		batch.emit(e.world+normal*.055,v,clock,rng.randf_range(.11,.35),rng.randf_range(.010,.022),Color(1.,.49,.12,1.),0.)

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
