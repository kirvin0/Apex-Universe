extends SceneTree
var failures := 0
var checks := 0
var Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func posed_vertex_error(batch: Dictionary) -> float:
	var baked: ArrayMesh=batch.mesh.bake_mesh_from_current_skeleton_pose() if DisplayServer.get_name()!="headless" else null
	var maximum := 0.0
	for chunk in batch.chunks:
		var original: PackedVector3Array=chunk.source.mesh.surface_get_arrays(chunk.source_surface)[Mesh.ARRAY_VERTEX]
		var arrays: Array=batch.mesh.mesh.surface_get_arrays(chunk.surface)
		var rendered: PackedVector3Array=baked.surface_get_arrays(chunk.surface)[Mesh.ARRAY_VERTEX] if baked else arrays[Mesh.ARRAY_VERTEX]
		var transform: Transform3D=Geometry._relative(chunk.source,batch.model)
		for index in original.size():
			var actual: Vector3=rendered[chunk.start+index]
			if baked==null:
				var bone: int=arrays[Mesh.ARRAY_BONES][(chunk.start+index)*4]
				actual=batch.skeleton.get_bone_global_pose(bone)*batch.mesh.skin.get_bind_pose(bone)*actual
			maximum=maxf(maximum,actual.distance_to(transform*original[index]))
	return maximum

func run() -> void:
	var Batch=load("res://scripts/presentation/vehicle_render_batch.gd")
	check(Batch!=null,"Rigid rendering batch implementation exists")
	if Batch==null:
		print("VEHICLE_RENDER_BATCH_TEST ",checks," checks, ",failures," failures")
		quit(1)
		return
	var model := Node3D.new()
	root.add_child(model)
	var material := StandardMaterial3D.new()
	var links: Array=[]
	var sources: Array=[]
	for index in range(3):
		var pivot := Node3D.new()
		model.add_child(pivot)
		pivot.position=Vector3(index,0,0)
		var source := MeshInstance3D.new()
		var primitive := BoxMesh.new()
		primitive.size=Vector3(.2,.3,.4)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,primitive.surface_get_arrays(0))
		source.mesh=mesh
		source.material_override=material
		pivot.add_child(source)
		links.append({"node":pivot,"base":pivot.transform,"data":{"native_motion":"spring" if index==2 else "suspension_link"}})
		sources.append(source)
	var state := {"model":model,"links":links,"geometry":{"authored":true}}
	var batch: Dictionary=Batch.create(state)
	check(not batch.is_empty(),"Two rigid parts produce a render batch")
	if batch.is_empty(): quit(1);return
	check(batch.skeleton.get_bone_count()==2,"Elastic springs retain their original deformation path")
	check(batch.mesh.mesh.get_surface_count()==1,"Rigid equal-material parts use one surface")
	check(sources[0].layers==0 and sources[1].layers==0 and sources[2].layers==1,"Only batched geometry stops drawing; excluded springs remain visible")
	check(sources[0].visible and sources[1].visible,"Original hierarchy and child visibility stay usable")
	links[0].node.transform=Transform3D(Basis.from_euler(Vector3(.2,.1,-.3)),Vector3(.1,.3,.2))
	links[1].node.position+=Vector3(0,.15,-.1)
	Batch.apply(batch)
	await process_frame
	var baked: ArrayMesh=batch.mesh.bake_mesh_from_current_skeleton_pose() if DisplayServer.get_name()!="headless" else null
	check(baked!=null or DisplayServer.get_name()=="headless","The GPU skin can bake its actual skeleton pose; the dummy renderer uses native bone matrices")
	var maximum_error := 0.0
	for chunk in batch.chunks:
		var original: PackedVector3Array=chunk.source.mesh.surface_get_arrays(chunk.source_surface)[Mesh.ARRAY_VERTEX]
		var arrays: Array=batch.mesh.mesh.surface_get_arrays(chunk.surface)
		var rendered: PackedVector3Array=baked.surface_get_arrays(chunk.surface)[Mesh.ARRAY_VERTEX] if baked else arrays[Mesh.ARRAY_VERTEX]
		var transform: Transform3D=Geometry._relative(chunk.source,model)
		for index in original.size():
			var actual: Vector3=rendered[chunk.start+index]
			if baked==null:
				var bone: int=arrays[Mesh.ARRAY_BONES][(chunk.start+index)*4]
				actual=batch.skeleton.get_bone_global_pose(bone)*batch.mesh.skin.get_bind_pose(bone)*actual
			maximum_error=maxf(maximum_error,actual.distance_to(transform*original[index]))
	check(maximum_error<0.00001,"GPU skin batching retains actual posed vertices within 0.01mm")
	links[0].node.scale=Vector3(1,.9,1)
	Batch.apply(batch)
	check(not batch.active,"Unexpected nonrigid motion falls back to the original renderer")
	check(sources[0].layers==1 and sources[1].layers==1,"Batch teardown restores original draw layers")
	model.free()
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars.filter(func(car):return car.id=="aurora")[0]
	for suffix in ["-player","-race"]:
		var imported=(load("res://assets/cars/aurora"+suffix+".glb") as PackedScene).instantiate() as Node3D
		root.add_child(imported)
		preload("res://assets/native_assets.gd").apply_source_visibility(imported)
		var binding: Dictionary=Geometry.bind(imported,spec)
		var actual: Dictionary=Batch.create(binding)
		check(not actual.is_empty(),"Actual Aurora rigid mechanisms batch: "+suffix)
		if actual.is_empty(): imported.free();continue
		check(actual.sources.size()>20 and actual.mesh.mesh.get_surface_count()<actual.sources.size()/2,"Actual opaque mechanism surfaces combine without dropping parts: "+suffix)
		for pose in range(3):
			Geometry.apply(binding,{"steer":(pose-1)*.3,"pitch":.012*(pose-1),"roll":.015*(pose-1),"body_drop":.012,"forward_speed":5.0},.016)
			Batch.apply(actual,true)
			await process_frame
			var error := posed_vertex_error(actual)
			maximum_error=maxf(maximum_error,error)
			check(actual.active and error<0.00001,"Actual skinned mechanism vertices match their original posed meshes: "+suffix)
		Batch.prepare_race(binding,suffix=="-player")
		var tyre_count: int = binding.tyre_shadows.size()
		check(actual.mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Suspension does not repeat in shadow passes")
		var shell := binding.shell as Node3D
		Batch.set_cockpit(binding,true)
		if suffix == "-player":
			check(tyre_count>=4 and binding.enclosed_parts.size()>=4,"Closed cabin has tyre shadows and protected hardware")
			check(binding.enclosed_parts.all(func(x):return not x.visible) and shell.visible,"Cabin keeps the body and hides enclosed hardware")
			check(binding.tyre_shadows.all(func(x):return x.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY),"Tyres still cast shadows from inside")
		else:
			check(tyre_count==0 and binding.enclosed_parts.is_empty() and actual.mesh.is_visible_in_tree(),"Opponents stay visible to racing and mirror cameras")
		Batch.set_cockpit(binding,false)
		check(binding.enclosed_parts.all(func(x):return x.visible) and binding.tyre_shadows.all(func(x):return x.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON),"External cameras restore full wheel geometry")
		print("ACTUAL_RIG_RENDER_BATCH ",suffix," sources=",actual.sources.size()," surfaces=",actual.mesh.mesh.get_surface_count()," bones=",actual.skeleton.get_bone_count())
		Batch.restore(actual)
		imported.free()
	print("VEHICLE_RENDER_BATCH_TEST ",checks," checks, ",failures," failures; maximum_vertex_error_m=",maximum_error," renderer=",DisplayServer.get_name())
	quit(failures)
