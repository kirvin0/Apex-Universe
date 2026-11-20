extends RefCounted
## Presentation only. Positions use the existing road frame and grass-bank profile.

const MODULES := "res://assets/tracks/apex-park-venue.glb"
const BANK_OFFSETS := [12.7, 19.0, 30.0, 46.0, 68.0, 100.0]
const BANK_DROP := [0.002, 0.035, 0.11, 0.30, 0.63, 1.0]
const CELL_METRES := 180.0
const VENUES := [
	# Track station, lateral position, module and span along the road.
	[18, 23, "Hospitality", 8], [29, 24, "Hospitality", 8], [43, 25, "Hospitality", 8],
	[2599, -17, "SectorBoard", 7], [314, 18, "MarshalPost", 5],
	[585, -17, "SectorBoard", 7], [611, -17, "MarshalPost", 5],
	[735, 17, "MarshalPost", 5], [758, 18, "SectorBoard", 7],
	[945, -18, "MarshalPost", 5], [1055, 20, "SectorBoard", 7],
	[1200, 17, "MarshalPost", 5], [1266, -22, "SectorBoard", 7],
	[1408, -19, "MarshalPost", 5], [1444, 17, "SectorBoard", 7],
	[1610, 18, "MarshalPost", 5], [1760, -19, "SectorBoard", 7],
	[1910, 18, "MarshalPost", 5], [2050, -20, "SectorBoard", 7],
	[2220, 18, "MarshalPost", 5], [2368, -18, "SectorBoard", 7],
	[2378, -18, "MarshalPost", 5], [2515, 19, "MarshalPost", 5],
]


static func attach(circuit: Node3D, track, quality: String) -> Dictionary:
	var source := load(MODULES) as PackedScene
	if source == null:
		push_error("APEX Park venue modules are unavailable")
		return {}
	var prototypes := source.instantiate()
	var meshes: Dictionary = {}
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = false
	finish.roughness = .79
	finish.metallic_specular = .25
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	for prototype: MeshInstance3D in prototypes.find_children("*", "MeshInstance3D", true, false):
		var mesh := prototype.mesh as ArrayMesh
		mesh.surface_set_material(0, finish)
		meshes[str(prototype.name)] = mesh
	prototypes.free()
	var venue := Node3D.new()
	venue.name = "APEXParkVenue"
	circuit.add_child(venue)
	var old_leg := circuit.find_child("Mesh_015", true, false) as MeshInstance3D
	if old_leg and meshes.has("Gantry"):
		var old_arch := old_leg.get_parent() as Node3D
		var arch_pose := venue.global_transform.affine_inverse() * old_arch.global_transform
		_add_mesh(venue, "Gantry", meshes.Gantry, arch_pose)
		_install_start_lights(venue, arch_pose)
		old_arch.hide()

	var tower := circuit.find_child("Mesh_046", true, false) as MeshInstance3D
	if tower:
		var tower_pose := venue.global_transform.affine_inverse() * tower.global_transform
		# The cabin's long side faces the circuit. Fit mullions to that face.
		var facade := Transform3D(Basis(Vector3.UP, PI/2).scaled_local(Vector3(1.54, 1, 1.48)), Vector3.ZERO)
		_add_mesh(venue, "ControlCladding", meshes.ControlCladding, tower_pose * facade)
	for entry in [["Mesh_027", 75.0], ["Mesh_033", 64.0]]:
		var roof := circuit.find_child(entry[0], true, false) as MeshInstance3D
		if roof:
			var stand := roof.get_parent() as Node3D
			var pose := venue.global_transform.affine_inverse() * stand.global_transform
			var module_pose := Transform3D(Basis.IDENTITY, Vector3(7.9, 0, -float(entry[1])-3.0))
			_add_mesh(venue, "StandEnd", meshes.StandEnd, pose * module_pose)

	var batches: Dictionary = {}
	var paddock := circuit.find_child("Mesh_035", true, false) as MeshInstance3D
	if paddock:
		var building := paddock.get_parent() as Node3D
		var pose := venue.global_transform.affine_inverse() * building.global_transform
		for bay in range(12):
			var offset := Vector3(-8.48, 0, -67.1+bay*12.20)
			_queue(batches, "PitBay", pose * Transform3D(Basis(Vector3.UP, PI/2), offset))
	var rng := RandomNumberGenerator.new()
	rng.seed = 21357
	for entry in VENUES:
		var pose := _roadside(track, entry[0], entry[1], true)
		if _clear_of_course(track, pose.origin, 16.0):
			_queue(batches, entry[2], pose)
	# Flag groups punctuate the spectator areas and individual corner approaches.
	for station: float in [3.0, 45.0, 306.0, 614.0, 740.0, 955.0, 1230.0, 1413.0, 1608.0, 1905.0, 2210.0, 2362.0, 2540.0]:
		for i in range(3):
			var side := 1.0 if int(station) % 2 != 0 else -1.0
			var transform := _roadside(track, station + i*8.0, side*(15.6+i*.4), true)
			transform.basis = transform.basis.rotated(Vector3.UP, rng.randf_range(-.32, .32))
			if _clear_of_course(track, transform.origin, 14.4):
				_queue(batches, "Banner", transform)
	for station in range(0, track.n, 18):
		for side: float in [-1.0, 1.0]:
			var brace := _roadside(track, float(station), side*track.apron, true)
			brace.origin.y = track.py[station]+1.20
			_queue(batches, "FenceBracket", brace)
	_scatter_landscape(track, batches, rng)
	var count := 0
	for key: String in batches:
		var batch: Dictionary = batches[key]
		var name: String = batch.name
		var poses: Array[Transform3D] = batch.poses
		var landscape := meshes.has(name+"Far")
		if landscape and quality == "low":
			_add_instances(venue, key, meshes[name+"Far"], poses, 0.0, 0.0)
		else:
			var lod_distance := 115.0 if name in ["Shrub", "Rock"] else 205.0
			var near_limit := lod_distance if landscape else 165.0 if name == "FenceBracket" else 0.0
			_add_instances(venue, key, meshes[name], poses, 0.0, near_limit)
			if landscape:
				_add_instances(venue, key+"_far", meshes[name+"Far"], poses, lod_distance, 0.0 if name in ["Oak", "Fir"] else 390.0)
		count += poses.size()
	return {"props": count, "batches": venue.get_child_count(), "modules": meshes.size()}


static func _scatter_landscape(track, batches: Dictionary, rng: RandomNumberGenerator) -> void:
	for station in range(26, track.n, 7):
		# Denser groves at specific turns, with open views between them.
		var density := .38 + .24*sin(station*.029) + .18*sin(station*.011+1.9)
		for side: float in [-1.0, 1.0]:
			if station < 310 or rng.randf() > density:
				continue
			var offset := rng.randf_range(19.0, 48.0)*side
			var pose := _roadside(track, station+rng.randf_range(-2.5, 2.5), offset)
			if not _clear_of_course(track, pose.origin, 17.0):
				continue
			var chance := rng.randf()
			var name := "Oak" if chance < .25 else "Fir" if chance < .48 else "Shrub" if chance < .86 else "Rock"
			var size := rng.randf_range(.64, 1.62)
			pose.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(size, size*rng.randf_range(.85, 1.1), size))
			pose.origin.y -= .17 if name in ["Oak", "Fir"] else .08
			_queue(batches, name, pose)
	# Tall trees frame the approach to the arch. Keep them behind the fences.
	for entry in [[2617, -21, 1.43], [2636, -20, 1.62], [2648, -25, 1.22], [8, 32, 1.34], [52, 32, 1.32], [66, 44, 1.52]]:
		var pose := _roadside(track, entry[0], entry[1])
		pose.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE*float(entry[2]))
		_queue(batches, "Oak", pose)


static func _roadside(track, station: float, offset: float, face_track: bool = false) -> Transform3D:
	var frame: Dictionary = track.at(station)
	var position := Vector3(frame.x+frame.rx*offset, frame.y, frame.z+frame.rz*offset)
	var distance := absf(offset)
	for i in range(1, BANK_OFFSETS.size()):
		if distance <= BANK_OFFSETS[i]:
			var blend := clampf(inverse_lerp(BANK_OFFSETS[i-1], BANK_OFFSETS[i], distance), 0, 1)
			position.y -= lerpf(BANK_DROP[i-1], BANK_DROP[i], blend)*(float(frame.y)+25.0)
			break
	var heading := atan2(float(frame.tx), float(frame.tz))
	if face_track:
		heading += -PI/2 if offset > 0 else PI/2
	return Transform3D(Basis(Vector3.UP, heading), position)


static func _clear_of_course(track, position: Vector3, clearance: float) -> bool:
	var nearest: int = track.nearest(position.x, position.z)
	return Vector2(position.x-track.px[nearest], position.z-track.pz[nearest]).length_squared() > clearance*clearance


static func _queue(batches: Dictionary, name: String, pose: Transform3D) -> void:
	var key := "%s_%d_%d" % [name, floori(pose.origin.x/CELL_METRES), floori(pose.origin.z/CELL_METRES)]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"name": name, "poses": poses}
	batches[key].poses.append(pose)


static func _add_mesh(parent: Node3D, name: String, mesh: Mesh, pose: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.transform = pose
	parent.add_child(node, true)


static func _install_start_lights(parent: Node3D, pose: Transform3D) -> void:
	var lens := BoxMesh.new()
	lens.size = Vector3(.41, .21, .028)
	var lamp_surface := StandardMaterial3D.new()
	lamp_surface.albedo_color = Color("ff3239")
	lamp_surface.emission_enabled = true
	lamp_surface.emission = Color("ff181d")
	lamp_surface.emission_energy_multiplier = 1.3
	lens.material = lamp_surface
	var poses: Array[Transform3D] = []
	for index in range(5):
		var x := -1.6+index*.8
		for side: float in [-1.0, 1.0]:
			poses.append(pose * Transform3D(Basis.IDENTITY, Vector3(x, 9.34, side*.733)))
	var lamps := _add_instances(parent, "GantryStartLights", lens, poses, 0.0, 0.0)
	lamps.multimesh.visible_instance_count = 0


static func _add_instances(parent: Node3D, name: String, mesh: Mesh, poses: Array[Transform3D], begin: float, end: float) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = poses.size()
	for index in poses.size():
		multimesh.set_instance_transform(index, poses[index])
	var node := MultiMeshInstance3D.new()
	node.name = name
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	parent.add_child(node)
	return node
