extends SceneTree

const Energy = preload("res://scripts/engineering/race_energy.gd")
const Wear = preload("res://scripts/engineering/part_wear.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Career = preload("res://scripts/domain/native_career.gd")
const Rewards = preload("res://scripts/domain/native_rewards.gd")
const Bench = preload("res://scripts/engineering/native_bench.gd")
const Dashboard = preload("res://scripts/presentation/cockpit_dashboard.gd")
var checks := 0
var failed := 0
var catalog: Dictionary
var track: Dictionary

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func _initialize() -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	track=catalog.tracks[0]
	var ids:Array=catalog.cars.map(func(c):return c.id)
	ids.append("traccia") # Owner-only online model lives outside the public catalog.
	check(ids.size()==Energy.FLEET.size() and Energy.FLEET.keys().all(func(id):return id in ids),"Fleet coverage")
	for car in catalog.cars: fleet(car)
	money()
	reward()
	print("SERVICE_AND_ENERGY ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)

func fleet(c: Dictionary) -> void:
	var id: String=c.id
	var p=Profile.new(catalog)
	p.path="user://fleet-costs-"+id+".json"
	p.data.ownedCars=[id]
	var m: Dictionary=c.powertrain
	var run=Race.create(c,track,{"opponents":1,"laps":2})
	var v=run.player
	var trip=Energy.new(id,p.data)
	trip.plan(track,2,1.0)
	v.enable_driver_panel()
	v.begin_service({},trip)
	var parts=v.service
	check(parts and run.cars[1].service==null and parts.items.has("turbo")==m.turbo,"Installed hardware "+id)
	check(parts.items.has("gear%d"%int(m.gears)) and not parts.items.has("gear%d"%(int(m.gears)+1)),id+" gear count")
	check(parts.items.has("oil")!=m.electric and parts.items.has("cells")==m.electric and parts.items.has("clutch")!=m.electric,id+" energy type")
	check(trip.left==trip.capacity and trip.recommended>0,id+" first fill")
	for i in 30: run.step(1./60.,{})
	check(trip.used==0 and parts.loss==parts.initial,id+" countdown free")
	if m.electric: check(is_equal_approx(v.electric.energyJ,trip.left*3600000.0),"Grid consumes no battery reserve")
	run.begin_racing()
	for i in 260: run.step(1./60.,{"throttle":1.0})
	check(trip.used>0 and trip.distance>.02 and v.speed>5,id+" work costs energy")
	check(parts.loss.gear1>0 and parts.loss["inverter" if m.electric else "rings"]>0,id+" real drivetrain")
	var before: float=trip.left
	run.pause()
	for i in 15: run.step(1./60.,{"throttle":1.0})
	check(before==trip.left,id+" pause")
	run.resume()
	var dash=Dashboard.new()
	dash.configure(c)
	dash.set_readings(v)
	if m.electric:
		check(is_equal_approx(v.electric.soc,trip.fraction()) and dash.fuel_fraction<0 and dash.readings.battery==roundi(100*trip.fraction()),"Volt net SOC")
	else:
		check(dash.litres==trip.left and dash.fuel_fraction==trip.fraction(),id+" cockpit fuel")
	dash.free()
	run.respawn()
	check(trip.left==before,id+" no reset refill")
	var cash: int=p.data.credits
	check(parts.save_run(p) and parts.save_run(p) and p.data.credits==cash,id+" save once")
	var loaded=Profile.new(catalog)
	check(loaded.load_from(p.path) and is_equal_approx(loaded.data.tanks[id].left,before),id+" persisted")
	var worn=Wear.new(id,c.setup,loaded.data.service)
	check(is_equal_approx(worn.loss.gear1,parts.loss.gear1),id+" persistent gears")
	var cost: int=worn.price("gear1")
	check(worn.replace_part(loaded,c.setup,"gear1") and not worn.replace_part(loaded,c.setup,"gear1") and loaded.data.credits==cash-cost,id+" one replacement")
	var bank=loaded.data.service
	var original=bank.duplicate(true)
	var rig=Bench.new(c,{},{"mode":"pull","service":bank})
	for i in 9: rig.step(.3)
	check(rig.service and bank==original and rig.service.tank==null,id+" free dyno")
	var tyre=worn.loss.damperFR
	worn.contact(.93,.8,.3)
	check(worn.loss.damperFR>tyre and worn.loss.damperFL==worn.initial.damperFL and worn.loss.radiator>worn.initial.radiator,id+" directed impact")
	var low=Energy.new(id,{"tanks":{id:{"left":0.0}}})
	run.restart()
	v=run.player
	v.begin_service(bank,low)
	run.begin_racing()
	v.select_range(0)
	v.select_range(-1)
	for i in 40: run.step(1./60.,{"throttle":1.0})
	check(absf(v.forward_speed)<.4 and low.left==0 and low.flow==0,id+" no propulsion or consumption at zero")
	run.restart()
	run.player.network_stock=true
	run.player.begin_service(bank,trip)
	check(not run.player.service,id+" network isolation")

func money() -> void:
	var p=Profile.new(catalog)
	p.path="user://station_test.json"
	p.data.credits=12
	p.data.tanks={"aurora":{"left":0.0}}
	var first=Energy.new("aurora",p.data)
	first.plan(track,3,1.0)
	check(not first.purchase(p,1000) and not first.purchase(p,NAN) and not first.purchase(p,-1),"Reject invalid volume")
	check(not first.purchase(p,10) and not first.purchase(p,first.capacity,true) and p.data.credits==12,"Only the recommended amount is subsidised")
	check(first.purchase(p,first.recommended,true) and p.data.credits==0,"No soft lock")
	check(not first.purchase(p,first.recommended,true),"Stale quote rejected")
	p.data.credits=900
	var start=Energy.new("aurora",p.data)
	for i in range(1,11):
		var now=Energy.new("aurora",p.data)
		check(now.purchase(p,start.left+i*.1),"Top up")
	check(p.data.credits==893,"Split purchases carry fractional balances")
	var card=Energy.new("aurora",p.data)
	p.path="user://station_test.json/invalid"
	var snapshot=p.data.duplicate(true)
	check(not card.purchase(p,card.capacity) and p.data==snapshot,"Failed purchase rolls back")
	p.path="user://station_test.json"
	p.data.service={"aurora":{"oil@0":.89,"gear2@0":.98,"tyreFL@1":.1}}
	var worn=Wear.new("aurora",catalog.cars[0].setup,p.data.service)
	var keys=worn.due()
	check(keys==["gear2","oil"],"Work order sorted by remaining life")
	check(not worn.replace_all(p,catalog.cars[0].setup,["oil","oil"]),"Duplicate work rejected")
	p.data.credits=129
	check(not worn.replace_all(p,catalog.cars[0].setup,keys) and p.data.service.aurora.size()==3,"No partial service")
	p.data.credits=400
	check(worn.replace_all(p,catalog.cars[0].setup,keys) and p.data.credits==245 and p.data.service.aurora=={"tyreFL@1":.1},"Only authorised items")
	var raw=Energy.normalize({"aurora":{"left":INF,"history":NAN,"awards":{"other":7}},"volt":{"left":-80},"alien":{}})
	check(raw.size()==2 and raw.volt.left==0 and raw.aurora.left==45 and raw.aurora.awards.is_empty(),"Import sanitisation")

func reward() -> void:
	var p=Profile.new(catalog)
	p.path="user://rebates_test.json"
	var career=Career.new(catalog,p.data)
	var rewards=Rewards.new(p,career)
	for index in 11:
		var s=Wear.new("aurora",catalog.cars[0].setup,{})
		var t=Energy.new("aurora",p.data)
		s.tank=t
		t.plan(track,2,1.0)
		t.distance=t.kms
		t.used=1.5 if index!=10 else 4.0
		t.left-=t.used
		check(s.save_run(p),"Save measured energy")
		var result={"session_id":"eff-"+str(index),"mode":"circuit","carId":"aurora","trackId":track.id,"difficulty":"normal","position":4 if index==8 else 1,"laps":2,"participants":4,"opponents":3,"resets":0,"collisions":1 if index==9 else 0,"offTrackSeconds":0.0}
		var receipt=rewards.complete(result,"",s)
		check(receipt.ok and receipt.after.credits-receipt.before.credits==receipt.reward.credits,"Credit statement")
		var rate:=35 if index<3 else 50 if index<7 else 65
		check(t.rebate_percent()==rate and t.bonus==(roundi(t.used*t.rate*rate*.01) if index<8 else 0),"Clean efficient top-half bonus "+str(index))
		var cash=p.data.credits
		check(not rewards.complete(result,"",s).ok and p.data.credits==cash,"Receipt replay")
	check(p.data.tanks.aurora.awards[track.id]==8,"Route-specific progression")
