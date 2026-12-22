extends SceneTree
## Matched stock starts. Every run has fresh soil and the production driver panel.
const RangeRig=preload("res://tests/valley_range.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Soil=preload("res://scripts/roam/ground.gd")
const Screen=preload("res://scripts/presentation/cockpit_telemetry.gd")
var cars:Dictionary={}
var failed:=0
var checks:=0

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		push_error(what)

func start(lane:int,steps:int=0,id:="kerbside",reverse:=false)->Dictionary:
	var world:=RangeRig.new()
	world.lane=lane
	world.from_z=-100.
	var sim:=Drive.new()
	sim.open(world,cars[id],Vector3.ZERO)
	var car=sim.player
	var panel=car.driver_panel
	if steps:check(panel.adjust(panel.SPECIAL,steps),"Rally axle control")
	var slip:=Vector2.ZERO
	if reverse:
		check(car.driver_shift(false) and car.driver_shift(false) and car.reverse,"Select N then R in clay")
	var pedals:={"throttle":1.}
	for i in 360:
		sim.step(1./60.,pedals)
		for w in car.wheels:
			slip[w.index/2]+=absf(w.slip_speed)/720.
	var screen:=Screen.new()
	screen.configure(id,Vector2i(512,181))
	screen.set_readings(car)
	check(is_equal_approx(screen.readings.front,50.+5.*steps),"Live requested split")
	screen.free()
	print(id," ",Soil.NAME[lane]," ",panel.values.frontSplit,"%  m ",car.pos.z," slip ",slip)
	return {"distance":car.pos.z,"slip":slip,"tray":car.clearance}

func _initialize()->void:
	for spec in JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars:
		cars[spec.id]=spec
	var balanced:=start(Soil.BOG)
	var front:=start(Soil.BOG,6)
	var rear:=start(Soil.BOG,-6)
	check(balanced.distance>4. and balanced.distance<18.,"Can pull away on deep peat, still drag limited")
	check(balanced.distance>maxf(front.distance,rear.distance)+2.,"Four patches share the work")
	check(front.slip.x>front.slip.y*2. and rear.slip.y>rear.slip.x*2.,"Driven axle changes with trim")
	var volt:=start(Soil.BOG,0,"volt")
	check(volt.distance<balanced.distance and volt.tray<balanced.tray,"Road AWD retains its own footprint")
	check(start(Soil.MUD).distance>24.,"Through churned clay")
	check(start(Soil.MUD,0,"kerbside",true).distance<-.75,"Back out of mud")
	check(start(Soil.SAND).distance>54.,"Sand flotation")
	check(absf(start(Soil.ROAD).distance-114.93)<1.0,"Preserve paved acceleration")
	print("KERBSIDE TERRAIN ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)
