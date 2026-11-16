extends RefCounted
## Native glTF adapter for source visibility and spatially partitioned MultiMesh.
## All coordinates are metres, +Y up, +Z vehicle-forward, +X driver/left side.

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

static func attach_track_instances(track_root: Node3D, track_id: String, prototype_scene: Node3D = null, instance_data: Dictionary = {}) -> Node3D:
	var parent := Node3D.new()
	parent.name = "NativeTrackInstances"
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
	for batch in data.get("batches", []):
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
		if colors is Array:
			for surface in range(multimesh.mesh.get_surface_count()):
				var material := multimesh.mesh.surface_get_material(surface) as BaseMaterial3D
				if material:
					material.vertex_color_use_as_albedo = true
		parent.add_child(node)
		index += 1
	prototypes.free()
	track_root.add_child(parent)
	return parent
