extends SceneTree

const Spray = preload("res://scripts/presentation/wheel_spray.gd")
const Road = preload("res://scripts/presentation/rendered_road.gd")
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const DT := 1./60.
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _venue(id: String) -> NativeTrack:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
	var track := NativeTrack.new(raw)
	Road.configure(track,raw)
	return track


func _place(car: NativeVehicle, station: float, across: float, speed: float) -> void:
	var pose: Dictionary = car.track.at(station)
	car.place_at(pose.x+pose.rx*across,pose.z+pose.rz*across,NativeTrack.tangent_to_yaw(pose.tx,pose.tz))
	car.vx = pose.tx*speed
	car.vz = pose.tz*speed


func _drive(fx: Spray, car: NativeVehicle, carrier: Node3D, wheels: Dictionary, controls: Dictionary, ticks: int, observer: NativeVehicle = null) -> void:
	for frame in ticks:
		car.step(DT,controls)
		Geometry.ground_carrier(carrier,wheels,car,car.track)
		Geometry.apply(wheels,car,DT,car.track)
		fx.advance(DT)
		fx.sample_car(car,wheels,observer if observer else car,DT)


func _fleet(spec: Dictionary, track: NativeTrack) -> void:
	var fx := Spray.new(track)
	root.add_child(fx)
	var car := NativeVehicle.new(spec,track)
	var carrier := Node3D.new()
	root.add_child(carrier)
	var model := (load("res://assets/cars/%s-player.glb" % spec.id) as PackedScene).instantiate() as Node3D
	carrier.add_child(model)
	var wheels := Geometry.bind(model,spec)
	_place(car,77.,0.,32.)
	_drive(fx,car,carrier,wheels,{},18)
	check(not fx.batches[0].visible and not fx.batches[1].visible, spec.id+" clean rolling")
	_drive(fx,car,carrier,wheels,{"brake":1.},8)
	check(not fx.batches[0].visible,spec.id+" normal braking")
	_drive(fx,car,carrier,wheels,{"handbrake":true},23)
	check(fx.batches[0].visible and not fx.batches[1].visible,spec.id+" real rear lock")
	var patches: Array = fx.sources[car.get_instance_id()].patches
	check(patches[0].intensity == 0. and patches[1].intensity == 0. and patches[2].intensity > .25 and patches[3].intensity > .25,spec.id+" rear axle only")
	fx.reset_session()
	_place(car,77.,track.half_width+track.kerb_width+.06,26.)
	_drive(fx,car,carrier,wheels,{},18)
	check(fx.batches[1].visible,spec.id+" real verge fragments")
	if fx.sources.has(car.get_instance_id()):
		patches = fx.sources[car.get_instance_id()].patches
		for i in 4:
			var at: Vector3 = wheels.corners[Spray.TAGS[i]].pivot.global_position
			var road := Road.sample(track,at.x,at.z,car.surface.index)
			check((patches[i].intensity > 0.) == (road.surface_kind == &"apron"),spec.id+" split surface "+str(i))
	carrier.remove_child(model)
	model.free()
	# The lightweight race mesh has different wheel nodes from the cockpit mesh.
	model = (load("res://assets/cars/%s-race.glb" % spec.id) as PackedScene).instantiate() as Node3D
	carrier.add_child(model)
	wheels = Geometry.bind(model,spec)
	var observer := NativeVehicle.new(spec,track)
	fx.reset_session()
	_place(car,77.,0.,32.)
	observer.pos = car.pos - car.forward*12.
	_drive(fx,car,carrier,wheels,{},12,observer)
	check(not fx.batches[2].visible,spec.id+" rival clean rolling")
	_drive(fx,car,carrier,wheels,{"handbrake":true},23,observer)
	check(fx.batches[2].visible and not fx.batches[0].visible,spec.id+" rival rear lock")
	fx.reset_session()
	_place(car,451.,10.74,24.)
	observer.pos = car.pos - car.forward*12.
	_drive(fx,car,carrier,wheels,{},18,observer)
	check(fx.batches[2].visible and fx.batches[3].visible,spec.id+" rival gravel spray")
	carrier.free()
	fx.free()


func _patches(fx: Spray, car: NativeVehicle, wheels: Dictionary, duration: float, fps: int = 60) -> void:
	for frame in roundi(duration*fps):
		fx.advance(1./fps)
		fx.sample_car(car,wheels,car,1./fps)


func _support(wheels: Dictionary, car: NativeVehicle, offset := 0.) -> void:
	for i in 4:
		var wheel: Node3D = wheels.corners[Spray.TAGS[i]].pivot
		var point := car.pos + car.right*(-.82 if i%2 == 0 else .82) + car.forward*(1.3 if i<2 else -1.3)
		var road := Road.sample(car.track,point.x,point.z,car.surface.index)
		wheel.global_position = Vector3(point.x,road.y+.34+offset,point.z)


func _lifecycle(fx: Spray, car: NativeVehicle, wheels: Dictionary) -> void:
	_place(car,120.,0.,32.)
	_support(wheels,car)
	car.kap_f = -.47
	car.wheel_load_ratio.assign([.25,1.35,1.,1.])
	_patches(fx,car,wheels,.3)
	var patches: Array = fx.sources[car.get_instance_id()].patches
	check(patches[0].intensity < patches[1].intensity and patches[1].intensity > .4,"braking load transfer")
	check(patches[2].intensity == 0. and patches[3].intensity == 0.,"rolling rear stays clear")
	car.wheel_load_ratio.fill(1.)
	car.wheel_tyre_temp[0] = 45.
	car.wheel_tyre_temp[1] = 138.
	_patches(fx,car,wheels,.1)
	check(patches[0].intensity < patches[1].intensity,"hotter rubber at identical load")
	var clock := fx.clock
	var cursor := fx.batches[0].cursor
	fx.advance(0.)
	fx.sample_car(car,wheels,car,0.)
	check(clock == fx.clock and cursor == fx.batches[0].cursor,"paused race freezes particle ages and births")
	car.contact[0] = 0.
	_patches(fx,car,wheels,.2)
	check(cursor == fx.batches[0].cursor,"unloaded tyres leave no smoke")
	car.contact[0] = 1.
	_support(wheels,car,.22)
	_patches(fx,car,wheels,.2)
	check(cursor == fx.batches[0].cursor,"airborne hub leaves no smoke")
	_support(wheels,car)
	fx.advance(2.)
	check(not fx.batches[0].visible,"plume fades away without new deposits")
	wheels.placement_changed = true
	_patches(fx,car,wheels,.15)
	check(fx.sources.is_empty() and not fx.batches[0].visible,"reset cannot draw a connecting trail")
	wheels.placement_changed = false
	car.ghost = true
	_patches(fx,car,wheels,.35)
	check(not fx.batches[0].visible,"ghosts never emit")
	car.ghost = false
	_place(car,120.,0.,0.)
	car.kap_r = -.72
	_patches(fx,car,wheels,.25)
	check(not fx.batches[0].visible,"braking at rest cannot create smoke")
	car.kap_r = .91
	car.throttle = 1.
	_patches(fx,car,wheels,.25)
	check(fx.batches[0].visible,"driven tyre can spin at rest")
	fx.reset_session()
	check(fx.sources.is_empty() and fx.batches.all(func(b): return not b.visible and b.multimesh.visible_instance_count == 0),"restart clears all sources and slots")


func _parity(fx: Spray, car: NativeVehicle, wheels: Dictionary) -> void:
	var observer := NativeVehicle.new(car.spec,car.track)
	for quality: String in ["low","medium","high","cinematic"]:
		fx.configure(quality)
		for terrain in ["lock","soil","spin","corner"]:
			_place(car,451.,10.74 if terrain=="soil" else 0.,31.)
			_support(wheels,car)
			if terrain=="lock": car.kap_r = -.43
			if terrain=="spin": car.kap_r = .18
			if terrain=="corner": car.af_rel = .14
			observer.pos = car.pos - car.forward*18.
			fx.reset_session()
			_patches(fx,car,wheels,.35)
			var mist := fx.batches[0].cursor
			var bits := fx.batches[1].cursor
			var last_seed := fx.rng.state
			var colour := fx.batches[0].multimesh.get_instance_color(0)
			var title: String = quality+" "+terrain
			check(mist>0 and (bits>0)==(terrain=="soil"),title+" responds to tyre contact")
			fx.reset_session()
			for i in 21:
				fx.advance(DT)
				fx.sample_car(car,wheels,observer,DT)
			check(fx.batches[2].cursor==mist and fx.batches[3].cursor==bits and fx.rng.state==last_seed,title+" same births for a nearby rival")
			check(fx.batches[2].multimesh.get_instance_color(0)==colour,title+" same colour and opacity")
			check(not fx.batches[0].visible and not fx.batches[1].visible,title+" no player effect leaks into comparison")
			fx.reset_session()
	# Time-trial ghosts are not participants. An interpolated online car is.
	_place(car,110.,0.,22.)
	_support(wheels,car)
	observer.pos = car.pos - car.forward*12.
	car.ghost = true
	car.kap_r = -.38
	fx.sample_car(car,wheels,observer,DT)
	check(not fx.batches[2].visible,"unconnected ghost remains clean")
	car.remote = true
	for i in 6:
		fx.advance(DT)
		fx.sample_car(car,wheels,observer,DT)
	check(fx.batches[2].visible,"remote participant can smoke")
	car.remote_parked = true
	var before := fx.batches[2].cursor
	for i in 12:
		fx.advance(DT)
		fx.sample_car(car,wheels,observer,DT)
	check(fx.batches[2].cursor==before and fx.sources.is_empty(),"stale network pose stops emitting")
	car.remote_parked = false
	car.ghost = false
	car.remote = false
	fx.reset_session()


func _smoke_stream(fx: Spray, car: NativeVehicle) -> void:
	# Reproduce the light inside tyre at 66 km/h in the industrial zone.
	# A weaker contact should lose opacity, not leave isolated puffs.
	var speed := 66./3.6
	_place(car,120.,0.,speed)
	for quality: String in ["low","cinematic"]:
		fx.configure(quality)
		for hz: int in [30,60,120]:
			var dt := 1./hz
			var dose := 0.
			for power: float in [.19,.9]:
				fx.reset_session()
				var source := Spray.Source.new()
				var patch := source.patches[3]
				patch.input.axis=car.forward
				var batch := fx.batches[0]
				var at := car.pos
				var previous_birth := -1.
				var mass := 0.
				var linked := true
				var gap := 0.
				for frame in hz/2:
					at+=car.forward*speed*dt
					fx.clock+=dt
					fx._emit_patch(source,car,3,0,Spray.Ground.TARMAC,at,power,speed,1.,dt)
				for i in batch.count:
					var x := batch.pool[i]
					var span := Vector3(x.data.r,x.data.g,x.data.b)
					if i>0:
						linked=linked and span.dot(car.forward)>0. and x.birth>previous_birth
						gap=maxf(gap,speed*(x.birth-previous_birth))
					else:
						linked=linked and span==Vector3.ZERO
					previous_birth=x.birth
					mass+=x.tint.a
				var tag := "%s %d Hz, %.2f slip work" % [quality,hz,power]
				check(linked and batch.count>=7 and gap<(1.36 if quality=="low" else .89),tag+" continuous motion-aligned deposits")
				if dose>0.:check(mass>dose*2.,tag+" higher work increases opacity")
				dose=mass
				var first := batch.count
				fx.clock+=dt
				fx._emit_patch(source,car,3,0,Spray.Ground.TARMAC,at+Vector3.RIGHT*50.,power,speed,1.,dt)
				var fresh := batch.pool[first].data
				check(Vector3(fresh.r,fresh.g,fresh.b)==Vector3.ZERO,tag+" no smoke bridge after correction")
	fx.reset_session()


func _crowd(fx: Spray, player: NativeVehicle, wheels: Dictionary) -> void:
	fx.reset_session()
	_place(player,80.,0.,34.)
	_support(wheels,player)
	var group: Array[NativeVehicle] = []
	for i in 7:
		var rival := NativeVehicle.new(player.spec,player.track)
		_place(rival,80.,0.,34.)
		rival.kap_r = -.43
		group.append(rival)
	for i in 60:
		fx.advance(DT)
		for rival in group: fx.sample_car(rival,wheels,player,DT)
	var mist := fx.batches[2]
	check(is_equal_approx(mist.allowance,1.),"seven simultaneous rear locks keep full density")
	check(mist.multimesh.visible_instance_count > Spray.CAP[fx.tier]*2 and mist.multimesh.visible_instance_count < mist.multimesh.instance_count,"pack preserves fading tails within a fixed budget")
	check(fx.batches[0].allowance == 1. and not fx.batches[0].visible,"rivals cannot consume player reserve")
	player.kap_r = -.43
	_patches(fx,player,wheels,.3)
	check(fx.batches[0].visible and fx.batches[2].visible,"player and rival trails coexist")
	for frame in 130: fx.advance(DT)
	check(fx.batches.all(func(b):return not b.visible and b.allowance == 1.), "idle batches recover and stop drawing")
	fx.reset_session()


func _surface_tests(fx: Spray, car: NativeVehicle, wheels: Dictionary) -> void:
	var road: NativeTrack = car.track
	var start := 451. if road.id == "apex-park" else 80.
	var offset := 10.74 if road.id == "apex-park" else road.half_width+road.kerb_width+1.6
	_place(car,start,offset,31.)
	_support(wheels,car)
	_patches(fx,car,wheels,.3)
	check(fx.batches[0].visible,road.id+" shoulder haze at speed without slip")
	check(fx.batches[1].visible == (road.id != "port-aurora"),road.id+" no gravel on a concrete apron")
	if road.id == "apex-park":
		check(fx._ground({"surface_kind":&"apron","lateral":10.9,"s":451.}) == Spray.Ground.GRAVEL, "inside tapered gravel trap")
		check(fx._ground({"surface_kind":&"apron","lateral":-10.9,"s":451.}) == Spray.Ground.TURF, "grass opposite trap")
		check(fx._ground({"surface_kind":&"kerb","lateral":8.,"s":451.}) == Spray.Ground.KERB, "kerb wins over verge")
		var slot := fx.batches[0].cursor
		_place(car,start,0.,30.)
		_support(wheels,car)
		_patches(fx,car,wheels,.15)
		check(fx.batches[0].cursor != slot, "brief dirt release on re-entry")
		_patches(fx,car,wheels,2.4)
		check(not fx.batches[0].visible and fx.sources.is_empty(), "clean tyres after re-entry")
	fx.reset_session()
	_place(car,77.,0.,34.)
	_support(wheels,car)
	car.ar_rel = .37
	_patches(fx,car,wheels,.35,30)
	var at_30 := fx.batches[0].cursor
	fx.reset_session()
	_patches(fx,car,wheels,.35,120)
	check(at_30 > 0 and absi(at_30-fx.batches[0].cursor) <= 3,road.id+" slip sample rate independent of fps")
	fx.reset_session()
	var other := NativeVehicle.new(car.spec,road)
	other.pos = car.pos
	for frame in 22:
		fx.advance(DT)
		fx.sample_car(car,wheels,other,DT)
	check(fx.batches[2].visible and not fx.batches[0].visible,road.id+" rival has separate slots")
	other.pos += Vector3(180,0,0)
	var last := fx.batches[2].cursor
	fx.sample_car(car,wheels,other,.1)
	check(fx.batches[2].cursor == last and fx.sources.is_empty(),"distant car culled")
	_place(car,77.,road.apron-.75,28.)
	_support(wheels,car)
	var outward := Vector3(road.rx[car.surface.index],0.,road.rz[car.surface.index])
	car.wall_contact = car.pos+outward*1.05
	car.wall_impact = .8
	# Local contacts belong to 06A. Only a stock network replica uses the legacy impulse.
	fx.reset_session()
	fx.sample_car(car,wheels,car,.001)
	check(fx.batches[1].cursor == 0,"no duplicate wall burst on the local solver")
	car.network_stock = true
	fx.reset_session()
	fx.sample_car(car,wheels,car,.001)
	var burst := fx.batches[1].cursor
	var origin := fx._impact_origin(car,-outward)
	var across := absf(car.surface.lateral)+outward.dot(origin-car.pos)
	check(across>road.apron-.10 and across<road.apron,"wide car contact clipped to the inside of the barrier")
	# The headless renderer has no MultiMesh transform readback.
	if DisplayServer.get_name() != "headless":
		var outermost := -INF
		for bit in burst:
			var at := fx.batches[1].multimesh.get_instance_transform(bit).origin
			outermost = maxf(outermost,outward.dot(at-car.pos))
		check(outermost>.60 and outermost<.75,"sparks start on the track side of the barrier")
	fx.sample_car(car,wheels,car,.001)
	check(burst > 4 and fx.batches[1].cursor == burst,"one burst for one impact")
	car.network_stock = false
	for quality: String in ["low","medium","high","cinematic"]:
		fx.configure(quality)
		fx.reset_session()
		_patches(fx,car,wheels,2.7)
		var count := fx.batches[0].multimesh.visible_instance_count
		check(count>0 and count<=Spray.CAP[fx.tier] and fx.get_child_count()==4,"bounded batches "+quality)
		var rate := fx.density
		fx.advance(DT,3)
		check(fx.density < rate,"frame pressure scales down "+quality)
	fx.reset_session()


func _shapes(fx: Spray) -> void:
	var cloud := fx.batches[0].multimesh.mesh
	var chip := fx.batches[1].multimesh.mesh
	check(cloud==fx.batches[2].multimesh.mesh and chip==fx.batches[3].multimesh.mesh,"all vehicles use the same two shapes")
	var outline: PackedVector3Array = cloud.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var clearance := INF
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		clearance = minf(clearance,a.cross(b).length()/a.distance_to(b))
	check(outline.size()==8 and is_equal_approx(clearance,1.),"hull encloses the circular silhouette without clipping")
	check(chip.get_aabb().size.z>.6 and chip.surface_get_array_index_len(0)==24,"faceted debris has depth")


# Exercise both shader variants with the actual renderer. A single isolated
# volume must light the centre but never its rectangular bounding corners.
func _pixels(track: NativeTrack) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(320,240)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.position.z = 4.
	camera.fov = 52.
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	view.add_child(camera)
	var fx := Spray.new(track)
	view.add_child(fx)
	for quality: String in ["low","cinematic"]:
		fx.configure(quality)
		fx.reset_session()
		fx.batches[0].emit(Vector3.ZERO,Vector3.ZERO,.65,1.,1.,Color.WHITE,.5)
		for frame in 2: await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var lit := 0
		var probe := Vector2i.ZERO
		var outside := 0
		for row in range(0,240,2):
			for col in range(0,320,2):
				if image.get_pixel(col,row).r < .019: continue
				lit += 1
				probe = Vector2i(col,row)
				if Vector2((col-165.)/54.,(row-116.)/38.).length_squared()>1.: outside += 1
		check(lit>120 and outside==0,quality+" rounded plume in a rendered frame")
		fx.advance(2.)
		for frame in 2: await RenderingServer.frame_post_draw
		check(view.get_texture().get_image().get_pixelv(probe).r<.019,quality+" no residue after expiry")
	view.free()


func run() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var park := _venue("apex-park")
	for spec: Dictionary in catalog.cars:
		_fleet(spec,park)
	var wheels := {"corners":{}, "geometry":{"wheel_radius":.34}}
	for tag in Spray.TAGS:
		var wheel := Node3D.new()
		root.add_child(wheel)
		wheels.corners[tag] = {"pivot":wheel, "road_cache":{}}
	for id: String in ["apex-park","port-aurora","sierra-alta","drag-strip"]:
		var track := park if id == "apex-park" else _venue(id)
		var car := NativeVehicle.new(catalog.cars[0],track)
		var fx := Spray.new(track)
		root.add_child(fx)
		if track == park:
			_shapes(fx)
			_lifecycle(fx,car,wheels)
			_parity(fx,car,wheels)
			_smoke_stream(fx,car)
			_crowd(fx,car,wheels)
		_surface_tests(fx,car,wheels)
		fx.free()
	for tag in Spray.TAGS: wheels.corners[tag].pivot.free()
	if DisplayServer.get_name() != "headless": await _pixels(park)
	print("Wheel spray: ",checks," checks, ",failures," failures, ",catalog.cars.size()," vehicles")
	quit(1 if failures>0 else 0)
