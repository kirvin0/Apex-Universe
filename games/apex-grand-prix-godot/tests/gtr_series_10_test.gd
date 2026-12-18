extends SceneTree
## Sheet 10. Exercise the exact imported assets, including a rotated player
## instance, an untouched second car, and front-facing cabin coverage.
const Body = preload("res://scripts/presentation/gtr_body.gd")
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
			coverage(tub, Vector3(x,.321,z),Vector3(x,.11,z),"floor")
	for z in [-.70,-.49,-.23,-.02,.16,.34,.47,.58,.64]:
		for side in [-1,1]:
			for y in [.223,.34,.42,.52,.545]:
				coverage(tub,Vector3(.46*side,y,z),Vector3(.83*side,y,z),"door")
	for x in [-.36,-.22,0,.22,.36]:
		for z in [-.56,-.50,-.38,-.24,-.12,-.05]:
			coverage(tub,Vector3(x,.91,z),Vector3(x,1.22,z),"roof")
		for y in [.245,.38,.46,.57]:
			coverage(tub,Vector3(x,y,-.68),Vector3(x,y,-1.23),"firewall")
			coverage(tub,Vector3(x,y,.62),Vector3(x,y,.96),"footwell")
	shell.free()

func test_display(model: Node3D, _spec: Dictionary) -> void:
	# Cast through the aperture from the real eye point. Check the speed,
	# gear, shift lights and the trip computer on the live screen.
	var blockers: Array[Node]=[]
	for name in ["GT10Tub","GT10Rim","GT10Vanes","GT10PodL","GT10PodR","GT10Carbon","GT10Jade","GT10handbrake","GT10paddle_up","GT10paddle_down"]:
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
	var eye:=model.to_global(preload("res://scripts/presentation/gtr_trim.gd").EYE)
	var space:=model.get_world_3d().direct_space_state
	for mark in [Vector2(62,107),Vector2(452,106),Vector2(256,17),Vector2(121,17),Vector2(391,17),Vector2(256,160),
			Vector2(206,92),Vector2(310,92),Vector2(71,222),Vector2(295,214)]:
		var target:=face.to_global(Vector3((mark.x/512.-.5)*.275,(.5-mark.y/240.)*.069,0))
		var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
		var hit:=space.intersect_ray(query)
		rays+=1
		check(hit.is_empty(),"Blocked TFT mark %s at %s"%[mark,hit.get("position","")])
	var monitor:=model.find_child("gtr-telemetry-display",true,false) as Node3D
	for u in [-.088,0,.088]:
		for v in [-.021,.021]:
			var target:=monitor.to_global(Vector3(u,v,0))
			var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
			rays+=1
			var hit:=space.intersect_ray(query)
			if not hit.is_empty():print("Monitor obstruction ",hit.collider.get_parent().name," ",model.to_local(hit.position))
			check(hit.is_empty(),"Auxiliary display visible %s"%Vector2(u,v))
	# The driver's eye must clear the mount and A-pillars, including when
	# the driver glances across at the far mirror from a moving cockpit.
	for suffix in ["left","centre","right"]:
		var glass:=model.find_child("GT10RearGlass" if suffix=="centre" else "mirror-"+suffix+"-surface",true,false) as MeshInstance3D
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
		var target:=model.to_global(Vector3(-.084+i*.070,.627,.307))
		var query:=PhysicsRayQueryParameters3D.create(eye+model.global_basis*Vector3(-.085,.0,.036),target,128)
		rays+=1
		check(space.intersect_ray(query).is_empty(),"Visible dial %d"%i)
	for body in blockers:body.free()

func budget(model: Node3D, label: String) -> void:
	var exterior:=0
	var cockpit:=0
	var shell:=model.find_child("Shell",true,false)
	var cabin:=shell.get_node_or_null("Cockpit")
	for node: MeshInstance3D in model.find_children("GT10*","MeshInstance3D",true,false):
		if node.name=="GT10Caster":continue
		var tris:=node.mesh.get_faces().size()/3
		if cabin and cabin.is_ancestor_of(node):cockpit+=tris
		else:exterior+=tris
	print("GT10 ",label," triangles: exterior ",exterior," cabin ",cockpit)
	if label=="high":
		check(exterior<134000 and cockpit<64000 and exterior+cockpit<197000,"Close-up body and trim budget")
		check(model.find_child("GT10Jade",true,false).lod_bias>1.0,"Preserve crown curvature")
	elif label=="low":
		check(exterior+cockpit<90000,"Triangle budget, custom geometry")
	else:
		check(exterior<48000 and cockpit==0,"Opponent budget")

func run() -> void:
	var packed := load("res://assets/cars/apex-gt-player.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	var other := packed.instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0,.35,-3.1))
	Assets.apply_source_visibility(model)
	Body.install(model,false)
	Body.install(model,false)
	check(not other.find_child("GT10*",true,false),"Stock meshes are independent")
	check(model.find_children("GT10Jade","MeshInstance3D",true,false).size()==1,"Single body")
	var caster:=model.find_child("GT10Caster",true,false) as MeshInstance3D
	check(caster and caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Race sun silhouette")
	var tub:=model.find_child("GT10Tub",true,false) as MeshInstance3D
	check(tub!=null,"10/B installed")
	Assets.apply_source_visibility(other)
	root.add_child(other)
	Body.install(other,true)
	check(not other.find_child("gtr-helmet-and-racing-suit",true,false),"Unoccupied seats")
	check(not other.find_child("GT10Caster",true,false),"No proxy in garage")
	check(model.find_child("active_wing",true,false).has_node("GT10Wing"),"Wing follows active pivot")
	for tag in ["fl","fr","rl","rr"]:
		var suffix: String="L" if tag.ends_with("l") else "R"
		var hub:=model.find_child("wheel_"+tag,true,false)
		var spin:=hub.find_child("wheel_spin_"+tag,true,false)
		check(spin.get_parent().has_node("GT10Brake"+suffix),"Caliper on hub "+tag)
		check(spin.has_node("GT10Rim"+suffix),"Forged rim on spin "+tag)
		var tyre:=spin.get_node("GT10Tyre"+suffix) as MeshInstance3D
		var envelope:=tyre.mesh.get_aabb().size*tyre.scale
		var width:=.244 if tag.begins_with("r") else .238
		check(absf(envelope.x-width)<.0005,"Axle-specific tyre width "+tag)
		check(absf(envelope.y-.720)<.0005 and absf(envelope.z-.720)<.0005,"Rolling diameter "+tag)
	budget(model,"high")
	await test_enclosure(tub)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c):return c.id=="apex-gt").front()
	await test_display(model,spec)
	var economy:=packed.instantiate() as Node3D
	root.add_child(economy)
	Assets.apply_source_visibility(economy)
	Body.install(economy,false,"low")
	budget(economy,"low")
	check(economy.find_child("GT10Harness",true,false)==null,"No second interior in low cockpit")
	await test_enclosure(economy.find_child("GT10Tub",true,false))
	await test_display(economy,spec)
	economy.free()
	var grid:Node3D=load("res://assets/cars/apex-gt-race.glb").instantiate()
	root.add_child(grid)
	Assets.apply_source_visibility(grid)
	Body.install(grid,false,"high",true)
	check(grid.find_child("GT10Harness",true,false)!=null and grid.find_child("GT10Tub",true,false)==null,"Single lightweight cabin")
	check(grid.find_child("active_wing",true,false).has_node("GT10Wing"),"AI wing pivot")
	budget(grid,"grid")
	grid.free()
	var geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
	var binding:Dictionary=geometry.bind(other,spec)
	var foil:=other.find_child("active_wing",true,false) as Node3D
	var car:={"pos":Vector3.ZERO,"yaw":0.0,"g_pitch":0.0,"g_roll":0.0,"a_long":0.0,"last_lat_accel":0.0,"forward_speed":50.0,"steer":0.0,"brake":0.0,"setup":spec.setup,"powertrain":{"mass":float(spec.phys.mass)*1180.0}}
	for degrees in [0.,7.5,13.2,20.]:
		car.wing_angle=degrees
		geometry.apply(binding,car,1./60)
		check(binding.has("coils") and binding.coils.size()==4,"Suspension fitted")
		check(is_equal_approx(foil.rotation.x,deg_to_rad(degrees)),"Angle follows aero solver")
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
		check(rig.dashboard_view.size==Vector2i(512,240),"Display ratio")
		check(not rig.roles.has("shifter") and not rig.roles.has("pedal_clutch"),"Sequential paddles and two pedals")
		check(rig.auxiliary_view and rig.auxiliary_dashboard,"Secondary display")
		for id in ["handbrake","paddle_up","paddle_down","pedal_brake","pedal_throttle",
				"fan_spindle","temperature_spindle","distribution_spindle",
				"lights_lever","lamp_lever","dim_lever","wipers_lever","hazard_lever"]:
			var skin:=model.find_child("GT10"+id,true,false) as MeshInstance3D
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
		check(rig.equipment.dial_faces.size()==3 and rig.roles.has("mirror_center"),"Inputs separated from temperatures")
		check(rig.auxiliary_dashboard.readings.get("coolant")==94.,"Live thermal data")
		for gear in [3,4,5,6,7,6,5,4,3,2,1]:
			var up: bool=gear>state.gear
			state.gear=gear
			state.shift_flash=.14
			for i in 4: rig.tick(state,.016,true)
			var paddle: String="paddle_up" if up else "paddle_down"
			var lever:Node3D=rig.roles[paddle].node
			check(lever.rotation.x<-.05,"Shift direction "+str(gear))
			check(lever.get_parent().name=="cockpit_steering" and lever.position.is_equal_approx(rig.roles[paddle].base.origin),"Paddle mount")
			for i in 9: rig.tick(state,.05,true)
			check(absf(lever.rotation.x)<.001,"Spring return "+str(gear))
		state.handbrake=true
		for i in 4: rig.tick(state,.04,true)
		for id in ["pedal_brake","pedal_throttle","handbrake","wiper_left"]:
			check(rig.roles[id].base!=rig.roles[id].node.transform,"Motion "+id)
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
	other.free()
	model.free()
	print("GT-R 10: %d checks, %d rays, %d failures" % [checks,rays,failures])
	quit(1 if failures else 0)
