extends SceneTree
var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var world=preload("res://scripts/presentation/garage_world.gd").new()
	root.add_child(world)
	world.apply_quality("high")
	checks+=1
	if root.msaa_3d!=Viewport.MSAA_2X:
		failures+=1
		push_error("High quality keeps detailed shadows with the balanced2xAA budget")
	world.apply_quality("cinematic")
	checks+=1
	if root.msaa_3d!=Viewport.MSAA_8X:
		failures+=1
		push_error("Cinematic retains its explicit8xAA mode")
	world.free()
	print("GRAPHICS_QUALITY_TEST ",checks," checks, ",failures," failures")
	quit(failures)
