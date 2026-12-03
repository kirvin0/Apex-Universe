extends RefCounted
## Port Aurora scenery only. The authored road, kerbs, barriers and collision stay intact.

const CELL := 180.0
const INK := Color("23313a")
const STEEL := Color("566771")
const CONCRETE := Color("929b9a")
const SAFETY := Color("e6ad43")
# Distance references for the two high-speed approaches into the dockside
# complexes. The braking points themselves remain up to the driver.
const BRAKING_ZONES := [878.0, 2080.0]
const BOARD_DISTANCES := [150, 100, 50]
const BOARD_HEIGHT := 2.05
const BOARD_WIDTH := 2.30

static func attach(circuit: Node3D, track, quality: String) -> Dictionary:
	var venue := Node3D.new()
	venue.name = "PortAuroraVenue"
	circuit.add_child(venue)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.78
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var containers := [
		_container(Color("47768a"), material),
		_container(Color("b46e50"), material),
		_container(Color("c4a354"), material),
		_container(Color("657d70"), material),
	]
	var batches := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 740389
	# The near side of the opening straight is a working cargo yard. The sea
	# side remains open between the cranes so the waterfront is still visible.
	for station in range(85, 835, 23 if quality == "high" else 35):
		for lane in range(3 if quality == "high" else 2):
			var pose := _roadside(track, float(station) + rng.randf_range(-5.0, 5.0), -31.0 - lane * 12.0)
			if not track.clear_of_samples(pose.origin.x, pose.origin.z, 14.0):
				continue
			pose.origin.y = 1.38 + (2.78 if lane == 2 and station % 3 == 0 else 0.0)
			pose.basis = pose.basis.rotated(Vector3.UP, rng.randf_range(-0.08, 0.08))
			_queue(batches, "Container%d" % (posmod(station / 23 + lane, 4)), pose)
	# Continue the industrial language around the other three sides of the loop.
	for station in range(970, 2610, 45 if quality == "high" else 68):
		for side in [-1.0, 1.0]:
			var offset: float = side * (33.0 + rng.randf_range(0.0, 18.0))
			var pose := _roadside(track, float(station) + rng.randf_range(-6.0, 6.0), offset)
			if not track.clear_of_samples(pose.origin.x, pose.origin.z, 15.0):
				continue
			pose.origin.y = 1.38
			_queue(batches, "Container%d" % rng.randi_range(0, 3), pose)
			if rng.randf() < 0.36:
				var upper := pose
				upper.origin.y += 2.77
				_queue(batches, "Container%d" % rng.randi_range(0, 3), upper)
	var total := 0
	for key in batches:
		var entry: Dictionary = batches[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = containers[int(entry.kind)]
		multi.instance_count = entry.poses.size()
		for index in entry.poses.size():
			multi.set_instance_transform(index, entry.poses[index])
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = multi
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 560.0
		venue.add_child(node)
		total += multi.instance_count
	var crane := _crane(material)
	var pier := _pier(material)
	for station in [35.0, 190.0, 460.0, 735.0]:
		_add(venue, pier, _roadside(track, station, 43.0), "CargoPier", 700.0)
		_add(venue, crane, _roadside(track, station, 43.0), "QuaysideCrane", 900.0)
	for station in [1090.0, 1700.0, 2230.0]:
		var pose := _roadside(track, station, -59.0)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 35.0):
			_add(venue, crane, pose, "YardCrane", 850.0)
	var warehouse := _warehouse(material)
	for station in [320.0, 620.0, 1270.0, 1910.0, 2420.0]:
		var pose := _roadside(track, station, -51.0 if station < 900.0 else 52.0)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 28.0):
			_add(venue, warehouse, pose, "DockWarehouse", 720.0)
	var tanks := _tank_cluster(material)
	for station in [1040.0, 1510.0, 2060.0, 2510.0]:
		var pose := _roadside(track, station, 58.0)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 31.0):
			_add(venue, tanks, pose, "FuelDepot", 760.0)
	var lamp := _floodlight(material)
	for station in range(55, 2660, 105 if quality == "high" else 145):
		for side in [-1.0, 1.0]:
			var pose := _roadside(track, float(station), side * 21.5)
			if track.clear_of_samples(pose.origin.x, pose.origin.z, 12.0):
				_add(venue, lamp, pose, "Floodlight", 390.0)
	var ship := _freighter(material)
	_add(venue, ship, _roadside(track, 555.0, 96.0), "ContainerFreighter", 1100.0)
	var boards := _attach_braking_boards(venue, track)
	return {"containers": total, "cranes": 7, "warehouses": 5, "braking_boards": boards}

static func _sign_material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

static func _sign_piece(size: Vector3, color: Color, unshaded := false) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _sign_material(color, unshaded)
	return mesh

static func _attach_braking_boards(venue: Node3D, track) -> int:
	var signs := Node3D.new()
	signs.name = "BrakingBoards"
	venue.add_child(signs)
	var plate := _sign_piece(Vector3(BOARD_WIDTH, 0.96, 0.10), Color("e8e8df"), true)
	var pole := _sign_piece(Vector3(0.10, BOARD_HEIGHT, 0.10), INK)
	var stripe := _sign_piece(Vector3(0.15, 0.96, 0.12), SAFETY, true)
	var numeral_material := _sign_material(Color("101b21"), true)
	var numerals := {}
	for distance: int in BOARD_DISTANCES:
		var number := TextMesh.new()
		number.text = str(distance)
		number.font = ThemeDB.fallback_font
		number.font_size = 88
		number.pixel_size = 0.0095
		number.depth = 0.045
		number.material = numeral_material
		numerals[distance] = number
	var count := 0
	for zone_index in BRAKING_ZONES.size():
		for distance: int in BOARD_DISTANCES:
			var station := float(BRAKING_ZONES[zone_index]) - distance
			# Put boards on the outside of the left turns, away from the
			# driver's near-side A-pillar on the preceding straight.
			var pose := _roadside(track, station, track.half_width + 3.2)
			pose.basis = pose.basis.rotated(Vector3.UP, PI)
			var board := Node3D.new()
			board.name = "Approach%d_%dm" % [zone_index + 1, distance]
			signs.add_child(board)
			board.transform = pose
			_add(board, pole, Transform3D(Basis.IDENTITY, Vector3(0, BOARD_HEIGHT * 0.5, 0)), "Post", 240.0)
			_add(board, plate, Transform3D(Basis.IDENTITY, Vector3(0, BOARD_HEIGHT, 0)), "Plate", 240.0)
			_add(board, stripe, Transform3D(Basis.IDENTITY, Vector3(-BOARD_WIDTH * 0.43, BOARD_HEIGHT, 0.08)), "SafetyStripe", 240.0)
			_add(board, numerals[distance], Transform3D(Basis.IDENTITY, Vector3(0.075, BOARD_HEIGHT + 0.01, 0.13)), "Distance", 240.0)
			count += 1
	return count

static func _roadside(track, station: float, offset: float) -> Transform3D:
	var frame: Dictionary = track.at(station)
	return Transform3D(Basis(Vector3.UP, atan2(float(frame.tx), float(frame.tz))), Vector3(frame.x + frame.rx * offset, frame.y, frame.z + frame.rz * offset))

static func _queue(batches: Dictionary, kind: String, pose: Transform3D) -> void:
	var key := "%s_%d_%d" % [kind, floori(pose.origin.x / CELL), floori(pose.origin.z / CELL)]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"kind": kind.trim_prefix("Container").to_int(), "poses": poses}
	batches[key].poses.append(pose)

static func _add(parent: Node3D, mesh: Mesh, pose: Transform3D, title: String, distance: float) -> void:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.transform = pose
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = distance
	parent.add_child(node)

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _finish(tool: SurfaceTool, material: Material) -> Mesh:
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for quad in [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]:
		_face(tool, p[quad[0]], p[quad[1]], p[quad[2]], color)
		_face(tool, p[quad[0]], p[quad[2]], p[quad[3]], color)

static func _container(color: Color, material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3.ZERO, Vector3(2.85, 2.55, 11.6), color)
	for z in range(-5, 6):
		for side in [-1.0, 1.0]:
			_box(tool, Vector3(side * 1.46, 0.0, z * 0.96), Vector3(0.075, 2.27, 0.14), color.darkened(0.17))
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(0.0, 0.0, side * 5.84), Vector3(2.65, 2.24, 0.07), color.darkened(0.2))
		for x in [-1.1, 0.0, 1.1]:
			_box(tool, Vector3(x, 0.0, side * 5.89), Vector3(0.065, 2.12, 0.08), Color("d2d1bc"))
	for x in [-1.25, 1.25]:
		for y in [-1.1, 1.1]:
			_box(tool, Vector3(x, y, 0.0), Vector3(0.16, 0.16, 11.85), INK)
	return _finish(tool, material)

static func _pier(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, -0.85, 0), Vector3(44, 1.8, 41), CONCRETE)
	for x in [-21.5, 21.5]:
		_box(tool, Vector3(x, 0.22, 0), Vector3(0.7, 0.55, 41), Color("d6c08d"))
	for z in [-17.0, -7.0, 7.0, 17.0]:
		for x in [-20.5, 20.5]:
			_box(tool, Vector3(x, 0.72, z), Vector3(0.8, 1.5, 0.8), INK)
	return _finish(tool, material)

static func _crane(material: Material) -> Mesh:
	var tool := _tool()
	for x in [-15.0, 15.0]:
		for z in [-8.0, 8.0]:
			_box(tool, Vector3(x, 16.0, z), Vector3(1.25, 32.0, 1.25), STEEL)
			_box(tool, Vector3(x, 0.55, z), Vector3(3.2, 1.1, 3.2), INK)
		for y in [9.0, 18.0, 27.0]:
			_box(tool, Vector3(x, y, 0), Vector3(0.45, 0.45, 17.0), SAFETY)
	_box(tool, Vector3(0, 32.2, 0), Vector3(36.0, 2.4, 3.3), SAFETY)
	_box(tool, Vector3(0, 34.0, 0), Vector3(37.0, 0.35, 4.0), INK)
	_box(tool, Vector3(0, 31.0, 0), Vector3(8.0, 2.8, 4.0), STEEL)
	_box(tool, Vector3(0, 28.9, 0), Vector3(5.0, 1.0, 3.0), INK)
	for x in [-2.1, 2.1]:
		_box(tool, Vector3(x, 22.3, 0), Vector3(0.14, 13.0, 0.14), Color("c3c1a7"))
	_box(tool, Vector3(0, 15.9, 0), Vector3(9.0, 0.75, 3.6), SAFETY)
	for x in [-17.5, 17.5]:
		_box(tool, Vector3(x, 32.0, 0), Vector3(0.8, 4.0, 4.8), INK)
	return _finish(tool, material)

static func _warehouse(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, 8.5, 0), Vector3(16.0, 17.0, 42.0), Color("728895"))
	_box(tool, Vector3(0, 17.4, 0), Vector3(18.0, 1.4, 45.0), INK)
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side * 8.15, 13.8, 0), Vector3(0.35, 1.0, 42.0), SAFETY)
		for z in [-16.0, -5.5, 5.5, 16.0]:
			_box(tool, Vector3(side * 8.2, 4.2, z), Vector3(0.23, 6.8, 7.6), Color("314d57"))
			for y in [2.2, 4.2, 6.2]:
				_box(tool, Vector3(side * 8.35, y, z), Vector3(0.17, 0.14, 7.6), Color("96a9a6"))
			_box(tool, Vector3(side * 9.7, 7.9, z), Vector3(3.7, 0.35, 8.7), STEEL)
		for z in range(-19, 20, 3):
			_box(tool, Vector3(side * 8.3, 11.3, float(z)), Vector3(0.13, 5.0, 0.24), Color("b6c5c2"))
	return _finish(tool, material)

static func _tank_cluster(material: Material) -> Mesh:
	var tool := _tool()
	for z in [-12.0, 0.0, 12.0]:
		var radius := 4.1 if z == 0.0 else 3.3
		var height := 17.0 if z == 0.0 else 12.5
		for index in range(12):
			var a := TAU * index / 12.0
			var b := TAU * (index + 1) / 12.0
			var p := Vector3(cos(a) * radius, 0, sin(a) * radius + z)
			var q := Vector3(cos(b) * radius, 0, sin(b) * radius + z)
			var color := Color("9eb2b3") if index % 3 else Color("748c91")
			_face(tool, p, q, q + Vector3.UP * height, color)
			_face(tool, p, q + Vector3.UP * height, p + Vector3.UP * height, color)
			_face(tool, Vector3(0, height, z), p + Vector3.UP * height, q + Vector3.UP * height, Color("c5c9bd"))
		_box(tool, Vector3(0, height - 1.0, z), Vector3(radius * 2.2, 0.23, 0.22), SAFETY)
	_box(tool, Vector3(-5.0, 2.5, 0), Vector3(0.55, 0.55, 33.0), STEEL)
	return _finish(tool, material)

static func _floodlight(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, 0.35, 0), Vector3(1.7, 0.7, 1.7), CONCRETE)
	_box(tool, Vector3(0, 10.5, 0), Vector3(0.42, 20.5, 0.42), STEEL)
	_box(tool, Vector3(0, 20.7, 0), Vector3(6.5, 0.27, 0.45), INK)
	for x in [-2.5, -0.8, 0.8, 2.5]:
		_box(tool, Vector3(x, 20.4, -0.46), Vector3(1.1, 0.48, 0.25), Color("f9e3ad"))
	return _finish(tool, material)

static func _freighter(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, 0.3, 0), Vector3(20.0, 4.5, 115.0), Color("263f4d"))
	_box(tool, Vector3(0, 2.7, 0), Vector3(17.0, 0.65, 108.0), Color("7b5147"))
	for z in range(-43, 43, 13):
		for x in [-4.8, 4.8]:
			for level in range(2):
				var tint: Color = [Color("b9714b"), Color("5f8492"), Color("c3a457")][posmod(z / 13 + level + int(x), 3)]
				_box(tool, Vector3(x, 4.3 + level * 2.7, float(z)), Vector3(7.6, 2.55, 11.7), tint)
	_box(tool, Vector3(0, 8.1, -50.0), Vector3(15.0, 10.0, 13.0), Color("dedbd0"))
	_box(tool, Vector3(0, 10.8, -56.7), Vector3(13.5, 2.8, 0.22), Color("2b4b59"))
	_box(tool, Vector3(0, 15.0, -50.0), Vector3(12.0, 0.6, 16.0), INK)
	return _finish(tool, material)
