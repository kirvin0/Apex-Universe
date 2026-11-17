extends SceneTree
## Finite front-face sightline coverage across all actual player cabins.
const Assets=preload("res://assets/native_assets.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
var checks:=0
var failures:=0
var records: Array=[]
var world: Node3D
func _initialize() -> void:call_deferred("run")
func cast(a: Vector3,b: Vector3,mask: int=1) -> Dictionary:
	# Match RaceView.camera.near. Near-eye pilot fragments clipped by the
	# actual renderer must not count as a closed floor or door.
	var query:=PhysicsRayQueryParameters3D.create(a+(b-a).normalized()*.06,b,mask);query.hit_back_faces=false;query.hit_from_inside=true
	return world.get_world_3d().direct_space_state.intersect_ray(query)
func collider(faces: PackedVector3Array,transform: Transform3D,layer: int) -> void:
	if faces.is_empty():return
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=false;shape.set_faces(faces)
	var body:=StaticBody3D.new();body.collision_layer=layer;world.add_child(body);body.global_transform=transform
	var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision)
func run() -> void:
	var output:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	var camera: Camera3D
	if DisplayServer.get_name()!="headless":
		root.size=Vector2i(1280,800);root.unfocusable=true
		camera=Camera3D.new();root.add_child(camera);camera.current=true;camera.near=.06;camera.fov=78
		var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("e32fb4")
		environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.8
		var env:=WorldEnvironment.new();env.environment=environment;root.add_child(env)
		var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-40,-30,0);root.add_child(light)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec: Dictionary in catalog.cars:
		world=Node3D.new();root.add_child(world)
		var model: Node3D=(load("res://assets/cars/%s-player.glb"%spec.id) as PackedScene).instantiate()
		world.add_child(model);Assets.apply_source_visibility(model)
		var binding: Dictionary=Geometry.bind(model,spec)
		for figure in binding.driver:figure.visible=false
		for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if mesh.mesh==null or not mesh.is_visible_in_tree():continue
			var faces:=PackedVector3Array()
			var glazing:=PackedVector3Array()
			var ancestor: Node=mesh;var glass_group:=false
			while ancestor!=model and ancestor!=null:
				if ancestor.name=="Glass":glass_group=true
				ancestor=ancestor.get_parent()
			for surface in mesh.mesh.get_surface_count():
				var material=mesh.get_active_material(surface)
				var transparent: bool=material is BaseMaterial3D and material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
				if transparent and not glass_group:continue
				var arrays: Array=mesh.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
				var triangle_indices: Array=Array(indices) if not indices.is_empty() else range(points.size())
				var triangles:=PackedVector3Array()
				for index in triangle_indices:triangles.append(points[index])
				# Match the actual renderer's authored two-sided trim policy.
				# Adding a reverse physics face does not alter the source material.
				if material is BaseMaterial3D and material.cull_mode==BaseMaterial3D.CULL_DISABLED:
					for index in range(0,triangle_indices.size(),3):
						triangles.append(points[triangle_indices[index+2]]);triangles.append(points[triangle_indices[index+1]]);triangles.append(points[triangle_indices[index]])
				if transparent:glazing.append_array(triangles)
				else:faces.append_array(triangles)
			collider(faces,mesh.global_transform,1);collider(glazing,mesh.global_transform,2)
		for frame in 3:await physics_frame
		var width: float=spec.body.W
		var eye: Dictionary=spec.cockpit.eye
		var record: Dictionary={"id":spec.id,"groups":{},"method":"Sightlines from the actual driver eye; actual opaque render faces including source two-sided trim. Glazing tested separately and window rays reported separately. Finite visible floor/lower-door coverage, not exhaustive part contact validation."}
		var origin:=Vector3(eye.x,eye.y,eye.z)
		for x in [-.40,-.35,-.27,-.18,0,.18,.27,.35,.40]:
			for dz in [-.3,-.1,.1,.3,.5,.7]:sample(record,"floor",origin,Vector3(width*x,-.2,float(eye.z)+dz))
		for side in [-1,1]:
			for drop in [.65,.75,.85,.95]:
				for dz in [-.3,-.1,.1,.3,.5]:sample(record,"door_"+str(side),origin,Vector3(side*width*.60,float(eye.y)-drop,float(eye.z)+dz))
		for group in record.groups:
			if record.groups[group].misses:
				failures+=1;push_error("Cabin coverage misses "+spec.id+" "+group+": "+str(record.groups[group]))
		if camera!=null and not output.is_empty():
			camera.position=origin
			for shot in [["floor",Vector3(eye.x,0,float(eye.z)+.3)],["left-door",Vector3(width*.42,float(eye.y)-.6,float(eye.z)+.1)],["right-door",Vector3(-width*.42,float(eye.y)-.6,float(eye.z)+.1)]]:
				camera.look_at(shot[1])
				for frame in 3:await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(output+"/"+spec.id+"-"+shot[0]+".png")
		records.append(record);world.free();await process_frame
	if not output.is_empty():
		var file:=FileAccess.open(output+"/coverage.json",FileAccess.WRITE);file.store_string(JSON.stringify({"checks":checks,"failures":failures,"cars":records},"  "))
	print("FLEET_CABIN_COVERAGE_TEST ",checks," samples, ",failures," failing groups")
	quit(failures)
func sample(record: Dictionary,group: String,a: Vector3,b: Vector3) -> void:
	checks+=1
	if not record.groups.has(group):record.groups[group]={"samples":0,"misses":0,"window_rays":0,"examples":[]}
	var entry: Dictionary=record.groups[group];entry.samples+=1
	if cast(a,b).is_empty():
		if not cast(a,b,2).is_empty():entry.window_rays+=1;return
		entry.misses+=1
		if entry.examples.size()<3:entry.examples.append({"from":[a.x,a.y,a.z],"to":[b.x,b.y,b.z]})
