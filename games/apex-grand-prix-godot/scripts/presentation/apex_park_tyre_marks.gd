extends Node3D
## Session-local rubber, sampled from the rendered wheel hubs and road.

const ROAD = preload("res://scripts/presentation/rendered_road.gd")
const AUDIO = preload("res://scripts/audio/native_audio_model.gd")
const INK = preload("res://scripts/presentation/apex_park_tyre_marks.gdshader")
const WHEELS := [&"fl", &"fr", &"rl", &"rr"]
const CELL := 77.0
const CELL_LIMIT := 48
const STROKES_PER_CELL := 256
const SAMPLE_SPACING := .37
const MAX_LINK := 3.4

var track: NativeTrack
var material := ShaderMaterial.new()
var cells: Dictionary = {}
var dirty: Dictionary = {}
var contacts: Dictionary = {}
var sequence := 0
var upload_clock := 0.0


func _init(road: NativeTrack) -> void:
	track = road
	name = "LiveTyreMarks"
	material.shader = INK


func deposit(car, binding: Dictionary, player_position: Vector3) -> void:
	var id: int = car.get_instance_id()
	if car.ghost or binding.get("placement_changed", false) or car.pos.distance_squared_to(player_position) > 6400.0:
		contacts.erase(id)
		return
	var slip := AUDIO.tyre_slip_levels(car)
	if maxf(slip.x, slip.y) < .12:
		contacts.erase(id)
		return
	if not contacts.has(id):
		contacts[id] = {}
	var history: Dictionary = contacts[id]
	var half_width := float(binding.geometry.wheel_width)*.46
	for i in WHEELS.size():
		var tag: StringName = WHEELS[i]
		var axle := 0 if i < 2 else 1
		var intensity := clampf((slip[axle]-.12)/.88, 0.0, 1.0)*float(car.contact[axle])
		var wheel: Node3D = binding.corners[String(tag)].pivot
		if intensity < .017 or not is_instance_valid(wheel):
			history.erase(tag)
			continue
		var center := wheel.global_position
		var last: Dictionary = history.get(tag, {})
		var opacity := .09 + .67*pow(intensity, .72)
		if last.is_empty():
			history[tag] = {"center": center, "pair": [], "distance": 0.0, "alpha": 0.0}
			continue
		var movement: Vector3 = center-last.center
		movement.y = 0.0
		var span := movement.length()
		if span < SAMPLE_SPACING:
			continue
		if span > MAX_LINK:
			history.erase(tag)
			continue
		var across := movement.cross(Vector3.UP)/span*half_width
		var steps := ceili(span/.64)
		var start: Vector3 = last.center
		var hint := int(car.surface.index)
		var previous: Array = last.pair
		if previous.is_empty():
			previous = _road_edges(start, across, hint)
		for step in range(1, steps+1):
			var at := start.lerp(center, float(step)/steps)
			var pair := _road_edges(at, across, hint)
			var length: float = last.distance+span/steps
			if not previous.is_empty() and not pair.is_empty():
				_add_strip(previous, pair, last.alpha, opacity, last.distance, length)
			last.distance = length
			last.alpha = opacity if not pair.is_empty() else 0.0
			previous = pair
		last.center = center
		last.pair = previous


func _road_edges(center: Vector3, across: Vector3, hint: int) -> Array:
	var edges := []
	for side: float in [-1.0, 1.0]:
		var point := center+across*side
		var road := ROAD.sample(track, point.x, point.z, hint)
		if absf(float(road.lateral)) >= track.half_width-.14 or not road.rendered_triangle:
			return []
		point.y = float(road.y)+.017
		edges.append(point)
	return edges


func _add_strip(start: Array, end: Array, alpha_start: float, alpha_end: float, distance_start: float, distance_end: float) -> void:
	var point: Vector3 = end[0]
	var key := Vector2i(floori(point.x/CELL), floori(point.z/CELL))
	sequence += 1
	if not cells.has(key):
		if cells.size() == CELL_LIMIT:
			var oldest: Vector2i = cells.keys()[0]
			for id: Vector2i in cells:
				if cells[id].last < cells[oldest].last:
					oldest = id
			cells[oldest].node.queue_free()
			cells.erase(oldest)
			dirty.erase(oldest)
		var node := MeshInstance3D.new()
		node.mesh = ArrayMesh.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		cells[key] = {"node": node, "strips": [], "cursor": 0, "last": 0}
	var cell: Dictionary = cells[key]
	var strip := [start[0], start[1], end[0], end[1], alpha_start, alpha_end, distance_start, distance_end]
	if cell.strips.size() < STROKES_PER_CELL:
		cell.strips.append(strip)
	else:
		cell.strips[cell.cursor] = strip
		cell.cursor = (cell.cursor+1)%STROKES_PER_CELL
	cell.last = sequence
	dirty[key] = true


func update_meshes(delta: float) -> void:
	upload_clock += delta
	if upload_clock < .032 or dirty.is_empty():
		return
	upload_clock = 0.0
	for key: Vector2i in dirty:
		var cell: Dictionary = cells[key]
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var uv := PackedVector2Array()
		var indices := PackedInt32Array()
		for strip: Array in cell.strips:
			var first := points.size()
			for i in 4:
				var finish := i >= 2
				points.append(strip[i])
				normals.append(Vector3.UP)
				colors.append(Color(1.0, 1.0, 1.0, strip[5 if finish else 4]))
				uv.append(Vector2(i%2, strip[7 if finish else 6]))
			indices.append_array([first, first+1, first+2, first+1, first+3, first+2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh: ArrayMesh = cell.node.mesh
		mesh.clear_surfaces()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
	dirty.clear()


func reset_session() -> void:
	for cell: Dictionary in cells.values():
		cell.node.queue_free()
	cells.clear()
	dirty.clear()
	contacts.clear()
	sequence = 0
	upload_clock = 0.0
