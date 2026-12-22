extends SceneTree
# Exercise real driver input through the fixed step for track, valley and stock network physics.
const Race=preload("res://scripts/driving/native_race.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const TestRange=preload("res://tests/valley_range.gd")
const Tuning=preload("res://scripts/domain/native_tuning.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Codec=preload("res://scripts/network/native_net_codec.gd")
const Dashboard=preload("res://scripts/presentation/cockpit_dashboard.gd")
const DT:=1./60.
var count:=0
var failures:=0
var tag:=""

func _initialize():
	call_deferred("run")

func check(ok:bool,what:String):
	count+=1
	if not ok:
		push_error(tag+" "+what)
		failures+=1

func ticks(sim,n:int,controls:Dictionary={}):
	for i in n:sim.step(DT,controls)

func fixture_track(radius_value: float = 10000.0) -> Dictionary:
	var data := {"id":"test","ds":TAU*radius_value/1024.0,"halfWidth":8.0,"apron":1000.0,"gates":10,"px":[],"py":[],"pz":[],"tx":[],"tz":[],"rx":[],"rz":[],"curv":[],"radius":[],"lineOffset":[],"lineCurv":[],"speedLimit":[]}
	for i in range(1024):
		var a := TAU*i/1024.0
		for key in ["px","py","pz","tx","tz","rx","rz","curv","radius","lineOffset","lineCurv","speedLimit"]:
			var value: float = 0.0
			match key:
				"px": value = radius_value*cos(a)
				"pz": value = radius_value*sin(a)
				"tx": value = -sin(a)
				"tz": value = cos(a)
				"rx": value = -cos(a)
				"rz": value = -sin(a)
				"curv", "lineCurv": value = 1.0/radius_value
				"radius": value = radius_value
				"speedLimit": value = 72.0
			data[key].append(value)
	return data

func run():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var course:=TestRange.new()
	for spec in catalog.cars:
		var prepared:Dictionary=spec.duplicate(true)
		prepared.setup=Tuning.factory_setup(spec)
		prepared.powertrain=Tuning.drivetrain(spec,prepared.setup)
		for mode in ["auto","manual","valley","network"]:
			tag=spec.id+"/"+mode
			var sim
			if mode=="valley":
				sim=Drive.new()
				sim.open(course,prepared,Vector3(0,0,-12))
			else:
				sim=Race.create(prepared,fixture_track(),{"mode":"practice","opponents":0,"skip_countdown":true,"transmission":mode})
			var car:NativeVehicle=sim.player
			car.network_stock=mode=="network"
			if not car.network_stock:
				car.begin_service({},Energy.new(car.spec.id,{}))
				car.consuming=true
			ticks(sim,55,{"brake":1.})
			check(not car.reverse and car.speed<.1,"stationary brake")
			sim.step(DT,{"shift_down":true})
			check(car.selected_gear()==0 and Dashboard.gear_text(car)=="N","neutral")
			ticks(sim,45,{"throttle":1.})
			check(car.speed<.1 and car.driveline_torque_nm<.01 and (car.rpm>.7 or car.powertrain.electric),"neutral decoupling")
			ticks(sim,10)
			sim.step(DT,{"shift_down":true})
			check(car.reverse and Dashboard.gear_text(car)=="R","reverse selected at rest")
			ticks(sim,35)
			check(car.speed<.1,"no reverse creep")
			ticks(sim,92,{"throttle":.8})
			check(car.forward_speed<-.8,"reverse responds to throttle "+str(car.forward_speed))
			sim.step(DT,{"shift_up":true})
			sim.step(DT,{"shift_up":true})
			check(car.selector==0,"no direction reversal at speed")
			ticks(sim,150,{"brake":1.})
			check(car.speed<.22,"brake stops reversing "+str(car.speed))
			sim.step(DT,{"shift_up":true})
			check(car.selector==1,"drive")
			sim.step(DT,{"handbrake":true})
			ticks(sim,38,{"throttle":.7})
			check(car.parking and car.handbrake and car.speed<.15,"parking holds")
			sim.step(DT,{"handbrake":true})
			check(not car.parking and not car.handbrake,"second press releases")
			ticks(sim,10)
			sim.step(DT*.5,{"ignition":true})
			sim.step(DT*.5,{})
			check(not car.engine_running,"power cut at high render FPS")
			var fuel:float=car.service.tank.left if car.service else 0.
			ticks(sim,60,{"throttle":1.})
			check(car.speed<.15 and car.rpm==0. and (not car.service or car.service.tank.left==fuel),"no power or fuel use while off")
			sim.step(DT,{"ignition":true,"throttle":1.})
			check(car.crank_left>0. and not car.engine_running,"starter")
			ticks(sim,75,{"throttle":1.})
			check(car.engine_running and car.crank_left==0.,"ready")
			check(car.speed<.15 and car.drive_pedal==0.,"no launch while pedal held across restart")
			ticks(sim,3)
			ticks(sim,120,{"throttle":1.})
			check(car.speed>2.,"drive after restart")
			sim.step(DT,{"neutral":true})
			sim.step(DT,{"shift_down":true})
			check(car.selected_gear()==-1 and car.reverse and car.forward_speed>0.,"rolling reverse preserves forward momentum")
			check(Dashboard.gear_text(car)=="R","rolling reverse instrument")
			if car.service:
				check(car.service.delta("gear1" if car.powertrain.electric else "reversePair")>0.,"rolling reverse wear")
			ticks(sim,185,{"handbrake":true,"brake":1.})
			check(not car.parking,"lever held through stop stays momentary")
			ticks(sim,4)
			check(not car.handbrake,"lever releases")
			if car.service:
				car.service.tank.left=0.
				if car.powertrain.electric:car.electric.energyJ=0.
				sim.step(DT,{})
				sim.step(DT,{"ignition":true})
				ticks(sim,63)
				check(not car.engine_running and car.speed<.2,"empty tank")
		print("DRIVER ",spec.id," failures=",failures)
	print("DRIVER_CONTROLS ",count," checks ",failures," failures")
	quit(1 if failures>0 else 0)
