extends SceneTree

const MARKS = preload("res://scripts/presentation/apex_park_tyre_marks.gd")
const ROAD = preload("res://scripts/presentation/rendered_road.gd")
const GEOMETRY = preload("res://scripts/presentation/vehicle_geometry.gd")
const AUDIO = preload("res://scripts/audio/native_audio_model.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park.json"))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var track := NativeTrack.new(raw)
	ROAD.configure(track, raw)
	var spec: Dictionary = catalog.cars.filter(func(entry): return entry.id == "aurora")[0]
	var car := NativeVehicle.new(spec, track)
	var carrier := Node3D.new()
	root.add_child(carrier)
	var model := (load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate() as Node3D
	carrier.add_child(model)
	var binding := GEOMETRY.bind(model, spec)
	var marks := MARKS.new(track)
	root.add_child(marks)
	_place(car, track.at(120.0), 0.0, 25.0)
	_drive(car, carrier, binding, marks, {}, 24)
	check(marks.sequence == 0, "A rolling car with grip should not leave skid marks")
	var loudest := 0.0
	for i in 54:
		_drive(car, carrier, binding, marks, {"handbrake": true, "steer": .16}, 1)
		loudest = maxf(loudest, AUDIO.tyre_slip_levels(car).y)
	check(loudest > .25 and marks.sequence > 24, "Physical handbrake slip must produce both tyre squeal and new rubber")
	var visible_vertices := 0
	var bad_vertices := 0
	for cell: Dictionary in marks.cells.values():
		var mesh: ArrayMesh = cell.node.mesh
		if mesh.get_surface_count() == 0:
			continue
		var arrays := mesh.surface_get_arrays(0)
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var contact := ROAD.sample(track, point.x, point.z)
			visible_vertices += 1
			if absf(point.y-float(contact.y)-MARKS.ROAD_LIFT) > .004 or absf(float(contact.lateral)) > track.half_width:
				bad_vertices += 1
	check(visible_vertices > 80 and bad_vertices == 0, "The uploaded mesh follows the rendered asphalt at both tyre edges")
	var deposits: int = marks.sequence
	car.vx = 0.0
	car.vz = 0.0
	_drive(car, carrier, binding, marks, {}, 24)
	check(marks.sequence == deposits and not marks.cells.is_empty(), "Rubber should remain when the car stops and releases the brake")
	_place(car, track.at(400.0), track.half_width+track.kerb_width+2.3, 24.0)
	_drive(car, carrier, binding, marks, {"handbrake": true}, 22)
	check(marks.sequence == deposits, "Reset jumps and off-road travel must not generate an asphalt ribbon")
	car.ghost = true
	_place(car, track.at(135.0), 0.0, 26.0)
	_drive(car, carrier, binding, marks, {"handbrake": true}, 24)
	check(marks.sequence == deposits, "Ghosts must leave the asphalt untouched")
	marks.reset_session()
	check(marks.cells.is_empty() and marks.sequence == 0, "Starting a new race clears previous deposits")

	# Three simultaneous dirty cells represent rivals braking in separate
	# sectors. The frame budget must smooth uploads, not drop strip data.
	for lane in 3:
		var x := 150.0*lane
		marks._add_strip([Vector3(x,0,0),Vector3(x+.2,0,0)],
			[Vector3(x,0,1),Vector3(x+.2,0,1)],.5,.5,0.0,1.0)
	marks.update_meshes(.1)
	check(marks.dirty.size() == 2, "Only one dirty rubber cell may upload per frame")
	marks.update_meshes(1.0/60.0)
	marks.update_meshes(1.0/60.0)
	var uploaded := 0
	for cell: Dictionary in marks.cells.values():
		if cell.node.mesh.get_surface_count() == 1: uploaded += 1
	check(uploaded == 3 and marks.dirty.is_empty(), "Deferred rubber cells upload without dropping any strip")
	marks.reset_session()
	check(marks.pending_uploads.is_empty(), "Race reset clears the outstanding upload queue")
	_check_patch_continuity(car, track)
	_check_other_venues(spec, carrier, binding)
	carrier.free()
	marks.free()
	print("APEX_PARK_TYRE_MARKS_TEST ", checks, " checks, ", failures, " failures; ", visible_vertices, " rendered vertices")
	quit(failures)


func _place(car: NativeVehicle, frame: Dictionary, offset: float, speed: float) -> void:
	car.place_at(frame.x+frame.rx*offset, frame.z+frame.rz*offset, NativeTrack.tangent_to_yaw(frame.tx, frame.tz))
	car.vx = frame.tx*speed
	car.vz = frame.tz*speed


func _drive(car: NativeVehicle, carrier: Node3D, binding: Dictionary, marks: Node3D, controls: Dictionary, frames: int) -> void:
	const DT := 1.0/60.0
	for i in frames:
		car.step(DT, controls)
		GEOMETRY.ground_carrier(carrier, binding, car, car.track)
		GEOMETRY.apply(binding, car, DT, car.track)
		marks.deposit(car, binding, car.pos)
		marks.update_meshes(DT)


func _check_other_venues(spec: Dictionary, carrier: Node3D, binding: Dictionary) -> void:
	for track_id in ["port-aurora", "sierra-alta", "drag-strip"]:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % track_id))
		var venue := NativeTrack.new(raw)
		ROAD.configure(venue, raw)
		var vehicle := NativeVehicle.new(spec, venue)
		var marks := MARKS.new(venue)
		root.add_child(marks)
		_place(vehicle, venue.at(120.0), 0.0, 25.0)
		_drive(vehicle, carrier, binding, marks, {"handbrake": true}, 30)
		check(marks.sequence > 12, "Handbrake lock-up must leave rubber on %s" % track_id)
		marks.free()


func _check_patch_continuity(car: NativeVehicle, track: NativeTrack) -> void:
	var marks := MARKS.new(track)
	root.add_child(marks)
	var wheel := Node3D.new()
	root.add_child(wheel)
	var geometry := {"wheel_radius": .34, "wheel_width": .24, "rear_wheel_width": .33}
	var binding := {"geometry": geometry, "corners": {}}
	for tag in MARKS.WHEELS:
		binding.corners[tag] = {"pivot": wheel, "road_cache": {}}
	var point := track.at(120.0)
	var direction := Vector3(point.tx, 0, point.tz)
	var start := Vector3(point.x, 0, point.z)
	car.ghost = false
	car.place_at(point.x, point.z, NativeTrack.tangent_to_yaw(point.tx,point.tz))
	car.vx = direction.x*35.0
	car.vz = direction.z*35.0
	car.kap_f = 0.0
	car.kap_r = -.95
	car.wheel_load_ratio.assign([1.0, 1.0, .35, 1.4])
	wheel.basis = Basis.looking_at(direction, Vector3.UP)
	for i in 4:
		_patch_position(wheel, track, start+direction*float(i), geometry.wheel_radius)
		marks.deposit(car, binding, car.pos)
	var history: Dictionary = marks.contacts[car.get_instance_id()]
	check(history.has(&"rl") and history.has(&"rr") and not history.has(&"fl") and not history.has(&"fr"), "Only the slipping axle leaves marks")
	check(float(history.rr.alpha) > float(history.rl.alpha)*2.0, "Outside tyre under load deposits more rubber than the unloaded tyre")
	check(history.rr.pair[0].distance_to(history.rr.pair[1]) > geometry.wheel_width, "Rear footprint uses its own authored width")
	var before := marks.sequence
	wheel.position.y += .25
	marks.deposit(car, binding, car.pos)
	_patch_position(wheel, track, start+direction*4.0, geometry.wheel_radius)
	marks.deposit(car, binding, car.pos)
	check(before == marks.sequence, "Airborne and first landing samples cannot draw a connecting segment")
	_patch_position(wheel, track, start+direction*5.0, geometry.wheel_radius)
	marks.deposit(car, binding, car.pos)
	check(marks.sequence > before, "Fresh wheel contact deposits new rubber after landing")
	before = marks.sequence
	_patch_position(wheel, track, start+direction*11.0, geometry.wheel_radius)
	marks.deposit(car, binding, car.pos)
	check(marks.sequence == before, "A six-metre jump at 60 Hz cannot bridge teleport endpoints")
	for dist in [11.0, 15.0]:
		_patch_position(wheel, track, start+direction*dist, geometry.wheel_radius)
		marks.deposit(car, binding, car.pos, .10)
	check(marks.sequence > before, "Four metres of ordinary travel at low frame rate keeps the ribbon connected")
	car.contact[1] = 0.0
	before = marks.sequence
	_patch_position(wheel, track, start+direction*16.0, geometry.wheel_radius)
	marks.deposit(car, binding, car.pos)
	check(marks.sequence == before and not marks.contacts.has(car.get_instance_id()), "Physical loss of axle load ends both rear marks")
	_check_kerb_transfer(car, track, marks, wheel, binding)
	wheel.free()
	marks.free()


func _patch_position(wheel: Node3D, track: NativeTrack, at: Vector3, radius: float) -> void:
	var road := ROAD.sample(track, at.x, at.z)
	wheel.position = Vector3(at.x, float(road.y)+radius, at.z)


func _check_kerb_transfer(car: NativeVehicle, track: NativeTrack, marks: Node3D, wheel: Node3D, binding: Dictionary) -> void:
	var station := 0.0
	for i in track.radius.size():
		if track.radius[i] < 160.0 and track.radius[(i+2)%track.radius.size()] < 160.0:
			station = float(i)*track.ds
			break
	var frame := track.at(station)
	var side := Vector3(frame.rx, 0, frame.rz)
	var start := Vector3(frame.x, 0, frame.z)
	var across := side*.10
	var kerb := start+side*(track.half_width+track.kerb_width*.5)
	var apron := start+side*(track.half_width+track.kerb_width+.5)
	var on_road: Array = marks._road_edges(start, across, frame.index)
	var on_kerb: Array = marks._road_edges(kerb, across, frame.index)
	check(on_road.size()==3 and on_kerb.size()==3 and on_kerb[2]<on_road[2], "Painted kerbs accept lighter rubber transfer than bare asphalt")
	check(marks._road_edges(apron, across, frame.index).is_empty(), "Apron beyond the kerb must break the ribbon")
	car.place_at(kerb.x,kerb.z,NativeTrack.tangent_to_yaw(frame.tx,frame.tz))
	car.vx = frame.tx*25.0
	car.vz = frame.tz*25.0
	car.kap_r = -.95
	var before: int = marks.sequence
	for i in 4:
		var step := track.at(station+i*.5)
		var pos := Vector3(step.x, 0, step.z) + Vector3(step.rx,0,step.rz)*(track.half_width+track.kerb_width*.5)
		_patch_position(wheel, track, pos, binding.geometry.wheel_radius)
		marks.deposit(car, binding, car.pos)
	check(marks.sequence > before, "A loaded and skidding wheel must deposit actual segments on the painted kerb")
