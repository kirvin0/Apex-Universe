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
		body.free();model.free()
		await physics_frame
	print("RENDERED_ROAD_CONTACT_TEST ",checks," checks, ",failures," failures ",JSON.stringify(reports))
	quit(failures)
