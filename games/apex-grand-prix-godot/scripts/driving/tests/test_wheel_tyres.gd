extends SceneTree

const Race = preload("res://scripts/driving/native_race.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const DT := 1.0/60.0
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"mode":"practice","skip_countdown":true,"opponents":0})
	var car: NativeVehicle=race.player
	var tune: Dictionary=car.setup.duplicate(true)
	tune.values.pressureF=26.0
	tune.values.pressureR=30.0
	race.apply_setup(tune,car.powertrain)
	check(car.wheel_tyre_pressure==[26.0,26.0,30.0,30.0],"Garage pressures apply to the corresponding wheel pairs on the grid")
	for tick in range(960):
		var steer_input := 0.62 if tick>=300 else 0.0
		race.step(DT,{"throttle":0.86,"steer":steer_input,"handbrake":tick>360 and tick%150<45})
	check(car.wheel_tyre_wear.max()>0.0 and car.speed>0.0,"Driving through the race entry point works the tyres")
	check(absf(car.wheel_tyre_wear[0]-car.wheel_tyre_wear[1])>0.000001,"Cornering produces unequal wear across the front axle")
	check(is_equal_approx(car.tyre_temp[1],(car.wheel_tyre_temp[2]+car.wheel_tyre_temp[3])*0.5),"Legacy axle temperature reports both rear contact patches")
	var saved: Dictionary=car.snapshot()
	race.respawn()
	check(car.wheel_tyre_wear==saved.wheel_tyre_wear,"A track recovery preserves tyre wear")
	race.place_on_grid()
	check(car.wheel_tyre_temp==[65.0,65.0,65.0,65.0] and car.wheel_tyre_wear.max()==0.0,"Regridding fits a fresh set")
	check(saved.wheel_tyre_wear.max()>0.0,"Snapshots own their wheel state")

	# Controlled contact-patch bench: hold the RWD hubs fixed and spin the rear
	# tyres against the road. Front wheels stay parked under the same ambient.
	var compound: Dictionary=Vehicle.COMPOUNDS.sport
	car.place_at(car.pos.x,car.pos.z,car.yaw)
	car.front_force=Vector2.ZERO
	car.rear_force=Vector2(7.0,0.0)
	car.kap_r=1.6
	for tick in range(4800):
		car._update_axle_tyres(0,DT,0.0,0.0,0.0,compound)
		car._update_axle_tyres(1,DT,0.0,0.0,0.0,compound)
	check(car.wheel_tyre_temp[2]>65.0 and car.wheel_tyre_temp[0]<65.0,"At zero road speed a slipping driven tyre heats and an unworked tyre cools")
	check(car.wheel_tyre_temp[2]>car.wheel_tyre_core[2] and car.wheel_tyre_core[2]>65.0,"Carcass heating lags surface heating")
	check(car.wheel_tyre_wear[2]>0.0 and car.wheel_tyre_wear[0]==0.0,"Wear follows sliding work even at zero hub speed")
	var expected := (30.0+14.696)*(car.wheel_tyre_core[2]+273.15)/338.15-14.696
	check(absf(car.wheel_tyre_pressure[2]-expected)<0.000001 and expected>30.0,"Gauge pressure follows the absolute core temperature")

	# Sustained right-hand slide under a repeatable lateral load.
	car.reset_tyres()
	car.last_lat_accel=0.9
	car.vx=car.right.x*6.0
	car.vz=car.right.z*6.0
	car.rear_force=Vector2(4.0,5.0)
	car.kap_r=0.6
	var fresh_grip := car._update_axle_tyres(1,DT,27.0,26.0,0.0,compound)
	var hot_grip := fresh_grip
	for tick in range(1800):
		hot_grip=car._update_axle_tyres(1,DT,27.0,26.0,0.0,compound)
	var hot_surface := car.wheel_tyre_temp[2]
	check(hot_surface>float(compound.optimum)+float(compound.window) and hot_grip<fresh_grip*0.9,"Sustained sliding overheats the tread and reduces force capacity")
	check(hot_surface>car.wheel_tyre_temp[3] and car.wheel_tyre_wear[2]>car.wheel_tyre_wear[3],"Outer tyre runs hotter and wears faster")
	var worn := car.wheel_tyre_wear[2]
	car.place_at(car.pos.x,car.pos.z,car.yaw)
	for tick in range(480): car.step(DT,{})
	check(car.wheel_tyre_temp[2]<hot_surface and is_equal_approx(car.wheel_tyre_wear[2],worn),"Parking cools the surface without restoring tread")

	# Compare the same contact work at identical load, tuning and initial temperature.
	car.reset_tyres()
	var soft_grip := car._update_wheel_tyre(0,DT,20.0,28.0,1.0,1800.0,0.0,Vehicle.COMPOUNDS.soft)
	var hard_grip := car._update_wheel_tyre(1,DT,20.0,28.0,1.0,1800.0,0.0,Vehicle.COMPOUNDS.hard)
	check(soft_grip>hard_grip and car.wheel_tyre_wear[0]>car.wheel_tyre_wear[1],"Soft compound trades accelerated wear for higher grip")
	car.reset_tyres()
	var tuned_grip := car._update_wheel_tyre(0,DT,20.0,28.0,1.0,1800.0,0.0,compound)
	var low_grip := car._update_wheel_tyre(1,DT,20.0,20.0,1.0,1800.0,0.0,compound)
	var loaded_grip := car._update_wheel_tyre(2,DT,20.0,28.0,1.7,1800.0,0.0,compound)
	check(tuned_grip>low_grip and tuned_grip>loaded_grip,"Pressure away from optimum and increased normal load both reduce the friction coefficient")
	car.wheel_tyre_wear[0]=0.8
	var aged_grip := car._update_wheel_tyre(0,DT,20.0,28.0,1.0,1800.0,0.0,compound)
	check(aged_grip<tuned_grip*0.8,"Worn tread loses grip independently of temperature fade")
	race.place_on_grid()
	car.network_stock=true
	for tick in range(360): car.step(DT,{"throttle":1.0,"steer":0.1})
	check(car.speed>2.0 and car.wheel_tyre_temp==[65.0,65.0,65.0,65.0] and car.wheel_tyre_wear.max()==0.0,"Legacy network stock retains frozen tyre condition while driving")
	print("WHEEL TYRE CHECKS: %d, failures: %d, loaded outer surface %.1f C, grip %.3f -> %.3f"%[checks,failures,hot_surface,fresh_grip,hot_grip])
	quit(1 if failures>0 else 0)
