extends SceneTree
const Actions=preload("res://tests/valley_manoeuvres.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const DT=1./60.
var g:=Map.new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var checks:=0
var issues:=0

func check(ok:bool,subject:String)->void:
	checks+=1
	if not ok:
		issues+=1
		push_error(subject)

func depart(point:Vector3)->Drive:
	var store:=NativeProfile.new(catalog)
	store.path="user://valley-mobility-lab/save-%d.json"%checks
	DirAccess.make_dir_recursive_absolute(store.path.get_base_dir())
	var career:=NativeCareer.new(catalog,store.data)
	g.ruts=Map.RutField.new()
	g.seconds=0.
	var sim:=Drive.new()
	check(sim.start_profile(g,store,career,"aurora",point),"Activate a baseline Aurora")
	return sim

func marsh(rock:bool):
	var driver:=Actions.Marsh.new()
	driver.rock=rock
	var sim:=depart(driver.departure())
	var car=sim.player
	var first:=-1.
	var cut:=.0
	var idle:=.0
	var peak:=.0
	var retreat:=INF
	var lunge:=.0
	var start:=driver.along(car)
	for tick in 780:
		var action:=driver.controls(car)
		sim.step(DT,action)
		var rear=car.wheels[3]
		var current:=driver.along(car)
		if driver.phase==2:
			if first<0.:first=rear.patch.rut
			cut=maxf(cut,rear.patch.rut)
			peak=maxf(peak,car.belly)
			if car.speed<.085 and absf(rear.slip_speed)>1.:idle+=DT
		if driver.phase>=3:retreat=minf(retreat,current)
		if driver.phase==4:lunge=maxf(lunge,current-retreat)
		if driver.phase==5 and current<=-3.63:break
	var exit_at:=driver.along(car)
	print("Basin rocked=",rock," entry %.3fm stopped %.2fs rear %.3f to %.3fm plate %.3f lunge %.3f exit %.3fm at %.2fm/s"%[start,idle,first,cut,peak,lunge,exit_at,car.forward_speed])
	check(driver.laden>=83 and first>.03,"Coasted into mud from the bank")
	check(idle>1.8 and cut>first+.055 and peak>.08,"Spinning, displaced material and support at the belly")
	check(sim.collisions==0 and sim.resets==0,"Continuous marsh traversal")
	if rock:
		check(lunge>.06 and exit_at< -3.60 and car.forward_speed< -2.5,"Drive-reverse-drive-reverse frees the car")
	else:
		check(exit_at>1. and car.speed<.20,"Holding the throttle does not free the car")

func survey()->Vector3:
	# Two 8 m long sample strips fixed to the first pass, not the current
	# tyre position. Include both shoulders and record the deepest line.
	var patch:=Map.Ground.Patch.new()
	var result:=Vector3.ZERO
	for side in [-1,1]:
		for i in range(-40,41):
			var at:=Actions.ReturnLoop.FLOOR+Vector2(i*.1,-8.5+.78*side)
			var depth:=.0
			var pack:=.0
			var rim:=.0
			for r in range(-4,5):
				g.sample(at+Vector2(0.,r*.1),patch)
				depth=maxf(depth,patch.rut)
				pack=maxf(pack,patch.packed)
				rim=maxf(rim,patch.dh)
			result+=Vector3(depth,pack,rim)
	return result/162.

var commands:Array[Dictionary]=[]
var before:Vector3
var after:Vector3
var control_point:Vector3
var pace:=0.
var here:=Vector3.ZERO
var returning:=0
var probe:=0

func traverse(pristine:bool):
	var driver:=Actions.ReturnLoop.new()
	var sim:=depart(driver.departure())
	g.ruts.capacity=18
	var car=sim.player
	var initial:=.0
	var previous:=.0
	var over:=0
	var revisit:=0
	for tick in 2200:
		var action:=driver.controls(car)
		if pristine:action=commands[tick]
		else:
			commands.append(action)
			if driver.cursor>=driver.repeat_index-14 and returning==0:
				returning=tick
				control_point=car.pos
			if driver.cursor>=driver.repeat_index+21 and probe==0:probe=tick
		if pristine and tick==returning:
			# Only the control run gets virgin sand at the far turn. Replay
			# the identical recorded inputs, including steering corrections.
			check(car.pos.distance_to(control_point)<.001,"Identical trajectories up to the last turn")
			g.ruts=Map.RutField.new()
			g.ruts.capacity=18
		sim.step(DT,action)
		if tick==probe:
			if pristine:
				print("At equal time, returning / pristine: %.3f / %.3f km/h, delta %.3f m"%[pace,car.speed_kmh,car.pos.distance_to(here)])
				check(absf(pace-car.speed_kmh)>.35 and car.pos.distance_to(here)>.1,"The old ruts have a physical effect for the same inputs")
			else:
				here=car.pos
				pace=car.speed_kmh
		if not pristine:
			if driver.cursor<=23 and driver.cursor>=6:
				initial+=car.wheels[1].patch.rut
				over+=1
			if driver.cursor>=driver.repeat_index+6 and driver.cursor<=driver.repeat_index+23:
				previous+=car.wheels[1].patch.rut
				revisit+=1
			if before==Vector3.ZERO and driver.along>45.:before=survey()
			# Record through the next apex (end of straight + half a turn).
			# Leave the equal-time probe above unchanged. The slower virgin
			# run replays all commands and must also clear both hairpins.
			var apex:=Actions.ReturnLoop.HALF*2+ceili(Actions.ReturnLoop.RADIUS*PI*.5)
			if driver.cursor>=driver.repeat_index+apex:break
		elif tick==commands.size()-1:break
	print("Control ",pristine," total ",sim.distance_m,"m, route progress ",driver.along)
	check(sim.collisions==0 and sim.resets==0 and sim.distance_m>130.,"Two hairpins under own power")
	if not pristine:
		after=survey()
		print("Pit cuts / packing / shoulder ",before," -> ",after,". Front wheel first contact %.4f -> %.4f. Path %.2f m. Reloads %d"%[initial/maxi(1,over),previous/maxi(1,revisit),sim.distance_m,g.ruts.reloads])
		check(before.x>.02 and before.z>.001 and after.x>before.x and after.y>before.y,"The same sand is displaced and compacted again")
		check(over>0 and revisit>0 and previous/revisit>initial/over+.007 and g.ruts.reloads>0,"Wheel reenters its own stored furrow after eviction")

func _initialize():
	g.open(false)
	marsh(false)
	marsh(true)
	traverse(false)
	traverse(true)
	print("VALLEY REAL GROUND %d checks, %d failures"%[checks,issues])
	quit(1 if issues else 0)
