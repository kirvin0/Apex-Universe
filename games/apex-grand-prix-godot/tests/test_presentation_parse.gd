extends SceneTree
func _initialize() -> void:
	var failed := 0
	for name in ["ui","garage_world","career_screen","race_view","line_chart","track_map","results_screen","workshop_screen","settings_screen","save_transfer","lobby_screen","assembly_motion","touch_wheel"]:
		var script = load("res://scripts/presentation/%s.gd" % name)
		if script == null or not script.can_instantiate():
			failed += 1
			push_error("Cannot compile native presentation: "+name)
	print("PRESENTATION_PARSE: failures=",failed)
	quit(failed)
