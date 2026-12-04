extends RefCounted
## Native glTF adapter for source visibility and spatially partitioned MultiMesh.
## All coordinates are metres, +Y up, +Z vehicle-forward, +X driver/left side.

const STATIC_VENUE_CACHE_LIMIT := 2
static var static_venue_cache: Array[Dictionary] = []

static func apply_source_visibility(root: Node) -> void:
	var extras = root.get_meta("extras", {})
	if extras is Dictionary:
		for key in extras:
			root.set_meta(key, extras[key])
	for child in root.get_children():
		apply_source_visibility(child)
	if root is Node3D and root.has_meta("source_visible"):
		root.visible = bool(root.get_meta("source_visible"))
	if root is GeometryInstance3D and root.has_meta("source_cast_shadow"):
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if root.get_meta("source_cast_shadow") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func attach_track_instances(track_root: Node3D, track_id: String, prototype_scene: Node3D = null, instance_data: Dictionary = {}, exclude: Callable = Callable()) -> Node3D:
	var parent := Node3D.new()
	parent.name = "NativeTrackInstances"
	# Stock batch resources are static. A replay can share the GPU buffers,
	# while fresh Nodes retain independent visibility and material overrides.
	var stock := instance_data.is_empty() and prototype_scene==null and (not exclude.is_valid() or exclude.get_object() is Script)
	if stock:
		for i in range(static_venue_cache.size()-1,-1,-1):
			var entry: Dictionary = static_venue_cache[i]
			if entry.track_id!=track_id or entry.exclude!=exclude: continue
			for record: Dictionary in entry.props:
				var node:=MultiMeshInstance3D.new()
				node.name=record.name
				node.multimesh=record.buffer
				node.cast_shadow=record.shadow
				node.visibility_range_end=record.distance
				if record.has("source_name"): node.set_meta("source_name",record.source_name)
				parent.add_child(node)
			static_venue_cache.remove_at(i)
			static_venue_cache.append(entry)
			track_root.add_child(parent)
			return parent
	var path := "res://assets/tracks/%s-instances" % track_id
	var data = instance_data if not instance_data.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	if not data is Dictionary:
		push_error("Cannot load native track instances: " + track_id)
		return parent
	var prototypes: Node3D = prototype_scene
	if prototypes == null:
		var packed := load(path + ".glb") as PackedScene
		if packed == null:
			push_error("Cannot load native track prototypes: " + track_id)
			return parent
		prototypes = packed.instantiate()
	var meshes := {}
	for node in prototypes.find_children("prototype_*", "MeshInstance3D", true, false):
		meshes[String(node.name)] = node.mesh
	var index := 0
	var batches: Array = data.get("batches", [])
	if exclude.is_valid():
		batches = batches.filter(func(batch: Dictionary) -> bool: return not exclude.call(str(batch.get("name", ""))))
	if track_id == "apex-park":
		# APEX Park's authored 128 m chunks contain many tiny batches for the same
		# prototype. Coalesce those into 512 m sectors to cut draw calls while
		# keeping enough spatial bounds for useful frustum culling.
		batches = coalesce_track_batches(batches, 512.0)
	elif track_id == "sierra-alta":
		batches = coalesce_track_batches(batches, 256.0)
	for batch in batches:
		if not meshes.has(batch.prototype):
			push_error("Missing native track prototype: " + String(batch.prototype))
			continue
		var transforms: Array = batch.transforms
		var colors = batch.get("colors")
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = colors is Array
		multimesh.mesh = meshes[batch.prototype]
		multimesh.instance_count = transforms.size() / 16
		for instance in range(multimesh.instance_count):
			var offset := instance * 16
			var basis := Basis(Vector3(transforms[offset], transforms[offset + 1], transforms[offset + 2]), Vector3(transforms[offset + 4], transforms[offset + 5], transforms[offset + 6]), Vector3(transforms[offset + 8], transforms[offset + 9], transforms[offset + 10]))
			multimesh.set_instance_transform(instance, Transform3D(basis, Vector3(transforms[offset + 12], transforms[offset + 13], transforms[offset + 14])))
			if colors is Array:
				var c := instance * 4
				multimesh.set_instance_color(instance, Color(colors[c], colors[c + 1], colors[c + 2], colors[c + 3]))
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d" % [batch.get("name", "Props"), index]
		node.multimesh = multimesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if batch.get("cast_shadow", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if track_id == "apex-park":
			var source_name := str(batch.get("source_name", batch.get("name", "")))
			node.set_meta("source_name", source_name)
			if source_name.begins_with("oak-leaf-detail"):
				node.visibility_range_end = 125.0
			elif source_name.begins_with("verge-grass-detail"):
				node.visibility_range_end = 122.0
			elif source_name.begins_with("grandstand-spectator"):
				node.visibility_range_end = 250.0
		if colors is Array:
			for surface in range(multimesh.mesh.get_surface_count()):
				var material := multimesh.mesh.surface_get_material(surface) as BaseMaterial3D
				if material:
					material.vertex_color_use_as_albedo = true
		parent.add_child(node)
		index += 1
	prototypes.free()
	if stock:
		var props: Array[Dictionary]=[]
		for node: MultiMeshInstance3D in parent.get_children():
			var record := {"name":node.name,"buffer":node.multimesh,"shadow":node.cast_shadow,"distance":node.visibility_range_end}
			if node.has_meta("source_name"): record.source_name=node.get_meta("source_name")
			props.append(record)
		if static_venue_cache.size()>=STATIC_VENUE_CACHE_LIMIT: static_venue_cache.pop_front()
		static_venue_cache.append({"track_id":track_id,"exclude":exclude,"props":props})
	track_root.add_child(parent)
	return parent

static func coalesce_track_batches(batches: Array, cell_size: float) -> Array:
	var groups: Dictionary = {}
	var sector_size := maxf(64.0, cell_size)
	for source in batches:
		if not source is Dictionary:
			continue
		var transforms: Array = source.get("transforms", [])
		var source_colors = source.get("colors")
		var has_colors := source_colors is Array
		var colors: Array = source_colors if has_colors else []
		var prototype := str(source.get("prototype", ""))
		var source_name := str(source.get("name", ""))
		var casts_shadow := bool(source.get("cast_shadow", true))
		# Grass blades and leaf clumps are culled at close range. Their AABBs
		# need to be tighter than the sectors used for persistent props.
		var chunk_size := minf(sector_size, 128.0) if source_name.begins_with("oak-leaf-detail") or source_name.begins_with("verge-grass-detail") else sector_size
		for instance_index in range(int(transforms.size() / 16)):
			var offset := instance_index * 16
			var cell_x := floori(float(transforms[offset + 12]) / chunk_size)
			var cell_z := floori(float(transforms[offset + 14]) / chunk_size)
			var key := "%s|%d|%d|%d|%d" % [prototype, cell_x, cell_z, int(casts_shadow), int(has_colors)]
			if not groups.has(key):
				groups[key] = {
					"prototype": prototype,
					"name": "APEX_%s_%d_%d" % [prototype, cell_x, cell_z],
					"source_name": source_name,
					"cell_size": chunk_size,
					"cell_x": cell_x,
					"cell_z": cell_z,
					"cast_shadow": casts_shadow,
					"transforms": [],
					"colors": [] if has_colors else null
				}
			var merged: Dictionary = groups[key]
			var merged_transforms: Array = merged["transforms"]
			for value_index in range(16):
				merged_transforms.append(transforms[offset + value_index])
			if has_colors:
				var merged_colors: Array = merged["colors"]
				var color_offset := instance_index * 4
				for channel in range(4):
					merged_colors.append(colors[color_offset + channel])
	var result: Array = []
	var keys: Array = groups.keys()
	keys.sort()
	for key in keys:
		result.append(groups[key])
	return result

static func car_paint(source: StandardMaterial3D, color: Color, venue: Texture2D, studio: bool, detailed: bool) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://scripts/presentation/vehicle_lacquer.gdshader")
	finish.resource_name = "exterior_paint"
	finish.set_shader_parameter("paint_color", color)
	finish.set_shader_parameter("venue_reflection", venue)
	finish.set_shader_parameter("studio", studio)
	finish.set_shader_parameter("detailed", detailed)
	if source.albedo_texture:
		finish.set_shader_parameter("base_map", source.albedo_texture)
		finish.set_shader_parameter("has_base_map", true)
	return finish

static func contact_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/presentation/contact_shadow.gdshader")
	return material
