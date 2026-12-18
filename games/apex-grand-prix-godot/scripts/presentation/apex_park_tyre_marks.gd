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
const ROAD_LIFT := .008

var track: NativeTrack
var material := ShaderMaterial.new()
var cells: Dictionary = {}
var dirty: Dictionary = {}
var pending_uploads: Array[Vector2i] = []
var contacts: Dictionary = {}
var sequence := 0
var cell_budget := CELL_LIMIT
var strip_budget := STROKES_PER_CELL
var upload_interval := .040
var max_distance_squared := 6400.0
var upload_clock := 0.0


func _init(road: NativeTrack) -> void:
	track = road
	name = "LiveTyreMarks"
	material.shader = INK
	# Rubber sits on the asphalt, behind all transparent airborne debris.
	material.render_priority = -4


# Draw the actual ribbon layout once under the loading screen. Compatibility
# otherwise compiles the first visible surface during a player's braking zone.
func warm_up(camera: Camera3D) -> void:
	if not cells.is_empty() or not contacts.is_empty(): return
	var lens := camera.global_transform
	var center := lens * Vector3(0,0,-2.5)
	var across := lens.basis.x * .2
	var along := lens.basis.y * .45
	_add_strip([center-across,center+across],[center+along-across,center+along+across],.5,.5,0.0,.45)
	update_meshes(1.0)
	await RenderingServer.frame_post_draw
	reset_session()


func configure(quality: String) -> void:
	cell_budget = 12 if quality == "low" else 24 if quality == "medium" else CELL_LIMIT
	strip_budget = 96 if quality == "low" else 160 if quality == "medium" else STROKES_PER_CELL
	upload_interval = .10 if quality == "low" else .066 if quality == "medium" else .040
	max_distance_squared = 900.0 if quality == "low" else 2500.0 if quality == "medium" else 6400.0

	# A mid-race downgrade must also release geometry already above the budget.
	for key: Vector2i in cells.keys():
		var cell: Dictionary = cells[key]
		if cells.size() > cell_budget or cell.points.size() > strip_budget * 4:
			cell.node.queue_free()
			cells.erase(key)
			dirty.erase(key)


func deposit(car: NativeVehicle, binding: Dictionary, player_position: Vector3, delta := 1.0/60.0) -> void:
	var valley:=track.mode=="roam"
	if valley:material.set_shader_parameter("elapsed",track.seconds)
	var id := car.get_instance_id()
	var stopped := car.speed < 1.5 and car.throttle < .1
	if (car.ghost and (not car.remote or car.remote_parked)) or stopped or binding.get("placement_changed", false) or car.pos.distance_squared_to(player_position) > max_distance_squared:
		contacts.erase(id)
		return
	# Slip can begin at launch, or with only two wheels still on the asphalt.
	# Each contact patch checks its own road surface below.
	var slip := AUDIO.tyre_slip_levels(car, true)
	var history: Dictionary = contacts.get(id, {})
	# In the valley even a free-rolling wheel can print the water or fines
	# carried out of the last contact. Select these below, per corner.
	var fx=binding.get("contact_fx")
	if not fx and not valley and history.is_empty() and maxf(slip.x, slip.y) <= .20:
		return
	var hint := int(car.surface.index)
	var radius := float(binding.geometry.wheel_radius)
	var near_edge := valley or absf(float(car.surface.lateral)) > track.half_width-float(binding.geometry.get("track", 1.8))
	var max_link := clampf(car.speed*maxf(delta, 0.0)*1.6+.7, 1.5, 12.0)
	for i in WHEELS.size():
		var tag: StringName = WHEELS[i]
		var axle := i / 2
		var corner: Dictionary = binding.corners[String(tag)]
		var wheel: Node3D = corner.pivot
		var load_ratio := car.wheel_load_ratio[i]*float(car.contact[axle])
		var last: Dictionary = history.get(tag, {})
		var local:=car.patch_slip(i)
		var lateral:=smoothstep(.082,.29,absf(local.y))
		var longitudinal:=smoothstep(.125,.56,absf(local.x))
		var patch_slip:=maxf(lateral,longitudinal)
		var pressure := smoothstep(.16, 1.0, lerpf(slip[axle],patch_slip,.62)) * clampf(load_ratio, 0.0, 1.5)
		if fx:
			# The same post-solver work gate as smoke. Film transfer below
			# remains independent of rubber breakaway.
			var signal_value:float=fx.patches[i].input.mark
			pressure=minf(1.,signal_value*(.86+.14*pressure))
		var hot:=smoothstep(42.,135.,car.wheel_tyre_temp[i])
		var opacity := minf(.70, pressure*(.48+.18*hot))
		# Water and fine sediment carried from the previous patch leave
		# separate fading prints, even without locking a wheel.
		var deposit:=Vector2.ZERO
		if valley:
			var tyre=car.wheels[i]
			var film:=maxf(0.,tyre.water_film-maxf(.04,tyre.patch.wet*.65))
			var carried:=maxf(.60*film,.42*tyre.loose_film)*clampf(load_ratio,.0,1.08)
			if carried>opacity and carried>.016:
				opacity=carried
				deposit=Vector2(track.seconds,1. if film>tyre.loose_film*.47 else 2.)
		if not is_instance_valid(wheel) or load_ratio < .12 or float(car.contact[axle]) < .16 or (opacity < .01 and (last.is_empty() or last.alpha < .01)):
			history.erase(tag)
			continue
		var center := wheel.global_position
		var height: float
		if near_edge:
			var surface := ROAD.sample(track, center.x, center.z, hint)
			if not surface.rendered_triangle or surface.surface_kind not in [&"asphalt", &"kerb"]:
				history.erase(tag)
				continue
			height = surface.y
		else:
			height = ROAD.height(track, center.x, center.z, hint, corner.road_cache)
		if center.y-radius > height+.045:
			history.erase(tag)
			continue
		if last.is_empty():
			history[tag] = {"center": center, "pair": [], "distance": float(i)*17.37, "alpha": 0.0, "direction": Vector3.ZERO}
			continue
		var movement: Vector3 = center-last.center
		movement.y = 0.0
		var span := movement.length()
		if span < SAMPLE_SPACING:
			continue
		var direction := movement/span
		if span > max_link or direction.dot(last.direction) < -.2:
			history.erase(tag)
			continue
		# Across a sideways slide the patch sweeps its fore-aft length. In a
		# straight lock-up it sweeps the full tread width of this axle.
		var width := float(binding.geometry.wheel_width if axle == 0 else binding.geometry.get("rear_wheel_width", binding.geometry.wheel_width))
		var across := direction.cross(Vector3.UP)
		var axle_projection := clampf(absf(across.dot(wheel.global_basis.x.normalized())), 0.0, 1.0)
		var half_width := width*.48*lerpf(.82, 1.0, clampf(load_ratio,0.0,1.0))
		var half_length := radius*.22
		across *= sqrt(lerpf(half_length*half_length, half_width*half_width, axle_projection*axle_projection))
		var steps := ceili(span/(.22 if near_edge else .62))
		var start: Vector3 = last.center
		var previous: Array = last.pair
		if previous.is_empty():
			previous = _road_edges(start, across, hint)
		for step in range(1, steps+1):
			var at := start.lerp(center, float(step)/steps)
			var pair := _road_edges(at, across, hint)
			var step_length := span/steps
			var length: float = last.distance+step_length
			var next_alpha := move_toward(float(last.alpha), opacity, step_length*.68)
			if not previous.is_empty() and not pair.is_empty() and maxf(last.alpha, next_alpha) >= .01:
				_add_strip(previous, pair, last.alpha*previous[2], next_alpha*pair[2], last.distance, length, deposit)
			last.distance = length
			last.alpha = next_alpha if not pair.is_empty() else 0.0
			previous = pair
		last.center = center
		last.pair = previous
		last.direction = direction
	if history.is_empty():
		contacts.erase(id)
	else:
		contacts[id] = history


func _road_edges(center: Vector3, across: Vector3, hint: int) -> Array:
	var edges := []
	var transfer := 0.0
	for side: float in [-1.0, 1.0]:
		var point := center+across*side
		var road := ROAD.sample(track, point.x, point.z, hint)
		if not road.rendered_triangle or road.surface_kind not in [&"asphalt", &"kerb"]:
			return []
		point.y = float(road.y)+ROAD_LIFT
		edges.append(point)
		transfer += .31 if road.surface_kind == &"kerb" else .5
	edges.append(transfer)
	return edges


func _add_strip(start: Array, end: Array, alpha_start: float, alpha_end: float, distance_start: float, distance_end: float, deposit:=Vector2.ZERO) -> void:
	var point: Vector3 = end[0]
	var key := Vector2i(floori(point.x/CELL), floori(point.z/CELL))
	sequence += 1
	if not cells.has(key):
		while cells.size() >= cell_budget:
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
		cells[key] = {"node": node, "points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
			"uv": PackedVector2Array(), "deposit": PackedVector2Array(), "indices": PackedInt32Array(), "cursor": 0, "last": 0}
	var cell: Dictionary = cells[key]
	var count: int = cell.points.size() / 4
	var slot := count
	if count < strip_budget:
		var first := count * 4
		cell.points.resize(first + 4)
		cell.normals.resize(first + 4)
		cell.colors.resize(first + 4)
		cell.uv.resize(first + 4)
		if track.mode=="roam":cell.deposit.resize(first+4)
		cell.indices.append_array([first, first+2, first+1, first+1, first+2, first+3])
	else:
		slot = cell.cursor
		cell.cursor = (slot + 1) % count
	var along: Vector3 = end[0]-start[0]
	var across: Vector3 = start[1]-start[0]
	var normal := along.cross(across).normalized()
	if normal.y < 0.0: normal = -normal
	for i in 4:
		var vertex := slot * 4 + i
		cell.points[vertex] = start[i] if i < 2 else end[i-2]
		cell.normals[vertex] = normal
		cell.colors[vertex] = Color(1, 1, 1, alpha_start if i < 2 else alpha_end)
		if track.mode=="roam":cell.deposit[vertex]=deposit
		cell.uv[vertex] = Vector2(i % 2, distance_start if i < 2 else distance_end)
	cell.last = sequence
	dirty[key] = true


func update_meshes(delta: float) -> void:
	upload_clock += delta
	if pending_uploads.is_empty():
		if upload_clock < upload_interval or dirty.is_empty():
			return
		upload_clock = 0.0
		pending_uploads.assign(dirty.keys())
	# A fixed one-cell upload budget prevents simultaneous rebuilds when
	# multiple cars lock up in different cells. Keep every accepted strip.
	while not pending_uploads.is_empty():
		var key: Vector2i = pending_uploads.pop_front()
		if not dirty.has(key) or not cells.has(key):
			continue
		var cell: Dictionary = cells[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = cell.points
		arrays[Mesh.ARRAY_NORMAL] = cell.normals
		arrays[Mesh.ARRAY_COLOR] = cell.colors
		arrays[Mesh.ARRAY_TEX_UV] = cell.uv
		if track.mode=="roam":arrays[Mesh.ARRAY_TEX_UV2]=cell.deposit
		arrays[Mesh.ARRAY_INDEX] = cell.indices
		var mesh: ArrayMesh = cell.node.mesh
		mesh.clear_surfaces()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		dirty.erase(key)
		return


func reset_session() -> void:
	for cell: Dictionary in cells.values():
		cell.node.queue_free()
	cells.clear()
	dirty.clear()
	pending_uploads.clear()
	contacts.clear()
	sequence = 0
	upload_clock = 0.0
