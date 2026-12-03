extends RefCounted
## Lightweight, scenery-only distance boards shared by the authored venues.

const HEIGHT := 2.05
const WIDTH := 2.30

static func attach(venue: Node3D, track, zones: Array, distances: Array, palette: Dictionary) -> int:
	var signs := Node3D.new()
	signs.name = "BrakingBoards"
	venue.add_child(signs)
	var plate := _piece(Vector3(WIDTH, 0.96, 0.10), palette.plate, true)
	var pole := _piece(Vector3(0.10, HEIGHT + 0.40, 0.10), palette.post)
	var stripe := _piece(Vector3(0.15, 0.96, 0.12), palette.stripe, true)
	var numeral_material := _material(palette.ink, true)
	var numerals := {}
	for distance: int in distances:
		var number := TextMesh.new()
		number.text = str(distance)
		number.font = ThemeDB.fallback_font
		number.font_size = 88
		number.pixel_size = 0.0095
		number.depth = 0.045
		number.material = numeral_material
		numerals[distance] = number
	var count := 0
	for index in zones.size():
		var zone: Vector2 = zones[index]
		for distance: int in distances:
			var station := zone.x - distance
			var frame: Dictionary = track.at(station)
			var offset: float = zone.y * (track.half_width + 3.2)
			var origin := Vector3(frame.x + frame.rx * offset, frame.y, frame.z + frame.rz * offset)
			if not track.clear_of_samples(origin.x, origin.z, track.half_width + 1.5):
				continue
			var board := Node3D.new()
			board.name = "Approach%d_%dm" % [index + 1, distance]
			signs.add_child(board)
			board.transform = Transform3D(Basis(Vector3.UP, atan2(-float(frame.tx), -float(frame.tz))), origin)
			_mesh(board, pole, Vector3(0, HEIGHT * 0.5 - 0.20, 0), "Post")
			_mesh(board, plate, Vector3(0, HEIGHT, 0), "Plate")
			_mesh(board, stripe, Vector3(-WIDTH * 0.43, HEIGHT, 0.08), "SafetyStripe")
			_mesh(board, numerals[distance], Vector3(0.075, HEIGHT + 0.01, 0.13), "Distance")
			count += 1
	return count

static func _material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

static func _piece(size: Vector3, color: Color, unshaded := false) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color, unshaded)
	return mesh

static func _mesh(parent: Node3D, mesh: Mesh, position: Vector3, title: String) -> void:
	var node := MeshInstance3D.new()
	node.name = title
	node.position = position
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 240.0
	parent.add_child(node)
