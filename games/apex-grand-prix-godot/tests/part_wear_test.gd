extends SceneTree
const Wear = preload("res://scripts/engineering/part_wear.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Bench = preload("res://scripts/engineering/native_bench.gd")
const Heat = preload("res://scripts/driving/native_thermal.gd")
var failures := 0
var checks := 0
var catalog: Dictionary
var car: Dictionary

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_test")

func _cycle(ecu: float, duct: float, fan: float, bank := {}) -> Dictionary:
	var config: Dictionary = car.setup.duplicate(true)
	config.values.merge({"ecu":ecu,"coolingDuct":duct,"fanDuty":fan},true)
	var m := Tuning.drivetrain(car,config)
	var s := Wear.new(car.id,config,bank)
	s.bind(m,config.values)
	var h := Heat.create()
	var input := {"rpmFraction":.87,"throttle":1.0,"slip":.01,"speedKmh":130.0,"brake":0.0,"roadLoad":.22}
	var power := []
	for i in 3600:
		Heat.step(h,car,m.effects,input,.1)
		s.step(.1,h,m.effects,input,4)
		if i in [149,599,1199,3599]: power.append(snappedf(h.powerFactor*ecu,.001))
	print("CYCLE ",ecu," ducts ",duct," power at 15/60/120/360s ",power," coolant ",snappedf(h.coolant,.1)," oil loss ",snappedf(s.loss.oil,.001)," turbo ",snappedf(s.loss.turbo,.001))
	return {"service":s,"power":power,"heat":h}

func _test() -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	car=catalog.cars[0]
	var stock := _cycle(1,65,70)
	var attack := _cycle(1.12,25,30)
	var cool := _cycle(1.12,100,100)
	var old := _cycle(1,65,70,{"aurora":{"oil@0":.95,"radiator@0":.85,"gearOil@0":.9}})
	check(attack.power[0]>stock.power[0] and attack.power[-1]<stock.power[-1],"Short advantage must turn into a penalty")
	check(attack.service.loss.oil>cool.service.loss.oil and cool.power[-1]>attack.power[-1],"Airflow buys sustained power")
	check(old.service.loss.bearings>stock.service.loss.bearings and old.service.loss.gear4>stock.service.loss.gear4,"Lubrication matters")
	check(stock.service.loss.gear4>0 and stock.service.loss.gear1==0 and stock.service.loss.sync==0,"Only the engaged pair wears")
	check(stock.service.loss.padF==0 and stock.service.loss.damperFL>0,"Brakes need energy")
	var spec := Tuning.tuned_car(car,car.setup.installed)
	spec.setup=car.setup.duplicate(true)
	spec.powertrain=Tuning.drivetrain(spec,spec.setup)
	var race=Race.create(spec,catalog.tracks[0],{"mode":"practice","skip_countdown":true,"transmission":"manual","opponents":1})
	var v = race.player
	v.begin_service({})
	check(v.service!=null and race.cars[1].service==null,"Local player only")
	for i in 180: race.step(1./60,{"throttle":1.0})
	check(v.service.loss.oil>0 and v.service.loss.gear1>0,"Real drive causes wear")
	check(v.shift_up() and not v.shift_up() and v.gear==1,"Prevent button repeat")
	v.step_gearbox(.09,10,10)
	check(v.gear==1 and v.power_cut<.01,"Torque interruption")
	v.step_gearbox(.2,10,10)
	check(v.gear==2 and v.power_cut>.99,"Drive restored")
	v.driven_wheel_speed=28
	check(not v.shift_down() and v.refused_shift>0,"Reject overrev")
	var amount = v.service.loss.oil
	race.respawn()
	check(v.service.loss.oil==amount,"Track reset does not repair")
	var profile=Profile.new(catalog)
	profile.path="user://wear_test.json"
	profile.data.credits=601
	check(v.service.save_run(profile) and v.service.save_run(profile),"Idempotent run")
	var reload=Profile.new(catalog)
	check(reload.load_from(profile.path),"Load service")
	var s=Wear.new(car.id,car.setup,reload.data.service)
	check(is_equal_approx(s.loss.oil,amount),"Round trip")
	var swap=car.setup.duplicate(true)
	swap.components.transmission=1
	var sport=Wear.new(car.id,swap,reload.data.service)
	check(sport.loss.gear1==0 and sport.loss.oil==s.loss.oil,"Swaps preserve fluids and separate gearsets")
	check(not s.replace_part(reload,swap,"gear1"),"Reject stale part quote")
	reload.data.credits=2
	check(not s.replace_part(reload,car.setup,"oil"),"Reject insufficient funds")
	reload.data.credits=601
	check(s.replace_part(reload,car.setup,"oil") and not s.replace_part(reload,car.setup,"oil"),"Replace once")
	check(profile.load_from(profile.path) and profile.data.credits==556,"Payment survives reload")
	var repaired=Wear.new(car.id,car.setup,profile.data.service)
	check(repaired.loss.oil==0 and repaired.loss.gear1>0,"Independent repairs")
	var before := JSON.stringify(profile.data)
	var damaged := {"aurora":{"oil@0":INF,"rings@0":-1,"gear2@0":2,"tyreFL@3":.2,"not-a-part":.7},"nord":{"oil@0":1},"unknown":{"oil@0":.1},"volt":{"oil@0":1,"gear2@0":1}}
	check(Wear.normalize(damaged)=={"aurora":{"gear2@0":1.0,"tyreFL@3":.2},"nord":{"oil@0":1.0}},"Bounded maintenance import")
	var path=profile.path
	profile.path=path+"/invalid" # An existing file cannot be a directory.
	var unpaid=Wear.new(car.id,car.setup,profile.data.service)
	check(not unpaid.replace_part(profile,car.setup,"gear1") and JSON.stringify(profile.data)==before,"Save failure rolls back repair and payment")
	profile.path=path
	var road_bank={"aurora":{"tyreFL@1":.8,"damperFL@0":.95,"gear3@0":1.0,"padF@0":.95,"sync@0":1.0,"clutch@0":.89}}
	var worn=Race.create(spec,catalog.tracks[0],{"mode":"practice","skip_countdown":true,"opponents":0})
	var player=worn.player
	player.begin_service(road_bank)
	check(player.wheel_tyre_wear[0]==.8 and player.wheel_tyre_wear[1]==0,"Independent wheel history")
	var road_setup=car.setup.duplicate(true)
	road_setup.compound="road"
	check(Wear.new(car.id,road_setup,road_bank).loss.tyreFL==0,"Compound swap selects another set")
	var model=Tuning.drivetrain(spec,spec.setup)
	var service=player.service
	service.bind(model,spec.setup.values)
	service._refresh(model.effects,3,1,25)
	var third=service.power
	service._refresh(model.effects,4,1,25)
	check(third<service.power and service.power<1 and service.slip>0,"Only third loses gear efficiency, clutch slips in both")
	check(service.shift_seconds>stock.service.shift_seconds and service.front_brake<service.rear_brake and service.front_support<service.rear_support,"Sync, pad and damper wear affect their own systems")
	for i in 180: worn.step(.0166666667,{"throttle":1.0,"steer":.3})
	check(player.wheel_tyre_wear[0]>.8 and service.loss.tyreFL==player.wheel_tyre_wear[0],"Measured abrasion updates the installed tyre")
	check(service.loss.damperRL!=service.loss.damperRR,"Left and right damper loads depend on the corner")
	for program in Bench.MODES:
		var b=Bench.new(car,{},{"mode":program.id,"service":profile.data.service})
		b.step(10)
		check(b.service!=null and is_finite(b.thermal.powerFactor),program.id+" auto")
		if program.id not in Bench.MANUAL_PROGRAMS: continue
		b=Bench.new(car,{},{"manual":true,"mode":program.id,"service":profile.data.service})
		b.set_pedals(1,0)
		b.step(3)
		check(b.set_live_values({"ecu":1.12}),"Live boost")
		if program.id=="brakes":
			b.set_pedals(1,1)
			b.step(4)
			check(b.service.loss.padF>b.service.loss.padR and b.service.loss.discR>0,"Brake axle loading")
		if program.id=="gearing":
			check(b.shift(1),"Manual shift")
			b.step(.35)
			check(b.rig.gear==2 and b.service.loss.sync>0,"Shift wear")
	check(before==JSON.stringify(profile.data),"No cost for dyno")
	for other in catalog.cars.slice(1):
		var b=Bench.new(other,{},{"mode":"pull","service":profile.data.service})
		check(b.service!=null and not b.set_live_values({"ecu":1.12}),"Service and ECU limit "+other.id)
		check(b.set_live_values({"ecu":Tuning.max_ecu(other.id)}),"Rated power "+other.id)
	print("Wear checks ",checks," failures ",failures)
	quit(1 if failures else 0)
