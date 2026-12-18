extends SceneTree
## Sheet 08. Exercise the exact imported assets, including a rotated player
## instance, an untouched second car, and front-facing cabin coverage.
const Body = preload("res://scripts/presentation/volt_body.gd")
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
		for z in [-1.45,-.74,-.69,-.12,-.05]:
			coverage(tub,Vector3(x,1.18,z),Vector3(x,1.58,z),"roof")
		for y in [.45,.58,.72,.823]:
			coverage(tub,Vector3(x,y,-.68),Vector3(x,y,-1.84),"firewall")
			coverage(tub,Vector3(x,y,.62),Vector3(x,y,.96),"footwell")
	shell.free()

func test_decks(model: Node3D) -> void:
	var colliders:Array[Node]=[]
	for name in ["VE08Mint","VE08Black","VE08Pearl"]:
		var part:=model.find_child(name,true,false) as MeshInstance3D
		var shell:=StaticBody3D.new()
		var shape:=CollisionShape3D.new()
		shape.shape=part.mesh.create_trimesh_shape()
		shell.add_child(shape)
		part.add_child(shell)
		colliders.append(shell)
	for i in 3: await physics_frame
	var surface:=model.find_child("VE08Mint",true,false) as MeshInstance3D
	for side in [-1,1]:
		for x in [.005,.092,.183,.212,.244,.367,.448,.534,.606,.677]:
			for z in [2.182,2.194,-2.199,-2.205]:
				var lower:=.510 if z>0 else .849
				coverage(surface,Vector3(x*side,1.10,z),Vector3(x*side,lower,z),"Deck edge")
		# Enter horizontally above the top of the bumper. A gap must not
		# pass the test just because a ray from above hits the panel below.
		for x in [.268,.31,.375,.42,.49,.59,.65]:
			coverage(surface,Vector3(x*side,.558,2.36),Vector3(x*side,.558,2.15),"Bonnet return")
		for x in [.035,.153,.221,.332,.405]:
			coverage(surface,Vector3(x*side,.926,-2.34),Vector3(x*side,.926,-2.18),"Tail return")
	for shell in colliders:shell.free()

func tft(model: Node3D,role: String) -> Node3D:
	for child in model.find_children("*","MeshInstance3D",true,false):
		if child.get_meta("native_cockpit_role","")==role:return child
	return null

func test_display(model: Node3D) -> void:
	# Cast through the aperture from the real eye point. Check the speed,
	# direction, power and battery charge on the live screen.
	var blockers: Array[Node]=[]
	for name in ["VE08Tub","VE08Rim","VE08PodL","VE08PodR","VE08Black","VE08Cladding","VE08Mint","VE08shifter"]:
		var part:=model.find_child(name,true,false) as MeshInstance3D
		var body:=StaticBody3D.new()
		body.collision_layer=128
		var collision:=CollisionShape3D.new()
		collision.shape=part.mesh.create_trimesh_shape()
		body.add_child(collision)
		part.add_child(body)
		blockers.append(body)
	for i in 3: await physics_frame
	var face:=tft(model,"cluster_screen")
	var eye:=model.to_global(preload("res://scripts/presentation/volt_trim.gd").EYE)
	var space:=model.get_world_3d().direct_space_state
	for mark in [Vector2(132,27),Vector2(421,30),Vector2(90,116),Vector2(256,108),
			Vector2(421,116),Vector2(62,147),Vector2(256,150),Vector2(430,147)]:
		var target:=face.to_global(Vector3((mark.x/512.-.5)*.303,(.5-mark.y/204.)*.104,0))
		var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
		var hit:=space.intersect_ray(query)
		rays+=1
		check(hit.is_empty(),"Blocked TFT mark %s at %s"%[mark,hit.get("position","")])
	for role in ["telemetry_screen","energy_graph"]:
		var panel:=tft(model,role)
		for x in [-.115,0,.115]:
			var target:=panel.to_global(Vector3(x,0.,0.))
			var query:=PhysicsRayQueryParameters3D.create(eye,target,128)
			rays+=1
			check(space.intersect_ray(query).is_empty(),"Visible "+role)
	# Hit testing alone ignores occlusion. Check the printed face from the
	# driver's actual eye, including both ends of each legend beside the wheel.
	for id in ["lights","wipers","hazard","dim","lamp"]:
		var cap:=model.find_child("VE08"+id+"_lever",true,false) as MeshInstance3D
		var front:=cap.get_aabb().get_center()
		front.z=cap.get_aabb().position.z-.001
		for dx in [-.012,0.,.012]:
			var target:=cap.to_global(front+Vector3(dx,-.003,0.))
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,target,128))
			rays+=1
			check(hit.is_empty(),"Occluded switch %s at %s"%[id,hit.get("position","")])
	for x in [.598,.640]:
		var target:=model.to_global(Vector3(x,.644,.084))
		rays+=1
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,target,128)).is_empty(),"Window key clear of pull")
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
		var target:=model.to_global(Vector3(i*.071,.839,.223))
		var query:=PhysicsRayQueryParameters3D.create(eye+model.global_basis*Vector3.ZERO,target,128)
		rays+=1
		check(space.intersect_ray(query).is_empty(),"Visible dial %d"%i)
	for body in blockers:body.free()

func run() -> void:
	var packed := load("res://assets/cars/volt-player.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	var other := packed.instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0,.35,-3.1))
	Assets.apply_source_visibility(model)
	Body.install(model,false)
	Body.install(model,false)
	check(not other.find_child("VE08*",true,false),"Stock meshes are independent")
	check(model.find_children("VE08Mint","MeshInstance3D",true,false).size()==1,"Single body")
	var caster:=model.find_child("VE08Caster",true,false) as MeshInstance3D
	check(caster and caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Race sun silhouette")
	var tub:=model.find_child("VE08Tub",true,false) as MeshInstance3D
	check(tub!=null,"08/B installed")
	Assets.apply_source_visibility(other)
	root.add_child(other)
	Body.install(other,true)
	check(not other.find_child("volt-driver",true,false),"Unoccupied seats")
	check(not other.find_child("VE08Caster",true,false),"No proxy in garage")
	for tag in ["fl","fr","rl","rr"]:
		var suffix: String="L" if tag.ends_with("l") else "R"
		var hub:=model.find_child("wheel_"+tag,true,false)
		var spin:=hub.find_child("wheel_spin_"+tag,true,false)
		check(spin.get_parent().has_node("VE08Brake"+suffix),"Caliper on hub "+tag)
		check(spin.has_node("VE08Rim"+suffix),"Forged rim on spin "+tag)
		var tyre:=spin.get_node("VE08Tyre"+suffix) as MeshInstance3D
		check(absf(tyre.get_aabb().size.y-.700)<.004,"350 mm nominal radius "+tag)
		var coil:=model.find_child("VE08Coil_"+tag,true,false) as MeshInstance3D
		check(coil!=null and coil.get_parent()==tub.get_parent().get_parent(),"Suspended from shell "+tag)
	var triangles:=0
	for part: MeshInstance3D in model.find_children("VE08*","MeshInstance3D",true,false):
		if part!=caster:triangles+=part.mesh.get_faces().size()/3
	check(triangles<175000,"Triangle budget, custom geometry")
	print("VE08 triangles (excluding reused rig and caster): ",triangles)
	await test_enclosure(tub)
	await test_decks(model)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary = catalog.cars.filter(func(c):return c.id=="volt").front()
	await test_display(model)
	var geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
	var binding:Dictionary=geometry.bind(other,spec)
	var travel:={"fl":.026,"fr":-.027,"rl":.013,"rr":-.014}
	geometry.fixture_pose(binding,{"wheel_travel":travel},0.,0.,false)
	for tag in travel:
		var spring:Node3D=binding.coils[tag]
		var extent:float=.120*spring.scale.y
		var perch:float=binding.corners[tag].pivot.position.y+.257
		check(is_equal_approx(spring.position.y-extent,perch),"Spring reaches moving seat "+tag)
	var state := {"gear":2, "gear_sel":2, "gear_time":.25, "shift_flash":.16, "forward_speed":19.,
		"rpm":.67, "speed_kmh":68., "powertrain":spec.powertrain, "over_rev":false, "throttle":.8, "brake":.5, "electric":{"soc":.63,"packC":33.,"driveKw":308.,"limitKw":620.,"regenKw":0.},"thermal":{"motor":96., "inverter":70., "brakes":352.}}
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
		check(rig.dashboard_view.size==Vector2i(512,204),"Cluster matches the 308 x 122 mm glass")
		check(rig.roles.shifter.node.get_meta("selector_type","")=="rotary","Drive selector")
		check(not rig.roles.has("pedal_clutch") and rig.auxiliary_view.size.x==1024,"EV cockpit")
		for id in ["shifter","pedal_brake","pedal_throttle",
				"fan_spindle","temperature_spindle","distribution_spindle",
				"lights_lever","lamp_lever","dim_lever","wipers_lever","hazard_lever"]:
			var skin:=model.find_child("VE08"+id,true,false) as MeshInstance3D
			check(skin.get_parent()==rig.roles["hazard_switch" if id=="hazard_lever" else id].node,"Parent "+id)
			check(skin.global_transform.is_equal_approx(model.global_transform),"Neutral "+id)
		check(rig.equipment.dial_faces.size()==3,"Three stationary scales")
		check(rig.roles.has("window_left") and rig.roles.has("window_right"),"Working window switches")
		# The entire cap is a moving unit. The click target doesn't retreat
		# into the console, even for the three-state wiper control.
		for stem in ["lights","lamp","wipers","hazard","dim"]:
			var key: String=stem+"_switch"
			var contact: String=key if stem=="hazard" else stem+"_lever"
			var cap: Node3D=rig.roles[contact].node
			var neutral:=cap.transform
			if stem!="hazard":
				var printwork:=cap.find_children("*","Label3D",false,false)
				check(printwork.size()==1 and printwork[0].position.z<-.009,"Printed on face "+key)
			check(rig.activate(key),"Press "+key)
			rig.tick(state,.03,true)
			check(cap.basis.is_equal_approx(neutral.basis) and
				cap.position.is_equal_approx(neutral.origin+Vector3.BACK*.003),"3 mm stroke "+key)
			var held:=cap.transform
			rig.tick(state,.08,true,true)
			check(cap.transform.is_equal_approx(held),"Pause holds "+key)
			for i in 4:rig.tick(state,.04,true)
			check(cap.transform.is_equal_approx(neutral),"Contact returns "+key)
			if stem!="hazard":
				check(rig.equipment.indicators[key].emission_energy_multiplier>1.,"Latched indicator "+key)
			if stem=="wipers":
				var slow: Color=rig.equipment.indicators[key].emission
				rig.activate(key)
				rig.tick(state,.04,true)
				check(slow!=rig.equipment.indicators[key].emission,"Two wiper speeds")
			rig.activate(key)
		for key in ["abs_switch","map_switch","pit_switch","base_switch"]:
			var button: Node3D=rig.roles[key].node
			var rest:=button.position
			check(rig.activate(key),"Wheel key "+key)
			rig.tick(state,.04,true)
			check(button.position.z>rest.z and rig.equipment.faces[key].get_parent()==button,"Moving legend "+key)
			for i in 4:rig.tick(state,.04,true)
			check(button.position.is_equal_approx(rest),"Thumb key returns "+key)
		var rotor:=rig.roles.distribution_spindle.node as Node3D
		var text: Label3D=rig.equipment.dial_faces.distribution_dial
		var pose:=text.global_transform
		var start:=rotor.basis
		rig.activate("distribution_dial",1)
		for i in 6:rig.tick(state,.06,true)
		check(not rotor.basis.is_equal_approx(start) and text.global_transform.is_equal_approx(pose),"Fixed regeneration scale")
		check(text.text==rig.panel.reading("distribution_dial").replace(" %","%"),"Live regeneration value")
		rig.switches.wipers=2
		state.gear=1
		state.gear_sel=1
		state.manual=false
		state.shift_flash=0.0
		for frame in 15: rig.tick(state,.06,true)
		check(rig.dashboard.readings.speed==68 and rig.dashboard.readings.gear=="1","Drive")
		var selector:=rig.roles.shifter.node as Node3D
		check(selector.rotation.y<-.55,"Drive detent")
		check(rig.dashboard.readings.battery==63 and rig.dashboard.readings.drive_kw==308.,"Battery and power")
		var screens=rig.auxiliary_dashboard.volt_screens
		check(screens.motor==96. and screens.inverter==70. and screens.history[-1]==308.,"EV telemetry")
		for id in ["pedal_brake","pedal_throttle"]:
			check(rig.roles[id].base!=rig.roles[id].node.transform,"Motion "+id)
		state.electric.driveKw=0.
		state.electric.regenKw=51.
		for frame in 4:rig.tick(state,.06,true)
		check(screens.history[-1]==-51. and rig.dashboard.readings.regen_kw==51.,"Regen")
		state.forward_speed=-2.
		for frame in 10:rig.tick(state,.06,true)
		check(rig.dashboard.readings.gear=="R" and selector.rotation.y>.55,"Reverse detent")
		state.electric.driveKw=308.
		state.electric.regenKw=0.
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
	# Lower detail opponents should still carry the 08 paint break and driver
	# compartment, without instantiating the player's gauges or detailed rig.
	var grid:Node3D=load("res://assets/cars/volt-race.glb").instantiate()
	root.add_child(grid)
	Assets.apply_source_visibility(grid)
	Body.install(grid,false,true)
	for id in ["Mint","Pearl","Harness","RimL","RimR","Wing","Trace","Stop","Clear"]:
		check(grid.find_child("VE08"+id,true,false)!=null,"Race shell "+id)
	check(grid.find_child("VE08Tub",true,false)==null,"No instrument geometry in grid car")
	var grid_tris:=0
	for part: MeshInstance3D in grid.find_children("*","MeshInstance3D",true,false):
		if part.mesh:grid_tris+=part.mesh.get_faces().size()/3
	check(grid_tris>18000 and grid_tris<35000,"Reduced grid budget")
	print("VE08 grid triangles including caster: ",grid_tris)
	await test_decks(grid)
	grid.free()
	other.free()
	model.free()
	print("Volt E-RS 08: %d checks, %d rays, %d failures" % [checks,rays,failures])
	quit(1 if failures else 0)
