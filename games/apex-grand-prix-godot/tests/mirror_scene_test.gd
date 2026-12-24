extends SceneTree
## Real exported mirror hardware/optics with rear scene landmarks and horizon.
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
const Assets=preload("res://assets/native_assets.gd")
var failures:=0
var checks:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var assets:="";var output:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):assets=arg.trim_prefix("--assets-dir=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	var world:=Node3D.new();root.add_child(world)
	var model: Node3D
	if assets.is_empty():model=(load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate()
	else:
		var doc:=GLTFDocument.new();var state:=GLTFState.new()
		if doc.append_from_file(assets+"/aurora-player.glb",state)!=OK:quit(2);return
		model=doc.generate_scene(state)
	world.add_child(model);Assets.apply_source_visibility(model)
	var spec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars.filter(func(c):return c.id=="aurora")[0]
	var rig:=Rig.new();world.add_child(rig);rig.configure_quality("high");check(rig.setup(model,spec),"Actual exported player cabin binds")
	rig.isolate_player_from_mirrors()
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true;camera.near=.025;camera.fov=64;camera.position=Vector3(.35,1.15,-.32);rig.main_camera=camera
	var rendered:=DisplayServer.get_name()!="headless"
	if not rendered:rig.shutdown();quit(failures);return
	root.size=Vector2i(1280,800);root.unfocusable=true
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("88bce9")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.8
	var env:=WorldEnvironment.new();env.environment=environment;world.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-30,0);sun.light_energy=.8;world.add_child(sun)
	var ground:=MeshInstance3D.new();ground.mesh=PlaneMesh.new();ground.mesh.size=Vector2(160,1400)
	var asphalt:=StandardMaterial3D.new();asphalt.albedo_color=Color("424a52");asphalt.roughness=.9;ground.material_override=asphalt;world.add_child(ground)
	for pair in [[-1.8,Color.BLUE],[1.8,Color.RED]]:
		var marker:=MeshInstance3D.new();marker.mesh=BoxMesh.new();marker.mesh.size=Vector3(.7,.8,.6);marker.position=Vector3(pair[0],1.3,-18)
		var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=pair[1];marker.material_override=material;world.add_child(marker)
	for x in [-3.5,3.5]:
		var line:=MeshInstance3D.new();line.mesh=BoxMesh.new();line.mesh.size=Vector3(.10,.003,90);line.position=Vector3(x,.002,-20)
		var white:=StandardMaterial3D.new();white.albedo_color=Color.WHITE;line.material_override=white;world.add_child(line)
	var vehicle:={"rpm":0.0,"gear":1,"speed_kmh":0.0,"forward_speed":0.0,"powertrain":{"idle":900,"redline":7200}}
	var report:={"mirrors":[]}
	# A marker above the lane and beyond the old 210 m culling plane.
	var far_sign:=MeshInstance3D.new()
	far_sign.mesh=BoxMesh.new()
	far_sign.mesh.size=Vector3(26.,10.,2.)
	far_sign.position=Vector3(0.,19.,-540.)
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=Color.GREEN
	far_sign.material_override=paint
	world.add_child(far_sign)
	for entry: Dictionary in rig.mirrors:
		var face: MeshInstance3D=rig.roles[entry.role].face
		var center: Vector3=face.global_transform*face.mesh.get_aabb().get_center()
		var seat:Dictionary=spec.cockpit.eye
		camera.position=Vector3(seat.x,seat.y,seat.z);camera.look_at(center)
		for frame in 20:
			rig.tick(vehicle,1.0/60.0,true)
			await RenderingServer.frame_post_draw
		var reflection: Image=entry.viewport.get_texture().get_image();var red:=0;var blue:=0;var sky:=0;var green:=0
		for y in reflection.get_height():
			for x in reflection.get_width():
				var color:=reflection.get_pixel(x,y)
				if color.g>.6 and color.r<.25 and color.b<.25:green+=1
				if color.r>.6 and color.g<.25 and color.b<.25:red+=1
				if color.b>.6 and color.r<.25 and color.g<.25:blue+=1
				if color.b>.6 and color.g>.4 and color.r>.25:sky+=1
		check(red>5 and blue>5,"Actual mirror sees both rear lane landmarks: "+entry.role)
		check(green>10,"Far sign stays visible in "+entry.role)
		check(sky>reflection.get_width()*reflection.get_height()*.08,"Actual mirror includes rear sky/horizon: "+entry.role)
		report.mirrors.append({"role":entry.role,"red_pixels":red,"blue_pixels":blue,"sky_pixels":sky,"width":reflection.get_width(),"height":reflection.get_height(),"requests":entry.render_requests})
		if not output.is_empty():reflection.save_png(output+"/reflection-"+entry.role+".png");root.get_texture().get_image().save_png(output+"/driver-"+entry.role+".png")
	for side in [-1,1]:
		camera.position=Vector3(side*1.8,1.30,1.1);camera.look_at(Vector3(side*.83,1.01,.57))
		for frame in 3:await RenderingServer.frame_post_draw
		if not output.is_empty():root.get_texture().get_image().save_png(output+"/mount-"+str(side)+".png")
	report.checks=checks;report.failures=failures
	if not output.is_empty():var file:=FileAccess.open(output+"/mirror-scene.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"  "))
	rig.shutdown();print("MIRROR_SCENE_TEST ",JSON.stringify(report));quit(failures)
