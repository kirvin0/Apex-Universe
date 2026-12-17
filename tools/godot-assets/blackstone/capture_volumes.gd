extends SceneTree
# Bake on a GPU offline. A separate world never contains the driver, traffic,
# dashboards, mirrors, weather pass or UI. The scene boxes are the single
# source of positions and projection dimensions, also used in game.
const SkyLight=preload("res://scripts/roam/daylight.gd")
const Volumes=preload("res://scripts/roam/light_volumes.tscn")
func _initialize():
	call_deferred("_capture")

func _capture():
	var out:=OS.get_environment("APEX_PROBE_PATH")
	if out.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.mode=Window.MODE_WINDOWED
	root.unfocusable=true
	root.size=Vector2i(32,32)
	root.position=Vector2i(-2000,-1400)
	var v=SubViewport.new()
	v.size=Vector2i(288,288)
	v.own_world_3d=true
	v.msaa_3d=Viewport.MSAA_2X
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var map=preload("res://scripts/roam/blackstone.gd").new()
	if not map.open(true):quit(3);return
	var sun=DirectionalLight3D.new()
	SkyLight.sun(sun,"cinematic")
	v.add_child(sun)
	var terrain=preload("res://scripts/roam/terrain.gd").new()
	v.add_child(terrain)
	terrain.build(map,"cinematic")
	# Never feed last bake back into a new one through transparent water.
	terrain.water.set_shader_parameter("volume_weight",0.)
	terrain.water.set_shader_parameter("screen_weight",0.)
	var cam=Camera3D.new()
	cam.environment=SkyLight.environment(terrain.library,"cinematic")
	cam.environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	cam.environment.tonemap_exposure=.54
	cam.fov=92.
	cam.near=.04
	cam.current=true
	v.add_child(cam)
	var city=preload("res://scripts/roam/structures.gd").new()
	var sites=preload("res://scripts/roam/settlements.gd").new()
	var woods=preload("res://scripts/roam/forest.gd").new()
	for set_piece in [city,sites,woods]:
		v.add_child(set_piece)
		if not set_piece.build(terrain,"cinematic"):
			quit(4)
			return
	var group=Volumes.instantiate()
	var spec=[]
	for box:ReflectionProbe in group.get_children():
		var p=box.position
		spec.append([str(box.name),p.x,p.y,p.z,box.size.x,box.size.y,box.size.z])
		var pos=Vector2(p.x,p.z)
		terrain.position=Vector3(p.x,0,p.z)
		terrain._update_tiles(pos,0.)
		terrain._water_window(pos)
		for mat in [terrain.ground,terrain.water]:mat.set_shader_parameter("focus",pos)
		cam.position=p
		cam.cull_mask=box.cull_mask
		city.lights.follow(p)
		woods.follow(p)
		var frames=[]
		for axis in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]:
			cam.look_at(p+axis,Vector3.UP if axis.y==0 else Vector3.FORWARD)
			var b=cam.basis
			await process_frame
			await RenderingServer.frame_post_draw
			var name="%s_%d.png"%[box.name,frames.size()]
			if v.get_texture().get_image().save_png(out.path_join(name))!=OK:quit(6);return
			frames.append([name,[b.x.x,b.x.y,b.x.z],[b.y.x,b.y.y,b.y.z],[-b.z.x,-b.z.y,-b.z.z]])
		spec.back().append(frames)
		print("Light box ",box.name)
	var file=FileAccess.open(out.path_join("bounds.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(spec))
	file.close()
	group.free()
	v.queue_free()
	for i in 6:await process_frame
	quit(0)
