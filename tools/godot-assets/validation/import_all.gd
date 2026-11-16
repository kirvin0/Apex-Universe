extends SceneTree

func _initialize() -> void:
	var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://assets/manifest.json"))
	var paths: Array=[]
	for car in manifest.cars: paths.append_array([car.path,car.player_path,car.race_path])
	for track in manifest.tracks: paths.append_array([track.path,track.prototypes])
	for assembly in manifest.assemblies: paths.append(assembly.path)
	for path in paths:
		var document:=GLTFDocument.new()
		var state:=GLTFState.new()
		if document.append_from_file(path,state)!=OK:
			push_error("Native asset import failed: "+path)
			quit(1)
			return
		var scene:=document.generate_scene(state)
		if scene==null:
			quit(1)
			return
		if "/cars/" in path:
			for anchor in ["Shell","Glass","wheel_fl","wheel_fr","wheel_rl","wheel_rr","wheel_spin_fl","wheel_spin_fr","wheel_spin_rl","wheel_spin_rr"]:
				if scene.find_child(anchor,true,false)==null:
					push_error("Missing native animation anchor "+anchor+" in "+path)
					quit(1)
					return
			if not path.ends_with("-race.glb"):
				if scene.find_child("Cockpit",true,false)==null or scene.find_child("cockpit_steering",true,false)==null:
					push_error("Missing native cockpit in "+path)
					quit(1)
					return
		scene.free()
	print("APEX_NATIVE_IMPORT_ALL ",paths.size()," glTF scenes passed")
	quit(0)
