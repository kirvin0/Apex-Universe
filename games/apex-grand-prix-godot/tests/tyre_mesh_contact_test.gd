extends SceneTree
## Measure the surface actually drawn by each imported wheel at arbitrary spin phases.
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const Road = preload("res://scripts/presentation/rendered_road.gd")
const Assets = preload("res://assets/native_assets.gd")

func _initialize() -> void:
	call_deferred("run")

func wheel_vertices(spin: Node3D, level: int) -> PackedVector3Array:
	var unique := {}
	for part: MeshInstance3D in spin.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.mesh == null:
			continue
		var relative := spin.global_transform.affine_inverse() * part.global_transform
		for surface in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var surface_data := RenderingServer.mesh_get_surface(part.mesh.get_rid(), surface)
			var lods: Array = surface_data.get("lods", [])
			if level >= 0 and not lods.is_empty():
				var indices: PackedByteArray = lods[mini(level, lods.size() - 1)].index_data
				var stride := 2 if points.size() <= 65536 else 4
				for at in range(0, indices.size(), stride):
					var index := indices.decode_u16(at) if stride == 2 else indices.decode_u32(at)
					unique[relative * points[index]] = true
			else:
				for point in points:
					unique[relative * point] = true
	return PackedVector3Array(unique.keys())

func contact_gap(spin: Node3D, points: PackedVector3Array, track: NativeTrack, hint: int) -> float:
	var hub := spin.global_position
	var road := Road.height(track, hub.x, hub.z, hint, {})
	var dx := (Road.height(track, hub.x + 0.1, hub.z, hint, {}) - road) / 0.1
	var dz := (Road.height(track, hub.x, hub.z + 0.1, hint, {}) - road) / 0.1
	var local_normal := spin.global_basis.transposed() * Vector3(-dx, 1.0, -dz)
	var support := Vector3.ZERO
	var minimum := INF
	for point in points:
		var distance := point.dot(local_normal)
		if distance < minimum:
			minimum = distance
			support = point
	var contact := spin.global_transform * support
	return contact.y - Road.height(track, contact.x, contact.z, hint, {})

func run() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var tracks: Array[NativeTrack] = []
	for source: Dictionary in catalog.tracks:
		var track := NativeTrack.new(source)
		Road.configure(track, source)
		tracks.append(track)
	var failures := 0
	var samples := 0
	for spec: Dictionary in catalog.cars:
		for variant in ["player", "race"]:
			var carrier := Node3D.new()
			root.add_child(carrier)
			var model := (load("res://assets/cars/%s-%s.glb" % [spec.id, variant]) as PackedScene).instantiate() as Node3D
			carrier.add_child(model)
			Assets.apply_source_visibility(model)
			var binding := Geometry.bind(model, spec)
			var points := {}
			for tag in Geometry.TAGS:
				points[tag] = []
				for level: int in [-1, 0, 100]:
					var vertices := wheel_vertices(binding.corners[tag].spin, level)
					if vertices.is_empty():
						push_error("Missing visible rolling geometry: %s %s %s" % [spec.id, variant, tag])
						failures += 1
					points[tag].append(vertices)
			var low := INF
			var high := -INF
			for track in tracks:
				for fraction: float in [0.013, 0.379, 0.627]:
					var distance := track.length * fraction if track.mode != "drag" else track.drag_start_s + 280.0 * fraction
					var p := track.at(distance)
					for offset: float in [2.0, -track.half_width + 2.0]:
						var vehicle := {"pos": Vector3(p.x + p.rx * offset, p.y, p.z + p.rz * offset), "yaw": atan2(-p.tx, p.tz), "surface": p, "forward_speed": 19.0, "steer": 0.18, "pitch": 0.012, "roll": 0.02}
						Geometry.ground_carrier(carrier, binding, vehicle, track)
						Geometry.apply(binding, vehicle, 1.0 / 60.0, track, variant == "player")
						for tag in Geometry.TAGS:
							for lod_points: PackedVector3Array in points[tag]:
								var gap := contact_gap(binding.corners[tag].spin, lod_points, track, p.index)
								low = minf(low, gap)
								high = maxf(high, gap)
								samples += 1
			print("TYRE_MESH_CONTACT %s-%s min=%.6f max=%.6f" % [spec.id, variant, low, high])
			if low < -0.010 or high > 0.004:
				failures += 1
			carrier.free()
	print("TYRE_MESH_CONTACT_TEST samples=%d failures=%d" % [samples, failures])
	quit(1 if failures else 0)
