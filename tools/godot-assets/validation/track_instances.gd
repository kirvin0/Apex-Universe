extends SceneTree

func _initialize() -> void:
	var adapter=load("res://assets/native_assets.gd")
	for id in ["apex-park","sierra-alta","port-aurora","drag-strip"]:
		var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s-instances.json" % id))
		var document:=GLTFDocument.new()
		var state:=GLTFState.new()
		assert(document.append_from_file("res://assets/tracks/%s-instances.glb" % id,state)==OK)
		var prototype=document.generate_scene(state)
		var track:=Node3D.new()
		var instances=adapter.attach_track_instances(track,id,prototype,data)
		assert(instances.get_child_count()==data.batches.size())
		var expected:=0
		var actual:=0
		for index in data.batches.size():
			var batch: Dictionary=data.batches[index]
			expected+=batch.transforms.size()/16
			var mesh: MultiMeshInstance3D=instances.get_child(index)
			actual+=mesh.multimesh.instance_count
			var transform: Transform3D=mesh.multimesh.get_instance_transform(0)
			if transform.origin.distance_to(Vector3(batch.transforms[12],batch.transforms[13],batch.transforms[14]))>=0.001:
				print("BAD_TRANSFORM ",index," actual ",transform.origin," expected ",Vector3(batch.transforms[12],batch.transforms[13],batch.transforms[14]))
				quit(1)
				return
			assert(transform.origin.distance_to(Vector3(batch.transforms[12],batch.transforms[13],batch.transforms[14]))<0.001)
			assert(mesh.multimesh.use_colors==(batch.colors is Array))
		assert(actual==expected)
		print("APEX_NATIVE_INSTANCES ",id," ",actual," instances in ",instances.get_child_count()," spatial batches")
		track.free()
	quit(0)
