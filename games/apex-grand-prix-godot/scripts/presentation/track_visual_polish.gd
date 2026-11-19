extends RefCounted
## Visual-only art direction for APEX Park. It never edits the NativeTrack data,
## road mesh, collision shapes, checkpoints, or race rules.

const ASPHALT_GRAIN: Texture2D = preload("res://assets/tracks/apex-park-asphalt-grain.png")
const ASPHALT_NORMAL: Texture2D = preload("res://assets/tracks/apex-park-asphalt-normal.png")

static func apply(track_root: Node3D, track_id: String, quality: String) -> Dictionary:
	if track_root == null or track_id != "apex-park":
		return {"applied": false, "overrides": 0}
	var material_cache: Dictionary = {}
	var overrides := 0
	var touched_meshes := 0
	for mesh_instance: MeshInstance3D in track_root.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		var kind := _surface_kind(str(mesh_instance.name))
		if kind.is_empty():
			continue
		var mesh_touched := false
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var cache_key := "%d:%s:%s" % [source.get_instance_id(), kind, quality]
			var polished: StandardMaterial3D = material_cache.get(cache_key)
			if polished == null:
				polished = _polish_material(source, kind, quality)
				material_cache[cache_key] = polished
			mesh_instance.set_surface_override_material(surface, polished)
			overrides += 1
			mesh_touched = true
		if mesh_touched:
			touched_meshes += 1
	track_root.set_meta("apex_park_visual_polish", 1)
	return {"applied": true, "meshes": touched_meshes, "overrides": overrides}

static func _surface_kind(node_name: String) -> String:
	if node_name == "Mesh":
		return "asphalt"
	if node_name in ["Mesh_006", "Mesh_007", "Mesh_008", "Mesh_009"]:
		return "outfield"
	if node_name.begins_with("infield-terrain-tile"):
		return "infield"
	if node_name in ["Mesh_057", "Mesh_058"]:
		return "hills"
	if node_name == "racing-line-rubber-deposits":
		return "rubber"
	return ""

static func _polish_material(source: StandardMaterial3D, kind: String, quality: String) -> StandardMaterial3D:
	var material := source.duplicate() as StandardMaterial3D
	match kind:
		"asphalt":
			material.albedo_color = _multiply_color(material.albedo_color, Color(0.78, 0.75, 0.68, 1.0))
			material.roughness = 0.96
			material.metallic = 0.0
			if quality != "low":
				material.detail_enabled = true
				material.detail_albedo = ASPHALT_GRAIN
				material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
				# The track UVs already map one texture tile to roughly six metres.
				if quality in ["high", "ultra"]:
					material.detail_normal = ASPHALT_NORMAL
		"outfield":
			material.albedo_color = _multiply_color(material.albedo_color, Color(0.72, 0.68, 0.66, 1.0))
			material.roughness = 1.0
		"infield":
			material.albedo_color = _multiply_color(material.albedo_color, Color(0.73, 0.77, 0.65, 1.0))
			material.roughness = 1.0
		"hills":
			material.albedo_color = _multiply_color(material.albedo_color, Color(0.86, 0.88, 0.86, 1.0))
			material.roughness = 1.0
		"rubber":
			var source_color := material.albedo_color
			material.albedo_color = Color(source_color.r * 0.62, source_color.g * 0.62, source_color.b * 0.62, minf(source_color.a * 1.8, 0.36))
			material.roughness = 0.98
	return material

static func _multiply_color(color: Color, tint: Color) -> Color:
	return Color(color.r * tint.r, color.g * tint.g, color.b * tint.b, color.a)
