extends SceneTree
## Serial native GPU thumbnails using the exact runtime garage and player GLBs.

func _initialize() -> void:
	call_deferred("render")

func render() -> void:
	root.size=Vector2i(768,344)
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(768,344)
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_8X
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	Engine.max_fps=60
	var world=load("res://scripts/presentation/garage_world.gd").new()
	viewport.add_child(world)
	for frame in 24:await process_frame
	# The same baked studio reflection and lights remain active. A clear dark
	# backdrop keeps architectural fixtures out of the compact catalog crop.
	for node in world.garage_root.get_children():
		if node is MeshInstance3D and node.name not in ["ShowroomFloor","ShowroomContactOcclusion"]:node.visible=false
	var ids: Array=["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]
	var requested := OS.get_cmdline_user_args()
	if not requested.is_empty():ids=ids.filter(func(id):return id in requested)
	var reports: Array=[]
	for id in ids:
		world.show_car(id)
		world.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		world.camera.keep_aspect=Camera3D.KEEP_WIDTH
		world.camera.size=5.8
		world.camera.position=Vector3(4.8,1.95,5.5)
		world.camera.look_at(Vector3(0,0.58,0))
		for frame in 12:await process_frame
		await RenderingServer.frame_post_draw
		var image:=viewport.get_texture().get_image()
		var destination: String="res://assets/thumbnails/%s.png" % id
		var status:=image.save_png(destination)
		if status!=OK:
			push_error("Cannot save native thumbnail "+id)
			quit(status)
			return
		reports.append({"car":id,"width":image.get_width(),"height":image.get_height(),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)})
	print("NATIVE_THUMBNAILS ",JSON.stringify(reports))
	world.free()
	quit(0)
