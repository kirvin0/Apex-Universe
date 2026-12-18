extends SceneTree
## Validate exported parts through the same composer and pose solver used at the bench.
const Detail = preload("res://scripts/presentation/workshop_detail.gd")
const Motion = preload("res://scripts/presentation/assembly_motion.gd")
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const Workshop = preload("res://scripts/presentation/workshop_screen.gd")
const Finish = preload("res://scripts/presentation/workshop_finish.gd")
var kit := Detail.new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cars: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	for spec in cars:
		if spec.id not in Detail.WHEELBASE:
			check(kit.build(spec.id,"engine",{})==null,"Unchanged power unit "+spec.id)
			continue
		check(kit.build(spec.id,"vehicle",{})==null,"Keep the roller car "+spec.id)
		for level in 3:
			for section in ["engine","gearing","suspension","chassis","brakes"]:
				_check_section(spec,section,level)
		for key in ["tyres","aero"]:
			var samples := {}
			for level in 4:
				var model := kit.build(spec.id,"vehicle",{key:level},key)
				check(model.get_child_count()==1,spec.id+" one "+key+" exhibit")
				var mesh := model.get_child(0) as MeshInstance3D
				samples[mesh.mesh.resource_path]=true
				check(int(mesh.get_meta("extras").package_tier)==level,"Package level")
				model.free()
			check(samples.size()==4,spec.id+" different "+key+" samples")
	print("WORKSHOP_DETAIL ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func _check_section(spec: Dictionary, section: String, level: int) -> void:
	var levels := {"internals":level,"cooling":level,"induction":level,"dampers":level,"transmission":level,"clutch":level,"brakeCooling":level,"brakes":level,"engine":level}
	var name := "%s %s %d "%[spec.id,section,level]
	var model := kit.build(spec.id,section,levels)
	root.add_child(model)
	Finish.apply(model,section,Color.WHITE)
	var motion := Motion.new()
	var setup := {"values":{"gear2":2.1} if level==2 else {}}
	if spec.id in ["pinnacle","apex-gt"] and section=="gearing" and level==2:setup.values.gear7=.81
	motion.configure(model,spec,setup)
	motion.apply(0.0,{},false,false,false,false,false)
	check(Geometry.bounds(model).has_volume(),name+"visible assembly")
	var views := Detail.details(spec.id,section,Workshop.DETAIL_VIEWS)
	check(views.size()>=2,name+"close views")
	for view in views:
		check(model.find_child(view[1],true,false)!=null,name+view[0])
	var count := 0
	for entry in motion.entries:
		if not entry.data.has("bench_slot"): continue
		count+=1
		if entry.data.has("shop_tier"):
			check(int(entry.data.shop_tier)==level,name+"only selected option")
		check(entry.node.mesh.resource_path.contains("/"+spec.id+"/") or entry.data.has("tooth_count"),name+"own mesh")
	check(count>0,name+"authored parts")
	var frame := {"manual":true,"rpm":4000,"outputRpm":1820,"speedKmh":61,"brake":1.0,
		"throttle":.81,"roadLoad":.8,"wheel_travel":{"fl":.032,"fr":-.027,"rl":-.025,"rr":.029},
		"steer":.046,"gear":2,"thermal":{"oil":171,"coolant":145,"gearbox":172,"clutch":250,"brakes":940,"damperF":151,"damperR":156}}
	if spec.id=="volt":
		frame.gear=1
		frame.thermal.motor=184.
		frame.thermal.inverter=160.
	for i in 4: motion.apply(.032,frame,true,false,true,false,true)
	var heated := false
	for entry in motion.entries:
		if not entry.data.has("sensor") or entry.materials.is_empty(): continue
		var m: Array=entry.materials[0]
		if not m[0].albedo_color.is_equal_approx(m[1]): heated=true
	check(heated,name+"heat shading")
	if section in ["chassis","brakes","suspension"]:
		var binding := motion.native_binding
		check(not binding.is_empty() and binding.pads.size()==8,name+"eight moving pads")
		for pad in binding.pads:
			var movement: float = pad.node.position.x-pad.base.origin.x
			check(is_equal_approx(movement,.00125*pad.side),name+"pad clearance")
		for tag in Geometry.TAGS:
			var hub: Dictionary=binding.corners[tag]
			check(absf(hub.travel-frame.wheel_travel[tag])<.0001,name+"measured travel "+tag)
			check(not hub.spin.basis.is_equal_approx(hub.spin_base.basis),name+"rotating hub")
			var axle := "F" if tag.begins_with("f") else "R"
			check(hub.spin.has_node("SweptTrack"+axle) and hub.pivot.has_node("Monobloc"+axle),name+"fixed clamp")
		if spec.id in ["nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"] and section!="brakes":
			check(binding.steering_reachable and absf(binding.rack_travel)>.0001,name+"live steering")
			check(model.find_children("Helix*","MeshInstance3D",true,false).size()==4,name+"one spring per corner")
			check(model.find_children("CV*","MeshInstance3D",true,false).size()==(8 if spec.id in ["kerbside","volt"] else 4),name+"sliding half shafts")
			if spec.id=="apex-gt":
				check(model.has_node("GRFinalDrive") and not model.has_node("GRFrontDrive"),name+"RWD")
				for tag in Geometry.TAGS:
					var rocker: Node3D=model.get_node("GRRocker"+tag)
					var link: Node3D=model.get_node(("GRPush" if tag.begins_with("f") else "GRPull")+tag)
					check(absf(rocker.rotation.z)>.03,name+"rocker travel "+tag)
					check(float(link.get_meta("native_constraint_residual",1.))<.00002,name+"rod length "+tag)
					var solve: Dictionary=binding.links.filter(func(e):return e.node==rocker)[0]
					var link_pose: Dictionary=binding.links.filter(func(e):return e.node==link)[0]
					var point: Vector3=solve.data.lever_joint
					var joint: Vector3=rocker.transform*solve.base.affine_inverse()*point
					check(joint.distance_to(link.transform*link_pose.base.affine_inverse()*point)<.00002,name+"rocker pin "+tag)
					var spring: Node3D=model.get_node("Helix"+str(level)+tag)
					check((spring.basis.determinant()-1.)*float(frame.wheel_travel[tag])<0,name+"inboard spring "+tag)
			if spec.id=="stratos":
				check(model.has_node("SRFinalDrive") and model.get_node("SRFinalDrive").position.z<0,name+"rear differential")
				for shaft in model.find_children("CV*","MeshInstance3D",true,false):
					check(shaft.get_meta("extras").wheel_tag.begins_with("r"),name+"no front drive shafts")
	elif spec.id=="volt" and section=="gearing":
		var pairs:=model.find_children("VEReduction*","MeshInstance3D",true,false)
		check(pairs.size()==4 and not motion.fitted,name+"single fixed reduction")
		var ratio: float=1.
		for stage in 2:
			var driver:=model.get_node("VEReduction%d0"%stage)
			var driven:=model.get_node("VEReduction%d1"%stage)
			var a:float=driver.get_meta("tooth_count")
			var b:float=driven.get_meta("tooth_count")
			check(absf(driver.rotation.z*a+driven.rotation.z*b)<.0001,name+"meshed teeth")
			check(absf(driver.position.distance_to(driven.position)-.002*(a+b))<.00001,name+"pitch circles")
			ratio*=b/a
		check(absf(ratio-spec.hardware.finalDrive)<.0001,name+"catalogue reduction")
		check(model.has_node("VEOilRail"+str(level)),name+"gear package")
	elif spec.id=="volt" and section=="engine":
		for axle in ["VEFront","VERear"]:
			var rotor:=model.get_node(axle+"Rotor")
			check(is_equal_approx(rotor.rotation.x,motion.phase),name+"rotor follows motor speed")
			check(model.get_node(axle+"Windings0").rotation.is_zero_approx(),name+"stationary stator")
		check(model.has_node("VEBridge"+str(level)) and model.has_node("VEFan"+str(level)),name+"motor package")
	elif section=="gearing":
		var gears:int=spec.hardware.gears
		check(motion.fitted and motion.source_gear_ratios.size()==gears,name+"all pairs")
		if spec.id!="aurora":
			check(absf(motion.dct_ratios[1]-(2.1 if level==2 else float(spec.hardware.ratios[1])))<.0001,name+"ratio calibration")
			check(model.find_children("MeshG*","MeshInstance3D",true,false).size()==gears*2,name+"input and output wheels")
			if spec.id in ["pinnacle","apex-gt"]:
				check(gears==7 and motion.dct_ratios.size()==7,name+"seven speeds")
				if level==2:check(is_equal_approx(motion.source_gear_ratios[6],1./.81),name+"seventh gear refit")
				for role in ["manual_disc","manual_pressure","manual_flywheel"]:
					check(motion.entries.filter(func(e):return e.data.get("motion")==role).size()==1,name+role)
				check(motion.entries.filter(func(e):return e.data.get("motion")=="manual_pair" and e.data.has("tooth_count")).size()==14,name+"seven meshing pairs")
			if spec.id in ["kerbside","cinder","stratos"]:
				check(gears==6 and motion.dct_ratios.size()==6,name+"six speeds")
				check(motion.entries.filter(func(e):return e.data.get("motion")=="manual_pair" and e.data.has("tooth_count")).size()==12,name+"six gear pairs")
				check(motion.entries.filter(func(e):return e.data.get("motion")=="manual_disc").size()==1,name+"single driven plate")
			for gear in range(1,gears+1):
				frame.gear=gear
				motion.apply(.021,frame,true,false,true,false,true)
				if spec.id in ["kerbside","stratos","apex-gt"]:
					var drum:Node3D=model.get_node({"kerbside":"KT","stratos":"SR","apex-gt":"GR"}[spec.id]+"SelectorDrum")
					check(drum.basis.is_equal_approx(Basis(Vector3.BACK,-(gear-1)*TAU/gears)),name+"selector drum "+str(gear))
				var active := 0
				for fork in model.find_children("Synchrofork*","MeshInstance3D",true,false):
					var pitch:=.060 if gears==7 else .078
					var rest: float = -.265+(int(str(fork.name).right(1))+.5)*pitch
					if absf(fork.position.z-rest)>.01: active+=1
				check(active==1,name+"fork "+str(gear))
			frame.shifting=true
			frame.shiftProgress=.42
			frame.shiftFrom=6
			frame.targetGear=5
			motion.apply(.03,frame,true,false,false,false,true)
			check(absf(model.get_node("Synchrofork4").position.z-(.005 if gears==7 else .086))<.00001,name+"unloaded fork")
	elif spec.id!="aurora":
		if spec.id=="apex-gt":
			var turbos:=motion.entries.filter(func(e):return e.data.get("motion")=="turbo")
			check(turbos.size()==2,name+"one compressor per bank")
			for e in turbos:
				check(not e.node.basis.is_equal_approx(e.base.basis),name+"spinning turbine")
			check(motion.entries.filter(func(e):return e.data.get("motion")=="butterfly").size()==2,name+"throttles")
			check(motion.entries.filter(func(e):return e.data.get("motion")=="valve").size()==16,name+"32 valves on paired followers")
			for i in 4:
				var a:Node3D=model.get_node("GRWrist"+str(i)+"L")
				var b:Node3D=model.get_node("GRWrist"+str(i)+"R")
				check(absf(a.get_meta("extras").crank_radius-.043)<.00001,name+"86 mm stroke")
				check(is_equal_approx(float(b.get_meta("extras").phase)-float(a.get_meta("extras").phase),PI/2),name+"shared pin")
		if spec.id=="stratos":
			var blades:=motion.entries.filter(func(e):return e.data.get("motion")=="butterfly")
			check(blades.size()==6 and blades.all(func(e):return not e.base.basis.is_equal_approx(e.node.basis)),name+"six throttles under load")
			check(motion.entries.filter(func(e):return e.data.get("motion")=="valve").size()==12,name+"24 valves")
			check(not motion.entries.any(func(e):return e.data.get("motion")=="turbo"),name+"naturally aspirated")
			var events:={}
			for i in 3:
				var a:Node3D=model.get_node("SRWrist"+str(i)+"L")
				var b:Node3D=model.get_node("SRWrist"+str(i)+"R")
				check(absf(a.position.x+b.position.x)<.00001 and is_equal_approx(a.position.y,.415),name+"opposed cylinders")
				for side in [a,b]:
					events[posmod(roundi(float(side.get_meta("extras").phase)*3./TAU),6)]=true
			check(events.size()==6,name+"120 degree firing intervals")
		if spec.id=="cinder":
			var blades:=motion.entries.filter(func(e):return e.data.get("motion")=="butterfly")
			check(blades.size()==4 and blades.all(func(e):return not e.base.basis.is_equal_approx(e.node.basis)),name+"four throttle plates")
			check(motion.entries.filter(func(e):return e.data.get("motion")=="valve").size()==16,name+"32 valves")
			var events:={}
			for i in 4:
				var a:Node3D=model.get_node("CNWrist"+str(i)+"L")
				var b:Node3D=model.get_node("CNWrist"+str(i)+"R")
				var left:Dictionary=a.get_meta("extras")
				var right:Dictionary=b.get_meta("extras")
				var angle:=float(left.bank)-float(left.phase)-float(right.bank)+float(right.phase)
				check(absf(wrapf(angle,-PI,PI))<.0001,name+"shared pin "+str(i))
				for side in [left,right]:
					events[roundi(float(side.phase)*2./PI)]=true
			check(events.size()==8,name+"eight firing events")
		if spec.id=="kerbside":
			check(motion.entries.filter(func(e):return e.data.get("motion")=="turbo").size()==1,name+"one turbo")
			check(motion.entries.filter(func(e):return e.data.get("motion")=="valve").size()==8,name+"16 valves")
			for e in motion.entries:
				if e.data.get("motion")=="piston":
					check(absf(e.node.position.y-e.base.origin.y)<.00001,name+"flat cylinder")
		if spec.id=="pinnacle":
			var butterflies:=motion.entries.filter(func(e):return e.data.get("motion")=="butterfly")
			var followers:=motion.entries.filter(func(e):return e.data.has("cam_event") and e.data.get("motion")=="valve")
			check(butterflies.size()==12,name+"individual throttles")
			check(followers.size()==24,name+"paired intake and exhaust poppets")
			for e in butterflies:
				check(not e.base.basis.is_equal_approx(e.node.basis),name+"throttle motion")
			check(followers.any(func(e):return e.node.position.distance_to(e.base.origin)>.001),name+"cam lift")
		var cylinders := 0
		for e in motion.entries:
			if e.data.get("motion")!="connectingRod": continue
			cylinders+=1
			var n:=Vector3.UP.rotated(Vector3.BACK,float(e.data.get("bank",0)))
			var length_m := float(e.data.rod_length)
			var pin: Vector3 = e.base.origin-n*length_m*.5+n.rotated(Vector3.BACK,motion.phase-float(e.data.phase))*float(e.data.crank_radius)
			check((e.node.transform*(-n*length_m*.5)).distance_to(pin)<.00001,name+"crankpin joint")
		check(cylinders==int(spec.engineering.engine.cylinders),name+"cylinder count")
	var before := motion.phase
	motion.apply(.04,frame,true,false,false,true,true)
	check(before==motion.phase,name+"reduced motion")
	motion.apply(0.0,{},false,true,false,false,true)
	check(Geometry.bounds(model).has_volume(),name+"exploded view")
	motion.apply(0.0,{},false,false,false,false,false)
	for entry in motion.entries:
		if entry.data.has("bench_slot") and entry.data.has("cutawayOpacity"):
			check(entry.node.visible,name+"cover restored")
	root.remove_child(model)
	model.free()
