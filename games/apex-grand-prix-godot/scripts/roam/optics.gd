extends RefCounted
## Only the player's materials get the local landscape. Studio and circuit
## captures keep their original, much smaller texture/sampler footprint.
const Terrain = preload("res://scripts/roam/terrain.gd")
const FINISHES={
	preload("res://scripts/presentation/vehicle_lacquer.gdshader"): preload("res://scripts/roam/vehicle_lacquer.gdshader"),
	preload("res://scripts/presentation/cockpit_window.gdshader"): preload("res://scripts/roam/cockpit_window.gdshader"),
	preload("res://scripts/presentation/exterior_mirror.gdshader"): preload("res://scripts/roam/exterior_mirror.gdshader"),
}

static func bind(surfaces:Array,terrain:Terrain,env:Environment,quality:String)->void:
	var sky:=env.sky.sky_material as ShaderMaterial
	for material:ShaderMaterial in surfaces:
		if not material:continue
		if FINISHES.has(material.shader):
			material.shader=FINISHES[material.shader]
		if not FINISHES.values().has(material.shader):continue
		terrain.volumes.bind(material,quality)
		if terrain._textures.has("diffuse_field"):
			material.set_shader_parameter("diffuse_field",terrain._textures.diffuse_field)
			material.set_shader_parameter("local_fill",1.)
		material.set_shader_parameter("vista",terrain.water.get_shader_parameter("vista"))
		material.set_shader_parameter("sundome",sky.get_shader_parameter("sundome"))
		material.set_shader_parameter("earth",terrain._textures.relief_map)
		material.set_shader_parameter("ink",terrain._textures.colour_map)
		material.set_shader_parameter("survey",terrain._textures.history_map)
		var highest:=quality=="cinematic" and OS.get_cmdline_user_args().has("--max-lighting")
		material.set_shader_parameter("reflection_budget",15 if highest else 12 if quality=="cinematic" else 10 if quality=="high" else 8 if quality=="medium" else 5)
