extends RefCounted

const WIND := preload("res://scripts/presentation/apex_park_wind.gdshader")

const GRASS := preload("res://scripts/presentation/apex_park_grass_wind.gdshader")

static var _tree: ShaderMaterial
static var _grass: ShaderMaterial


static func tree() -> ShaderMaterial:
	if _tree == null:
		_tree = ShaderMaterial.new()
		_tree.shader = WIND
		_tree.set_shader_parameter("canopy",true)
		_tree.set_shader_parameter("leaf_map",preload("res://assets/tracks/apex-park-turf-detail.png"))
		_tree.resource_name = "Park wind / grounded tree crowns"
	return _tree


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
