extends SceneTree
const Motion = preload("res://scripts/presentation/spectator_motion.gd")
const People = preload("res://scripts/presentation/drag_spectators.gd")
var checks := 0
var failures := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		push_error(message)
		failures += 1

func car(x: float, z: float, vx: float) -> Dictionary:
	return {"pos":Vector3(x,0,z),"vx":vx,"vz":0.,"speed":absf(vx)}

func run_pass(fps: int) -> Vector4:
	var controller := Motion.new()
	controller.add(Vector3.ZERO,Vector3(150,0,0),"high")
	for i in fps*2:
		var s := float(i+1)/fps
		controller.advance(1./fps,[car(4.+s*36.,20.,36.)],Vector3.ZERO,false)
	return controller.banks[0].wave[7]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var motion := Motion.new()
	var mat := motion.add(Vector3.ZERO,Vector3(150,0,0),"high")
	var remote := motion.add(Vector3(420,0,0),Vector3(540,0,0),"low")
	var bank = motion.banks[0]
	check(mat!=remote and mat.shader==remote.shader,"Each bank controls the same shader independently")
	var stopped := car(70.,18.,0.)
	var leader := car(70.,18.,39.)
	var second := car(118.,-23.,42.)
	var ghost := leader.duplicate()
	ghost.ghost = true
	for i in 12:
		motion.advance(1./30.,[stopped,ghost,car(70.,108.,35.)],Vector3.ZERO,false)
	check(bank.wave[7]==Vector4.ZERO and motion.clock>0.,"Idle animation with no cheering for ghosts, parked or distant traffic")
	for i in 12: motion.advance(1./30.,[stopped,leader,second],Vector3.ZERO,false)
	check(bank.wave[7].y>.85 and bank.wave[12].y>.85,"Both passing rivals cause local cheering")
	check(bank.wave[0].y==0. and not motion.banks[1].active,"Separate sections stay calm until a car reaches them")
	check(bank.wave[5].x>0. and bank.wave[9].x<0.,"Heads track the passing car from opposite sides")
	var before: PackedVector4Array = bank.wave.duplicate()
	var clock := motion.clock
	motion.advance(0.,[],Vector3.ZERO,false)
	check(clock==motion.clock and before==bank.wave,"Pause holds gesture and attention")
	motion.advance(.05,[],Vector3.ZERO,false)
	check(bank.wave[7].y>0. and bank.wave[7].y<before[7].y,"Applause outlives the passing car")
	for i in 160: motion.advance(1./30.,[],Vector3.ZERO,true)
	check(bank.wave[7].y<.003 and mat.get_shader_parameter("amount")<.4,"Crowd settles and reduced motion is applied")
	motion.advance(.1,[car(455.,18.,-35.)],Vector3(460.,0.,0.),false)
	check(not bank.active and bank.wave[7]==Vector4.ZERO and motion.banks[1].wave[4].y>.3,"Camera cut idles old stand and reverse pass wakes the new bank")
	motion.reset()
	check(motion.clock==0. and motion.banks[1].wave[4]==Vector4.ZERO,"Restart clears reactions")
	var reference := run_pass(30)
	for fps in [60,100,120,144]:
		check(run_pass(fps).distance_to(reference)<.10,"Similar timing at %d FPS"%fps)
	var fans := People.new()
	var stage := Node3D.new()
	root.add_child(stage)
	for section in ["Club","Ridge","Woodland"]:
		fans.populate_park(stage,section,Transform3D.IDENTITY,3,"high")
		var group := stage.get_node(section+"Supporters")
		check(group.get_child_count()==6,"Six batched gestures at "+section)
		var total := 0
		for node: MultiMeshInstance3D in group.get_children():
			total += node.multimesh.instance_count
			check(node.material_override==fans.motion.banks[-1].material,"All poses use the same local wave")
		check(total>50,"Populated rows in "+section)
	for template in fans.templates:
		var arrays := template.surface_get_arrays(0)
		var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var pieces := {}
		for tag in tags: pieces[roundi(tag.x)]=true
		check(pieces.size()==7 and tags.size()==arrays[Mesh.ARRAY_VERTEX].size(),"Feet, torso, head, upper arms and wrists have their own pivots")
	stage.free()
	print("SPECTATOR MOTION ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
