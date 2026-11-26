extends RefCounted
## Alpine scenery is presentation only. All placements follow the existing road.

const CELL := 220.0

static func attach(circuit: Node3D, track, quality: String) -> Dictionary:
	var venue := Node3D.new()
	venue.name = "SierraAltaVenue"
	circuit.add_child(venue)
	for mountain_name in ["Mesh_031", "Mesh_032"]:
		var mountain := circuit.find_child(mountain_name, true, false) as MeshInstance3D
		if mountain and mountain.mesh:
			var source := mountain.mesh.surface_get_material(0) as StandardMaterial3D
			if source:
				var toned := source.duplicate() as StandardMaterial3D
				toned.albedo_color = Color("b8c2bc")
				mountain.set_surface_override_material(0, toned)
	for tile: MeshInstance3D in circuit.find_children("infield-terrain-tile*", "MeshInstance3D", true, false):
		if tile.mesh:
			var original := tile.mesh.surface_get_material(0) as StandardMaterial3D
			if original:
				var meadow := original.duplicate() as StandardMaterial3D
				meadow.albedo_color = Color("829d81")
				tile.set_surface_override_material(0, meadow)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.albedo_color = Color("5e7063")
	finish.roughness = 0.88
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pines := [_pine(Color("315e48"), Color("568665"), finish), _pine(Color("365a63"), Color("60848a"), finish)]
	var stone_finish := finish.duplicate() as StandardMaterial3D
	stone_finish.albedo_color = Color("b9b3a4")
	var rock := _rock(stone_finish)
	var scrub := _shrub(finish)
	var batches := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 427911
	var spacing := 9.0 if quality == "high" else 14.0 if quality == "medium" else 25.0
	var station := 0.0
	while station < track.n * track.ds:
		for side in [-1.0, 1.0]:
			for band in range(3 if quality == "high" else 2):
				var distance := 18.0 + band * 17.0 + rng.randf_range(-4.0, 6.0)
				var pose := _roadside(track, station + rng.randf_range(-3.0, 3.0), side * distance)
				if not track.clear_of_samples(pose.origin.x, pose.origin.z, 14.0):
					continue
				pose.origin.y -= distance * 0.055
				pose.basis = pose.basis.scaled(Vector3.ONE * rng.randf_range(1.1, 1.85))
				_queue(batches, "Pine%d" % ((band + int(station)) % 2), pose)
				if band == 0 and rng.randf() < 0.68:
					var stone := _roadside(track, station + 3.0, side * (distance + rng.randf_range(2.0, 10.0)))
					stone.origin.y -= distance * 0.055 + 0.5
					stone.basis = stone.basis.scaled(Vector3(rng.randf_range(2.3, 5.4), rng.randf_range(1.5, 4.2), rng.randf_range(1.6, 3.6)))
					_queue(batches, "Rock", stone)
				if band == 0 and rng.randf() < 0.76:
					var bush := _roadside(track, station + 4.0, side * (13.0 + rng.randf_range(0.0, 4.0)))
					bush.origin.y -= 0.1
					bush.basis = bush.basis.scaled(Vector3.ONE * rng.randf_range(0.65, 1.35))
					_queue(batches, "Shrub", bush)
		station += spacing
	var meshes := {"Pine0": pines[0], "Pine1": pines[1], "Rock": rock, "Shrub": scrub}
	var count := 0
	for key in batches:
		var entry: Dictionary = batches[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[entry.name]
		multi.instance_count = entry.poses.size()
		for index in entry.poses.size():
			multi.set_instance_transform(index, entry.poses[index])
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = multi
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 620.0
		venue.add_child(node)
		count += multi.instance_count
	# A few recognisable mountain-pass landmarks beside the original course.
	for s in [240.0, 820.0, 1480.0, 2180.0, 2770.0]:
		_add_chalet(venue, _roadside(track, s, 39.0), finish)
	for s in [510.0, 1090.0, 1750.0, 2470.0]:
		_add_lookout(venue, _roadside(track, s, -22.0), finish)
	for s in [384.0, 660.0, 1035.0, 1320.0, 1690.0, 2050.0, 2410.0, 2690.0]:
		_add_warning(venue, _roadside(track, s, -17.5))
	return {"instances": count, "batches": batches.size(), "landmarks": 17}

static func replaces_instance(source: String) -> bool:
	if source.begins_with("Mesh_") and source.trim_prefix("Mesh_").is_valid_int():
		var index := source.trim_prefix("Mesh_").to_int()
		if index >= 33 and index <= 73:
			return true
	for prefix in ["distant-pine-canopies", "distant-oak-canopies", "distant-forest-trunks", "oak-leaf-detail"]:
		if source.begins_with(prefix):
			return true
	return false

static func _roadside(track, s: float, offset: float) -> Transform3D:
	var frame: Dictionary = track.at(s)
	var point := Vector3(frame.x + frame.rx * offset, frame.y, frame.z + frame.rz * offset)
	return Transform3D(Basis(Vector3.UP, atan2(float(frame.tx), float(frame.tz))), point)

static func _queue(batches: Dictionary, name: String, pose: Transform3D) -> void:
	var key := "%s_%d_%d" % [name, floori(pose.origin.x / CELL), floori(pose.origin.z / CELL)]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"name": name, "poses": poses}
	batches[key].poses.append(pose)

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _ring(tool: SurfaceTool, low: float, high: float, radius: float, color: Color) -> void:
	for i in range(9):
		var a := TAU * i / 9.0
		var b := TAU * (i + 1) / 9.0
		var left := Vector3(cos(a) * radius * (0.86 if i % 3 == 0 else 1.08), low + (i % 3) * 0.18, sin(a) * radius * (0.86 if i % 3 == 0 else 1.08))
		var right := Vector3(cos(b) * radius * (0.86 if (i+1) % 3 == 0 else 1.08), low + ((i+1) % 3) * 0.18, sin(b) * radius * (0.86 if (i+1) % 3 == 0 else 1.08))
		_face(tool, left, right, Vector3(0.16, high, -0.12), color.lightened(0.07) if i % 2 == 0 else color)

static func _pine(dark: Color, light: Color, material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(5):
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		var v0 := Vector3(cos(a) * 0.27, 0, sin(a) * 0.27)
		var v1 := Vector3(cos(b) * 0.27, 0, sin(b) * 0.27)
		_face(tool, v0, v1, v1 + Vector3.UP * 4.0, Color("5f5347"))
		_face(tool, v0, v1 + Vector3.UP * 4.0, v0 + Vector3.UP * 4.0, Color("5f5347"))
	_ring(tool, 1.4, 7.1, 2.8, dark)
	_ring(tool, 3.8, 9.5, 2.25, light)
	_ring(tool, 6.2, 12.1, 1.55, dark.lightened(0.08))
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _shrub(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(tool, 0.0, 1.5, 0.95, Color("719253"))
	_ring(tool, 0.35, 2.0, 0.65, Color("779b64"))
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _rock(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom := [Vector3(-1,-0.2,-0.75), Vector3(0.8,-0.15,-0.9), Vector3(1.1,-0.25,0.6), Vector3(-0.7,-0.2,0.9)]
	var top := Vector3(-0.1, 1.0, 0.08)
	var colors := [Color("777d76"), Color("a5a79d"), Color("626d6b"), Color("8d9088")]
	for i in range(4):
		_face(tool, bottom[i], bottom[(i+1)%4], top, colors[i])
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _block(parent: Node3D, name: String, pose: Transform3D, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.transform = pose
	parent.add_child(node)

static func _add_chalet(parent: Node3D, pose: Transform3D, _finish: Material) -> void:
	pose.origin.y -= 2.0
	_block(parent, "AlpineLodge", pose * Transform3D(Basis.IDENTITY, Vector3(0, 2.7, 0)), Vector3(13, 5.4, 8.0), Color("827768"))
	_block(parent, "LodgeRoof", pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.8, 0)), Vector3(15, 0.8, 10.0), Color("39454a"))
	_block(parent, "LodgeBand", pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.4, 4.06)), Vector3(11, 0.4, 0.2), Color("d2d3c5"))
	for x in [-4.4, -1.4, 1.6, 4.6]:
		_block(parent, "LodgeWindow", pose * Transform3D(Basis.IDENTITY, Vector3(x, 2.5, 4.13)), Vector3(1.3, 1.5, 0.12), Color("324a55"))

static func _add_lookout(parent: Node3D, pose: Transform3D, _finish: Material) -> void:
	pose.origin.y -= 1.0
	_block(parent, "LookoutDeck", pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0)), Vector3(10, 0.45, 5), Color("8d8575"))
	_block(parent, "LookoutRoof", pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.0, 0)), Vector3(11, 0.5, 6), Color("343f46"))
	for x in [-4.4, 4.4]:
		for z in [-2.0, 2.0]:
			_block(parent, "LookoutPost", pose * Transform3D(Basis.IDENTITY, Vector3(x, 3.1, z)), Vector3(0.22, 3.4, 0.22), Color("656b67"))

static func _add_warning(parent: Node3D, pose: Transform3D) -> void:
	_block(parent, "PassMarkerPost", pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0)), Vector3(0.2, 3.8, 0.2), Color("7d8480"))
	_block(parent, "PassMarkerBoard", pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.55, 0)), Vector3(3.1, 1.25, 0.16), Color("273337"))
	_block(parent, "PassMarkerAccent", pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.9, 0.11)), Vector3(2.65, 0.18, 0.04), Color("f0b844"))
