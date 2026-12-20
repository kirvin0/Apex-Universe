extends "res://scripts/presentation/wheel_spray.gd"
## World-space GPU batches for fines, ballistic stones, droplets,
## cohesive clods and the splash sheet. No centreline lookup, emission timers or scene per speck.
const Soil=preload("res://scripts/roam/ground.gd")
const Wheel=preload("res://scripts/roam/contact.gd")
var meadow:=preload("res://scripts/roam/meadow.gd").new()
var drops:=ShaderMaterial.new()
var clods:=ShaderMaterial.new()
var curtain:=ShaderMaterial.new()

var emitted:=[0,0,0,0,0]
var thrown:=[0,0,0,0]

static func _clay_cluster()->ArrayMesh:
	# Two smaller fragments can break away from the core during flight.
	# Each piece closes at the poles; both seams share the same position.
	var mesh:=ArrayMesh.new()
	var pos:=PackedVector3Array()
	var skin:=PackedVector2Array()
	var ids:=PackedInt32Array()
	for part in 3:
		var rings:=8 if part==0 else 3
		var sides:=12 if part==0 else 5
		var offset:=pos.size()
		for j in range(rings+1):
			var a:=PI*j/rings
			for i in sides:
				var turn:=TAU*i/sides+.34*(j%2)
				pos.append(Vector3(cos(turn)*sin(a),cos(a),sin(turn)*sin(a)))
				skin.append(Vector2(part,0.))
				if j==rings:continue
				var x:=offset+sides*j+i
				var y:=offset+sides*j+(i+1)%sides
				if j>0:ids.append_array(PackedInt32Array([x,x+sides,y]))
				if j+1<rings:ids.append_array(PackedInt32Array([y,x+sides,y+sides]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_TEX_UV]=skin
	arrays[Mesh.ARRAY_INDEX]=ids
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func _fan_mesh()->ArrayMesh:
	# Sheet torn into ligaments by the velocity gradient from the
	# bead at the tyre to the free edge. Gravity pulls the lip down.
	var fan:=ArrayMesh.new()
	var pos:=PackedVector3Array()
	var tex:=PackedVector2Array()
	var ix:=PackedInt32Array()
	for h in 6:
		for i in 17:
			var u:=float(i)*.0625
			var v:=float(h)*.2
			pos.append(Vector3(u-.5,v,0.))
			tex.append(Vector2(u,v))
			if i and h:
				var k:=h*17+i
				ix.append_array(PackedInt32Array([k-18,k-17,k,k-18,k,k-1]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_TEX_UV]=tex
	arrays[Mesh.ARRAY_INDEX]=ix
	fan.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return fan

func _init(venue: NativeTrack,sun:DirectionalLight3D=null) -> void:
	super(venue,sun)
	drops.shader=preload("res://scripts/roam/droplet.gdshader")
	drops.render_priority=3
	if sun:drops.set_shader_parameter("sun_vector",sun.basis.z.normalized())
	batches[2].material_override=drops
	batches[2].mist=false
	batches[3].chips=false
	batches[3].clumps=true
	batches[2].name="ThrownWater"
	batches[3].name="Clods"
	clods.shader=preload("res://scripts/roam/clod.gdshader")
	clods.set_shader_parameter("eddies",turbulence)
	batches[3].multimesh.mesh=_clay_cluster()
	batches[3].material_override=clods
	curtain.shader=preload("res://scripts/roam/fan.gdshader")
	curtain.set_shader_parameter("eddies",turbulence)
	curtain.render_priority=1
	if sun:curtain.set_shader_parameter("sun_vector",sun.basis.z.normalized())
	var fan:=Batch.new("PressureSheet",curtain,CAP.back()*2,_fan_mesh())
	batches.append(fan)
	add_child(fan)
	for batch in batches:batch.custom_aabb=AABB(Vector3(-2120,-140,-2120),Vector3(4240,820,4240))

func configure(quality:String) -> void:
	super(quality)
	if batches.size()<4:return
	for i in batches.size():
		var batch:=batches[i]
		var reserve:int=CAP.back()*(5 if i==2 else 2 if i==4 else 3)
		if batch.multimesh.instance_count<reserve:
			batch.multimesh.instance_count=reserve
			batch.multimesh.visible_instance_count=0

func sky(air)->void:
	var use_solar:bool=tier>=2 and air!=null and air.response!=null
	clouds.set_shader_parameter("has_solar",use_solar)
	clouds.set_shader_parameter("solar",air.response.get_shader_parameter("solar") if use_solar else null)

func _set_clock()->void:
	super()
	if curtain:curtain.set_shader_parameter("sim_clock",clock)
	if clods:clods.set_shader_parameter("sim_clock",clock)

func prime(camera:Camera3D) -> void:
	super(camera)
	drops.set_shader_parameter("sim_clock",clock)
	var at:=camera.global_transform*Vector3(.32,.08,-2.)
	for i in [2,3,4]:
		batches[i].emit(at,Vector3.UP,clock-.02,.25,.084,Color.WHITE,.64)

func advance(delta:float, pressure:=0) -> void:
	super(delta,pressure)
	drops.set_shader_parameter("sim_clock",clock)
	if batches[2].visible:drops.set_shader_parameter("wind",air.sample(observer))

func reset_session()->void:
	super()
	meadow.clear()

func sample_car(car: NativeVehicle,wheels:Dictionary,_player:NativeVehicle,delta:float) -> void:
	if delta<=0.:return
	var id:=car.get_instance_id()
	var distance:=car.pos.distance_to(_player.pos)
	if car.remote_parked or (car.ghost and not car.remote) or distance>reach or wheels.get("placement_changed",false):
		sources.erase(id)
		return
	meadow.stamp(car,air.time)
	if not sources.has(id):sources[id]=Source.new()
	var state:=continuity(car,sources[id])
	var lod:=1.-smoothstep(.48*reach,reach,distance)
	var dt:=minf(.1,delta)
	state.budget(dt,CAP[tier]*1.45)
	for w:Wheel in car.wheels:
		var m:=w.patch
		var p:=state.patches[w.index]
		var signal_in:=p.input
		signal_in.valley(car,w,dt)
		emitted_total+=signal_in.rubber*dt
		var at:=signal_in.at
		var stress:=sqrt(clampf(w.normal/w.rest,0.,1.65))
		var wet:=smoothstep(.002,.105,m.water)*sqrt(m.coverage)
		if w.normal<.06 or car.speed+absf(w.slip_speed)+absf(w.sideways)<.19:
			p.ground=-1
			p.intensity=0.
			continue
		p.intensity=signal_in.rubber
		if p.intensity>=SMOKE_MIN:
			_emit_patch(state,car,w.index,0,Ground.TARMAC,at,p.intensity,car.speed,lod,dt)
		else:
			p.ground=-1
		if m.ground<=Soil.CONCRETE and w.water_film<.22 and w.loose_film<.17 and m.water<=.002 and signal_in.hard>.86:
			continue
		# Separate fractional accumulators on mixed patches. A half-wet
		# contact cannot reset or tint the rubber already in flight.
		var loose:Patch=state.loose[w.index]
		_soil(car,w,loose,at,stress,wet,dt,lod)
	if car.network_stock and car.wall_impact>.25 and state.impact<.15:
		var momentum:=Vector3(car.vx,0.,car.vz)
		for i in mini(32,ceili(3.+car.wall_impact*4.)):
			var v:=momentum*rng.randf_range(-.21,.31)+Vector3(rng.randf_range(-3.,3.),rng.randf_range(-2.,3.),rng.randf_range(-3.,3.))
			batches[1].emit(car.wall_contact,v,clock,.48,.019,Color(1.,.51,.1,1.),0.)
	state.impact=car.wall_impact

func _soil(car:NativeVehicle,w:Wheel,p:Patch,at:Vector3,stress:float,wet:float,dt:float,lod:float) -> void:
	var m:=w.patch
	var stream:=Vector3(m.flow.x,0.,m.flow.y)
	var speed:=(Vector3(car.vx,0.,car.vz)-stream).length()
	var spin:=absf(w.slip_speed)
	var spray_speed:=minf(43.,absf(w.rolling_speed)+absf(w.sideways))
	var speed_mix:=smoothstep(.55,21.,speed)
	var moving:=smoothstep(.22,4.6,spray_speed+speed*.4)
	var shear:=smoothstep(.23,8.,spin+absf(w.sideways))
	var penetration:=smoothstep(.003,.149,w.sunk)
	var dry:=(1.-smoothstep(.23,.77,m.wet))*(1.-smoothstep(.05,.69,w.water_film))
	var expelled:=smoothstep(.0000008,.000054,w.ejected_m3/maxf(.25,dt*60.))
	var intensity:=minf(1.35,(.19+.44*speed_mix+.38*shear+.27*penetration+.27*expelled)*moving*stress)*lod
	var kind:=m.kind+20
	if kind!=p.ground or at.distance_squared_to(p.previous)>pow(speed*dt*1.65+.95,2):
		p.ground=kind
		p.previous=at
		p.vapor=rng.randf()
		p.fragments=rng.randf()
		p.drops=rng.randf()
		p.jets=rng.randf()
	var road:=m.ground<=Soil.CONCRETE
	var splash:=maxf(wet,smoothstep(.15,.83,w.water_film)*.28)
	var soft_share:=1. if not road else .0
	if m.primary!=m.secondary and (m.primary<=Soil.CONCRETE)!=(m.secondary<=Soil.CONCRETE):
		soft_share=lerpf(float(m.primary>Soil.CONCRETE),float(m.secondary>Soil.CONCRETE),clampf(m.mix,0.,1.))
	var dust:=dry*lerpf(w.loose_film*.27,m.yielding,soft_share)
	var turf:=m.ground in [Soil.GRASS,Soil.DEW]
	var gravel:=m.ground==Soil.GRAVEL
	var grab:=soft_share*(1.-.74*wet)*(.57+.43*maxf(expelled,maxf(float(gravel),float(turf))))
	var mist:=clampf((dust+.84*splash+.22*m.clay)*intensity,0.,1.)
	var fine_rate:=batches[0].rate((12.+1.45*minf(54.,speed))*sqrt(density*screen_load*mist),1.)
	var chip_type:=3 if m.clay>.34 or m.ground==Soil.LOAM else 1
	var chip_rate:=batches[chip_type].rate((28.+2.5*spray_speed)*grab*intensity*density,1.)
	var drop_rate:=batches[2].rate((187.*splash+49.*m.clay)*(1.+speed_mix)*intensity*density,1.)
	p.vapor+=dt*fine_rate
	p.fragments+=dt*chip_rate
	p.drops+=dt*drop_rate
	var shoulder:=-1. if w.index%2==0 else 1.
	var outward:=Vector3(-w.direction.y,.0,w.direction.x)*shoulder
	# Offset to the wet part of the footprint. Inward jets hit the
	# wheelhouse before clearing the lip; limit their vertical velocity.
	var open_arch:=clampf(.78+.36*m.lateral_wet*shoulder-w.deflection*.71,.28,1.)
	at+=outward*(m.lateral_wet*shoulder*w.width*.35*wet)
	var forward:=Vector3(w.direction.x,.0,w.direction.y)
	var throw_axis:=-forward*signf(w.rolling_speed if absf(w.rolling_speed)>.04 else w.hub_speed)
	var momentum:=Vector3(car.vx,0.,car.vz)
	var lateral:=Vector3(-w.direction.y,.0,w.direction.x)*w.sideways
	throw_axis=(throw_axis-lateral/maxf(2.,absf(w.rolling_speed))).normalized()
	var force:=minf(8.5,(1.25+.13*spray_speed+penetration*.95+shear*.55+expelled*1.35))*sqrt(intensity)
	var pigment:=Color("d8b27b") if m.sand>.5 else Color("beae98") if gravel else Color("b89570")
	var haze:=pigment.lerp(Color("bbc9ce"),splash)
	if m.clay>.35:haze=Color("95765e").lerp(Color("acbec9"),wet)
	if turf:haze=Color("a9a375")
	if linear:haze=haze.srgb_to_linear()
	# Resolve the near sheet before the fine phase. A straight rolling
	# wheel pushes a bow outward; a digging wheel throws a plume aft.
	var speed_head:=smoothstep(1.05,15.,speed)*wet
	var jet:=minf(1.,(.29+.94*moving)*stress*(wet*.74+shear*.29+penetration*.62))*moving
	var sheet:=maxf(wet,maxf(m.clay,minf(dust,m.sand)))*(.69+.31*maxf(expelled,wet))
	var rate:=batches[4].rate((13.+minf(speed,39.)*1.72)*density*sqrt(sheet*jet),1.)
	p.jets+=dt*rate
	var amount:=mini(6,int(p.jets))
	p.jets-=amount
	for j in amount:
		var lag:=minf(dt,(p.jets+j)/maxf(1.,rate))
		var source:=at.lerp(p.previous,lag/dt)+Vector3.UP*(m.water+.019+w.sunk*.27)
		var dir:=outward*(.42+.63*wet)+throw_axis*(.56+.237*shear)
		dir=(dir+stream*.14+forward*(speed_head*signf(w.hub_speed)*.72)).normalized()
		source+=outward*(w.width*.44)+throw_axis*(.163-.363*speed_head)
		var pressure:=force*(.64+.386*penetration)+speed_head*3.48
		var v:=dir*pressure*rng.randf_range(.62,1.05)+momentum*rng.randf_range(.073,.25)
		v.y=(.91+.329*pressure+.140*minf(23.,speed)*wet)*jet*rng.randf_range(.78,1.296)
		v.y*=open_arch
		v+=stream*.54
		var tint:=Color("d4b282") if m.sand>.48 else Color("624836")
		if wet>.024:tint=tint.lerp(Color("cedfe2").lerp(Color("91725a"),maxf(m.clay,m.suspended)),wet)
		if linear:tint=tint.srgb_to_linear()
		tint.a=.84 if wet>.31 else .51 if m.clay>.34 else .18
		var length:=clampf(pressure*.053,.193,.567)
		batches[4].emit(source,v,clock-lag,length,w.width*(1.07+.69*jet),tint,atan2(dir.z,dir.x))
		emitted[4]+=1
	var number:=mini(7,int(p.vapor))
	p.vapor-=number
	for j in number:
		var lag:=minf(dt,(p.vapor+j)/maxf(1.,fine_rate))
		var source:=at.lerp(p.previous,lag/dt)+Vector3.UP*(m.water+.026)
		var v:=momentum*rng.randf_range(.04,.31)+throw_axis*rng.randf_range(.8,2.4)+outward*rng.randf_range(-.39,1.94)
		v.y=rng.randf_range(.5,1.6)*(.62+intensity)*(.95+.22*dust)
		var life:=lerpf(1.87,.76,splash)*rng.randf_range(.76,1.21)
		var size:=rng.randf_range(.71,1.42)*(.56+.63*mist)*(.92+.64*dust)
		haze.a=clampf(mist*(.36+.247*dust)/maxf(.61,sqrt(screen_load*density)),.042,.69)
		batches[0].emit(source,v,clock-lag,life,size,haze,(4. if dust>.2 else 2.)+rng.randf_range(.04,.94))
		emitted[0]+=1
	number=mini(11,int(p.fragments))
	p.fragments-=number
	for j in number:
		var lag:=minf(dt,(p.fragments+j)/maxf(1.,chip_rate))
		var source:=at.lerp(p.previous,lag/dt)+outward*rng.randf_range(-.04,.128)+Vector3.UP*(.011+w.sunk*.49)
		var v:=throw_axis*(.53+.47*shear)*force*rng.randf_range(.57,1.53)+outward*rng.randf_range(-.35,1.04)*force
		v+=momentum*rng.randf_range(-.055,.16)
		v.y=force*rng.randf_range(.20,.93)
		var bit:=Color("342923") if chip_type==3 else Color("708444") if turf else Color("887361") if gravel else pigment
		bit*=rng.randf_range(.58,1.39)
		if linear:bit=bit.srgb_to_linear()
		bit.a=clampf(.62*m.wet+.13*shear+.18*wet,.08,.91) if chip_type==3 else .14 if turf else .66 if gravel else .41
		var extent:=(.031+.038*penetration+.032*expelled) if chip_type==3 else .061 if gravel else .028
		var size:=lerpf(.011,extent,pow(rng.randf(),1.82))
		if chip_type==3:
			v*=1.-(.34+.22*m.clay)*size/extent
			v.y*=open_arch
		elif m.sand>.48:
			v.y*=lerpf(.96,.27,size/extent)
			v+=momentum*.081*(1.-size/extent)
		var slope:=-(m.normal.x*v.x+m.normal.z*v.z)/maxf(.66,m.normal.y)
		batches[chip_type].emit(source,v,clock-lag,rng.randf_range(.62,.95),size,bit,slope)
		emitted[chip_type]+=1
	number=mini(20,int(p.drops))
	p.drops-=number
	for j in number:
		var lag:=minf(dt,(p.drops+j)/maxf(1.,drop_rate))
		var source:=at.lerp(p.previous,lag/dt)+Vector3.UP*(m.water+.03)+outward*rng.randf_range(.01,.17)
		var v:=throw_axis*force*rng.randf_range(.23,1.19)+outward*force*rng.randf_range(.21,1.22)
		v+=momentum*rng.randf_range(.08,.47)
		v.y=(force+.226*minf(20.,speed)*wet)*rng.randf_range(.29,1.16)
		v.y*=open_arch
		v+=stream*.43
		var tint:=Color("cbe4f3").lerp(Color("785137"),maxf(m.clay,m.suspended))
		if linear:tint=tint.srgb_to_linear()
		tint.a=rng.randf_range(.61,.96)
		batches[2].emit(source,v,clock-lag,.72,rng.randf_range(.0012,.0067),tint,0.)
		emitted[2]+=1
	thrown[w.index]+=number
	p.previous=at
