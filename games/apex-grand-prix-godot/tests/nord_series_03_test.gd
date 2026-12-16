extends SceneTree
## Sheet 03. Exercise the exact imported assets, including a rotated player
## instance, an untouched second car, and front-facing cabin coverage.
const Body = preload("res://scripts/presentation/nord_body.gd")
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
	for z in [-.84,-.63,-.44,-.25,-.02,.16,.34,.47,.58,.64]:
		for x in [-.69,-.61,-.46,-.32,-.17,0,.17,.32,.46,.61,.69]:
			coverage(tub, Vector3(x,.321,z),Vector3(x,.11,z),"floor")
		for side in [-1,1]:
			for y in [.341,.42,.56,.67,.76,.816]:
				coverage(tub,Vector3(.51*side,y,z),Vector3(.95*side,y,z),"door")
	for x in [-.54,-.22,0,.22,.54]:
		for z in [-.9,-.68,-.46,-.27,-.14]:
			coverage(tub,Vector3(x,1.18,z),Vector3(x,1.48,z),"roof")
		for y in [.36,.49,.62,.75]:
			coverage(tub,Vector3(x,y,-.95),Vector3(x,y,-1.85),"rear")
			coverage(tub,Vector3(x,y,.58),Vector3(x,y,1.04),"firewall")
	shell.free()

func test_clearances(model: Node3D, tub: MeshInstance3D) -> void:
	# The windscreen starts at y=.86,z=.64 and finishes at y=1.28,z=-.06.
	# Reject a dash above the glass, or an unexplained gap at the base.
	var normal:=Vector3(0,.70,.42).normalized()
	var limit:=normal.dot(Vector3(0,.86,.64))
	var clearance:=INF
	for p: Vector3 in tub.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(p.x)<.56 and p.y>.83 and p.y<1.10 and p.z>.25:
			clearance=minf(clearance,limit-normal.dot(p))
	check(clearance>.002 and clearance<.06, "Windscreen clearance %.1f mm"%(clearance*1000))

	var pearl:=model.find_child("NR03Pearl",true,false) as MeshInstance3D
	var shell:=StaticBody3D.new()
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(pearl.mesh.get_faces())
	var collision:=CollisionShape3D.new()
	collision.shape=shape
	shell.add_child(collision)
	pearl.add_child(shell)
	for i in 3: await physics_frame
	for i in 13:
		var x: float=(i-6)*.121
		for z in [.72,1.05,1.36,1.7,1.94,2.21,-1.62,-1.95,-2.16,-2.22]:
			coverage(pearl,Vector3(x,1.1,z),Vector3(x,.53,z),"deck")
	for side in [-1,1]:
		for z in [-.84,-.51,-.14,.28,.59,.78]:
			for y in [.21,.47,.77]:
				coverage(pearl,Vector3(.96*side,y,z),Vector3(.79*side,y,z),"doors")
	shell.free()
	print("Nord glass clearance %.1f mm"%(clearance*1000))

func test_display(model: Node3D, spec: Dictionary) -> void:
	# Cast through the aperture from the real eye point. Check the speed,
	# gear, shift lights and three temperature values on the live screen.
	var blockers: Array[Node]=[]
	for name in ["NR03Tub","NR03Rim"]:
		var part:=model.find_child(name,true,false) as MeshInstance3D
		var body:=StaticBody3D.new()
		body.collision_layer=128
		var collision:=CollisionShape3D.new()
		collision.shape=part.mesh.create_trimesh_shape()
		body.add_child(collision)
		part.add_child(body)
		blockers.append(body)
	for i in 3: await physics_frame
	var face:=model.find_child("instrument-display",true,false) as Node3D
	var origin: Dictionary=spec.cockpit.eye
	var eye:=model.to_global(Vector3(origin.x,origin.y,origin.z))
	var space:=model.get_world_3d().direct_space_state
	for mark in [Vector2(133,17),Vector2(376,17),Vector2(127,75),Vector2(255,73),
			Vector2(389,74),Vector2(130,144),Vector2(293,144),Vector2(456,144)]:
		var target:=face.to_global(Vector3((mark.x/512.-.5)*.32,(.5-mark.y/168.)*.105,0))
		var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
		var hit:=space.intersect_ray(query)
		rays+=1
		check(hit.is_empty(),"Blocked TFT mark %s at %s"%[mark,hit.get("position","")])
	for body in blockers:body.free()

func run() -> void:
	var packed := load("res://assets/cars/nord-player.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	var other := packed.instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0,.35,-3.1))
	Assets.apply_source_visibility(model)
	Body.install(model,false)
	Body.install(model,false)
	check(not other.find_child("NR03*",true,false),"Stock meshes are independent")
	check(model.find_children("NR03Pearl","MeshInstance3D",true,false).size()==1,"Single body")
	var caster:=model.find_child("NR03Caster",true,false) as MeshInstance3D
	check(caster and caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Race sun silhouette")
	if caster:
		var bounds:=caster.get_aabb().size
		check(bounds.x>1.82 and bounds.y>1.20 and bounds.z>4.49,"Shadow covers roof, wing and splitter")
		var indices:=caster.mesh.get_faces().size()
		check(indices>=3 and indices<24000,"Race caster below 8k triangles")
		for panel in caster.get_parent().get_children():
			if panel is MeshInstance3D and panel!=caster and panel.name.begins_with("NR03"):
				check(panel.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"No duplicate shadow "+panel.name)
	root.add_child(other)
	Assets.apply_source_visibility(other)
	Body.install(other,true)
	check(not other.find_child("NR03Caster",true,false) and other.find_child("NR03Pearl",true,false).cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"Showroom keeps original shadows")
	root.remove_child(other)
	for name in ["Pearl","Leds","Stop","Lime","Louvres","Reverse","Tub","Rim","shifter"]:
		check(model.find_child("NR03"+name,true,false)!=null,"Assembly "+name)
	for corner in ["fl","fr","rl","rr"]:
		var pivot := model.find_child("wheel_spin_"+corner,true,false)
		check(pivot.has_node("NR03RimL" if corner.ends_with("l") else "NR03RimR"),"Wheel "+corner)
		var brake:=pivot.get_parent().get_node("NR03BrakeL" if corner.ends_with("l") else "NR03BrakeR") as Node3D
		check(not pivot.is_ancestor_of(brake) and brake.global_position.is_equal_approx(pivot.global_position),"Fixed caliper "+corner)
	var tub := model.find_child("NR03Tub",true,false) as MeshInstance3D
	if failures:
		model.free()
		other.free()
		quit(1)
		return
	await test_enclosure(tub)
	await test_clearances(model,tub)
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c):return c.id=="nord").front()
	await test_display(model,spec)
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
		check(rig.dashboard_view.size==Vector2i(512,168),"Display ratio")
		check(rig.roles.shifter.node.get_meta("selector_type","")=="dct","Drive selector")
		check(rig.linkage.folds.size()==1,"Flexible gaiter")
		for id in ["shifter","pedal_clutch","pedal_brake","pedal_throttle","hazard_cap","fan_spindle",
				"temperature_spindle","distribution_spindle","lights_cap","lamp_cap","dim_cap","wipers_cap"]:
			var skin:=model.find_child("NR03"+id,true,false) as MeshInstance3D
			check(skin.get_parent()==rig.roles[id].node,"Parent "+id)
			check(skin.global_transform.is_equal_approx(model.global_transform),"Neutral "+id)
		check(rig.equipment.dial_faces.size()==3,"Three stationary scales")
		check(rig.roles.has("window_left") and rig.roles.has("window_right"),"Working window switches")
		rig.switches.wipers=2
		state.gear=2
		state.gear_sel=2
		state.manual=false
		state.shift_flash=0.0
		for frame in 15: rig.tick(state,.06,true)
		var drive: Transform3D=rig.roles.shifter.node.transform
		state.gear=3
		state.gear_sel=3
		rig.tick(state,.06,true)
		check(drive.is_equal_approx(rig.roles.shifter.node.transform),"Automatic shifts stay in Drive")
		state.manual=true
		state.gear_sel=4
		state.shift_flash=.14
		rig.tick(state,.06,true)
		for id in ["pedal_brake","pedal_throttle","pedal_clutch","wiper_left","wiper_right"]:
			check(rig.roles[id].base!=rig.roles[id].node.transform,"Motion "+id)
		state.gear=4
		state.shift_flash=0
		for frame in 10:rig.tick(state,.05,true)
		check(rig.roles.shifter.node.basis.x.is_equal_approx(Vector3.RIGHT) and rig.roles.shifter.node.basis.y.z<-.16,"Fourth gear")
		var neck: Vector3=rig.linkage.folds[0].material.get_shader_parameter("boot_offset")
		check(neck.z<-.009,"Gaiter follows selector")
		check(rig.dashboard.readings.speed==68 and rig.dashboard.readings.gear=="4","Live TFT")
		check(rig.dashboard.readings.coolant==94 and rig.dashboard.readings.oil==87 and rig.dashboard.readings.brakes==352,"Three live temperatures")
		check(rig.panel.profile[0]=="powerLock","FWD locking differential")
		for role in ["lights_switch","lamp_switch","dim_switch","hazard_switch"]:
			check(rig.activate(role),"Button "+role)
		rig.tick(state,.02,true)
		check(rig.roles.lights_cap.node.position.z>0 and rig.roles.hazard_cap.node.position.z>0,"Button travel")
		check(rig.headlight_materials.size()==1 and rig.hazard_materials.size()==1,"Single switched lamp pair")
		check(rig.equipment.lamp.emission_energy_multiplier>2.0,"Overhead lamps on")
		state.forward_speed=-1
		for frame in 8:rig.tick(state,.05,true)
		check(rig.dashboard.readings.gear=="R","Reverse")
		state.forward_speed=19.
		rig.configure_quality("low")
		check(not rig.trim.material.get_shader_parameter("fine"),"Economy shading")
		rig.shutdown()
		rig.free()
		check(is_instance_valid(tub),"Camera cleanup preserves cabin")
	other.free()
	model.free()
	print("Nord RS 03: %d checks, %d rays, %d failures" % [checks,rays,failures])
	quit(1 if failures else 0)
