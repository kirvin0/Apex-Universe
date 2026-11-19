extends SceneTree

const Polish = preload("res://scripts/presentation/track_visual_polish.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var failures := 0
	var park := (load("res://assets/tracks/apex-park.glb") as PackedScene).instantiate() as Node3D
	var asphalt := park.find_child("Mesh", true, false) as MeshInstance3D
	var outfield_base := park.find_child("Mesh_006", true, false) as MeshInstance3D
	var outfield := park.find_child("Mesh_008", true, false) as MeshInstance3D
	var rubber := park.find_child("racing-line-rubber-deposits", true, false) as MeshInstance3D
	if asphalt == null or asphalt.mesh == null:
		push_error("APEX Park asphalt mesh is missing")
		quit(1)
		return
	var source_mesh := asphalt.mesh
	var source_material := asphalt.get_active_material(0) as StandardMaterial3D
	var source_vertices: PackedVector3Array = source_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vertex_count := source_vertices.size()
	var result: Dictionary = Polish.apply(park, "apex-park", "medium")
	var material := asphalt.get_surface_override_material(0) as StandardMaterial3D
	if not result.get("applied", false) or material == null:
		push_error("APEX Park visual polish did not override its asphalt material")
		failures += 1
	if material != null and (not material.detail_enabled or material.detail_albedo == null):
		push_error("Medium quality asphalt must include the filtered grain texture")
		failures += 1
	if material != null and source_material != null and material.albedo_color.r >= source_material.albedo_color.r * 0.8:
		push_error("APEX Park road should use the darker graphite base color")
		failures += 1
	if outfield_base == null or outfield_base.get_surface_override_material(0) == null or outfield == null or outfield.get_surface_override_material(0) == null:
		push_error("APEX Park outfield should receive its softened grass material")
		failures += 1
	if rubber == null or rubber.get_surface_override_material(0) == null or (rubber.get_surface_override_material(0) as StandardMaterial3D).albedo_color.a <= 0.18:
		push_error("Existing racing-line rubber marks should remain visible after art direction")
		failures += 1
	if asphalt.mesh != source_mesh or asphalt.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() != vertex_count:
		push_error("Visual polish changed the physical/render road mesh geometry")
		failures += 1
	Polish.apply(park, "apex-park", "high")
	var high_quality_material := asphalt.get_surface_override_material(0) as StandardMaterial3D
	if high_quality_material == null or high_quality_material.detail_normal == null:
		push_error("High quality APEX Park asphalt must include its subtle normal detail")
		failures += 1
	var sierra := (load("res://assets/tracks/sierra-alta.glb") as PackedScene).instantiate() as Node3D
	var sierra_asphalt := sierra.find_child("Mesh", true, false) as MeshInstance3D
	Polish.apply(sierra, "sierra-alta", "high")
	if sierra_asphalt == null or sierra_asphalt.get_surface_override_material(0) != null:
		push_error("APEX Park polish must not alter another track")
		failures += 1
	print("TRACK_VISUAL_POLISH_TEST ", "7 checks, ", failures, " failures; ", JSON.stringify(result))
	park.free()
	sierra.free()
	quit(failures)
