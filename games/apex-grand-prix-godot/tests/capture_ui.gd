extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	root.size = Vector2i(1920,1080)
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	for frame in range(45):
		await process_frame
	if app.get("world") == null or app.get("body") == null:
		push_error("Native application did not initialize")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var status := image.save_png("res://artifacts/native-garage.png")
	print("NATIVE_CAPTURE: ",image.get_width(),"x",image.get_height()," save=",status," draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit(status)
