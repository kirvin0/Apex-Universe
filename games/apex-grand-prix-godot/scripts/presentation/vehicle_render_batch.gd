extends RefCounted
## Render-only rigid skinning. Authoring meshes, pivots and force state stay separate.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const RIGID_ROLES=["suspension_link","anti_roll_arm","anti_roll_link","damper_body","damper_rod","spring_seat_lower","spring_seat_upper","plunge_shaft_inner","plunge_shaft_outer","wheel_carrier","rear_axle_beam","steering_rack"]

static func _rigid(basis: Basis) -> bool:
	return absf(basis.determinant()-1.0)<0.00001 and basis.x.is_normalized() and basis.y.is_normalized() and basis.z.is_normalized()

static func _bucket(material: Material) -> Dictionary:
	return {"material":material,"vertices":[],"normals":[],"tangents":[],"uv":[],"uv2":[],"colors":[],"bones":[],"weights":[],"indices":[]}

# Only race instances use this policy. The car body, tyre casings,
# wings, mirrors and the large cabin pieces still cast full shadows.
# Sub-centimetre fittings inside opaque housings must not be re-drawn
# in every sun cascade and every mirror. Materials and meshes are shared
# with the garage, so keep changes local to GeometryInstance3D.
static func prepare_race(state: Dictionary, closed_cockpit: bool) -> void:
	var model: Node3D = state.model
	var culled: Array[Node3D] = []
	var casings: Array[GeometryInstance3D] = []
	for group in ["Engine","Gearbox","Driveline","Suspension","RigidMechanismSkeleton","Cockpit"]:
		var branch := model.get_node_or_null(group) as Node3D
		if not branch: continue
		var cabin: bool = group == "Cockpit"
		for part: MeshInstance3D in branch.find_children("*","MeshInstance3D",true,false):
			if not part.mesh: continue
			if cabin and (Geometry._relative(part,model)*part.mesh.get_aabb()).size.length() > .38: continue
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if closed_cockpit and not cabin and branch.visible:
			culled.append(branch)
	# Veloce groups its powertrain under Shell, with the fixed inboard links.
	# Wheel pivots, brake discs and the outboard carriers stay independent.
	if closed_cockpit:
		var outer := model.find_child("GT02Rosso",true,false)
		if outer:
			var inner := outer.get_parent().get_node_or_null("Veloce-running-gear") as Node3D
			if inner and inner.visible: culled.append(inner)
	var radius := float(state.geometry.wheel_radius)
	for corner in state.corners.values():
		var wheel: Node3D = corner.pivot
		if not wheel: continue
		var parts := wheel.find_children("*","MeshInstance3D",true,false)
		var blockers: Array[GeometryInstance3D] = []
		for part: MeshInstance3D in parts:
			if not part.mesh or not part.is_visible_in_tree() or not part.layers: continue
			if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON: continue
			var box: AABB = Geometry._relative(part,wheel) * part.mesh.get_aabb()
			if box.size.x >= .4*radius and minf(box.size.y,box.size.z) >= 1.94*radius:
				blockers.append(part)
		# Keep the original shadow path for an unfamiliar wheel assembly.
		if blockers.is_empty(): continue
		for part: MeshInstance3D in parts:
			if not part.mesh or not part.is_visible_in_tree() or not part.layers: continue
			if part in blockers:
				if closed_cockpit: casings.append(part)
			else:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if closed_cockpit: culled.append(part)
	state.enclosed_parts = culled
	state.tyre_shadows = casings
	state.in_cabin = false

static func set_cockpit(state: Dictionary, inside: bool) -> void:
	if state.get("in_cabin",inside) == inside: return
	state.in_cabin = inside
	for part: Node3D in state.enclosed_parts: part.visible = not inside
	for part: GeometryInstance3D in state.tyre_shadows:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if inside else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

static func create(state: Dictionary) -> Dictionary:
	if not state.geometry.authored: return {}
	var model: Node3D=state.model
	var motion_nodes := {}
	for entry in state.links: motion_nodes[entry.node]=entry
	var skeleton := Skeleton3D.new()
	skeleton.name="RigidMechanismSkeleton"
	var skin := Skin.new()
	var bones: Array=[]
	var buckets := {}
	var chunks: Array=[]
	var sources := {}
	for entry in state.links:
		if str(entry.data.native_motion) not in RIGID_ROLES or not _rigid(entry.base.basis): continue
		var candidates: Array=[entry.node] if entry.node is MeshInstance3D else []
		candidates.append_array(entry.node.find_children("*","MeshInstance3D",true,false))
		var selected: Array=[]
		for source: MeshInstance3D in candidates:
			var owner_node: Node=source
			while owner_node!=model and not motion_nodes.has(owner_node): owner_node=owner_node.get_parent()
			if owner_node!=entry.node or source.mesh==null or not source.mesh is ArrayMesh or source.skin!=null: continue
			if not source.is_visible_in_tree() or source.layers!=1 or source.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON: continue
			if source.mesh.get_blend_shape_count()!=0: continue
			var allowed := true
			for surface in source.mesh.get_surface_count():
				var material=source.get_active_material(surface)
				if not material is BaseMaterial3D or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or material.uv1_triplanar or material.uv2_triplanar:
					allowed=false
				if source.mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES: allowed=false
			if allowed: selected.append(source)
		if selected.is_empty(): continue
		var bone := skeleton.get_bone_count()
		skeleton.add_bone("mechanism_%d"%bone)
		var rest: Transform3D=Geometry._relative(entry.node,model)
		skeleton.set_bone_rest(bone,rest)
		var inverse: Transform3D=rest.affine_inverse()
		skin.add_bind(bone,inverse)
		bones.append({"entry":entry,"inverse":inverse,"index":bone})
		for source: MeshInstance3D in selected:
			var transform: Transform3D=Geometry._relative(source,model)
			var normal_basis := transform.basis.inverse().transposed()
			for surface in source.mesh.get_surface_count():
				var material: Material=source.get_active_material(surface)
				var key: int=material.get_instance_id()
				if not buckets.has(key): buckets[key]=_bucket(material)
				var bucket: Dictionary=buckets[key]
				var arrays: Array=source.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
				var tangents: PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
				var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
				var uv2: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2]!=null else PackedVector2Array()
				var colors: PackedColorArray=arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
				var offset: int=bucket.vertices.size()
				for index in vertices.size():
					bucket.vertices.append(transform*vertices[index])
					var normal := (normal_basis*normals[index]).normalized() if index<normals.size() else Vector3.UP
					bucket.normals.append(normal)
					var tangent := normal.cross(Vector3.UP).normalized() if absf(normal.y)<.99 else Vector3.RIGHT
					var handedness := 1.0
					if index*4+3<tangents.size():
						tangent=(transform.basis*Vector3(tangents[index*4],tangents[index*4+1],tangents[index*4+2])).normalized()
						handedness=tangents[index*4+3]
					bucket.tangents.append_array([tangent.x,tangent.y,tangent.z,handedness])
					bucket.uv.append(uv[index] if index<uv.size() else Vector2.ZERO)
					bucket.uv2.append(uv2[index] if index<uv2.size() else Vector2.ZERO)
					bucket.colors.append(colors[index] if index<colors.size() else Color.WHITE)
					bucket.bones.append_array([bone,0,0,0])
					bucket.weights.append_array([1.0,0.0,0.0,0.0])
				var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
				for index in indices if not indices.is_empty() else range(vertices.size()): bucket.indices.append(offset+index)
				chunks.append({"source":source,"source_surface":surface,"key":key,"start":offset,"count":vertices.size()})
			sources[source]=source.layers
	if sources.size()<2 or buckets.size()>=sources.size():
		skeleton.free()
		return {}
	var combined := ArrayMesh.new()
	var surface_indices := {}
	for key in buckets:
		var bucket: Dictionary=buckets[key]
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array(bucket.vertices)
		arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array(bucket.normals)
		arrays[Mesh.ARRAY_TANGENT]=PackedFloat32Array(bucket.tangents)
		arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array(bucket.uv)
		arrays[Mesh.ARRAY_TEX_UV2]=PackedVector2Array(bucket.uv2)
		arrays[Mesh.ARRAY_COLOR]=PackedColorArray(bucket.colors)
		arrays[Mesh.ARRAY_BONES]=PackedInt32Array(bucket.bones)
		arrays[Mesh.ARRAY_WEIGHTS]=PackedFloat32Array(bucket.weights)
		arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(bucket.indices)
		surface_indices[key]=combined.get_surface_count()
		combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		combined.surface_set_material(combined.get_surface_count()-1,bucket.material)
	for chunk in chunks: chunk.surface=surface_indices[chunk.key]
	var instance := MeshInstance3D.new()
	instance.name="RigidMechanismBatch"
	instance.mesh=combined
	instance.skin=skin
	model.add_child(skeleton)
	skeleton.add_child(instance)
	instance.skeleton=NodePath("..")
	for source in sources: source.layers=0
	var result := {"model":model,"skeleton":skeleton,"mesh":instance,"bones":bones,"chunks":chunks,"sources":sources,"active":true}
	apply(result)
	return result

static func apply(batch: Dictionary, solved_poses_are_current: bool = false) -> void:
	if batch.is_empty() or not batch.active: return
	if not is_instance_valid(batch.model) or not is_instance_valid(batch.skeleton): return
	for bone in batch.bones:
		# RaceView calls this synchronously after the kinematic solve. Other
		# callers retain the live hierarchy path, including external animations.
		var current: Transform3D=bone.entry.model_pose if solved_poses_are_current and bone.entry.has("model_pose") else Geometry._relative(bone.entry.node,batch.model)
		# These bones have no parents; Godot bone poses are local transforms,
		# while Skin contains the inverse rest matrices for root-space vertices.
		var pose: Transform3D=current
		if not _rigid(pose.basis):
			restore(batch)
			return
		batch.skeleton.set_bone_pose(bone.index,pose)

static func restore(batch: Dictionary) -> void:
	if batch.is_empty() or not batch.active: return
	for source in batch.sources:
		if is_instance_valid(source): source.layers=int(batch.sources[source])
	batch.active=false
	if is_instance_valid(batch.skeleton):
		batch.skeleton.get_parent().remove_child(batch.skeleton)
		batch.skeleton.queue_free()
