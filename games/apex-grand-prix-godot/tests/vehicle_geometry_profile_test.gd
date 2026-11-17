extends SceneTree
## Real imported-rig/NativeTrack CPU regression; no renderer or physics edits.
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const Simulation = preload("res://scripts/driving/native_race.gd")

class ProfileTrack extends "res://scripts/driving/native_track.gd":
	var force_global := false
	var global_scans := 0
	var local_scans := 0
	var nearest_usec := 0
	var project_calls := 0
	var repeated_points := 0
	var point_batch := {}
	func project(x: float, z: float, hint: int = -1) -> Dictionary:
		if project_calls%8==0: point_batch.clear()
		var point := Vector2(x,z)
		if point_batch.has(point): repeated_points+=1
		point_batch[point]=true
		project_calls+=1
		return super.project(x,z,hint)
	func nearest(x: float, z: float, hint: int = -1) -> int:
		if force_global: hint=-1
		if hint<0: global_scans+=1
		else: local_scans+=1
		var started := Time.get_ticks_usec()
		var result := super.nearest(x,z,hint)
		nearest_usec+=Time.get_ticks_usec()-started
		return result
	func reset_counts() -> void:
		global_scans=0
		local_scans=0
		nearest_usec=0
		project_calls=0
		repeated_points=0
		point_batch.clear()

var checks := 0
var failures := 0

func check(value: bool, message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars[0]
	var data: Dictionary=catalog.tracks[0]
	for entry in catalog.tracks:
		if entry.id=="apex-park": data=entry
	var track := ProfileTrack.new(data)
	var reference := ProfileTrack.new(data)
	reference.force_global=true
	var packed := load("res://assets/cars/aurora-player.glb") as PackedScene
	check(packed!=null,"The production Aurora rig imports for the CPU regression")
	if packed==null:
		quit(failures)
		return
	var carrier := Node3D.new()
	var reference_carrier := Node3D.new()
	root.add_child(carrier)
	root.add_child(reference_carrier)
	var model := packed.instantiate() as Node3D
	var reference_model := packed.instantiate() as Node3D
	carrier.add_child(model)
	reference_carrier.add_child(reference_model)
	var state: Dictionary=Geometry.bind(model,spec)
	var reference_state: Dictionary=Geometry.bind(reference_model,spec)
	check(state.geometry.authored,"The CPU regression exercises the authored presentation path")
	var race=Simulation.create(spec,data,{"opponents":7,"skip_countdown":true,"seed":31})
	var elapsed_usec := 0
	var reference_elapsed_usec := 0
	var maximum_pose_error := 0.0
	var maximum_travel_error := 0.0
	var frames := 24
	for frame in range(frames):
		race.step(1.0/60.0,{"throttle":0.75,"brake":0.0,"steer":0.15 if frame>12 else 0.0})
		for car in race.cars:
			carrier.position=car.pos
			carrier.rotation=Vector3(car.g_pitch,-car.yaw,car.g_roll)
			reference_carrier.transform=carrier.transform
			var started := Time.get_ticks_usec()
			Geometry.apply(state,car,1.0/60.0,track)
			elapsed_usec+=Time.get_ticks_usec()-started
			started=Time.get_ticks_usec()
			Geometry.apply(reference_state,car,1.0/60.0,reference)
			reference_elapsed_usec+=Time.get_ticks_usec()-started
			maximum_pose_error=maxf(maximum_pose_error,state.model.transform.origin.distance_to(reference_state.model.transform.origin))
			for axis in [0,1,2]: maximum_pose_error=maxf(maximum_pose_error,state.model.basis[axis].distance_to(reference_state.model.basis[axis]))
			for tag in Geometry.TAGS:
				maximum_travel_error=maxf(maximum_travel_error,absf(float(state.corners[tag].travel)-float(reference_state.corners[tag].travel)))
				maximum_pose_error=maxf(maximum_pose_error,state.corners[tag].pivot.global_position.distance_to(reference_state.corners[tag].pivot.global_position))
	check(track.global_scans==0,"Valid physics surface indices must never trigger a full-route presentation scan")
	check(track.local_scans>0,"The real authored rig must still sample measured wheel road heights")
	check(maximum_pose_error<0.000001 and maximum_travel_error<0.000001,"Hinted sampling preserves the old global-search body and wheel pose within 1 micrometre")
	var report := {"frames":frames,"cars":race.cars.size(),"track_samples":track.n,"global_scans":track.global_scans,"local_scans":track.local_scans,"nearest_ms":track.nearest_usec/1000.0,"apply_ms_per_eight_cars":elapsed_usec/1000.0/frames,"reference_global_scans":reference.global_scans,"reference_nearest_ms":reference.nearest_usec/1000.0,"reference_apply_ms_per_eight_cars":reference_elapsed_usec/1000.0/frames,"maximum_pose_error_m":maximum_pose_error,"maximum_travel_error_m":maximum_travel_error}
	print("VEHICLE_GEOMETRY_PROFILE ",JSON.stringify(report))
	print("VEHICLE_GEOMETRY_EXACT_ROAD_REPEATS ",track.repeated_points,"/",track.project_calls)
	var phase_usec := {"body":0,"corners":0,"links":0}
	for iteration in range(64):
		var started := Time.get_ticks_usec()
		Geometry._fit_body_pose(state,race.cars[-1],track,race.cars[-1].surface.index)
		phase_usec.body+=Time.get_ticks_usec()-started
		started=Time.get_ticks_usec()
		Geometry._apply_corner_kinematics(state,race.cars[-1].steer)
		phase_usec.corners+=Time.get_ticks_usec()-started
		started=Time.get_ticks_usec()
		Geometry._apply_links(state)
		phase_usec.links+=Time.get_ticks_usec()-started
	print("VEHICLE_GEOMETRY_PHASE_USEC ",JSON.stringify(phase_usec)," iterations=64 links=",state.links.size())
	check(absf((float(state.solved_angles.fl)+float(state.solved_angles.fr))*0.5+float(race.cars[-1].steer))<0.00000001,"The production rack reaches the existing Newton tolerance without float32 rack quantization")
	var maximum_road_error := 0.0
	var road_samples := 0
	for entry in catalog.tracks:
		var local_track := ProfileTrack.new(entry)
		var global_track := ProfileTrack.new(entry)
		global_track.force_global=true
		# Include both sides of every route, hills, sharp turns and index wrap.
		for index in range(0,local_track.n,29):
			var frame: Dictionary=local_track.at(float(index))
			for corner in [Vector2(-0.8,-1.3),Vector2(-0.8,1.3),Vector2(0.8,-1.3),Vector2(0.8,1.3)]:
				var x: float=frame.x+frame.rx*corner.x+frame.tx*corner.y
				var z: float=frame.z+frame.rz*corner.x+frame.tz*corner.y
				maximum_road_error=maxf(maximum_road_error,absf(float(local_track.project(x,z,index).y)-float(global_track.project(x,z).y)))
				road_samples+=1
		check(local_track.global_scans==0,"Valid physics hints stay local across "+str(entry.id))
	check(maximum_road_error<0.000001,"Hinted wheel-height sampling matches full-route projection across every shipped track within 1 micrometre")
	print("VEHICLE_GEOMETRY_ROAD_PARITY samples=",road_samples," maximum_height_error_m=",maximum_road_error)
	# A bound parent may still animate: cached parent frames must observe its
	# exact current transform rather than pinning links to their bind-time pose.
	var link: Dictionary=state.links[0]
	var moving_parent := Node3D.new()
	state.model.add_child(moving_parent)
	link.node.reparent(moving_parent)
	state=Geometry.bind(model,spec)
	Geometry.apply(state,race.cars[-1],0.0,track)
	var expected_link: Transform3D=Geometry._relative(link.node,state.model)
	moving_parent.transform=Transform3D(Basis.from_euler(Vector3(0.03,-0.02,0.01)),Vector3(0.01,0.02,-0.01))
	Geometry.apply(state,race.cars[-1],0.0,track)
	var moved_link: Transform3D=Geometry._relative(link.node,state.model)
	check(moved_link.origin.distance_to(expected_link.origin)<0.000001 and moved_link.basis.is_equal_approx(expected_link.basis),"An animated imported parent cannot invalidate the intended model-space link pose")
	# Dictionary telemetry in the workshop can omit surface; its road fallback
	# remains available. Older rigs now share basic road-contact presentation.
	track.reset_counts()
	Geometry.apply(state,{"pitch":0.0,"roll":0.0,"body_drop":0.0},0.016,track)
	check(track.global_scans>0,"A caller without a physics surface retains the measured-road fallback")
	var old_packed := load("res://assets/cars/nord.glb") as PackedScene
	if old_packed:
		var legacy := old_packed.instantiate() as Node3D
		carrier.add_child(legacy)
		var legacy_state: Dictionary=Geometry.bind(legacy,catalog.cars.filter(func(entry):return entry.id=="nord")[0])
		check(not legacy_state.geometry.authored,"The real older car exercises legacy presentation")
		track.reset_counts()
		Geometry.ground_carrier(carrier,legacy_state,race.player,track)
		Geometry.apply(legacy_state,race.player,0.016,track)
		check(track.global_scans==0 and track.local_scans>0,"Legacy presentation uses bounded hinted road queries for basic wheel contact")
		var contact_error:=0.0
		for corner:Dictionary in legacy_state.corners.values():
			var point:Vector3=corner.pivot.global_position
			var height:float=Geometry.RenderedRoad.sample(track,point.x,point.z,race.player.surface.index).y
			contact_error=maxf(contact_error,absf(point.y-float(legacy_state.geometry.wheel_radius)-height))
		check(contact_error<.003,"Actual older rig tyres meet the rendered surface within3mm")
	carrier.free()
	reference_carrier.free()
	print("VEHICLE_GEOMETRY_PROFILE_TEST ",checks," checks, ",failures," failures")
	quit(failures)
