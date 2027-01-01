extends RefCounted

const WIND := preload("res://scripts/presentation/apex_park_wind.gdshader")

const GRASS := preload("res://scripts/presentation/apex_park_grass_wind.gdshader")

static var _alpine:ShaderMaterial

static func alpine()->ShaderMaterial:
	if not _alpine:
		_alpine=ShaderMaterial.new()
		_alpine.shader=preload("res://scripts/presentation/sierra_alta_foliage.gdshader")
		_alpine.set_shader_parameter("needles",preload("res://assets/tracks/apex-park-turf-detail.png"))
	return _alpine

static var verge: WeakRef
static func materials()->Array:
	return [_grass,_tree,_alpine,verge.get_ref() if verge else null]

static func sample_air(air)->void:
	var frame:=Vector4(air.background.x,air.background.z,air.time,float(air.fixed))
	for m in materials():
		if m:m.set_shader_parameter("breeze_frame",frame)

static var _tree: ShaderMaterial
static var _grass: ShaderMaterial


static func tree() -> ShaderMaterial:
	if _tree == null:
		_tree = ShaderMaterial.new()
		_tree.shader = WIND
		_tree.resource_name = "Blackstone woodland / APEX Park"
	return _tree

static func tree_interval(root: Vector3, distance_m: float) -> Vector2:
	var seed := fposmod(root.x*.1271 + root.z*.3173, 1.0)
	var shift := (seed-.5)*.10
	return Vector2(.84 + shift,1.16 + shift) * distance_m

# Godot measures a visibility range from the centre of a whole MultiMesh.
# Use that range only to skip fully hidden draws. The shader blends each
# tree independently with the same two distances on both of its models.
static func tree_band(batch: MultiMeshInstance3D, poses: Array, distance_m: float, near: bool) -> float:
	var draw := batch.multimesh
	var box := draw.mesh.get_aabb()
	var bounds: AABB = poses[0] * box
	for pose: Transform3D in poses:
		bounds = bounds.merge(pose * box)
	var center := bounds.get_center()
	bounds.position -= batch.position
	draw.custom_aabb = bounds.grow(.5)
	var first := INF
	var last := 0.0
	for i in poses.size():
		var root: Vector3 = poses[i].origin
		var interval := tree_interval(root,distance_m)
		draw.set_instance_custom_data(i,Color(interval.x,interval.y,0,1))
		# Include the displacement of the most off-centre tree plus
		# rounding slack for the half-precision Compatibility buffer.
		var offset := center.distance_to(root) + 1.0
		first = minf(first,interval.x-offset)
		last = maxf(last,interval.y+offset)
	if near:
		batch.visibility_range_end = last
	else:
		batch.visibility_range_begin = maxf(first,0.0)
	return last


static func grass() -> ShaderMaterial:
	if _grass == null:
		_grass = ShaderMaterial.new()
		_grass.shader = GRASS
		_grass.resource_name = "Park wind / verge grass and wildflowers"
		_grass.set_shader_parameter("amplitude", .075)
		_grass.set_shader_parameter("rooted_height", .012)
		_grass.set_shader_parameter("flexible_height", .46)
		_grass.set_shader_parameter("wave_speed", 1.78)
		_grass.set_shader_parameter("bounce", Color("405122") * .48)
	return _grass
