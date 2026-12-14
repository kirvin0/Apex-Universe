extends SceneTree
## Exercise the same packed assets and bench poses as the tuning screen.
const Motion = preload("res://scripts/presentation/assembly_motion.gd")
const Bench = preload("res://scripts/engineering/native_bench.gd")
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")

var checks := 0
var failures := 0
var spec: Dictionary

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func assembly(section: String) -> Node3D:
	var packed := load("res://assets/assemblies/aurora/"+section+".glb") as PackedScene
	var model := packed.instantiate() as Node3D
	root.add_child(model)
	return model

func run() -> void:
	var cars: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	spec = cars.filter(func(c):return c.id == "aurora")[0]
	for level in 3:
		check_motor(level)
	check_bench()
	check_halfshafts()
	check_brakes()
	print("S1_MECHANISM_TEST ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func check_motor(level: int) -> void:
	var model := assembly("engine")
	var motion := Motion.new()
	Motion.install_components(model,"aurora","engine",{"internals":level,"induction":level})
	motion.configure(model,spec)
	var crank := model.find_child("Crankshaft",true,false) as Node3D
	var cover := model.find_child("Aurora S1 cam cover",true,false) as Node3D
	var cooler := model.find_child("Water radiator core",true,false) as Node3D
	var block := model.find_child("Sectioned block",true,false) as Node3D
	var cams := model.find_children("Overhead camshaft*","Node3D",true,false)
	var valves := model.find_children("Intake exhaust valve*","Node3D",true,false)
	var springs := model.find_children("Valve return spring*","Node3D",true,false)
	check(crank and cover and cooler and block and cams.size()==2 and valves.size()==16 and springs.size()==16,
			"One complete cam drive and 16 sprung valves on each tier")
	if not crank or not block or cams.size()!=2 or valves.size()!=16 or springs.size()!=16:
		model.free()
		return
	# The exported valve and spring pivots coincide at zero lift. At TDC
	# the companion cylinder is in valve overlap, so sample before posing.
	var seats := {}
	for spring in springs: seats[spring.position]=spring
	var companions := {}
	for valve in valves:
		var spring = seats.get(valve.position)
		check(spring != null,"Every tappet has a matching return spring")
		if spring == null:
			model.free()
			return
		companions[valve] = spring
	motion.apply(0,{})
	check(motion.belt_drives.size()==2,"Timing and accessory drives")
	for belt in motion.belt_drives:
		# Index 3 is on a straight span of both drives. The headless dummy
		# renderer returns identity for every instance, so query the path there.
		var offset: float = belt.path.get_baked_length() * 3.0 / 16
		var start := Motion._belt_mark(belt.path,offset).origin
		motion.phase = .05
		motion.apply(0,{})
		var end := Motion._belt_mark(belt.path,offset+belt.phase*belt.radius).origin
		check(absf(start.distance_to(end) - .05 * float(belt.radius)) < .00003,"Belt indices advance with crank pitch speed")
		if DisplayServer.get_name()!="headless":
			check(end.distance_to(belt.node.multimesh.get_instance_transform(3).origin) < .00001,"Drive mark reaches renderer")
		motion.phase = 0.0
		motion.apply(0,{})
	check(not crank.is_visible_in_tree() and cover.visible and not block.visible,"Opaque assembled motor")
	var pins := crank.find_children("Offset crankpin*","MeshInstance3D",true,false)
	pins.sort_custom(func(a,b):return a.position.z < b.position.z)
	check(pins.size()==4,"One offset journal per cylinder")
	var rods := []
	var pistons := []
	var min_y := Vector4.ONE * 100
	var max_y := Vector4.ONE * -100
	for i in 4:
		rods.append(model.find_child("Connecting rod %d"%(i+1),true,false))
		pistons.append(model.find_child("Piston %d"%(i+1),true,false))
	var peak_error := 0.0
	var peak_spring_error := 0.0
	var lift_error := 0.0
	motion.core_only = true
	# Sweep 720 degrees and directly compare both manufactured bearing
	# centres, instead of reusing the slider-crank equation as an oracle.
	for step in 145:
		motion.phase = step * TAU / 72
		motion.apply(0,{},true,false,false,false,true)
		var open_ports := {}
		for i in 4:
			var rod: Node3D = rods[i]
			var piston: Node3D = pistons[i]
			min_y[i] = minf(min_y[i],piston.position.y)
			max_y[i] = maxf(max_y[i],piston.position.y)
			peak_error = maxf(peak_error,rod.to_global(Vector3.DOWN*.082).distance_to(pins[i].global_position))
			peak_error = maxf(peak_error,rod.to_global(Vector3.UP*.082).distance_to(piston.global_position))
		for valve in valves:
			var data: Dictionary = valve.get_meta("extras")
			var key := "%d:%s"%[int(data.cylinder),data.port]
			var spring: Node3D = companions[valve]
			var amount: float = spring.position.y - valve.position.y
			if amount > .00899: open_ports[key] = int(open_ports.get(key,0))+1
			lift_error = maxf(lift_error,maxf(-amount,amount-.009))
			peak_spring_error = maxf(peak_spring_error,absf(.04*spring.scale.y+amount-.04))
		# At each nominal peak both valves of the indicated port must open.
		if step % 36 == 18:
			var cycle_index := floori(step / 36.0)
			var exhaust: int = [2,1,3,4][cycle_index]
			var inlet: int = [4,2,1,3][cycle_index]
			check(open_ports.get("%d:exhaust"%exhaust) == 2,"Both exhaust lobes peak 270 degrees after ignition")
			check(open_ports.get("%d:inlet"%inlet) == 2,"Both inlet lobes peak 450 degrees after ignition")
		check((cams[0].basis*Vector3.RIGHT).distance_to(Vector3.RIGHT.rotated(Vector3.BACK,motion.phase*.5)) < .00001,"Cam turns at half crank speed")
	print("ENGINE tier ",level," journal closure mm ",peak_error*1000," measured stroke mm ",(max_y-min_y)*1000)
	check(peak_error<.00001,"Big and small end closure within 0.01 mm throughout the cycle")
	check(peak_spring_error<.00001 and lift_error<.00001,"Valve springs follow retainers across the 9 mm lift")
	check((max_y-min_y).is_equal_approx(Vector4.ONE*.084),"All four actual strokes are 84 mm")
	check(block.is_visible_in_tree() and not cooler.visible and not cover.visible,"Accessories clear the service section")
	var before := crank.transform
	motion.apply(.04,{"rpm":5000},false,false,false,false,true)
	check(crank.transform.is_equal_approx(before),"Pause holds crank")
	motion.apply(.04,{"rpm":5000},true,false,false,true,true)
	check(crank.transform.is_equal_approx(before),"Reduced motion holds crank")
	motion.core_only = false
	motion.apply(.04,{"rpm":5500},true,false,false,false,false,false)
	check(cover.visible and cooler.visible and not crank.visible and not block.visible,"Return to closed view without pausing")
	model.free()

func check_bench() -> void:
	var test := Bench.new(spec,{},{"mode":"suspension"})
	var whole := Bench.new(spec,{},{"mode":"suspension"})
	var first := test.step(.15)
	check(absf(first.wheel_travel.fl)>.001 and first.wheel_travel.rl==0.0,"Rear rollers trail the front by wheelbase/speed")
	var peak := Vector4.ZERO
	var low := Vector4.ZERO
	for i in 600:
		test.step(1.0/60)
		peak = peak.max(test.travel)
		low = low.min(test.travel)
	check(peak[peak.max_axis_index()]<=.065001 and low[low.min_axis_index()]>=-.055001,"Mechanical travel stops")
	check(peak[peak.min_axis_index()]>.015 and low[low.max_axis_index()]<-.01,"All corners compress and rebound")
	whole.step(10.15)
	check(test.travel.is_equal_approx(whole.travel),"Fixed post response independent of render delta")
	check(absf(test.travel.x-test.travel.w)>.001 and absf(test.travel.y-test.travel.z)>.001,"Opposite diagonals do not share a waveform")
	var settings: Dictionary = spec.setup.duplicate(true)
	settings.values.reboundF = 9.0
	var changed := Bench.new(spec,settings,{"mode":"suspension"})
	changed.step(10.15)
	check(not is_equal_approx(test.travel.x,changed.travel.x) and is_equal_approx(test.travel.z,changed.travel.z),"Front damping changes only the front posts")
	test.reset()
	check(test.travel==Vector4.ZERO and test.unsprung_speed==Vector4.ZERO,"Reset clears post history")

func check_halfshafts() -> void:
	var model := assembly("chassis")
	var motion := Motion.new()
	motion.configure(model,spec)
	var test := Bench.new(spec,{},{"mode":"suspension"})
	var rig := motion.native_binding
	var error := 0.0
	for tick in 120:
		var frame := test.step(1.0/60)
		motion.apply(1.0/60,frame,true)
		error = maxf(error,rig.max_constraint_residual)
		for tag in ["fl","fr","rl","rr"]:
			check(absf(rig.corners[tag].travel-frame.wheel_travel[tag])<.00001,"Hub follows its own bench channel")
	check(error<.0005 and rig.unreachable_steering_frames==0,"All links close over the post cycle")
	var shafts := 0
	for link in rig.links:
		if not str(link.data.native_motion).begins_with("plunge_shaft"): continue
		shafts += 1
		var rel: Transform3D = Geometry._relative(link.node,model) * link.base.affine_inverse()
		var rest: Vector3 = link.rest_direction
		var axle: Vector3 = rel.basis * rest
		var spin := Basis(Quaternion(rest,axle)).inverse() * rel.basis
		var expected := Basis(Vector3.RIGHT,float(rig.corners[link.data.wheel_tag].phase))
		check(spin.is_equal_approx(expected),"CV angle follows the corresponding wheel without stretching")
	check(shafts==4,"Both halves of both driven shafts")
	var live := test.step(.03)
	motion.apply(.03,live,true,false,false,true)
	check(not test.travel.is_zero_approx(),"Bench keeps measuring when reduced motion is enabled")
	for tag in ["fl","fr","rl","rr"]:
		check(is_zero_approx(rig.corners[tag].travel),"Reduced motion parks the moving posts")
	model.free()

func check_brakes() -> void:
	var model := assembly("brakes")
	var motion := Motion.new()
	motion.configure(model,spec)
	var pistons := model.find_children("*hydraulic-piston*","MeshInstance3D",true,false)
	check(pistons.size()==16,"Four moving pistons per caliper")
	motion.apply(0,{"brake":0.0})
	var rest := {}
	for p in pistons: rest[p]=p.global_position
	motion.apply(0,{"brake":1.0})
	for p in pistons:
		check(absf(p.global_position.distance_to(rest[p])-.002)<.00001,"Hydraulic piston and pad travel together by 2 mm")
	model.free()
