extends SceneTree
## Sheet 07. Exercise the exact imported assets, including a rotated player
## instance, an untouched second car, and front-facing cabin coverage.
const Body = preload("res://scripts/presentation/cinder_body.gd")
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
	for z in [-.73,-.60,-.41,-.22,-.03,.15,.38,.54,.67]:
		for x in [-.50,-.46,-.32,-.17,0,.17,.32,.46,.50]:
			coverage(tub, Vector3(x,.252,z),Vector3(x,.134,z),"floor")
	for z in [-.70,-.49,-.23,-.02,.16,.34,.47,.58,.64]:
		for side in [-1,1]:
			for y in [.42,.51,.64,.70,.78]:
				coverage(tub,Vector3(.46*side,y,z),Vector3(.83*side,y,z),"door")
	for x in [-.36,-.22,0,.22,.36]:
		for z in [-.65,-.50,-.38,-.24,-.12,-.05]:
			coverage(tub,Vector3(x,1.18,z),Vector3(x,1.44,z),"roof")
		for y in [.45,.58,.72,.823]:
			coverage(tub,Vector3(x,y,-.68),Vector3(x,y,-1.23),"firewall")
			coverage(tub,Vector3(x,y,.62),Vector3(x,y,.96),"footwell")
	shell.free()

func test_decks(model: Node3D) -> void:
	var colliders:Array[Node]=[]
	for name in ["CN07Copper","CN07Black","CN07Pearl"]:
		var part:=model.find_child(name,true,false) as MeshInstance3D
		var shell:=StaticBody3D.new()
		var shape:=CollisionShape3D.new()
		shape.shape=part.mesh.create_trimesh_shape()
		shell.add_child(shape)
		part.add_child(shell)
		colliders.append(shell)
	for i in 3: await physics_frame
	var surface:=model.find_child("CN07Copper",true,false) as MeshInstance3D
	for side in [-1,1]:
		for x in [.005,.092,.183,.212,.244,.367,.448,.534,.606,.677]:
			for z in [2.382,2.388,-2.391,-2.394]:
				var lower:=.680 if z>0 else .755
				coverage(surface,Vector3(x*side,1.,z),Vector3(x*side,lower,z),"Deck edge")
		# Enter horizontally above the top of the bumper. A gap must not
		# pass the test just because a ray from above hits the panel below.
		for x in [.268,.31,.375,.42,.49,.59,.65]:
			coverage(surface,Vector3(x*side,.710,2.44),Vector3(x*side,.710,2.362),"Bonnet return")
		for x in [.035,.153,.221,.332,.405]:
			coverage(surface,Vector3(x*side,.798,-2.445),Vector3(x*side,.798,-2.376),"Tail return")
	for shell in colliders:shell.free()

func test_display(model: Node3D, spec: Dictionary) -> void:
	# Cast through the aperture from the real eye point. Check the speed,
	# gear, shift lights and the fuel readout on the live screen.
	var blockers: Array[Node]=[]
	for name in ["CN07Tub","CN07Rim","CN07PodL","CN07PodR","CN07Black","CN07Cladding","CN07Copper","CN07shifter"]:
		var part:=model.find_child(name,true,false) as MeshInstance3D
		var body:=StaticBody3D.new()
		body.collision_layer=128
		var collision:=CollisionShape3D.new()
		collision.shape=part.mesh.create_trimesh_shape()
		body.add_child(collision)
		part.add_child(body)
		blockers.append(body)
	for i in 3: await physics_frame
	var face:=model.find_child("cockpit-instrument-display",true,false) as Node3D
	var origin: Dictionary=spec.cockpit.eye
	var eye:=model.to_global(Vector3(origin.x,origin.y,origin.z))
	var space:=model.get_world_3d().direct_space_state
	for mark in [Vector2(133,17),Vector2(376,17),Vector2(127,75),Vector2(255,73),
			Vector2(389,74),Vector2(70,103),Vector2(255,106),Vector2(432,97)]:
		var target:=face.to_global(Vector3((mark.x/512.-.5)*.278,(.5-mark.y/128.)*.086,0))
		var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
		var hit:=space.intersect_ray(query)
		rays+=1
		check(hit.is_empty(),"Blocked TFT mark %s at %s"%[mark,hit.get("position","")])
	for i in [-1,0,1]:
		var target:=model.to_global(Vector3(.078*i,.802,.353))
		var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
		rays+=1
		check(space.intersect_ray(query).is_empty(),"Visible thermal needle %d"%i)
	# The driver's eye must clear the mount and A-pillars, including when
	# the driver glances across at the far mirror from a moving cockpit.
	for suffix in ["left","centre","right"]:
		var glass:=model.find_child("mirror-"+suffix+"-surface",true,false) as MeshInstance3D
		var rect:=glass.get_aabb()
		var missed:=0
		for offset in [Vector3.ZERO,Vector3(.017,.014,.017),Vector3(-.017,-.014,-.017)]:
			for u in [-.42,-.34,-.25,0,.25,.34,.42]:
				for v in [-.37,-.21,0,.21,.37]:
					if absf(u)>.4 and absf(v)>.25: continue
					var target:=glass.to_global(rect.get_center()+rect.size*Vector3(u,v,0))
					var query:=PhysicsRayQueryParameters3D.create(eye+model.global_basis*offset,target,128)
					query.hit_back_faces=true
					rays+=1
					var hit:=space.intersect_ray(query)
					if not hit.is_empty():
						missed+=1
						if missed==1: print(suffix," first obstruction ",hit.collider.get_parent().name," ",model.to_local(hit.position))
		check(missed==0,"%s mirror: %d obstructed rays"%[suffix,missed])
	for i in [-1,0,1]:
		var target:=model.to_global(Vector3(i*.073,.600,.355))
		var query:=PhysicsRayQueryParameters3D.create(eye+model.global_basis*Vector3.ZERO,target,128)
		rays+=1
		check(space.intersect_ray(query).is_empty(),"Visible dial %d"%i)
	for body in blockers:body.free()

func run() -> void:
	var packed := load("res://assets/cars/cinder-player.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	var other := packed.instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0,.35,-3.1))
	Assets.apply_source_visibility(model)
	Body.install(model,false)
	Body.install(model,false)
	check(not other.find_child("CN07*",true,false),"Stock meshes are independent")
	check(model.find_children("CN07Copper","MeshInstance3D",true,false).size()==1,"Single body")
	var caster:=model.find_child("CN07Caster",true,false) as MeshInstance3D
	check(caster and caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Race sun silhouette")
	var tub:=model.find_child("CN07Tub",true,false) as MeshInstance3D
	check(tub!=null,"07/B installed")
	Assets.apply_source_visibility(other)
	root.add_child(other)
	Body.install(other,true)
	check(not other.find_child("cinder-driver",true,false),"Unoccupied seats")
	check(not other.find_child("CN07Caster",true,false),"No proxy in garage")
	check(model.find_child("active_wing",true,false).has_node("CN07Wing"),"Adjustable ducktail")
	for tag in ["fl","fr","rl","rr"]:
		var suffix: String="L" if tag.ends_with("l") else "R"
		var hub:=model.find_child("wheel_"+tag,true,false)
		var spin:=hub.find_child("wheel_spin_"+tag,true,false)
		check(spin.get_parent().has_node("CN07Brake"+suffix),"Caliper on hub "+tag)
		check(spin.has_node("CN07Rim"+suffix),"Forged rim on spin "+tag)
		var tyre:=spin.get_node("CN07Tyre"+suffix) as MeshInstance3D
		check(absf(tyre.get_aabb().size.y-.740)<.004,"370 mm nominal radius "+tag)
		var coil:=model.find_child("CN07Coil_"+tag,true,false) as MeshInstance3D
		check(coil!=null and coil.get_parent()==tub.get_parent().get_parent(),"Suspended from shell "+tag)
	var triangles:=0
	for part: MeshInstance3D in model.find_children("CN07*","MeshInstance3D",true,false):
		if part!=caster:triangles+=part.mesh.get_faces().size()/3
	check(triangles<160000,"Triangle budget, custom geometry")
	print("CN07 triangles (excluding reused rig and caster): ",triangles)
	await test_enclosure(tub)
	await test_decks(model)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c):return c.id=="cinder").front()
	await test_display(model,spec)
	var geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
	var binding:Dictionary=geometry.bind(other,spec)
	var foil:=other.find_child("active_wing",true,false) as Node3D
	var car:={"pos":Vector3.ZERO,"yaw":0.0,"g_pitch":0.0,"g_roll":0.0,"a_long":0.0,"last_lat_accel":0.0,"forward_speed":50.0,"steer":0.0,"brake":0.0,"setup":spec.setup,"powertrain":{"mass":float(spec.phys.mass)*1180.0}}
	for degrees in [0.,7.5,13.2,20.]:
		car.wing_angle=degrees
		geometry.apply(binding,car,1./60)
		check(is_equal_approx(foil.rotation.x,deg_to_rad(degrees)),"Angle follows aero solver")
	var travel:={"fl":.026,"fr":-.027,"rl":.013,"rr":-.014}
	geometry.fixture_pose(binding,{"wheel_travel":travel},0.,0.,false)
	for tag in travel:
		var spring:Node3D=binding.coils[tag]
		var extent:float=.120*spring.scale.y
		var perch:float=binding.corners[tag].pivot.position.y+.254
		check(is_equal_approx(spring.position.y-extent,perch),"Spring reaches moving seat "+tag)
	var motion=preload("res://scripts/presentation/assembly_motion.gd").new()
	motion.configure(other,spec,{"values":{"wing":14.}})
	check(is_equal_approx(foil.rotation.x,deg_to_rad(14.)),"Angle at dyno entry")
	motion.set_wing({"wing":2.})
	motion.apply(.032,{"speedKmh":120.0},true)
	check(is_equal_approx(foil.rotation.x,deg_to_rad(2.)),"Live change on dyno")
	var state := {"gear":2, "gear_sel":2, "gear_time":.25, "shift_flash":.16, "forward_speed":19.,
		"rpm":.67, "speed_kmh":68., "powertrain":spec.powertrain, "over_rev":false, "throttle":.8, "brake":.5, "thermal":{"oil":87., "coolant":94., "brakes":352.}}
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
		check(rig.dashboard_view.size==Vector2i(512,128),"Display ratio")
		check(rig.roles.shifter.node.get_meta("selector_type","")=="manual","Drive selector")
		check(rig.linkage.folds.size()==1,"Single gaiter skin")
		for id in ["shifter","pedal_brake","pedal_throttle","pedal_clutch",
				"fan_spindle","temperature_spindle","distribution_spindle",
				"lights_lever","lamp_lever","dim_lever","wipers_lever","hazard_lever"]:
			var skin:=model.find_child("CN07"+id,true,false) as MeshInstance3D
			check(skin.get_parent()==rig.roles["hazard_switch" if id=="hazard_lever" else id].node,"Parent "+id)
			check(skin.global_transform.is_equal_approx(model.global_transform),"Neutral "+id)
		check(rig.equipment.dial_faces.size()==3,"Three stationary scales")
		check(rig.roles.has("window_left") and rig.roles.has("window_right"),"Working window switches")
		rig.switches.wipers=2
		state.gear=2
		state.gear_sel=2
		state.manual=false
		state.shift_flash=0.0
		for frame in 15: rig.tick(state,.06,true)
		check(rig.dashboard.readings.speed==68 and rig.dashboard.readings.gear=="2","Live instrument cluster")
		check(rig.equipment.dial_faces.size()==3 and rig.gauge_hits.size()==3,"Inputs separated from temperatures")
		check(rig.linkage.readings.get("coolant")==94.,"Live thermal data")
		for gear in [3,4,5,6,5,4,3,2,1]:

			state.gear=gear
			state.gear_sel=gear
			state.shift_flash=.12

			rig.tick(state,.04,true)
			var lever:Node3D=rig.roles.shifter.node

			for id in ["pedal_brake","pedal_throttle","pedal_clutch"]:
				check(rig.roles[id].base!=rig.roles[id].node.transform,"Motion "+id)
			state.shift_flash=0.0

			for i in 12:rig.tick(state,.04,true)
			var tip:=lever.basis*Vector3.UP*.132
			var slot:=preload("res://scripts/presentation/aurora_linkage.gd").slot(gear)
			check(Vector2(tip.x,tip.z).distance_to(slot)<.001,"H gate, gear "+str(gear))
		for role in ["lights_switch","lamp_switch","dim_switch","hazard_switch","window_switch_left","window_switch_right"]:
			check(rig.activate(role),"Button "+role)
		rig.tick(state,.04,true)
		check(rig.headlight_materials.size()==1 and rig.hazard_materials.size()==1,"Single switched lamp pair")
		check(rig.equipment.lamp.emission_energy_multiplier>2.0,"Overhead lamps on")
		state.forward_speed=19.
		rig.configure_quality("low")
		check(not rig.trim.material.get_shader_parameter("fine"),"Economy shading")
		rig.shutdown()
		rig.free()
		check(is_instance_valid(tub),"Camera cleanup preserves cabin")
	# Lower detail opponents should still carry the 07 paint break and driver
	# compartment, without instantiating the player's gauges or detailed rig.
	var grid:Node3D=load("res://assets/cars/cinder-race.glb").instantiate()
	root.add_child(grid)
	Assets.apply_source_visibility(grid)
	Body.install(grid,false,true)
	for id in ["Copper","Pearl","Harness","RimL","RimR","Wing","Stop","Clear"]:
		check(grid.find_child("CN07"+id,true,false)!=null,"Race shell "+id)
	check(grid.find_child("CN07Tub",true,false)==null,"No instrument geometry in grid car")
	var grid_tris:=0
	for part: MeshInstance3D in grid.find_children("*","MeshInstance3D",true,false):
		if part.mesh:grid_tris+=part.mesh.get_faces().size()/3
	check(grid_tris>18000 and grid_tris<35000,"Reduced grid budget")
	print("CN07 grid triangles including caster: ",grid_tris)
	await test_decks(grid)
	grid.free()
	other.free()
	model.free()
	print("Cinder V8 07: %d checks, %d rays, %d failures" % [checks,rays,failures])
	quit(1 if failures else 0)
