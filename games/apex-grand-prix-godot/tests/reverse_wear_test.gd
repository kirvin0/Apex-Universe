extends SceneTree

const Race = preload("res://scripts/driving/native_race.gd")
const Wear = preload("res://scripts/engineering/part_wear.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Dashboard = preload("res://scripts/presentation/cockpit_dashboard.gd")
const DT := 1.0/60
var checks := 0
var failures := 0
var catalog: Dictionary
var car: NativeVehicle
var pair: String
var origin: Vector3
var heading: float

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(car.spec.id + " " + label)

# Set an initial road/shaft speed only. All subsequent changes go through the tyre solver.
func roll(kmh: float, bank := {}, sideways := 0.) -> void:
	car.place_at(origin.x,origin.z,heading)
	car.thermal=NativeThermal.create()
	car.begin_service(bank)
	var velocity := (car.forward*kmh+car.right*sideways)/3.6
	car.vx=velocity.x
	car.vz=velocity.z
	car.consuming=true
	car.select_range(0)

func shift(kmh: float, gas := 0., bank := {}, sideways := 0.) -> float:
	roll(kmh,bank,sideways)
	check(car.driver_shift(false),"select R from N at %d" % kmh)
	car.step(DT,{"throttle":gas})
	check(Dashboard.gear_text(car)=="R","instrument")
	check(absf(car.forward_speed-kmh/3.6)<.7,"no speed snap")
	return car.service.delta(pair)

func persistence() -> void:
	var id: String=car.spec.id
	var profile=Profile.new(catalog)
	profile.path="user://reverse-service-"+id+".json"
	profile.data.ownedCars=[id]
	profile.data.credits=5000
	var amount:=shift(100)
	check(car.service.save_run(profile) and car.service.save_run(profile),"save once")
	var loaded=Profile.new(catalog)
	check(loaded.load_from(profile.path),"read profile")
	var state:=Wear.new(id,car.setup,loaded.data.get("service",{}))
	check(is_equal_approx(state.loss[pair],amount),"persist the relevant gear")
	var cost:=state.price(pair)
	var others: float=state.loss.diff
	check(state.replace_part(loaded,car.setup,pair) and not state.replace_part(loaded,car.setup,pair),"repair once")
	var repaired:=Wear.new(id,car.setup,loaded.data.service)
	check(loaded.data.credits==5000-cost and repaired.loss[pair]==0. and repaired.loss.diff==others,"isolated repair")

func fleet(spec: Dictionary) -> void:
	var run=Race.create(spec,catalog.tracks[0],{"mode":"practice","opponents":0,"skip_countdown":true})
	car=run.player
	origin=car.pos
	heading=car.yaw
	var ev: bool=car.powertrain.electric
	pair="gear1" if ev else "reversePair"
	roll(0)
	if not car.service.items.has(pair):
		check(false,"missing reverse hardware")
		return
	check(car.service.items.has("reversePair")!=ev,"EV shares its single reducer")
	check(shift(0)==0. and shift(-30)==0. and shift(0,0.,{},60)==0.,"no opposing engagement at rest, rolling back or sideways")
	var previous:=0.
	var series:=[]
	for speed in [5,20,60,100,160,220,260]:
		var loss:=shift(speed)
		series.append("%.4f"%(loss*100.))
		check(loss>previous and loss<1.,"increasing shock at %d km/h"%speed)
		previous=loss
		check(car.service.loss.diff>0. and car.service.loss.gearOil>0.,"driveline load")
		if ev:check(car.service.loss.inverter>0. and not car.service.loss.has("sync"),"electric reversal")
		else:check(car.service.loss.gear1==0. and car.service.loss.sync>0. and car.service.loss.clutch>0.,"separate reverse train")
		for i in 12:
			car.driver_shift(false)
			car.step(DT,{})
		check(is_equal_approx(car.service.delta(pair),loss),"no duplicate shock when held")
	var base:=shift(80)
	roll(80)
	car.thermal.gearbox=138.
	car.driver_shift(false)
	car.step(DT,{})
	check(car.service.delta(pair)>base,"hot gearbox")
	roll(80)
	car.driver_shift(false)
	car.select_range(0)
	car.step(DT,{})
	check(car.service.delta(pair)==0.,"cancelled before physics")
	roll(80)
	car.driver_shift(false)
	car.place_at(car.pos.x,car.pos.z,car.yaw)
	car.step(DT,{})
	check(car.service.delta(pair)==0. and not car.reverse,"respawn clears request")
	var worn: Dictionary={car.spec.id:{Wear.serial(pair,0):.96}}
	roll(0,worn)
	car.driver_shift(false)
	car.step(DT,{})
	check(car.service.power<.9,"drive loss in R")
	car.select_range(0)
	car.step(DT,{})
	car.driver_shift(true)
	for i in 5:car.step(DT,{})
	check((car.service.power<.9)==ev,"only EV shares forward and reverse teeth")
	var dirty: Dictionary={car.spec.id:{"gearOil@0":.85}}
	check(shift(80,0.,dirty)>base,"worn oil")
	check(shift(80,1.)>base,"load at engagement")
	check(car.driveline_torque_nm>0. and not car.over_rev,"counter-torque available")
	var before:=car.forward_speed
	for i in 36:car.step(DT,{"throttle":1.})
	var loaded_speed:=car.forward_speed
	shift(80)
	for i in 36:car.step(DT,{})
	check(loaded_speed<car.forward_speed-.35 and loaded_speed>0. and loaded_speed<before,"pedal opposes motion %.2f vs %.2f m/s"%[loaded_speed,car.forward_speed])
	shift(20,1.)
	for i in 190:car.step(DT,{"throttle":1.})
	check(car.forward_speed<-.5 and car.forward_speed>=-10.,"passes through zero to controlled reverse")
	roll(85)
	car.consuming=false
	car.driver_shift(false)
	car.step(DT,{})
	car.consuming=true
	car.step(DT,{})
	check(car.service.delta(pair)==0.,"no deferred damage for inactive simulation")
	persistence()
	print(spec.id," | 5/20/60/100/160/220/260 km/h | wear % ",series)

func _initialize():
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec in catalog.cars: fleet(spec)
	print("REVERSE_WEAR ",checks," checks ",failures," failures")
	quit(1 if failures>0 else 0)
