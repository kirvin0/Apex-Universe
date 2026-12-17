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
				node.position=record.get("position",Vector3.ZERO)
				node.visibility_range_end_margin=float(record.get("visibility_range_end_margin",0.0))
				node.visibility_range_fade_mode=int(record.get("visibility_range_fade_mode",GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED))
				node.cast_shadow=record.shadow
				node.visibility_range_end=record.distance
				for meta_key: String in ["source_name","batch_cell_size","batch_cell_x","batch_cell_z"]:
					if record.has(meta_key): node.set_meta(meta_key,record[meta_key])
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
	elif track_id == "port-aurora":
		# Non-shadowing port scenery is light enough for 512 m cells; keep shadow
		# casters in 256 m cells so distant container yards do not inflate shadows.
		batches = coalesce_track_batches(batches, 512.0, 256.0, true)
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
		node.position = batch.get("origin",Vector3.ZERO)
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
		elif track_id == "port-aurora":
			var source_name := str(batch.get("source_name", batch.get("name", "")))
			node.set_meta("source_name",source_name)
			if batch.has("cell_size"):
				node.set_meta("batch_cell_size",batch.cell_size)
				node.set_meta("batch_cell_x",batch.cell_x)
				node.set_meta("batch_cell_z",batch.cell_z)
			var range_end := 0.0
			if source_name.begins_with("catch-fence-supports"):
				range_end=1050.0
			elif source_name.begins_with("port-aurora-container-yards"):
				range_end=900.0
			elif source_name.begins_with("port-waterfront-warehouses"):
				range_end=1500.0
			elif source_name.begins_with("port-industrial-skyline"):
				range_end=1950.0
			elif source_name.begins_with("venue-architecture"):
				range_end=1200.0
			elif source_name == "start-lights":
				range_end=420.0
			if range_end > 0.0:
				node.visibility_range_end=range_end
				node.visibility_range_end_margin=minf(75.0,range_end*.08)
				node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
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
			var record := {"name":node.name,"buffer":node.multimesh,"shadow":node.cast_shadow,"distance":node.visibility_range_end,"position":node.position,"visibility_range_end_margin":node.visibility_range_end_margin,"visibility_range_fade_mode":node.visibility_range_fade_mode}
			for meta_key: String in ["source_name","batch_cell_size","batch_cell_x","batch_cell_z"]:
				if node.has_meta(meta_key): record[meta_key]=node.get_meta(meta_key)
			props.append(record)
		if static_venue_cache.size()>=STATIC_VENUE_CACHE_LIMIT: static_venue_cache.pop_front()
		static_venue_cache.append({"track_id":track_id,"exclude":exclude,"props":props})
	track_root.add_child(parent)
	return parent

static func coalesce_track_batches(batches: Array, cell_size: float, shadow_cell_size := 0.0, center_cells := false) -> Array:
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
		if casts_shadow and shadow_cell_size > 0.0:
			chunk_size = minf(chunk_size, shadow_cell_size)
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
		var group: Dictionary = groups[key]
		if center_cells:
			var origin := Vector3((float(group.cell_x)+.5)*float(group.cell_size),0.0,(float(group.cell_z)+.5)*float(group.cell_size))
			var centered: Array = group.transforms
			for transform_offset in range(0,centered.size(),16):
				centered[transform_offset+12]=float(centered[transform_offset+12])-origin.x
				centered[transform_offset+13]=float(centered[transform_offset+13])-origin.y
				centered[transform_offset+14]=float(centered[transform_offset+14])-origin.z
			group["origin"]=origin
		result.append(group)
	return result

# Metallic base, clear coat roughness, shoulder curvature and belt height.
# Race and garage use the same calibration for every body and paint colour.
const PAINT_PROFILES := {
	"aurora": Vector4(.53, .252, .175, .84),
	"veloce": Vector4(.54, .176, .24, .73),
	"nord": Vector4(.59, .208, .15, .81),
	"tempest": Vector4(.49, .163, .25, .66),
	"pinnacle": Vector4(.61, .167, .22, .61),
	"kerbside": Vector4(.35, .252, .14, .86),
	"cinder": Vector4(.57, .225, .18, .83),
	"volt": Vector4(.51, .188, .23, .86),
	"stratos": Vector4(.41, .218, .24, .63),
	"apex-gt": Vector4(.56, .175, .21, .66),
}

static func car_paint(source: StandardMaterial3D, color: Color, venue: Texture2D, studio: bool, detailed: bool, car_id: String = "") -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://scripts/presentation/vehicle_lacquer.gdshader")
	finish.resource_name = "exterior_paint"
	if PAINT_PROFILES.has(car_id):
		finish.set_shader_parameter("finish_profile", PAINT_PROFILES[car_id])
	finish.set_shader_parameter("paint_color", color)
	finish.set_shader_parameter("venue_reflection", venue)
	finish.set_shader_parameter("studio", studio)
	finish.set_shader_parameter("detailed", detailed)
	if source.albedo_texture:
		finish.set_shader_parameter("base_map", source.albedo_texture)
		finish.set_shader_parameter("has_base_map", true)
	return finish

static func finish_wheels(root: Node3D, car_id: String = "", driving:bool=false) -> void:
	var compound: ShaderMaterial
	if car_id == "aurora":
		compound = ShaderMaterial.new()
		compound.resource_name = "Tyre rubber"
		compound.shader = preload("res://scripts/presentation/aurora_tyre.gdshader")
		compound.set_shader_parameter("driving",driving)
		# In the car the coil is behind the liner. Keep the exposed
		# workshop spring and the red brake caliper on their own materials.
		for strut in root.find_children("*coil spring*motion", "Node3D", true, false):
			for mesh: MeshInstance3D in strut.find_children("*", "MeshInstance3D", true, false):
				if not mesh.mesh: continue
				for surface in mesh.mesh.get_surface_count():
					var source := mesh.get_active_material(surface) as StandardMaterial3D
					if not source or source.resource_name != "Caliper ceramic red": continue
					var shaded := source.duplicate() as StandardMaterial3D
					shaded.albedo_color = Color("372124")
					shaded.roughness = .62
					mesh.set_surface_override_material(surface, shaded)
	# Several imports share anonymous glTF materials between rims and trim.
	# Scope the override to the spinning wheel and keep tread maps and LODs.
	var finishes := {}
	for spin in root.find_children("wheel_spin_*","Node3D",true,false):
		for part: MeshInstance3D in spin.find_children("*","MeshInstance3D",true,false):
			if not part.mesh: continue
			for i in part.mesh.get_surface_count():
				var source := part.get_active_material(i) as StandardMaterial3D
				if not source or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: continue
				if compound and source.resource_name == "Tyre rubber":
					part.set_surface_override_material(i, compound)
					continue
				if not finishes.has(source):
					var rubber := source.metallic < .1 and source.roughness > .80 and source.albedo_color.v < .4
					var machined := source.metallic >= .45 and source.roughness <= .55
					if not rubber and not machined: continue
					var finish := source.duplicate() as StandardMaterial3D
					if rubber:
						finish.roughness = .771 if driving else .73
						finish.metallic_specular = .298 if driving else .26
					else:
						finish.roughness = maxf(.263,source.roughness*.89) if driving else maxf(.20, source.roughness * .77)
						finish.metallic = minf(.88, source.metallic + .079) if driving else minf(.95, source.metallic + .13)
						if source.resource_name == "S1 forged satin silver":
							finish.albedo_color = Color("c2c3c6")
							finish.metallic = .85
							finish.roughness = .27
					finishes[source] = finish
				part.set_surface_override_material(i, finishes[source])

static func contact_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/presentation/contact_shadow.gdshader")
	return material
