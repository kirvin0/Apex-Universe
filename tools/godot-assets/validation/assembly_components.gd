extends SceneTree

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func _initialize() -> void:
	var motion=load("res://scripts/presentation/assembly_motion.gd")
	var packed=load("res://assets/assemblies/aurora/engine.glb") as PackedScene
	if packed==null:
		fail("Import the native scenes before testing mixed components")
		return
	var cooled=packed.instantiate()
	motion.install_components(cooled,"aurora","engine",{"cooling":2,"induction":0,"internals":0})
	if cooled.find_child("cooling-tier-2",true,false)==null or cooled.find_child("high-flow-intake-filter",true,false)!=null:
		fail("Cooling tier2 must retain factory induction")
		cooled.free()
		return
	cooled.free()
	var intake=packed.instantiate()
	motion.install_components(intake,"aurora","engine",{"cooling":0,"induction":1,"internals":0})
	if intake.find_child("cooling-tier-0",true,false)==null or intake.find_child("high-flow-intake-filter",true,false)==null:
		fail("Intake tier1 must retain factory cooling")
		intake.free()
		return
	var animator=motion.new()
	animator.configure(intake)
	animator.apply(0.04,{"rpm":4000,"throttle":0.8},true,false,false)
	animator.apply(0.0,{"rpm":4000,"throttle":0.8},false,true,false)
	animator.apply(0.0,{},false,false,false)
	intake.free()
	print("APEX_MIXED_COMPONENTS exact category installation and native mechanism poses passed")
	quit(0)
