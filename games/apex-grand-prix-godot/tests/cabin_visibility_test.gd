extends SceneTree
## Front-face coverage of actual opaque imported triangles. No career/profile IO.
const Assets=preload("res://assets/native_assets.gd")
var failures:=0
var groups: Dictionary={}
var world: Node3D
var model: Node3D
var colliders: Node3D

func _initialize() -> void:call_deferred("run")

func cast(start: Vector3,finish: Vector3,backfaces: bool=false) -> Dictionary:
	var query:=PhysicsRayQueryParameters3D.create(start,finish,1)
	query.hit_back_faces=backfaces
	query.hit_from_inside=true
	return world.get_world_3d().direct_space_state.intersect_ray(query)

func sample(group: String,start: Vector3,finish: Vector3) -> void:
	if not groups.has(group):groups[group]={"samples":0,"misses":0,"backface_only":0,"examples":[]}
	var entry: Dictionary=groups[group]
	entry.samples+=1
	if cast(start,finish).is_empty():
		entry.misses+=1
		if not cast(start,finish,true).is_empty():entry.backface_only+=1
		if entry.examples.size()<5:entry.examples.append({"from":[start.x,start.y,start.z],"to":[finish.x,finish.y,finish.z]})

func run() -> void:
	var assets:=""
	var output:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):assets=arg.trim_prefix("--assets-dir=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	world=Node3D.new();root.add_child(world)
	if assets.is_empty():model=(load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate()
	else:
		var document:=GLTFDocument.new();var state:=GLTFState.new()
		if document.append_from_file(assets+"/aurora-player.glb",state)!=OK:quit(2);return
		model=document.generate_scene(state)
	world.add_child(model);Assets.apply_source_visibility(model)
	var rig
	if "--trim" in OS.get_cmdline_user_args():
		rig=preload("res://scripts/presentation/cockpit_presentation.gd").new()
		world.add_child(rig)
		rig.preview=true
		var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars[0]
		if not rig.setup(model,spec) or not rig.trim or not rig.trim.bound:
			push_error("Close cockpit surfaces did not bind")
			quit(1)
			return
	colliders=Node3D.new();world.add_child(colliders)
	var meshes:=0
	for source: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if source.mesh==null or not source.is_visible_in_tree():continue
		if source.name=="S1Crystals": continue
		var triangles:=PackedVector3Array()
		for surface in source.mesh.get_surface_count():
			var material=source.get_active_material(surface)
			if material is BaseMaterial3D and material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:continue
			var arrays: Array=source.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			for index in indices if not indices.is_empty() else range(points.size()):triangles.append(points[index])
		if triangles.is_empty():continue
		var shape:=ConcavePolygonShape3D.new();shape.backface_collision=false;shape.set_faces(triangles)
		var body:=StaticBody3D.new();body.name=source.name;body.collision_layer=1
		colliders.add_child(body);body.global_transform=source.global_transform
		var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);meshes+=1
	for frame in 3:await physics_frame
	for x in [-.79,-.74,-.69,-.58,-.40,-.25,0,.25,.40,.58,.69,.74,.79]:
		for z in [-.7,-.5,-.3,-.1,.1,.3,.5]:sample("floor",Vector3(x,.32,z),Vector3(x,.15,z))
	for side in [-1,1]:
		for y in [.30,.36,.42,.53,.68,.84,.92]:
			for z in [-.65,-.45,-.25,-.05,.15,.35,.55]:sample("door_"+str(side),Vector3(side*(.775 if y<.43 else .70),y,z),Vector3(side*1.02,y,z))
	for x in [-.4,0,.4]:
		for z in [-.85,-.6,-.35,-.1,.15]:sample("roof",Vector3(x,1.22,z),Vector3(x,1.53,z))
	var eye:=Vector3(.35,1.15,-.32)
	for target in [Vector3(-.76129194,2.16121191,2.27662872),Vector3(-1.62332319,1.95420985,1.79169176)]:sample("windshield_header",eye,target)
	sample("roof_shoulder",eye,Vector3(-2.55392791,1.90302391,-.33255835))
	for x in [-.3,0,.3]:sample("rear_header",eye,eye+(Vector3(x,1.405,-1.05)-eye)*3)
	for x in [-.55,-.3,0,.3,.55]:
		for y in [.35,.55,.8]:sample("rear",Vector3(x,y,-1.0),Vector3(x,y,-1.82))
	for group in groups:
		if groups[group].misses:
			failures+=1;push_error("Opaque cabin sightline escapes through "+group+": "+str(groups[group].misses)+" / "+str(groups[group].samples))
	var report:={"opaque_meshes":meshes,"groups":groups,"failing_groups":failures,"method":"actual imported opaque triangles; front faces only; glass excluded"}
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name()!="headless" and not output.is_empty():
		root.size=Vector2i(1280,800);root.unfocusable=true
		var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("e32fb4")
		environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.8
		var env:=WorldEnvironment.new();env.environment=environment;world.add_child(env)
		var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-40,-30,0);world.add_child(light)
		var camera:=Camera3D.new();world.add_child(camera);camera.current=true;camera.near=.025;camera.fov=78
		var shots:={"floor": [Vector3(.35,1.15,-.32),Vector3(.35,.27,.1)],"left-door":[Vector3(.35,1.15,-.32),Vector3(.84,.43,-.13)],"right-door":[Vector3(.35,1.15,-.32),Vector3(-.84,.42,-.1)],"rear":[Vector3(.35,1.15,-.32),Vector3(0,.46,-1.55)],"roof":[Vector3(.35,1.15,-.32),Vector3(0,1.43,-.2)]}
		for name in shots:
			camera.position=shots[name][0];camera.look_at(shots[name][1])
			for frame in 3:await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output+"/"+name+".png")
		if not rig:
			rig=preload("res://scripts/presentation/cockpit_presentation.gd").new()
			world.add_child(rig)
			rig.setup(model,{})
		rig.main_camera=camera
		camera.position=Vector3(.35,1.15,-.32);camera.look_at(Vector3(.84,.90,.05))
		var vehicle:={"rpm":0.0,"gear":1,"speed_kmh":0.0,"forward_speed":0.0,"powertrain":{"idle":900.0,"redline":7200.0}}
		var closed_image: Image
		for opened in [false,true]:
			if opened:rig.activate("window_switch_left");rig.activate("window_switch_right")
			for frame in 90:rig.tick(vehicle,1.0/60.0,true)
			for frame in 3:await RenderingServer.frame_post_draw
			var capture:=root.get_texture().get_image()
			capture.save_png(output+("/windows-down.png"if opened else"/windows-up.png"))
			if not opened:closed_image=capture
			else:
				var change:=0.0;var count:=0
				for y in range(500,650,4):
					for x in range(200,650,4):
						var a:=capture.get_pixel(x,y);var c:=closed_image.get_pixel(x,y)
						change+=absf(a.r-c.r)+absf(a.g-c.g)+absf(a.b-c.b);count+=1
				report.window_cabin_occlusion_delta=change/count
				if change/count>.025:failures+=1;push_error("Lowered glass crosses opaque door trim instead of disappearing into its cassette: "+str(change/count))
	report.failures=failures
	if not output.is_empty():
		var file:=FileAccess.open(output+"/coverage.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"  "))
	print("CABIN_VISIBILITY ",JSON.stringify(report))
	quit(failures)
