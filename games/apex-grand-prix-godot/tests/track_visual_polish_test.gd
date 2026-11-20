extends SceneTree

const Polish = preload("res://scripts/presentation/track_visual_polish.gd")
const Assets = preload("res://assets/native_assets.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var failures := 0
	var park := (load("res://assets/tracks/apex-park.glb") as PackedScene).instantiate() as Node3D
	root.add_child(park)
	var track := NativeTrack.new(JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park.json")))
	var asphalt := park.find_child("Mesh", true, false) as MeshInstance3D
	var outfield_base := park.find_child("Mesh_006", true, false) as MeshInstance3D
	var outfield := park.find_child("Mesh_008", true, false) as MeshInstance3D
	var rubber := park.find_child("racing-line-rubber-deposits", true, false) as MeshInstance3D
	var hill := park.find_child("Mesh_057", true, false) as MeshInstance3D
	if asphalt == null or asphalt.mesh == null:
		push_error("APEX Park asphalt mesh is missing")
		quit(1)
		return
	var source_mesh := asphalt.mesh
	var source_vertices: PackedVector3Array = source_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var root_children := park.find_children("*", "CollisionObject3D", true, false).size()
	var result: Dictionary = Polish.apply(park, "apex-park", "high", track)
	var material := asphalt.get_surface_override_material(0) as ShaderMaterial
	if not result.get("applied", false) or material == null:
		push_error("APEX Park visual polish did not override its asphalt material")
		failures += 1
	if material != null and (material.shader != Polish.PAVEMENT_SHADER or material.get_shader_parameter("aggregate_map") != Polish.PAVING or material.get_shader_parameter("normal_map") != Polish.PAVING_NORMAL or not material.get_shader_parameter("use_bump")):
		push_error("High quality asphalt must use the longitudinal wear shader and authored maps")
		failures += 1
	if material != null:
		var racing_line := material.get_shader_parameter("line_map") as Texture2D
		var baked := racing_line.get_image() if racing_line else null
		var station := 773
		var expected := clampf(.5 + track.line_offset[station] / (track.half_width*2), 0, 1)
		if baked == null or baked.get_width() != track.n or absf(baked.get_pixel(station, 0).r-expected) > .005:
			push_error("The pavement wear must follow the original APEX Park racing line")
			failures += 1
	var kerb := park.find_child("Mesh_004", true, false) as MeshInstance3D
	var wall := park.find_child("Mesh_010", true, false) as MeshInstance3D
	if _paint(kerb) != Polish.KERB or _paint(wall) != Polish.RAIL:
		push_error("Kerb and wall textures must use the APEX Park paint maps")
		failures += 1
	if outfield_base == null or not outfield_base.get_surface_override_material(0) is ShaderMaterial or outfield == null or outfield.get_surface_override_material(0) == null:
		push_error("APEX Park outfield and intermediate grass verge must retain their respective materials")
		failures += 1
	if rubber == null or rubber.visible or park.get_node_or_null("BrakingRubber0") == null:
		push_error("Authored braking strokes must replace the legacy twin lines")
		failures += 1
	var hill_material := hill.get_surface_override_material(0) as StandardMaterial3D if hill != null else null
	if hill_material == null or hill_material.albedo_color.g <= hill_material.albedo_color.r:
		push_error("APEX Park distant hills should retain a clear green landscape color")
		failures += 1
	if Polish.sky_material().get_shader_parameter("cloud_map") != Polish.CLOUD:
		push_error("APEX Park sky must have its authored cloud field")
		failures += 1
	if asphalt.mesh != source_mesh or asphalt.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != source_vertices or park.find_children("*", "CollisionObject3D", true, false).size() != root_children:
		push_error("Visual polish changed the physical/render road mesh geometry")
		failures += 1
	var venue := park.get_node_or_null("APEXParkVenue")
	var gantry := park.get_node_or_null("APEXParkVenue/Gantry") as MeshInstance3D
	if venue == null or gantry == null or not (gantry.get_active_material(0) as StandardMaterial3D).vertex_color_use_as_albedo or result.venue.get("props", 0) < 400:
		push_error("APEX Park must load its painted Blender modules and populated venue")
		failures += 1
	if park.get_node_or_null("StartingGridPaint") == null or park.get_node_or_null("GravelSafetyAprons") == null:
		push_error("APEX Park grid and runoff paint are missing")
		failures += 1
	if venue and (venue.find_children("MeadowRise*", "MultiMeshInstance3D", true, false).size() < 5 or venue.find_children("VergeTuft*", "MultiMeshInstance3D", true, false).size() < 20 or venue.find_children("WallSponsor*", "MultiMeshInstance3D", true, false).is_empty()):
		push_error("Trackside grass, ridge silhouettes and wall sponsors must be present in the race scene")
		failures += 1
	var instance_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park-instances.json"))
	var original_batches: Array = instance_data.get("batches", [])
	var merged_batches: Array = Assets.coalesce_track_batches(original_batches, 512.0)
	var original_instances := 0
	var merged_instances := 0
	var original_transform_sum := 0.0
	var merged_transform_sum := 0.0
	var original_color_sum := 0.0
	var merged_color_sum := 0.0
	var original_color_values := 0
	var merged_color_values := 0
	for batch in original_batches:
		var transforms: Array = batch.get("transforms", [])
		original_instances += int(transforms.size() / 16)
		for value in transforms:
			original_transform_sum += float(value)
		var colors = batch.get("colors")
		if colors is Array:
			original_color_values += colors.size()
			for value in colors:
				original_color_sum += float(value)
	for batch in merged_batches:
		var transforms: Array = batch.get("transforms", [])
		merged_instances += int(transforms.size() / 16)
		for value in transforms:
			merged_transform_sum += float(value)
		var colors = batch.get("colors")
		if colors is Array:
			merged_color_values += colors.size()
			for value in colors:
				merged_color_sum += float(value)
		for offset in range(0, transforms.size(), 16):
			var cell_size: float = batch.cell_size
			if floori(float(transforms[offset + 12]) / cell_size) != int(batch.cell_x) or floori(float(transforms[offset + 14]) / cell_size) != int(batch.cell_z):
				push_error("Coalesced APEX Park instances should remain within their spatial sector")
				failures += 1
				break
	if merged_batches.size() > int(original_batches.size() * 0.38):
		push_error("APEX Park instance batching must preserve both large sectors and local grass/leaf bounds")
		failures += 1
	if merged_instances != original_instances or absf(merged_transform_sum - original_transform_sum) > 0.1 or merged_color_values != original_color_values or absf(merged_color_sum - original_color_sum) > 0.1:
		push_error("Spatial batching should preserve all APEX Park transforms and instance colors")
		failures += 1
	var sierra := (load("res://assets/tracks/sierra-alta.glb") as PackedScene).instantiate() as Node3D
	var sierra_asphalt := sierra.find_child("Mesh", true, false) as MeshInstance3D
	Polish.apply(sierra, "sierra-alta", "high")
	if sierra_asphalt == null or sierra_asphalt.get_surface_override_material(0) != null:
		push_error("APEX Park polish must not alter another track")
		failures += 1
	print("TRACK_VISUAL_POLISH_TEST ", "15 checks, ", failures, " failures; batches ", original_batches.size(), " -> ", merged_batches.size(), "; instances ", merged_instances, "; ", JSON.stringify(result))
	park.free()
	sierra.free()
	quit(failures)


func _paint(mesh: MeshInstance3D) -> Texture2D:
	if mesh == null:
		return null
	var material := mesh.get_surface_override_material(0) as StandardMaterial3D
	return material.albedo_texture if material else null
