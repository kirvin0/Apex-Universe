extends SceneTree
## Matched A/B runs through NativeVehicle, including temperature and wheel slip.
const Race = preload("res://scripts/driving/native_race.gd")
const DriverPanel = preload("res://scripts/driving/driver_panel.gd")
var checks:=0
var failures:=0
var track: Dictionary

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void: call_deferred("_test")

func _car(spec: Dictionary, speed:=0.0, hardware:=true):
	var race=Race.create(spec,track,{"mode":"practice","opponents":0,"seed":5,"skip_countdown":true})
	var v=race.player
	if hardware:v.enable_driver_panel()
	v.begin_service({})
	v.vx=v.forward.x*speed
	v.vz=v.forward.z*speed
	v.manual=true
	v.gear_sel=mini(3,v.powertrain.gears) if speed>15 else 1
	v.gear=v.gear_sel
	return v

func _drive(v, controls: Dictionary, steps: int) -> void:
	for i in steps: v.step(1.0/60,controls)
	check(v.is_finite_state(),v.spec.id+" finite vehicle")

# Let the chassis initialise its road-relative rolling speeds, then set
# the rubber speed itself. The axle summaries are now outputs only.
func _seed_slip(v,ratio:float,indices:Array) -> void:
	v.step(1./60.,{})
	for index in indices:
		var wheel=v.dynamics.wheels[index]
		wheel.rolling_speed=v.forward_speed*(1.+ratio)
		wheel.kappa=ratio

func _common(spec: Dictionary) -> void:
	var a=_car(spec)
	var b=_car(spec,0,false)
	var p=a.driver_panel
	var before: Dictionary = a.setup.duplicate(true)
	var gas:={"throttle":1.0}
	_drive(a,gas,24)
	_drive(b,gas,24)
	check(a.snapshot()==b.snapshot(),spec.id+" default handling unchanged")
	var c=_car(spec)
	c.driver_panel.adjust(DriverPanel.MAP)
	_drive(c,gas,24)
	check(c.delivered_wheel_kw<a.delivered_wheel_kw and c.thermal_input.throttle<1,spec.id+" economy reduces demand and work")
	var limited=_car(spec)
	limited.manual=false
	limited.driver_panel.adjust(DriverPanel.PIT)
	_drive(limited,gas,285)
	print(spec.id," PIT ",snappedf(limited.speed_kmh,.01))
	check(limited.speed_kmh>55 and limited.speed_kmh<61,spec.id+" pit regulator settles by cutting torque")
	limited.driver_panel.adjust(DriverPanel.PIT)
	_drive(limited,gas,55)
	check(limited.speed_kmh>62,spec.id+" drive resumes")
	var spin=_car(spec,9)
	var slip=_car(spec,9)
	for v in [slip,spin]:_seed_slip(v,.25,[0,1,2,3])
	for i in 12: spin.driver_panel.adjust(DriverPanel.TC,-1)
	_drive(spin,gas,1)
	_drive(slip,gas,1)
	check(spin.kap_f+spin.kap_r>slip.kap_f+slip.kap_r,spec.id+" unassisted wheelspin")
	var stop=_car(spec,28)
	var manual=_car(spec,28)
	manual.driver_panel.adjust(DriverPanel.ABS)
	manual.driver_panel.adjust(DriverPanel.ABS)
	for v in [stop,manual]:_seed_slip(v,-.35,[0,1])
	for v in [stop,manual]:
		v.brake_pressure=1
		_drive(v,{"brake":1.0},1)
	check(stop.brake_modulation>manual.brake_modulation and manual.kap_f<stop.kap_f,spec.id+" front ABS releases pressure")
	for i in 35:p.adjust(DriverPanel.BIAS,-1)
	_drive(a,{"brake":.5},2)
	check(is_equal_approx(a.tyre_context.brakeBias,p.ranges[DriverPanel.BIAS][1]*.01),spec.id+" bias to rear stop")
	for i in 35:p.adjust(DriverPanel.BIAS,1)
	_drive(a,{"brake":.5},2)
	check(a.tyre_context.brakeBias>=.7,spec.id+" bias to front stop")
	if a.service:check(a.service.values.brakeBias==p.values.brakeBias,"Pad wear uses live bias")
	p.adjust(DriverPanel.MAP)
	p.adjust(DriverPanel.ABS)
	p.adjust(DriverPanel.PIT)
	p.adjust(DriverPanel.SPECIAL,-1)
	p.adjust(DriverPanel.RESET)
	check(a.setup==before and p.values==p.base and not p.limited and p.map_mode==0 and p.abs_mode==0,spec.id+" clean reset, workshop setup untouched")
	var locked:=DriverPanel.new(spec,a.setup,true)
	check(not locked.adjust(DriverPanel.PIT) and not locked.adjust(DriverPanel.BIAS,-1) and locked.values==locked.base,spec.id+" locked room")

func _unique(spec: Dictionary) -> void:
	var a=_car(spec,28)
	var b=_car(spec,28)
	for i in 20:
		a.driver_panel.adjust(DriverPanel.SPECIAL,-1)
		b.driver_panel.adjust(DriverPanel.SPECIAL,1)
	var n:=6
	var controls:={}
	match spec.id:
		"aurora":
			a.thermal.coolant=105; b.thermal.coolant=105
			for v in [a,b]:
				v.gear=5
				v.gear_sel=5
			controls={"throttle":.5}
			n=60
		"veloce":
			a.shift_up(); b.shift_up()
			controls={"throttle":1.0}
			n=5
		"nord":
			# Unload the left front and give the differential a speed split.
			for v in [a,b]:
				_seed_slip(v,.3,[0])
				v.dynamics.lean=.03
				v.throttle=1.
			controls={"throttle":1.0}
			n=1
		"kerbside":
			controls={"throttle":1.0}
			n=1
		"cinder": controls={"throttle":.5}
		"volt":
			for v in [a,b]:
				v.electric.soc=.6
				v.electric.energyJ=.6*v.electric.capacityJ
		"stratos":
			a.omega=.5; b.omega=.5
			n=1
		"apex-gt": controls={"brake":1.0}
	_drive(a,controls,n)
	_drive(b,controls,n)
	match spec.id:
		"aurora":check(a.thermal.coolant>b.thermal.coolant and a.tyre_context.drive>b.tyre_context.drive,"Fan adds cooling at an accessory cost")
		"veloce":check(a.shift_flash>b.shift_flash and a.power_cut<b.power_cut,"Fast clutch restores torque earlier")
		"nord":
			check(a.dynamics.wheels[0].normal<a.dynamics.wheels[1].normal and b.front_force.x>a.front_force.x,"FWD differential delivers more force with unequal loads")
		"tempest":check(a.forward_speed>b.forward_speed,"Engine braking on coast")
		"pinnacle":check(b.wing_angle<a.wing_angle and b.tyre_context.aero<a.tyre_context.aero,"Active wing flattens at speed")
		"kerbside":check(b.kap_f>a.kap_f and b.kap_r<a.kap_r,"AWD torque shifts between axles")
		"cinder":check(a.drive_pedal<b.drive_pedal and a.forward_speed<b.forward_speed,"Progressive pedal map")
		"volt":check(b.electric.energyJ>a.electric.energyJ and b.forward_speed<a.forward_speed,"Lift regen returns kinetic energy to battery")
		"stratos":check(absf(a.omega)>absf(b.omega),"Coast lock reduces yaw")
		"apex-gt":check(b.tyre_context.brakeBias>a.tyre_context.brakeBias,"Pedal pressure drives brake migration")
		_:check(false,"Add a physical check for "+spec.id)

func _test() -> void:
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	track=catalog.tracks.filter(func(t):return t.id=="drag-strip")[0]
	for spec in catalog.cars:
		_common(spec)
		_unique(spec)
	print("DRIVER_PANEL ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
