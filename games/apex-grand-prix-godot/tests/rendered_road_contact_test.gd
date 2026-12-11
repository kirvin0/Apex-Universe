extends SceneTree
## Independent contact check against the actual exported road triangles.
const Road=preload("res://scripts/presentation/rendered_road.gd")
const Track=preload("res://scripts/driving/native_track.gd")
var checks:=0
var failures:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var reports: Array=[]
	for source: Dictionary in catalog.tracks:
		if source.get("mode","")=="drag":continue
		var track:=Track.new(source)
		Road.configure(track,source)
		var model: Node3D=(load("res://assets/tracks/"+str(source.id)+".glb") as PackedScene).instantiate()
		root.add_child(model)
		var road: MeshInstance3D
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if part.name=="Mesh":road=part;break
		check(is_instance_valid(road),"Actual exported asphalt is present "+str(source.id))
		if not is_instance_valid(road):model.free();continue
		var body:=StaticBody3D.new();root.add_child(body)
		body.global_transform=road.global_transform
		var collision:=CollisionShape3D.new();collision.shape=road.mesh.create_trimesh_shape();body.add_child(collision)
		for frame in 3:await physics_frame
		var maximum:=0.0
		var misses:=0
		for fraction in [.013,.071,.137,.244,.379,.513,.627,.758,.891,.983]:
			var point: Dictionary=track.at(track.length*fraction)
			for lateral in [-track.half_width*.7,0.0,track.half_width*.7]:
				var x: float=point.x+point.rx*lateral
				var z: float=point.z+point.rz*lateral
				var probe: Dictionary=Road.sample(track,x,z)
				var query:=PhysicsRayQueryParameters3D.create(Vector3(x,float(probe.y)+2,z),Vector3(x,float(probe.y)-2,z))
				query.hit_back_faces=true
				var hit: Dictionary=model.get_world_3d().direct_space_state.intersect_ray(query)
				if hit.is_empty():misses+=1;continue
				maximum=maxf(maximum,absf(float(probe.y)-hit.position.y))
		check(misses==0,"No contact samples miss actual asphalt "+str(source.id))
		check(maximum<.004,"Support height matches actual exported asphalt within4mm "+str(source.id)+": "+str(maximum))
		reports.append({"track":source.id,"maximum_height_error_m":maximum,"ray_misses":misses,"samples":30})
		if source.id=="apex-park":
			await check_perimeter_kerbs(track,model)
		body.free();model.free()
		await physics_frame
	print("RENDERED_ROAD_CONTACT_TEST ",checks," checks, ",failures," failures ",JSON.stringify(reports))
	quit(failures)

# Cast against the actual replacement meshes, including the final wraparound section.
func check_perimeter_kerbs(track: NativeTrack, model: Node3D) -> void:
	var kerbs=preload("res://scripts/presentation/apex_park_kerbs.gd")
	kerbs.mount(model,track)
	var perimeter=model.get_node("APEXParkPerimeterKerbs")
	var bodies: Array[StaticBody3D]=[]
	var probes: Array[Vector3]=[]
	for side: Node3D in perimeter.get_children():
		for strip: MeshInstance3D in side.get_children():
			var collider:=StaticBody3D.new()
			collider.collision_layer=2
			root.add_child(collider)
			var shape:=CollisionShape3D.new()
			var triangles:=strip.mesh.create_trimesh_shape()
			triangles.backface_collision=true
			shape.shape=triangles
			collider.add_child(shape)
			bodies.append(collider)
			var arrays:=strip.mesh.surface_get_arrays(0)
			var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			# Central painted rail, both triangles; first and last row in each strip.
			for offset in [6,9,indices.size()-12,indices.size()-9]:
				probes.append((vertices[indices[offset]]+vertices[indices[offset+1]]+vertices[indices[offset+2]])/3.0)
	for frame in 2: await physics_frame
	var error:=0.0
	var misses:=0
	var painted:=0
	var space:=model.get_world_3d().direct_space_state
	for point in probes:
		var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP,point-Vector3.UP,2)
		ray.hit_back_faces=true
		var hit:=space.intersect_ray(ray)
		if hit.is_empty():
			misses+=1
			continue
		var road:=Road.sample(track,point.x,point.z)
		if road.get("surface_kind")==&"kerb": painted+=1
		error=maxf(error,absf(float(road.y)-hit.position.y))
	check(misses==0 and error<0.002,"Wheel contact must follow both painted kerbs including the track seam")
	check(painted==probes.size(),"Painted kerbs are reported as rubber-bearing surfaces")
	print("PAINTED KERB samples=",probes.size()," misses=",misses," max_error_m=",error)
	for collider in bodies: collider.free()
