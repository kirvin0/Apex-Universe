extends SceneTree
## Sheet 02. Exercise the exact imported assets, including a rotated player
## instance, an untouched second car, and front-facing cabin coverage.
const Body = preload("res://scripts/presentation/veloce_body.gd")
const Rig = preload("res://scripts/presentation/cockpit_presentation.gd")
const Assets = preload("res://assets/native_assets.gd")

var failures := 0
var checks := 0
var rays := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func coverage(surface: MeshInstance3D, a: Vector3, b: Vector3, label: String) -> void:
	var query := PhysicsRayQueryParameters3D.create(surface.to_global(a),surface.to_global(b))
	query.hit_back_faces = false
	rays += 1
	check(not surface.get_world_3d().direct_space_state.intersect_ray(query).is_empty(),
			"%s gap at %s" % [label,a])

func test_enclosure(tub: MeshInstance3D) -> void:
	var shell := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = false
	shape.set_faces(tub.mesh.get_faces())
	var collision := CollisionShape3D.new()
	collision.shape = shape
	shell.add_child(collision)
	tub.add_child(shell)
	for i in 3: await physics_frame
	for z in [-.84,-.63,-.44,-.25,-.02,.16,.34,.54,.67,.82]:
		for x in [-.69,-.61,-.46,-.32,-.17,0,.17,.32,.46,.61,.69]:
			coverage(tub, Vector3(x,.321,z),Vector3(x,.11,z),"floor")
		for side in [-1,1]:
			for y in [.341,.42,.56,.67,.76,.816]:
				coverage(tub,Vector3(.51*side,y,z),Vector3(.95*side,y,z),"door")
	for x in [-.54,-.22,0,.22,.54]:
		for z in [-.9,-.6,-.3,0,.17]:
			coverage(tub,Vector3(x,1.18,z),Vector3(x,1.48,z),"roof")
		for y in [.36,.49,.62,.75]:
			coverage(tub,Vector3(x,y,-.95),Vector3(x,y,-1.85),"rear")
			coverage(tub,Vector3(x,y,.76),Vector3(x,y,1.04),"firewall")
	shell.free()

func test_clearances(model: Node3D, tub: MeshInstance3D) -> void:
	# The GT's four windscreen corners are at (±742,833,890) and
	# (±591,1264,215) mm. Clip the test to the dash, clear of the A pillars.
	var forward := Vector3(0, .675, .431).normalized()
	var limit := Vector3(0,.833,.89).dot(forward)
	var gap := INF
	var dash: PackedVector3Array = tub.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in dash:
		if absf(p.x) < .57 and p.y > .838 and p.y < 1.07 and p.z > .35:
			gap = minf(gap,limit-p.dot(forward))
	check(gap > .004 and gap < .1, "Windscreen clearance %.1f mm" % (gap*1000))

	# Check the actual V6 valve covers, fasteners and plenum against the
	# finished paint. Use the body alone so the stripes cannot mask a gap.
	var body: MeshInstance3D = model.find_child("GT02Rosso",true,false)
	var cover := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(body.mesh.get_faces())
	var collision := CollisionShape3D.new()
	collision.shape = shape
	cover.add_child(collision)
	body.add_child(cover)
	for i in 3: await physics_frame
	var points := {}
	for part in body.get_parent().get_node("Veloce-running-gear").get_children():
		if not part is MeshInstance3D: continue
		var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var local: Transform3D = model.global_transform.affine_inverse() * part.global_transform
		for point in vertices:
			var p := local*point
			if p.y > .65 and p.z > .91 and absf(p.x) < .4:
				points[p]=true
	check(points.size()>10,"V6 fitted")
	for p: Vector3 in points:
		coverage(body,Vector3(p.x,1.,p.z),p+Vector3.UP*.004,"V6 clearance")
	print("Glass gap %.1f mm, %d upper engine points" % [gap*1000,points.size()])
	cover.free()

func run() -> void:
	var packed := load("res://assets/cars/veloce-player.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	var other := packed.instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0,.35,-3.1))
	Assets.apply_source_visibility(model)
	Body.install(model,false)
	Body.install(model,false)
	check(not other.find_child("GT02*",true,false),"Stock meshes are independent")
	check(model.find_children("GT02Rosso","MeshInstance3D",true,false).size()==1,"Single body")
	for name in ["Pearl","Leds","Stop","Wing","Louvres","Reverse","Tub","Rim","shifter"]:
		check(model.find_child("GT02"+name,true,false)!=null,"Assembly "+name)
	for corner in ["fl","fr","rl","rr"]:
		var pivot := model.find_child("wheel_spin_"+corner,true,false)
		check(pivot.has_node("GT02RimL" if corner.ends_with("l") else "GT02RimR"),"Wheel "+corner)
	var tub := model.find_child("GT02Tub",true,false) as MeshInstance3D
	if failures:
		model.free()
		other.free()
		quit(1)
		return
	await test_enclosure(tub)
	await test_clearances(model,tub)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c):return c.id=="veloce").front()
	var state := {"gear":2, "gear_sel":2, "gear_time":.25, "shift_flash":.16, "forward_speed":19.,
		"rpm":.67, "speed_kmh":68., "throttle":.8, "brake":.5, "thermal":{"oil":87., "coolant":94., "brakes":352.}}
	for preview in [true,false]:
		var rig := Rig.new()
		root.add_child(rig)
		rig.preview = preview
		rig.configure_quality("cinematic")
		check(rig.setup(model,spec) and rig.trim and rig.trim.bound,"Cockpit setup")
		if not rig.linkage:
			rig.free()
			check(false,"Gauge linkage")
			break
		for surface in ["detail","baked_light"]:
			check(rig.trim.material.get_shader_parameter(surface) is Texture2D,"Loaded "+surface)
		check(rig.dashboard_view.size==Vector2i(512,172),"Physical 306 by 103 mm display ratio")
		check(rig.roles.shifter.node.get_meta("selector_type","")=="dct","Drive selector")
		for id in ["oil_needle","brake_needle","water_needle","shifter","pedal_clutch",
				"pedal_brake","pedal_throttle","paddle_up","paddle_down","hazard_cap","fan_spindle"]:
			var skin := model.find_child("GT02"+id,true,false) as MeshInstance3D
			check(skin.get_parent()==rig.roles[id].node,"Parent "+id)
			check(skin.global_transform.is_equal_approx(model.global_transform),"Neutral "+id)
		rig.switches.wipers = 2
		state.gear = 2
		for frame in 12: rig.tick(state,.06,true)
		var drive: Transform3D = rig.roles.shifter.node.transform
		state.gear = 3
		rig.tick(state,.06,true)
		check(drive.is_equal_approx(rig.roles.shifter.node.transform),"No H-pattern jump on upshift")
		for id in ["paddle_up","pedal_brake","pedal_throttle","pedal_clutch","wiper_left","wiper_right",
				"oil_needle","water_needle","brake_needle"]:
			check(rig.roles[id].base!=rig.roles[id].node.transform,"Motion "+id)
		check(rig.dashboard.readings.speed==68,"Road speed on TFT")
		check(rig.dashboard.readings.coolant==94,"Actual coolant on TFT")
		rig.configure_quality("low")
		check(not rig.trim.material.get_shader_parameter("fine"),"Economy shading")
		rig.shutdown()
		rig.free()
		check(is_instance_valid(tub),"Camera cleanup preserves cabin")
	other.free()
	model.free()
	print("Veloce GT 02: %d checks, %d rays, %d failures" % [checks,rays,failures])
	quit(1 if failures else 0)
