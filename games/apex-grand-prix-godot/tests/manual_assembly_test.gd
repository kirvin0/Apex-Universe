extends SceneTree
## Exercise exported pivots and unique overrides, not just the numerical model.
const Bench = preload("res://scripts/engineering/native_bench.gd")
const Assembly = preload("res://scripts/presentation/assembly_motion.gd")
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for car in catalog.cars:
		for section in ["engine","gearing","brakes"]:
			test_rig(car,section)
	print("MANUAL ASSEMBLY ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func test_rig(car: Dictionary, section: String) -> void:
	var tag: String=car.id+" "+section
	var bench=Bench.new(car,{},{"manual":true,"mode":"pull" if section=="engine" else section})
	var model: Node3D=load("res://assets/assemblies/%s/%s.glb"%[car.id,section]).instantiate()
	root.add_child(model)
	var motion=Assembly.new()
	motion.configure(model,car)
	bench.set_pedals(1,0)
	var frame: Dictionary=bench.step(1.2)
	motion.apply(.04,frame,true,false,true,false,true)
	var rotating:=0
	var roles: Array=["shaft","piston"] if section=="engine" else ["gearshaft"] if section=="gearing" else ["wheel"]
	for entry in motion.entries:
		if entry.data.get("motion","") in roles or entry.node.name.begins_with("wheel_spin_"):
			if not entry.node.transform.is_equal_approx(entry.base): rotating+=1
	check(rotating>=1,tag+" moving parts")
	var before: float=motion.phase
	motion.apply(.04,frame,false,false,true,false,true)
	check(before==motion.phase,tag+" paused")
	motion.apply(.04,frame,true,false,true,true,true)
	check(before==motion.phase,tag+" reduced motion")
	if section=="gearing":
		for gear in range(1,bench.model.gears+1):
			if gear>1:
				check(bench.shift(1),tag+" allowed shift")
				motion.apply(.02,bench.step(.02),true,false,true,false,true)
				check(highlighted(motion,0)==0,tag+" disengaged in transition")
				motion.apply(.04,bench.step(.22),true,false,true,false,true)
			check(highlighted(motion,gear)==2,tag+" visible pair "+str(gear))
	elif section=="brakes":
		bench.set_pedals(0,1)
		frame=bench.step(.2)
		motion.apply(.04,frame,true,false,true,false,true)
		var pads:=0
		for entry in motion.entries:
			if entry.data.get("motion")=="brake" or entry.data.get("native_motion")=="brake_pad":
				if entry.node.position.distance_to(entry.base.origin)>.00001: pads+=1
		check(pads==8,tag+" eight moving pads, got "+str(pads))
	else:
		var sensor := "motor" if bench.model.electric else "coolant"
		bench.thermal[sensor]=car.engineering.thermal.hot[sensor]
		motion.apply(.04,bench.frame(),true,false,true,false,true)
		var changed := false
		for entry in motion.entries:
			if entry.data.get("sensor")==sensor:
				for pair in entry.materials:
					if pair[0].albedo_color.r>pair[0].albedo_color.g and pair[0].albedo_color!=pair[1]:
						changed=true
		check(changed,tag+" heat tint")
		motion.apply(.04,bench.frame(),true,false,false,false,true)
		for entry in motion.entries:
			for pair in entry.materials:
				check(pair[0].albedo_color.is_equal_approx(pair[1]),tag+" restore materials")
	model.free()

func highlighted(motion,gear: int) -> int:
	var count:=0
	for entry in motion.entries:
		if not entry.data.has("gear") or not entry.node.is_visible_in_tree(): continue
		for pair in entry.materials:
			var color: Color=pair[0].albedo_color
			if color.g>.89 and color.b<.48:
				count+=1
				check(gear==int(entry.data.gear),"Only the engaged pair is highlighted")
				break
	return count
