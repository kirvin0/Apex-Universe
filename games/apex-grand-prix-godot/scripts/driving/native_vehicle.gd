class_name NativeVehicle
extends RefCounted

const Dynamics = preload("res://scripts/driving/physics/dynamics.gd")
const Sweeps = preload("res://scripts/driving/physics/sweep.gd")
const Patches = preload("res://scripts/driving/physics/patches.gd")
var dynamics:=Dynamics.new()

const Thermal = preload("res://scripts/driving/native_thermal.gd")
const DriverPanel = preload("res://scripts/driving/driver_panel.gd")
var driver_panel: DriverPanel
const G := 9.81
const CG_H := 0.45
const GRID_TYRE_C := 65.0
const ATMOSPHERE_PSI := 14.696
const COMPOUNDS := {
	"road":{"grip":0.98,"optimum":55.0,"window":45.0,"wear":0.000006},
	"sport":{"grip":1.0,"optimum":65.0,"window":35.0,"wear":0.000014},
	"soft":{"grip":1.065,"optimum":80.0,"window":25.0,"wear":0.000045},
	"hard":{"grip":1.025,"optimum":85.0,"window":35.0,"wear":0.000009}}
var spec: Dictionary
var phys: Dictionary
var setup: Dictionary
var powertrain: Dictionary
var track
var num := 0
var is_player := false
var nid := 1
var remote := false
var ghost := false
# Remote simulation can also be a server-controlled AI. Only actual drivers
# carry the garage finish and the complete exterior package.
var online_driver := false
var paint_index := 0
var style_index := 0
var driver
var remote_input: Dictionary = {"brake":1.0}
var remote_age := 0.0
var remote_parked := false
var remote_pulses := 0
var driver_name := ""
var pos := Vector3.ZERO
var yaw := 0.0
var vx := 0.0
var vz := 0.0
var omega := 0.0
var forward := Vector3(0,0,1)
var right := Vector3(-1,0,0)
var steer := 0.0
var rear_steer := 0.0
var has_rack := false
var steer_input := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := false
# Keep forward ratio indices positive. Direction and clutch are independent:
# an idling engine, an open clutch and a stationary car are different states.
const LOW_SPEED_LIMIT := 3. / 3.6 # m/s, parking latch and R to D interlock
var selector := 1
var reverse := false
var _reverse_pending := false
var engine_running := true
var crank_left := 0.0
var parking := false
var lever_tap := false
var _lever_held := false
var _released_park := false
var _launch_guard := false
var control_notice := ""
var notice_seconds := 0.0
var pitch := 0.0
var roll := 0.0
var g_pitch := 0.0
var g_roll := 0.0
var body_drop := 0.0
var rpm := 0.0
var driven_wheel_speed := 0.0
var gear := 1
var gear_sel := 1
var manual := false
var shift_flash := 0.0
const Wear = preload("res://scripts/engineering/part_wear.gd")
var service: Wear
# A driver's personal battery meter does not participate in network physics.
var online_charge: Wear.Energy
var consuming := true
var gear_time := 0.0
var shift_from_rpm := 0.0
var refused_shift := 0.0
var power_cut := 1.0
var rev_frac := 0.0
var over_rev := false
var lugging := false
var slip := 0.0
var drift_state := 0.0
var drifting := 0.0
var disc_glow := 0.0
var impact := 0.0
var wall_impact := 0.0
var wall_contact := Vector3.ZERO
var off_track := 0.0
var delivered_wheel_kw := 0.0
var driveline_torque_nm := 0.0
var brake_modulation := 0.0
var last_lat_accel := 0.0
var engine_load := 0.0
var lf := 0.0
var lr := 0.0
var a_long := 0.0
var load_transfer_accel := 0.0
var drive_pedal := 0.0
var brake_pressure := 0.0
var slip_rear := 0.0
var kap_f := 0.0
var kap_r := 0.0
var af_rel := 0.0
var ar_rel := 0.0
var state := {"v_long":0.0,"v_lat":0.0,"omega":0.0}
var surface := {"index":0,"s":0.0,"lateral":0.0,"y":0.0}
var thermal := {}
var thermal_input := {"rpmFraction":0.0,"throttle":0.0,"speedKmh":0.0,"brake":0.0,"slip":0.0,"roadLoad":0.0,"ambient":25.0}
var electric := {}
var tyre_temp := [65.0,65.0]
var tyre_wear := [0.0,0.0]
# Surface and carcass temperatures in Celsius, pressure in gauge psi, wear as
# a fraction of tread consumed. Indices run front-left, front-right, rear-left, rear-right.
var wheel_tyre_temp: Array[float] = [65.0,65.0,65.0,65.0]
var wheel_tyre_core: Array[float] = [65.0,65.0,65.0,65.0]
var wheel_tyre_pressure: Array[float] = [28.0,28.0,28.0,28.0]
var wheel_tyre_wear: Array[float] = [0.0,0.0,0.0,0.0]
var wheel_load_ratio: Array[float] = [1.0,1.0,1.0,1.0]
var wheel_grips: Array[float] = [1.,1.,1.,1.]
var axle_grips: Array[float] = [1.0,1.0]
var contact := [1.0,1.0]
var wing_angle := 10.0
var road_velocity := 0.0
var last_road_y := 0.0
var network_stock := false
var front_force := Vector2.ZERO
var rear_force := Vector2.ZERO
var tyre_context := {}

# Race bookkeeping stays beside the physical state just as it does in vehicle.js.
var lap := 0
var laps_done := 0
var started := false
var gate_count := 0
var lap_start := 0.0
var lap_times: Array[float] = []
var best_lap := 0.0
var valid_best := 0.0
var lap_invalid := false
var finished := false
var finish_time := 0
var progress := 0.0
var position := 1
var last_s := 0.0
var drag_last_s := 0.0
var drag_distance_m := 0.0
var drag_raw_time_ms := 0
var drag_time_ms := 0
var drag_penalty_ms := 0
var drag_trap_speed_kmh := 0.0
var drag_launched := false
var false_start := false
var drag_reaction := 0.4
var drag_shift_point := 0.84

var speed: float:
	get: return sqrt(vx*vx+vz*vz)
var speed_kmh: float:
	get: return speed*3.6
var forward_speed: float:
	get: return vx*forward.x+vz*forward.z
var lateral_speed: float:
	get: return vx*right.x+vz*right.z
var view_pitch: float:
	get: return pitch+g_pitch+(setup.values.rideR-setup.values.rideF)/1000.0/phys.wb
var view_lean: float:
	get: return roll*0.9-g_roll

func _init(car_spec: Dictionary = {},track_data = null) -> void:
	spec=car_spec.duplicate(true)
	phys=spec.get("phys",{}).duplicate(true)
	track=track_data
	driver_name=str(spec.get("name","Driver"))
	setup=_default_setup()
	var supplied: Dictionary=spec.get("setup",{})
	for key in supplied:
		if key!="values": setup[key]=supplied[key]
	setup.values.merge(supplied.get("values",{}),true)
	powertrain=spec.get("powertrain",{}).duplicate(true)
	if powertrain.is_empty(): powertrain=_fallback_powertrain()
	thermal=Thermal.create()
	if float(spec.get("batteryKwh",0.0))>0.0: electric=Thermal.electric_state(spec.batteryKwh)
	has_rack=spec.get("id","")=="traccia"
	lf=float(phys.get("wb",2.5))*(0.52-0.1*float(phys.get("drift",0.55)))
	if has_rack: lf=phys.wb*.56
	lr=float(phys.get("wb",2.5))-lf
	wing_angle=float(setup.values.get("wing",10.0))
	reset_tyres()

func _default_setup() -> Dictionary:
	var values := {"ecu":1.0,"tc":0.8,"coolingDuct":65.0,"fanDuty":70.0,"powerLock":35.0,"coastLock":20.0,
		"frontSplit":50.0,"brakeBias":60.0,"brakeForce":100.0,"wing":10.0,"wingTravel":100.0,"aeroBalance":45.0,"regen":60.0,"pedalMap":100.0}
	for suffix in ["F","R"]:
		for pair in [["ride",100.0],["spring",70.0],["arb",25.0],["bump",4.0],["rebound",6.0],["camber",-1.5],["toe",0.05],["pressure",28.0]]:
			values[pair[0]+suffix]=pair[1]
	return {"version":1,"carId":spec.get("id","aurora"),"compound":"sport","values":values,"components":{}}

# Catalog entries carry the canonical drivetrain. This fallback also permits small
# standalone simulation fixtures and imported stock car dictionaries.
func _fallback_powertrain() -> Dictionary:
	var architectures := {"aurora":["RWD",6,7300.0,900.0],"veloce":["RWD",6,6900.0,720.0],"nord":["FWD",6,6800.0,780.0],"kerbside":["AWD",6,8000.0,1120.0],"tempest":["RWD",7,8600.0,850.0],"pinnacle":["RWD",7,9000.0,900.0],"cinder":["RWD",6,6400.0,650.0],"volt":["AWD",1,9800.0,0.0],"stratos":["RWD",6,8800.0,1000.0],"apex-gt":["RWD",7,8200.0,780.0]}
	var h: Array=architectures.get(spec.get("id","aurora"),architectures.aurora)
	var ratios: Array=[1.0] if h[1]==1 else [3.2,2.3,1.76,1.4,1.16,0.98,0.84] if h[1]==7 else [3.3,2.22,1.64,1.28,1.04,0.86]
	var wheel_radius := float(spec.get("body",{}).get("wheelR",0.33))
	var final_drive: float=h[2]*0.95*TAU*wheel_radius/(60.0*phys.top*ratios[-1])
	var mass_value := roundf(phys.mass*1180.0)
	var efficiency := 0.95 if h[1]==1 else 0.9
	var m := {"drive":h[0],"gears":h[1],"redline":h[2],"idle":h[3],"ratios":ratios,"radius":wheel_radius,"final":final_drive,
		"electric":h[1]==1,"mass":mass_value,"efficiency":efficiency,"peakTorque":mass_value*phys.base*0.92*wheel_radius/(ratios[0]*final_drive*efficiency),
		"ecu":1.0,"shiftRpm":h[2]*0.94,"effects":{"shiftTime":0.12,"damperSupport":1.0},"rolling":mass_value*G*0.012*1.01}
	setup.values.finalDrive=final_drive
	setup.values.shiftRpm=m.shiftRpm
	for i in range(ratios.size()): setup.values["gear%d"%(i+1)]=ratios[i]
	var force := 0.0
	for g in range(1,int(h[1])+1): force=maxf(force,wheel_force(m,phys.top,g))
	m.drag=maxf(0.12,(force-mass_value*G*0.012)/(phys.top*phys.top))
	return m

func configure_setup(new_setup: Dictionary,new_powertrain: Dictionary) -> void:
	setup=new_setup.duplicate(true)
	powertrain=new_powertrain.duplicate(true)
	if not dynamics.wheels.is_empty():dynamics.dimensions(self)
	if driver_panel: driver_panel.configure(spec,setup,network_stock)
	if service:
		service.bind(powertrain,driver_panel.values if driver_panel else setup.values)
		if service.tank and not powertrain.electric: service.tank.bind(self)
	gear_sel=clampi(gear_sel,1,int(powertrain.gears))
	gear=gear_sel
	_refresh_tyre_pressure()

func reset_tyres() -> void:
	wheel_tyre_temp.fill(GRID_TYRE_C)
	wheel_tyre_core.fill(GRID_TYRE_C)
	wheel_tyre_wear.fill(0.0)
	wheel_load_ratio.fill(1.0)
	tyre_temp.fill(GRID_TYRE_C)
	tyre_wear.fill(0.0)
	_refresh_tyre_pressure()

static func _tyre_pressure(set_pressure: float, core_c: float) -> float:
	# The garage sets warm grid pressure. At fixed volume the *absolute* gas
	# pressure follows the absolute core temperature, even as the tread cools.
	return (set_pressure+ATMOSPHERE_PSI)*(core_c+273.15)/(GRID_TYRE_C+273.15)-ATMOSPHERE_PSI

func _refresh_tyre_pressure() -> void:
	for wheel in range(4):
		var set_pressure := float(setup.values.pressureF if wheel<2 else setup.values.pressureR)
		wheel_tyre_pressure[wheel]=_tyre_pressure(set_pressure,wheel_tyre_core[wheel])

func refresh_tyre_averages() -> void:
	for axle in range(2):
		var left := 2*axle
		tyre_temp[axle]=(wheel_tyre_temp[left]+wheel_tyre_temp[left+1])*0.5
		tyre_wear[axle]=(wheel_tyre_wear[left]+wheel_tyre_wear[left+1])*0.5

func reset_energy() -> void:
	if not electric.is_empty(): electric=Thermal.electric_state(spec.batteryKwh)

func refresh_frames() -> void:
	forward=Vector3(-sin(yaw),0.0,cos(yaw))
	right=Vector3(-cos(yaw),0.0,-sin(yaw))

func place_at(x: float,z: float,heading: float) -> void:
	# Local presentation invalidation only; no force, snapshot or wire field changes.
	set_meta("visual_placement",int(get_meta("visual_placement",0))+1)
	pos=Vector3(x,0.0,z)
	yaw=heading
	vx=0.0
	vz=0.0
	omega=0.0
	selector=1
	reverse=false
	_reverse_pending=false
	engine_running=true
	crank_left=0.
	parking=false
	handbrake=false
	lever_tap=false
	_lever_held=false
	_released_park=false
	_launch_guard=false
	notice_seconds=0.
	state={"v_long":0.0,"v_lat":0.0,"omega":0.0}
	a_long=0.0
	load_transfer_accel=0.0
	drive_pedal=0.0
	brake_pressure=0.0
	slip_rear=0.0
	kap_f=0.0
	kap_r=0.0
	af_rel=0.0
	ar_rel=0.0
	steer=0.0
	rear_steer=0.0
	slip=0.0
	drift_state=0.0
	drifting=0.0
	disc_glow=0.0
	pitch=0.0
	roll=0.0
	g_pitch=0.0
	g_roll=0.0
	body_drop=0.0
	rpm=0.0
	driven_wheel_speed=0.0
	gear_sel=1
	gear=1
	shift_flash=0.0
	refused_shift=0.0
	surface=track.project(x,z)
	pos.y=surface.y
	last_road_y=surface.y
	road_velocity=0.0
	contact.fill(1.0)
	wing_angle=float(setup.values.get("wing",10.0))
	off_track=clampf((absf(surface.lateral)-track.half_width)/(track.apron-track.half_width),0.0,1.0)
	impact=0.0
	wall_impact=0.0
	last_s=surface.s
	drag_last_s=surface.s
	refresh_frames()
	dynamics.reset(self)

static func max_steer_angle(p: Dictionary,speed_value: float) -> float:
	return minf(deg_to_rad(p.steer),p.wb*p.grip*2.3/maxf(64.0,speed_value*speed_value)+0.18)

static func rpm_at(m: Dictionary,speed_value: float,gear_value: int) -> float:
	return absf(speed_value)*60.0/(TAU*m.radius)*m.ratios[clampi(gear_value-1,0,m.ratios.size()-1)]*m.final

static func wheel_force(m: Dictionary,speed_value: float,gear_value: int) -> float:
	var engine_rpm := maxf(m.idle,rpm_at(m,speed_value,gear_value))
	if engine_rpm>m.redline*1.015: return 0.0
	var ratio := clampf(engine_rpm/m.redline,0.0,1.0)
	var curve := minf(1.0,0.42/maxf(0.1,ratio)) if m.electric else 0.62+0.38*sin(PI*clampf((ratio-0.08)/1.23,0.0,1.0))
	if m.has("rotors"):
		curve=preload("res://traccia/spec.gd").torque(engine_rpm)/m.peakTorque
	return m.peakTorque*curve*m.ecu*m.ratios[gear_value-1]*m.final*m.efficiency/m.radius

func enable_driver_panel() -> DriverPanel:
	if network_stock or not is_player: return null
	if not driver_panel:
		driver_panel = DriverPanel.new(spec,setup)
		if service: service.values = driver_panel.values
	return driver_panel

func begin_service(bank: Dictionary, tank: Wear.Energy = null) -> void:
	if network_stock or not is_player or not Wear.supports(spec.id): return
	service = Wear.new(spec.id,setup,bank)
	service.tank = tank
	if tank: tank.bind(self)
	service.bind(powertrain,driver_panel.values if driver_panel else setup.values)
	service.wheel_loads = wheel_load_ratio
	for i in 4: wheel_tyre_wear[i] = service.loss["tyre"+Wear.CORNERS[i]]
	refresh_tyre_averages()

func _request_gear(next: int) -> bool:
	var m := powertrain
	if shift_flash>0 or next<1 or next>m.gears: return false
	if next<gear and rpm_at(m,driven_wheel_speed,next)>m.redline:
		refused_shift = 1.2
		return false
	refused_shift = 0
	shift_from_rpm = maxf(m.idle,rpm_at(m,driven_wheel_speed,gear))
	gear_sel = next
	gear_time = service.shift_seconds*(driver_panel.shift_scale if driver_panel else 1.0)
	shift_flash = gear_time
	return true

func _couple(dt: float, velocity: float) -> void:
	var m := powertrain
	refused_shift = maxf(0,refused_shift-dt)
	if not manual and not reverse and shift_flash<=0:
		var current := rpm_at(m,velocity,gear)
		if current>m.shiftRpm and gear<m.gears:
			_request_gear(gear+1)
		elif gear>1 and current<m.shiftRpm*.48 and rpm_at(m,velocity,gear-1)<m.shiftRpm*.92:
			_request_gear(gear-1)
	shift_flash = maxf(0,shift_flash-dt)
	var progress := 1-shift_flash/maxf(.001,gear_time)
	var target := maxf(m.idle,rpm_at(m,velocity,gear_sel))
	# Release, synchronise, lock the dog, then take up drive.
	if progress>=.72: gear=gear_sel
	var shaft := lerpf(shift_from_rpm,target,smoothstep(.12,.79,progress))
	shaft = maxf(shaft,.30*m.redline*drive_pedal*maxf(0,1-velocity/8))
	shaft += minf(maxf(0,m.redline-shaft),shaft*service.slip)
	rev_frac = shaft/m.redline
	over_rev = rev_frac>1
	lugging = rev_frac<.25
	power_cut = 0 if over_rev and rev_frac>1.015 else 1-smoothstep(0,.12,progress)+smoothstep(.72,1,progress)
	rpm = lerpf(rpm,clampf(inverse_lerp(m.idle,m.redline,shaft),0,1.05),1-exp(-22*dt))

func _shift_duration() -> float:
	var duration := float(powertrain.effects.get("shiftTime",0.12))
	return duration*driver_panel.shift_scale if driver_panel and not network_stock else duration

func selected_gear() -> int:
	return gear if selector>0 else selector

func _message(text:String, seconds:=1.35) -> void:
	control_notice=text
	notice_seconds=seconds

func has_energy() -> bool:
	if service and service.tank and service.tank.left<=Wear.Energy.EMPTY:return false
	return electric.is_empty() or float(electric.get("energyJ",1.))>0.

func toggle_ignition() -> void:
	if engine_running or crank_left>0.:
		engine_running=false
		crank_left=0.
		drive_pedal=0.
		shift_flash=0.
		gear_sel=gear
		_message("Питание выключено" if powertrain.electric else "Двигатель заглушён")
	elif has_energy():
		crank_left=.26 if powertrain.electric else lerpf(.72,.42,smoothstep(18.,83.,float(thermal.get("coolant",20.))))
		_launch_guard=true
		_message("Проверка систем" if powertrain.electric else "Запуск двигателя",crank_left)
	else:
		_message("Батарея разряжена" if powertrain.electric else "Нет топлива")

func select_range(next:int) -> bool:
	if next==selector:return false
	if next>0 and forward_speed < -LOW_SPEED_LIMIT:
		_message("Сначала остановитесь")
		return false
	var ratio:=1
	if next>0:
		# Re-engage a valid ratio when leaving neutral on the move.
		while ratio<powertrain.gears and rpm_at(powertrain,speed,ratio)>powertrain.shiftRpm:
			ratio+=1
		if rpm_at(powertrain,speed,ratio)>powertrain.redline:
			refused_shift=1.2
			return false
	selector=next
	reverse=next<0
	_reverse_pending=reverse
	gear=ratio
	gear_sel=ratio
	shift_flash=0.
	gear_time=0.
	drive_pedal=0.
	refused_shift=0.
	_message("R   ·   Задний ход" if reverse else "N   ·   Нейтраль" if selector==0 else "D   ·   Вперёд" if not manual else "%d   ·   Вперёд"%gear,.9)
	return true

func driver_shift(up:bool) -> bool:
	if selector<=0:
		return select_range(clampi(selector+(1 if up else -1),-1,1))
	if not up and gear_sel==1 and shift_flash<=0:
		return select_range(0)
	return shift_up() if up else shift_down()

func _lever(pressed:bool) -> void:
	if pressed and not _lever_held:
		_released_park=parking
		if parking or speed<=LOW_SPEED_LIMIT:
			parking=not parking
			_message("Стояночный тормоз включён" if parking else "Стояночный тормоз снят")
	if not pressed:_released_park=false
	_lever_held=pressed
	handbrake=parking or (pressed and not _released_park)

func _ignition_step(dt:float) -> void:
	notice_seconds=maxf(0.,notice_seconds-dt)
	if not has_energy():
		engine_running=false
		crank_left=0.
	elif crank_left>0.:
		crank_left=maxf(0.,crank_left-dt)
		if crank_left==0.:
			engine_running=true
			_message("READY" if powertrain.electric else "Двигатель запущен")
	if throttle<.04:_launch_guard=false
	if not engine_running or _launch_guard:
		throttle=0.
		drive_pedal=0.

func step_gearbox(dt: float,speed_value: float,_vf: float) -> void:
	if not engine_running or selector==0 or parking:
		# Free revs in neutral use engine inertia, never wheel speed.
		var target_rpm:=0. if powertrain.electric or not engine_running else minf(1.,pow(drive_pedal,.70))
		rpm=lerpf(rpm,target_rpm,1.-exp(-dt*(6. if target_rpm>rpm else 3.8)))
		if not engine_running:rpm=0.
		rev_frac=lerpf(powertrain.idle/powertrain.redline,1.,rpm) if engine_running else 0.
		gear=gear_sel
		shift_flash=0.
		over_rev=false
		lugging=false
		power_cut=0.
		return
	if service and not powertrain.electric:
		_couple(dt,speed_value)
		return
	var m := powertrain
	if not manual and not reverse and not m.electric and shift_flash<=0.0:
		var rev := rpm_at(m,speed_value,gear_sel)
		if rev>m.shiftRpm and gear_sel<m.gears:
			gear_sel+=1
			shift_flash=_shift_duration()
		elif gear_sel>1 and rev<m.shiftRpm*0.48 and rpm_at(m,speed_value,gear_sel-1)<m.shiftRpm*0.92:
			gear_sel-=1
			shift_flash=_shift_duration()
	gear=clampi(gear_sel,1,int(m.gears))
	gear_sel=gear
	var coupled := rpm_at(m,speed_value,gear)
	var rev: float = maxf(m.idle,coupled)/m.redline
	rev_frac=rev
	over_rev=rev>1.0
	lugging=not m.electric and rev<0.25
	shift_flash=maxf(0.0,shift_flash-dt)
	power_cut=0.0 if rev>1.015 else 0.18 if shift_flash>0.0 else 1.0
	var engine_rpm := maxf(maxf(m.idle,coupled),0.0 if m.electric else maxf(0.0,0.3*m.redline*throttle*(1.0-speed_value/8.0)))
	rpm=lerpf(rpm,clampf((engine_rpm-m.idle)/(m.redline-m.idle),0.0,1.05),1.0-exp(-18.0*dt))

func shift_up() -> bool:
	if not manual or gear_sel>=powertrain.gears: return false
	if service: return _request_gear(gear+1)
	gear_sel+=1
	shift_flash=_shift_duration()
	return true

func shift_down() -> bool:
	if not manual or gear_sel<=1: return false
	if service: return _request_gear(gear-1)
	gear_sel-=1
	shift_flash=_shift_duration()
	return true

static func _control(input: Dictionary,key: String,minimum: float = 0.0,maximum: float = 1.0) -> float:
	var value := float(input.get(key,0.0))
	return clampf(value,minimum,maximum) if is_finite(value) else 0.0

func shaft_speed(vf:float, driven_front:float) -> float:
	if dynamics.ready and not network_stock:
		var w:=dynamics.wheels
		return .5*lerpf(absf(w[0].rolling_speed+w[1].rolling_speed),absf(w[2].rolling_speed+w[3].rolling_speed),1.-driven_front)
	var front_speed := vf*cos(steer)+(lateral_speed+omega*lf)*sin(steer)
	var front_rolling := front_speed + kap_f*maxf(1.4,absf(front_speed))
	var rear_rolling := vf + kap_r*maxf(1.4,absf(vf))
	return lerpf(absf(rear_rolling), absf(front_rolling), driven_front)

# Signed speed at the driven axle(s), in m/s. Do not treat a sideways slide
# or a car already rolling backwards as a forward-spinning transmission.
func _reverse_shaft(vf: float, driven_front: float) -> float:
	if network_stock or not dynamics.ready: return vf
	var w:=dynamics.wheels
	return .5*lerpf(w[2].rolling_speed+w[3].rolling_speed,w[0].rolling_speed+w[1].rolling_speed,driven_front)

func _engage_reverse(vf: float, shaft: float, pedal: float) -> void:
	_reverse_pending=false
	if selector>=0 or not service or not consuming or (powertrain.electric and not engine_running): return
	# Include the road side of the mismatch even under a partial wheel lock.
	var opposing := .4*maxf(0.,vf)+.6*maxf(0.,shaft)
	var loss := service.engage_reverse(thermal,opposing,rpm_at(powertrain,opposing,1),pedal)
	if loss>=.0005:
		var part := "редуктора" if powertrain.electric else "шестерён"
		var percent := ("%.1f"%(100.*loss)).replace(".",",")
		_message("R   ·   Износ %s  +%s %%"%[part,percent],2.)

func step(dt: float,input: Dictionary) -> void:
	# The dynamometer and handling rig implement a road without a game mode.
	var roaming:bool=track is NativeTrack and track.mode=="roam"
	if not is_finite(dt) or dt<=0.0 or track==null or (track.n<4 and not roaming): return
	dt=minf(dt,0.1)
	refresh_frames()
	throttle=_control(input,"throttle")
	brake=_control(input,"brake")
	_ignition_step(dt)
	if is_player or remote:
		_lever(lever_tap or bool(input.get("handbrake",false)))
		lever_tap=false
		reverse=selector<0
	else:
		# AI recovery requests an explicit direction, independent of the pedals.
		handbrake=bool(input.get("handbrake",false))
		reverse=bool(input.get("reverse",false))
		if reverse and engine_running:
			throttle=1.
			brake=0.
	if not network_stock:
		if dynamics.wheels.size()!=4:dynamics.reset(self)
		dynamics.begin(self,dt)
	var coupled_drive:=engine_running and selector!=0 and not parking
	var vf := forward_speed
	var speed_abs := speed
	steer_input=_control(input,"steer",-1.0,1.0)
	var target_steer:=steer_input*max_steer_angle(phys,speed_abs)
	steer=lerpf(steer,target_steer,1.0-exp(-11.0*dt)) if network_stock else dynamics.steer(steer,target_steer,speed_abs,lateral_speed)
	if has_rack:
		var phase:float=driver_panel.values.rearPhase if driver_panel and not driver_panel.locked and not network_stock else 0.
		rear_steer=preload("res://traccia/spec.gd").rack(steer,rear_steer,speed_kmh,phase,dt)
	surface=track.project(pos.x,pos.z,surface.index)
	off_track=clampf((absf(surface.lateral)-track.half_width)/(track.apron-track.half_width),0.0,1.0)
	var surface_grip := lerpf(1.0,0.38,off_track*(1.0-phys.offroad*0.75))
	var mu: float=phys.grip*2.3/G*surface_grip
	var aero: float=phys.down*vf*vf
	drift_state=lerpf(drift_state,1.0 if handbrake else 0.0,1.0-exp(-(14.0 if handbrake else 10.0)*dt))
	var panel := driver_panel if not network_stock else null
	var v: Dictionary=panel.values if panel else setup.values
	var demand_pedal := panel.demand(throttle,vf) if panel else throttle
	var m := powertrain
	var driven_front: float=1.0 if m.drive=="FWD" else 0.0 if m.drive=="RWD" else v.frontSplit/100.0
	driven_wheel_speed=speed_abs*(1.0+maxf(0.0,kap_f*driven_front+kap_r*(1.0-driven_front)))
	if not network_stock:
		driven_wheel_speed = shaft_speed(vf,driven_front)
		var pedal_rate := 30.0 if m.electric else 16.0
		if panel and panel.response!=1:
			pedal_rate *= panel.response
			demand_pedal = pow(demand_pedal,1.0/panel.response)
		drive_pedal = lerpf(drive_pedal, demand_pedal, 1.0-exp(-dt*pedal_rate))
		if panel and panel.limited: drive_pedal=minf(drive_pedal,demand_pedal)
		brake_pressure = lerpf(brake_pressure, brake, 1.0-exp(-dt*(23.0 if brake>brake_pressure else 38.0)))
	else:
		drive_pedal = throttle
		brake_pressure = brake
	var shaft := _reverse_shaft(vf,driven_front) if selector<0 else 0.
	if _reverse_pending: _engage_reverse(vf,shaft,demand_pedal)
	# The clutch slips against forward rotation. Do not force the engine to
	# the absolute first-gear road RPM and cut all torque above redline.
	var coupled_speed := maxf(0.,-shaft) if selector<0 and not m.electric else driven_wheel_speed
	step_gearbox(dt,coupled_speed,vf)
	# Native shoulders constrain individual patches. Retain the old common
	# torque penalty only for sessions that require stock wire parity.
	var centre_loss:=off_track if network_stock else 0.
	var drive_a: float=drive_pedal*wheel_force(m,driven_wheel_speed,gear)/m.mass*lerpf(1.0,0.62,centre_loss)*power_cut
	if reverse:
		# Counter-torque passes through tyre grip and wheel inertia. Limit the
		# dissipated power at speed, keeping the existing reverse speed taper.
		var authority := 1. if selector<0 or vf<1.2 else 0. # AI recovery still waits for low speed.
		var capacity := minf(1.,(25. if m.electric else 16.)/maxf(1.,shaft))
		drive_a=-phys.base*.42*drive_pedal*power_cut*capacity*authority*(1.-smoothstep(6.6,9.,-vf))
	var brake_a: float=brake_pressure*phys.brake*v.brakeForce/100.0*lerpf(1.0,0.5,centre_loss)
	if network_stock and parking:brake_a=maxf(brake_a,.55*phys.brake)
	var regen_a := 0.0
	var axle_limit := 0.0
	if not electric.is_empty():
		var demand := Thermal.electric_demand(electric,m,vf,drive_pedal,brake_a,v,network_stock)
		var available_a: float=wheel_force(m,driven_wheel_speed,1)/m.mass
		axle_limit=available_a*demand.limit*0.72
		electric.effort=demand.pedal*demand.limit*clampf(available_a/(phys.base*0.92),0.0,1.0)
		drive_a=drive_a*demand.limit if reverse else available_a*demand.pedal*demand.limit*lerpf(1.0,0.62,centre_loss)
		if coupled_drive and not reverse:brake_a=demand.braking
		regen_a=0.0 if reverse or not coupled_drive else demand.regen
	if not coupled_drive:
		drive_a=0.
		if not electric.is_empty():electric.effort=0.
	var base_wing := float(v.get("wing",10.0))
	var active_wing := bool(spec.get("activeAero",false)) and not network_stock
	wing_angle=Thermal.adaptive_wing(base_wing,float(v.get("wingTravel",100.0)),wing_angle,vf,steer,brake,dt) if active_wing else base_wing
	var drag: float=m.drag*Thermal.wing_drag_factor(wing_angle)/Thermal.wing_drag_factor(base_wing) if active_wing else m.drag
	var coast_a: float=((m.rolling+drag*vf*vf)/m.mass+(0.35+rev_frac*0.55 if coupled_drive and throttle<0.02 and not m.electric else 0.0))*signf(vf)
	var engine_drag := 0.0
	if not network_stock:
		coast_a = (m.rolling+drag*speed_abs*absf(vf))/m.mass*signf(vf)
		if coupled_drive and not m.electric and not reverse:
			# Pumping torque follows RPM and is multiplied by the engaged gear.
			var coupled := smoothstep(float(m.idle), float(m.idle)*1.6, rpm_at(m,driven_wheel_speed,gear))
			var overrun_torque: float = m.peakTorque * (0.055+0.115*minf(1.2,rev_frac))
			engine_drag = overrun_torque*m.ratios[gear-1]*m.final*m.efficiency/(m.radius*m.mass)*coupled*(1.0-drive_pedal)*signf(vf)
			if panel: engine_drag*=panel.engine_brake
			if shift_flash>0.0: engine_drag=0.0
	var compound: Dictionary=COMPOUNDS.get(setup.get("compound","sport"),COMPOUNDS.sport)
	var vertical_speed: float=(surface.y-last_road_y)/maxf(0.001,dt)
	var road_rate := absf(vertical_speed-road_velocity)/maxf(0.001,dt)
	road_velocity=vertical_speed
	last_road_y=surface.y
	thermal_input={"rpmFraction":rev_frac,"throttle":demand_pedal,"speedKmh":speed_abs*3.6,"brake":brake,
		"slip":maxf(absf(kap_f),absf(kap_r)),"roadLoad":minf(2.0,0.04+road_rate*0.02+absf(last_lat_accel)*0.035),"ambient":25.0}
	if not network_stock:
		if service:
			thermal_input.slip += service.slip
			# Regeneration removes load from the friction brakes.
			thermal_input.brake = maxf(0,brake_pressure*v.brakeForce*.01-regen_a/maxf(.1,phys.brake))
			thermal_input.rearLock = drift_state
		if panel and panel.fan_ratio!=1:
			thermal_input.fanRatio=panel.fan_ratio
			drive_a*=1.0-(v.fanDuty-panel.base.fanDuty)*.00008
		Thermal.step(thermal,spec,m.effects,thermal_input,dt)
		if service and consuming:
			thermal_input.brake /= maxf(.01,v.brakeForce*.01)
			if not electric.is_empty():
				service.pack_temp=electric.packC
				service.charge_rate=electric.driveKw
				service.regen_rate=electric.regenKw
			if selector<0 and shaft>0.:
				thermal_input.counterKw=maxf(0.,-drive_a)*thermal.powerFactor*m.mass*shaft/1000.
			service.step(dt,thermal,m.effects,thermal_input,selected_gear(),off_track)
		drive_a*=thermal.powerFactor
		brake_a*=thermal.brakeFactor
		axle_limit*=thermal.powerFactor
		regen_a*=thermal.powerFactor
	driveline_torque_nm = absf(drive_a) * m.mass * m.radius / maxf(0.01, m.ratios[gear - 1] * m.final * m.efficiency)
	delivered_wheel_kw = absf(drive_a) * m.mass * driven_wheel_speed / 1000.0
	if not network_stock:dynamics.prepare(self)
	var damper_support: float=1.0 if network_stock else float(m.effects.get("damperSupport",1.0))*thermal.damperFactor
	for i in range(2):
		var suffix := "F" if i==0 else "R"
		if not network_stock:
			contact[i]=1.
			axle_grips[i]=dynamics.tyre_pair(self,i,speed_abs,compound)
			continue
		var support := damper_support
		if service: support *= service.front_support if i==0 else service.rear_support
		var target := clampf(1.0-road_rate*0.006*(v["bump"+suffix]/4.0)*(v["spring"+suffix]/70.0)*(100.0/v["ride"+suffix])/support,0.65,1.0)
		contact[i]=lerpf(contact[i],target,1.0-exp(-dt*(12.0/(v["rebound"+suffix]/6.0))))
		# Legacy network stock uses the original axle grip at fixed tyre condition.
		var pressure: float=v["pressure"+suffix]+(tyre_temp[i]-65.0)*0.035
		var heat_grip := clampf(1.0-maxf(0.0,absf(tyre_temp[i]-compound.optimum)-compound.window)*0.003,0.72,1.0)
		var lateral_load: float=absf(last_lat_accel)*(v["spring"+suffix]/70.0+v["arb"+suffix]/25.0)*0.011
		var camber := absf(v["camber"+suffix])
		axle_grips[i]=compound.grip*(1.0-minf(0.16,pow((pressure-28.0)/20.0,2.0)))*heat_grip*(1.0-tyre_wear[i]*0.24)*contact[i]*(1.0-lateral_load)*(1.0-camber*0.006+minf(1.0,absf(last_lat_accel))*camber*0.014)
	if not network_stock:
		refresh_tyre_averages()
	var bias: float = v.brakeBias*.01
	if panel: bias += panel.migration*brake_pressure
	if service: bias = bias*service.front_brake/lerpf(service.rear_brake,service.front_brake,bias)
	var t := {"mu":mu,"aero":aero*(1.0+(wing_angle-10.0)*0.035),"kf":16.0,"kr":lerpf(20.0,15.5,phys.drift),"sf":1.4,"sr":1.32,"kapP":0.12,
		"relaxF":0.75*(1.0+v.toeF)*28.0/(v.pressureF if network_stock else 0.5*(wheel_tyre_pressure[0]+wheel_tyre_pressure[1])),
		"relaxR":0.95*(1.0+v.toeR)*28.0/(v.pressureR if network_stock else 0.5*(wheel_tyre_pressure[2]+wheel_tyre_pressure[3])),
		"yawDamp":0.35+lerpf(v.coastLock,v.powerLock,throttle)*0.006+maxf(0.0,v.toeR)*0.6,
		"frontSplit":driven_front,"brakeBias":bias,"aeroFront":float(v.get("aeroBalance",45.0))/100.0,"tc":v.tc,
		"muF":axle_grips[0],"muR":axle_grips[1],"drive":drive_a,"regen":regen_a,"axleLimit":axle_limit,"brake":brake_a,"coast":coast_a,
		"lock":drift_state*clampf((speed_abs-2.5)/6.0,0.0,1.0),"reverse":reverse}
	tyre_context=t
	if not network_stock:
		t.engineDrag = engine_drag
		# The wheel solver takes several substeps. Sample the controls, intake
		# depth and total lateral capacity once per fixed update, after the
		# suspension, contact patches and tyre temperatures are current.
		t.lock_fraction=lerpf(v.coastLock,v.powerLock,drive_pedal)*.01
		t.intake_limit=1.
		if dynamics.free_drive:
			var inlet:float=float(spec.body.get("H",.55))*(1.29 if m.electric else 1.06)
			t.intake_limit=1.-smoothstep(inlet*.63,inlet,get("immersion"))
		t.steer_request=smoothstep(.035,.18,absf(steer_input))
		t.lever_pressure=drift_state if handbrake else pow(drift_state,3)
		var budget:=0.
		for w in dynamics.wheels:budget+=w.mu.y*w.normal
		t.grip_budget=budget
		t.absMode = panel.abs_mode if panel else 0
		var slope_normal := sqrt(1.0+g_pitch*g_pitch+g_roll*g_roll)
		t.slopeLong = G*g_pitch/slope_normal
		t.slopeLat = G*g_roll/slope_normal
		t.lateralDrag = drag*speed_abs/m.mass
	state.v_long=vf
	state.v_lat=lateral_speed
	state.omega=omega
	var steps := clampi(int(ceil(dt/0.006)),1,6 if network_stock else 17)
	var sd := dt/steps
	if not electric.is_empty():
		electric.driveKw=0.0
		electric.regenKw=0.0
	for _i in range(steps):
		if network_stock:step_tyres(sd,state,t)
		else:Patches.solve(self,dynamics,sd,state,t)
	if not electric.is_empty():
		electric.driveKw/=dt
		electric.regenKw/=dt
	if service and consuming and service.tank: service.tank.step(self,dt,speed_abs)
	var v_long: float=state.v_long
	var v_lat: float=state.v_lat
	omega=state.omega
	slip=atan2(v_lat,maxf(2.5,absf(v_long)))
	if not network_stock:
		dynamics.integrate(self,v_long,v_lat,t)
		return
	var level_ground: bool = network_stock or absf(g_pitch)*G <= m.rolling/m.mass
	if not (reverse and drive_a<0.) and (not roaming or (drive_a==0. and brake_a>0.)) and absf(v_long)<0.5 and absf(v_lat)<0.5 and absf(omega)<0.6 and level_ground:
		v_long*=maxf(0.0,1.0-8.0*dt)
		v_lat*=maxf(0.0,1.0-8.0*dt)
		omega*=maxf(0.0,1.0-6.0*dt)
	if parking and absf(v_long)<.18 and absf(v_lat)<.18 and absf(omega)<.17:
		v_long=0.
		v_lat=0.
		omega=0.
	if throttle<0.02 and brake<0.02 and not reverse and absf(v_long)<0.35 and level_ground: v_long=0.0
	if not network_stock and brake_a > absf(drive_a+G*g_pitch) and absf(v_long)<0.18 and absf(v_lat)<0.18:
		v_long=0.0
		v_lat=0.0
		omega=0.0
	var total := sqrt(v_long*v_long+v_lat*v_lat)
	var spin_angle := 0.0 if total<3.0 else atan2(v_lat,absf(v_long))
	# Leave working slip angles to the contact forces. Countersteering a
	# balanced slide must not meet an abrupt yaw clamp at 38 degrees.
	var catch_angle:=.66 if network_stock else .80+.16*smoothstep(.02,.24,signf(v_lat)*steer)
	if absf(spin_angle)>catch_angle:
		var over := absf(spin_angle)-catch_angle
		var bite := clampf(over/0.4,0.0,1.0)
		var wall := over*(1.0+over*3.0)*total
		v_lat-=clampf(wall,0.0,absf(v_lat))*signf(v_lat)*minf(1.0,6.0*dt)
		omega*=1.0-minf(1.0,(2.5+6.0*bite)*dt)
	vx=forward.x*v_long+right.x*v_lat
	vz=forward.z*v_long+right.z*v_lat
	yaw=wrapf(yaw+omega*dt,-PI,PI)
	refresh_frames()
	pos.x+=vx*dt
	pos.z+=vz*dt
	_resolve_wall(dt)
	pos.y=lerpf(pos.y,surface.y,1.0-exp(-26.0*dt))
	pitch=lerpf(pitch,clampf(-a_long*0.005+brake*0.022,-0.05,0.06)*140.0/(v.springF+v.springR),1.0-exp(-9.0*dt*12.0/(v.reboundF+v.reboundR)))
	roll=lerpf(roll,clampf(last_lat_accel*0.05,-0.08,0.08)*190.0/(v.springF+v.springR+v.arbF+v.arbR),1.0-exp(-7.0*dt))
	body_drop=lerpf(body_drop,clampf(brake*1.1+throttle*0.9,0.0,2.0)*0.022,1.0-exp(-8.0*dt))
	engine_load=clampf(throttle*0.85+rpm*0.35,0.0,1.0)
	_update_road_pose()
	var glow_work := clampf((brake+drift_state*0.7)*clampf(speed/24.0,0.0,1.0),0.0,1.4)
	disc_glow=lerpf(disc_glow,glow_work,1.0-exp(-(5.0 if glow_work>disc_glow else 0.5)*dt))

func _update_axle_tyres(axle: int, dt: float, speed_abs: float, vf: float, aero: float, compound: Dictionary) -> float:
	var front := axle==0
	var v: Dictionary=setup.values
	var pressure_set := float(v.pressureF if front else v.pressureR)
	var spring := float(v.springF if front else v.springR)
	var arb := float(v.arbF if front else v.arbR)
	var camber := absf(float(v.camberF if front else v.camberR))
	var toe := deg_to_rad(absf(float(v.toeF if front else v.toeR)))
	var cg_height := CG_H+(float(v.rideF)+float(v.rideR)-200.0)/2000.0
	var track_width := maxf(0.7,float(spec.body.get("track",1.6)))
	# Roll stiffness partitions the chassis' lateral weight transfer between axles.
	# Positive body lateral acceleration is towards the right, loading the left.
	var roll_share: float=(spring+arb)/(v.springF+v.springR+v.arbF+v.arbR)
	var axle_normal := axle_load(front,load_transfer_accel,aero)
	var left_share := clampf(0.5+last_lat_accel*G*cg_height*roll_share/(track_width*axle_normal),0.025,0.975)
	var static_normal: float=G*(lr if front else lf)/phys.wb*0.5
	var angle := steer if front else 0.0
	var hub_lateral := lateral_speed+omega*(lf if front else -lr)
	var longitudinal := vf*cos(angle)+hub_lateral*sin(angle)
	var across_tread := hub_lateral*cos(angle)-vf*sin(angle)
	# The contact solver defines kappa against a regularised hub speed. The
	# velocity difference therefore survives a spinning wheel at zero road speed.
	var slip_speed := absf(kap_f if front else kap_r)*maxf(1.4,absf(longitudinal))
	var force := front_force if front else rear_force
	var slip_power: float=powertrain.mass*(absf(force.x)*slip_speed+absf(force.y*across_tread))
	var corner_camber := 1.0-camber*0.006+minf(1.0,absf(last_lat_accel))*camber*0.014
	var axle_grip := 0.0
	for side in range(2):
		var wheel := 2*axle+side
		var share := left_share if side==0 else 1.0-left_share
		var load_ratio := axle_normal*share/static_normal
		wheel_load_ratio[wheel]=load_ratio
		var local_work:=slip_power*share
		if absf(omega)>.04 and speed_abs>3.:
			var local_slip:=patch_slip(wheel)
			var local_speed:=longitudinal+omega*track_width*(.5 if side==0 else -.5)
			var heat:=absf(force.x*local_slip.x)*maxf(1.4,absf(local_speed))
			local_work=share*powertrain.mass*(heat+absf(force.y*across_tread))
		wheel_grips[wheel]=_update_wheel_tyre(wheel,dt,speed_abs,pressure_set,load_ratio,local_work,toe,compound)
		axle_grip+=share*wheel_grips[wheel]
	return axle_grip*contact[axle]*corner_camber

func _update_wheel_tyre(wheel: int, dt: float, speed_abs: float, pressure_set: float, load_ratio: float, slip_watts: float, toe: float, compound: Dictionary) -> float:
	var surface_c := wheel_tyre_temp[wheel]
	var core_c := wheel_tyre_core[wheel]
	var pressure := wheel_tyre_pressure[wheel]
	var ambient := float(thermal_input.ambient)
	var flex := clampf(28.0/maxf(12.0,pressure),0.7,1.8)
	# Surface friction heats a thin tread layer. Hysteresis heats the carcass
	# while rolling, and hot brakes gradually conduct heat through the rim.
	var flex_heat := speed_abs*load_ratio*flex*0.012
	var scrub_heat := speed_abs*load_ratio*toe*1.6
	var surface_to_core := (surface_c-core_c)*0.065
	var air_loss := (surface_c-ambient)*(0.0035+0.00039*speed_abs)
	# Flow across the sidewalls and rim removes heat from the carcass as well
	# as the tread. At a standstill the assembly cools by natural convection.
	var core_loss := (core_c-ambient)*(0.0025+0.00011*speed_abs)
	var brake_heat := maxf(0.0,float(thermal.brakes)-core_c)*0.0008
	surface_c=clampf(surface_c+dt*(slip_watts*0.000105+scrub_heat+flex_heat*0.35-surface_to_core-air_loss),ambient,240.0)
	core_c=clampf(core_c+dt*(surface_to_core*0.23+flex_heat*0.40+brake_heat-core_loss),ambient,180.0)
	pressure=_tyre_pressure(pressure_set,core_c)
	var hot := maxf(0.0,surface_c-float(compound.optimum)-float(compound.window))
	var cold := maxf(0.0,float(compound.optimum)-float(compound.window)-surface_c)
	var abrasion := speed_abs*(0.012+toe*0.25)*load_ratio*flex+slip_watts*0.00018
	if service:
		abrasion *= 1+.65*service.damper_loss[wheel]*load_ratio
		abrasion *= 1+.25*off_track+maxf(0,absf(pressure-28.0)-2)*.034
		abrasion /= 1+.14*float(setup.get("installed",{}).get("tyres",0))
	var wear := minf(1.0,wheel_tyre_wear[wheel]+dt*float(compound.wear)*abrasion*(1.0+minf(3.0,hot*0.035)))
	wheel_tyre_temp[wheel]=surface_c
	wheel_tyre_core[wheel]=core_c
	wheel_tyre_pressure[wheel]=pressure
	wheel_tyre_wear[wheel]=wear
	if service and consuming: service.loss["tyre"+Wear.CORNERS[wheel]]=wear
	var heat_factor := maxf(0.52,1.0-hot*0.0058-cold*0.0040)
	var pressure_factor := 1.0-minf(0.22,pow((pressure-28.0)/21.0,2.0))
	var load_factor := clampf(pow(maxf(0.08,load_ratio),-0.09),0.81,1.15)
	if service: load_factor *= 1-.11*service.damper_loss[wheel]*clampf(load_ratio-.55,0,1)
	return float(compound.grip)*heat_factor*pressure_factor*load_factor*(1.0-0.36*wear)

func _resolve_wall(dt: float) -> void:
	if not network_stock:
		Sweeps.edge(self)
		return
	var wall_at: float=track.apron-0.75
	surface=track.project(pos.x,pos.z,surface.index)
	var hit := 0.0
	if absf(surface.lateral)>wall_at:
		var side := signf(surface.lateral)
		var nx: float=-side*track.rx[surface.index]
		var nz: float=-side*track.rz[surface.index]
		var excess := absf(surface.lateral)-wall_at
		pos.x+=nx*excess
		pos.z+=nz*excess
		var vn := vx*nx+vz*nz
		var vt := -vx*nz+vz*nx
		if vn< -0.12:
			hit=minf(1.0,-vn/18.0)
			if service and consuming: service.contact(hit,-nx*forward.x-nz*forward.z,-nx*right.x-nz*right.z)
			wall_contact=pos-Vector3(nx,0.0,nz)*float(spec.body.get("W",1.75))*.5
			var rest := lerpf(0.32,0.08,hit)
			var tang_loss := 1.0-minf(0.45,hit*0.5)
			vx=nx*(-vn*rest)-nz*vt*tang_loss
			vz=nz*(-vn*rest)+nx*vt*tang_loss
			var tangent := atan2(-track.tx[surface.index],track.tz[surface.index])
			if absf(wrapf(tangent-yaw,-PI,PI))>PI/2.0: tangent=wrapf(tangent+PI,-PI,PI)
			yaw=wrapf(yaw+wrapf(tangent-yaw,-PI,PI)*lerpf(0.35,0.75,hit),-PI,PI)
			omega*=1.0-0.6*hit
			refresh_frames()
		elif vn<0.0:
			var drop := 1.4*dt
			var t_after := 0.0 if absf(vt)<=drop else vt-signf(vt)*drop
			vx=nx*(-vn)-nz*t_after
			vz=nz*(-vn)+nx*t_after
		surface=track.project(pos.x,pos.z,surface.index)
	impact=maxf(impact*exp(-6.0*dt),hit)
	wall_impact=maxf(wall_impact*exp(-6.0*dt),hit)

func _update_road_pose() -> void:
	var wb: float=phys.wb
	var width := float(spec.body.get("track",1.6))
	var front_height := 0.0
	var rear_height := 0.0
	var left_height := 0.0
	var right_height := 0.0
	for front_axle in [true,false]:
		var along := wb*0.5*(1.0 if front_axle else -1.0)
		for side in [-1.0,1.0]:
			var sample: Vector3 = pos+forward*along+right*side*width*0.5
			var h: float=track.project_height(sample.x,sample.z,surface.index)
			if front_axle: front_height+=h*0.5
			else: rear_height+=h*0.5
			if side>0.0: right_height+=h*0.5
			else: left_height+=h*0.5
	g_pitch=clampf(-(front_height-rear_height)/wb,-0.2,0.2)
	g_roll=clampf((left_height-right_height)/width,-0.2,0.2)

func axle_load(front_axle: bool,acceleration: float,aero: float) -> float:
	var share: float=(lr if front_axle else lf)/phys.wb
	var shift: float=(-1.0 if front_axle else 1.0)*acceleration*(CG_H+((setup.values.rideF+setup.values.rideR)*0.5-100.0)/1000.0)/phys.wb
	var aero_front := float(tyre_context.get("aeroFront",0.5))
	return maxf(0.2,G*share+aero*G*(aero_front if front_axle else 1.0-aero_front)+shift)

# Each axle spends ONE friction circle on lateral and longitudinal demand. Slip
# relaxation and wheel inertia are integrated, so power/braking genuinely consume
# cornering grip and the rear's loss of grip produces yaw rather than a drift mode.
static func patch_force(peak: float,k: float,shape: float,alpha: float,kappa: float,kap_p: float) -> Vector2:
	var bn := tan(PI/(2.0*shape))
	var nx := absf(kappa)/kap_p
	var ny := absf(alpha)*k/(shape*bn)
	var norm := sqrt(nx*nx+ny*ny)
	if norm<0.00001: return Vector2.ZERO
	var magnitude := peak*sin(shape*atan(bn*norm))
	return Vector2(magnitude*nx/norm*signf(kappa),magnitude*ny/norm*signf(alpha))

# Signed longitudinal slip and slip angle at a corner. An open differential
# lets the inside tyre turn more slowly; a locked one scrubs it against the road.
func patch_slip(i:int) -> Vector2:
	if dynamics.ready and not network_stock:
		var w:=dynamics.wheels[i]
		return Vector2(w.kappa,w.alpha)
	var front:=i<2
	var base_k:=kap_f if front else kap_r
	var alpha:=af_rel if front else ar_rel
	if network_stock or absf(omega)<.01:return Vector2(base_k,alpha)
	var vf:=forward_speed
	var dv:=omega*float(spec.body.track)*(.5 if i%2==0 else -.5)
	var v:Dictionary=driver_panel.values if driver_panel else setup.values
	var lock:=lerpf(v.coastLock,v.powerLock,drive_pedal)*.01
	var lat:=lateral_speed+omega*(lf if front else -lr)
	var side_slip:=atan(lat/maxf(1.4,absf(vf)))-atan(lat/maxf(1.4,absf(vf+dv)))
	return Vector2(base_k-dv*lock/maxf(1.4,absf(vf+dv)),alpha+side_slip)

func rolling_at(i:int) -> float:
	if dynamics.ready and not network_stock:return dynamics.wheels[i].rolling_speed
	var roll:=forward_speed+omega*float(spec.body.track)*(.5 if i%2==0 else -.5)
	if i<2:roll=roll*cos(steer)+(lateral_speed+omega*lf)*sin(steer)
	return roll+patch_slip(i).x*maxf(1.4,absf(roll))

# Resolve both halves of a loaded sliding axle. Return the two net forces
# and the yaw moment due to the left-right longitudinal force difference.
func _sliding_pair(i:int, peak:float, k:float, shape:float, knee:float) -> Vector3:
	var first:=wheel_load_ratio[i]*wheel_grips[i]
	var second:=wheel_load_ratio[i+1]*wheel_grips[i+1]
	var share:=first/maxf(.001,first+second)
	var l:=patch_slip(i)
	var r:=patch_slip(i+1)
	var left:=patch_force(peak*share,k,shape,l.y,l.x,knee)
	var right_patch:=patch_force(peak*(1.-share),k,shape,r.y,r.x,knee)
	var arm:=float(spec.body.track)*.5
	return Vector3(left.x+right_patch.x,left.y+right_patch.y,(left.x-right_patch.x)*arm)

func step_tyres(sd: float,s: Dictionary,t: Dictionary) -> void:
	var sgn := 1.0 if s.v_long>=0.0 else -1.0
	var vden := maxf(1.4,absf(s.v_long))
	var brk: float=t.brake*clampf(absf(s.v_long)/0.9,0.0,1.0)
	var a_dem: float=t.drive-t.coast-brk*sgn
	if not network_stock: a_dem=load_transfer_accel
	var peak_f: float=t.mu*t.muF*axle_load(true,a_dem,t.aero)
	var peak_r: float=t.mu*t.muR*axle_load(false,a_dem,t.aero)
	var slide := clampf((absf(ar_rel)-0.1)/0.2,0.0,1.0)
	var traction: float=(1.0-slide)*(0.0 if t.lock>0.0 else 1.0)*t.tc/0.8
	var spin_cut := lerpf(0.95,2.9,traction)*minf(1.0,t.tc/0.15)
	var v: Dictionary=driver_panel.values if driver_panel and not network_stock else setup.values
	var lateral_transfer := clampf(absf(last_lat_accel)*(CG_H+(v.rideF+v.rideR-200.0)/2000.0)/maxf(0.7,float(spec.body.get("track",1.6))),0.0,0.45)
	var diff_transfer: float=1.0-lateral_transfer*(1.0-v.powerLock/100.0)
	var x_f: float=t.drive*t.frontSplit*diff_transfer*clampf(1.05-maxf(0.0,kap_f)*spin_cut,0.12,1.0)
	var x_r: float=t.drive*(1.0-t.frontSplit)*diff_transfer*clampf(1.05-maxf(0.0,kap_r)*spin_cut,0.12,1.0)
	if not network_stock:
		x_f -= t.engineDrag*t.frontSplit
		x_r -= t.engineDrag*(1.0-t.frontSplit)
	if not electric.is_empty():
		var limit: float=absf(t.drive)*0.72 if t.reverse else t.axleLimit
		x_f=clampf(x_f,-limit,limit)
		x_r=clampf(x_r,-limit,limit)
	var regen_share := 0.0
	brake_modulation = 0.0
	if brk>0.0005:
		var room := maxf(0.0,0.62*(peak_f+peak_r)-maxf(0.0,t.coast*sgn))
		var bb := -minf(brk,room)
		var hold_f := 1.0/(1.0+maxf(0.0,absf(kap_f)-0.14)*11.0)
		var hold_r := 1.0/(1.0+maxf(0.0,absf(kap_r)-0.14)*11.0)
		if not network_stock:
			bb = -brk
			# Brake pressure is apportioned before ABS. Each axle can release its
			# own pressure as lateral force consumes its available friction.
			var front_room := sqrt(maxf(0.0,peak_f*peak_f-front_force.y*front_force.y))
			var rear_room := sqrt(maxf(0.0,peak_r*peak_r-rear_force.y*rear_force.y))
			hold_f = minf(hold_f,maxf(0.0,0.98*front_room+sgn*x_f)/maxf(0.001,brk*t.brakeBias))
			hold_r = minf(hold_r,maxf(0.0,0.98*rear_room+sgn*x_r)/maxf(0.001,brk*(1.0-t.brakeBias)))
			# Sport accepts more longitudinal slip before bleeding pressure.
			# Switching ABS off leaves tyre force and wheel inertia in charge.
			if t.absMode==1:
				hold_f = lerpf(hold_f,1.0,.38)
				hold_r = lerpf(hold_r,1.0,.38)
			elif t.absMode==2:
				hold_f = 1.0
				hold_r = 1.0
		brake_modulation = 1.0 - (hold_f * t.brakeBias + hold_r * (1.0 - t.brakeBias))
		if not electric.is_empty(): regen_share=minf(t.regen/brk,1.0)*(-bb)*(t.brakeBias*hold_f+(1.0-t.brakeBias)*hold_r)
		x_f+=sgn*bb*t.brakeBias*hold_f
		x_r+=sgn*bb*(1.0-t.brakeBias)*hold_r
	var af0: float=sgn*steer-atan((s.v_lat+s.omega*lf)/vden)
	var ar0: float=-atan((s.v_lat-s.omega*lr)/vden)
	af_rel+=(af0-af_rel)*minf(1.0,sd/clampf(t.relaxF/vden,0.015,0.25))
	ar_rel+=(ar0-ar_rel)*minf(1.0,sd/clampf(t.relaxR/vden,0.015,0.25))
	front_force=patch_force(peak_f,t.kf,t.sf,af_rel,kap_f,t.kapP)
	rear_force=patch_force(peak_r,t.kr,t.sr,ar_rel,kap_r,t.kapP)
	var patch_moment:=0.
	if not network_stock and absf(omega)>.04 and vden>4.:
		var sliding:=smoothstep(.085,.28,absf(ar_rel))*maxf(drift_state,smoothstep(.05,.21,absf(kap_r)))
		if sliding>.001:
			var f:=_sliding_pair(0,peak_f,t.kf,t.sf,t.kapP)
			var r:=_sliding_pair(2,peak_r,t.kr,t.sr,t.kapP)
			front_force=front_force.lerp(Vector2(f.x,f.y),sliding)
			rear_force=rear_force.lerp(Vector2(r.x,r.y),sliding)
			patch_moment=sliding*(f.z*cos(steer)+r.z)
	var fxf: float=front_force.x
	var fyf: float=front_force.y
	var fxr: float=rear_force.x
	var fyr: float=rear_force.y
	kap_f=clampf(kap_f+(x_f-fxf)/(peak_f*0.12)*sd,-1.0,1.6)
	kap_r=clampf(kap_r+(x_r-fxr)/(peak_r*0.12)*(1.0-t.lock)*sd,-1.0,1.6)
	if t.lock>0.0:
		var rate: float=22.0*t.lock*sd
		kap_r+=clampf(-0.3*sgn-kap_r,-rate,rate)
	var acceleration: float=fxf+fxr-t.coast
	if not network_stock:
		var steering_cos := cos(steer)
		var steering_sin := sin(steer)
		# Front patch forces above are measured in the steered wheel's frame.
		var front_long := fxf*steering_cos-fyf*steering_sin
		fyf = fyf*steering_cos+fxf*steering_sin
		acceleration = front_long+fxr-t.coast+t.slopeLong
		load_transfer_accel = lerpf(load_transfer_accel,front_long+fxr,1.0-exp(-sd*16.0))
	var speed_before: float=s.v_long
	s.v_long+=acceleration*sd
	s.v_lat+=(fyf+fyr)*sd
	if not network_stock:
		s.v_lat += (t.slopeLat - t.lateralDrag*s.v_lat)*sd
	if brk>0.0005 and s.v_long*speed_before<0.: s.v_long=0.
	if engine_running and not electric.is_empty() and (not service or consuming): Thermal.step_electric(electric,powertrain.mass,t.drive,regen_share,fxf,fxr,speed_before,s.v_long,sd)
	var on_brakes := clampf(-acceleration/9.0,0.0,1.0)
	var moment: float=(lf*fyf-lr*fyr+patch_moment)/(0.36*phys.wb*phys.wb)-t.yawDamp*s.omega
	var want_slide := maxf(drift_state,clampf((kap_r-0.22)/0.25,0.0,1.0))
	var car_authority := clampf((1.0-phys.drift)*2.2,0.3,1.0)
	var authority := maxf(car_authority,0.8*on_brakes)*(1.0-clampf(want_slide,0.0,1.0))
	if not network_stock:
		var catching:=smoothstep(.04,.18,steer*signf(s.v_lat))*smoothstep(.12,.34,absf(ar_rel))
		authority*=1.-.78*catching
	if authority>0.01:
		var omega_cap: float=0.85*t.mu*G/maxf(8.0,absf(s.v_long))
		var asked := clampf(s.v_long*steer/phys.wb,-omega_cap,omega_cap)
		var side := signf(s.omega) if asked==0.0 else signf(asked)
		var over := maxf(0.0,(s.omega-asked)*side)
		moment-=minf(over*26.0,9.0)*authority*side
	s.omega+=moment*sd
	s.v_long=clampf(s.v_long,-12.0,150.0)
	s.v_lat=clampf(s.v_lat,-40.0,40.0)
	s.omega=clampf(s.omega,-4.5,4.5)
	a_long=acceleration
	last_lat_accel=(fyf+fyr)/G
	slip_rear=ar_rel
	drifting=clampf(maxf((absf(ar_rel)-0.11)/0.28,(absf(kap_r)/t.kapP-1.0)/4.0),0.0,1.0)

func is_finite_state() -> bool:
	return pos.is_finite() and is_finite(vx) and is_finite(vz) and is_finite(yaw) and is_finite(omega) and is_finite(kap_f) and is_finite(kap_r)

func snapshot() -> Dictionary:
	return {"id":spec.get("id",""),"name":driver_name,"num":num,"nid":nid,"is_player":is_player,"position":position,"pos":pos,"yaw":yaw,
		"vx":vx,"vz":vz,"omega":omega,"speed":speed,"speed_kmh":speed_kmh,"forward_speed":forward_speed,"steer":steer,"throttle":throttle,"brake":brake,
		"rpm":rpm,"rev_frac":rev_frac,"gear":selected_gear(),"manual":manual,"slip":slip,"drifting":drifting,"off_track":off_track,"impact":impact,
		"lap":lap,"laps_done":laps_done,"best_lap":best_lap,"valid_best":valid_best,"validBest":valid_best,"lap_times":lap_times.duplicate(),"lap_invalid":lap_invalid,"finished":finished,"finish_time":finish_time,
		"progress":progress,"drag_distance_m":drag_distance_m,"drag_time_ms":drag_time_ms,"drag_penalty_ms":drag_penalty_ms,"drag_trap_speed_kmh":drag_trap_speed_kmh,"false_start":false_start,
		"thermal":thermal.duplicate(true),"tyre_temp":tyre_temp.duplicate(),"tyre_wear":tyre_wear.duplicate(),"contact":contact.duplicate(),"electric":electric.duplicate(true),"wing_angle":wing_angle,
		"wheel_tyre_temp":wheel_tyre_temp.duplicate(),"wheel_tyre_core":wheel_tyre_core.duplicate(),"wheel_tyre_pressure":wheel_tyre_pressure.duplicate(),"wheel_tyre_wear":wheel_tyre_wear.duplicate(),"wheel_load_ratio":wheel_load_ratio.duplicate()}
