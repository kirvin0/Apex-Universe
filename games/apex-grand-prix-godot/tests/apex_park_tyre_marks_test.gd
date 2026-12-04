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
			if absf(point.y-float(contact.y)-.017) > .004 or absf(float(contact.lateral)) > track.half_width:
				bad_vertices += 1
	check(visible_vertices > 80 and bad_vertices == 0, "The uploaded mesh follows the rendered asphalt at both tyre edges")
	var deposits: int = marks.sequence
	car.vx = 0.0
	car.vz = 0.0
	_drive(car, carrier, binding, marks, {}, 24)
	check(marks.sequence == deposits and not marks.cells.is_empty(), "Rubber should remain when the car stops and releases the brake")
	_place(car, track.at(400.0), track.half_width+1.8, 24.0)
	_drive(car, carrier, binding, marks, {"handbrake": true}, 22)
	check(marks.sequence == deposits, "Reset jumps, kerbs and gravel must not generate an asphalt ribbon")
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
