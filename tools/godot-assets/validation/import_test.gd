extends SceneTree

func _initialize() -> void:
	var failures := 0
	for filename in OS.get_cmdline_user_args():
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var error := document.append_from_file(filename, state)
		if error != OK:
			push_error("Native import failed: %s (%d)" % [filename, error])
			failures += 1
			continue
		var scene := document.generate_scene(state)
		if scene == null:
			failures += 1
			continue
		var nodes := scene.find_children("*", "", true, false)
		var meshes := 0
		var instances := 0
		var hidden := 0
		for node in nodes:
			if node is MeshInstance3D:
				meshes += 1
			if node is MultiMeshInstance3D:
				instances += node.multimesh.instance_count
			if node.get_meta("extras", {}).get("source_visible", true) == false:
				hidden += 1
		if "/cars/" in filename.replace("\\", "/"):
			var required_nodes := ["Shell", "Glass", "wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr", "wheel_spin_fl", "wheel_spin_fr", "wheel_spin_rl", "wheel_spin_rr"]
			if not filename.get_file().ends_with("-race.glb"):
				required_nodes.append_array(["Cockpit", "cockpit_steering"])
			for required in required_nodes:
				if scene.find_child(required, true, false) == null:
					push_error("Missing native pivot %s in %s" % [required, filename])
					failures += 1
		if meshes == 0 and instances == 0:
			failures += 1
		print(JSON.stringify({"file": filename.get_file(), "native_meshes": meshes, "native_multimesh_instances": instances, "hidden_parts": hidden, "nodes": nodes.size()}))
		scene.free()
	quit(failures)
