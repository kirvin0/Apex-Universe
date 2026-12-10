extends RefCounted

const SURFACE := preload("res://scripts/presentation/apex_park_venue_finish.gdshader")
const DATA := preload("res://assets/tracks/apex-park-surface-data.png")


static func architecture() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = "Park / venue paint, steel and glazing"
	material.shader = SURFACE
	material.set_shader_parameter("finish_data", DATA)
	return material


static func mineral(tint: Color) -> ShaderMaterial:
	var material := architecture()
	material.resource_name = "Park / mineral ground and track paint"
	material.set_shader_parameter("vertex_paint", false)
	material.set_shader_parameter("mineral_ground", true)
	material.set_shader_parameter("finish_tint", tint)
	return material
