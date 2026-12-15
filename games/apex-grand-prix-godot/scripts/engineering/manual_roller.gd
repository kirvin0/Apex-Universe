extends RefCounted
## Driver-operated dynamometer. Rotation in rpm, roller speed in m/s.
## Only the workshop owns this transient state. Never write it into a setup.
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")

var mode: String
var rpm: float
var speed := 0.0
var gear := 1
var target_gear := 1
var shift_left := 0.0
var shift_duration := 0.0
var shift_start := 0.0
var shift_from := 1
var locked_time := 0.0
var pedals := Vector2.ZERO
var gas := 0.0
var brake := 0.0
var limiter := false
var electric := {}
var regen_kw := 0.0

func _init(program: String, motor: Dictionary, spec: Dictionary) -> void:
	mode = program
	if mode in ["brakes","pull"]: gear = 0
	target_gear = gear
	rpm = 0.0 if mode=="brakes" else float(motor.idle)
	if motor.electric and mode in ["gearing","vehicle"]:
		electric = Thermal.electric_state(spec.get("batteryKwh",82.0))

func shift(direction: int, motor: Dictionary) -> bool:
	if gear==0 or abs(direction)!=1 or shift_left>0 or motor.electric: return false
	var next := gear+direction
	if next<1 or next>motor.gears: return false
	if Tuning.rpm_at(motor,speed,next)>motor.redline:
		locked_time = 1.25
		return false
	locked_time = 0
	shift_start = rpm
	shift_from = gear
	shift_duration = motor.effects.shiftTime
	shift_left = shift_duration
	target_gear = next
	return true

func _torque(motor: Dictionary, heat: Dictionary) -> float:
	if mode=="brakes": return 0.0
	if shift_left>0 and (not heat.has("clutchSlip") or gear!=target_gear): return 0.0
	var demand := gas
	if shift_left>0: demand *= smoothstep(.72,1,1-shift_left/shift_duration)
	if not electric.is_empty():
		demand = electric.get("pedal",0.0)*electric.get("limit",1.0)
	# Match the resisting load near the limiter instead of alternating between
	# full and zero torque on successive display frames.
	if limiter and gear>0:
		var resistance: float = motor.drag*speed*speed+motor.rolling
		var maintain: float = resistance*motor.radius/(motor.ratios[gear-1]*motor.final*motor.efficiency)
		return minf(maintain,Tuning.torque_at(motor,rpm)*demand*heat.powerFactor)
	return Tuning.torque_at(motor,rpm)*demand*heat.powerFactor

func advance(dt: float, motor: Dictionary, spec: Dictionary, values: Dictionary, heat: Dictionary) -> void:
	gas = move_toward(gas,pedals.x,dt*6.0)
	brake = move_toward(brake,pedals.y,dt*8.0)
	locked_time = maxf(0,locked_time-dt)
	if mode=="pull":
		# Shaft dyno with a progressive absorber and a flywheel. S loads the
		# absorber, never the wheel brakes. No gearbox or road speed here.
		var revs := inverse_lerp(motor.idle,motor.redline,rpm)
		var torque := _torque(motor,heat)
		var drag: float = motor.peakTorque*(revs*(.10+.47*revs)+brake*.93)
		var inertia: float = maxf(.21,motor.peakTorque*.0022)
		rpm = clampf(rpm+(torque-drag)*dt*30.0/(PI*inertia),motor.idle,motor.redline)
		limiter = rpm>=motor.redline and gas>.8
		return
	var demand: float = brake * spec.phys.brake * values.brakeForce*.01 * heat.brakeFactor
	if mode=="brakes":
		# The motorised rollers can drive against the pads for a fade test.
		# When W is released, braking and rolling resistance stop the fixture.
		var drive: float = gas*maxf(16.0,spec.phys.brake*1.10+3.2)
		speed = clampf(speed+(drive-demand-.25-speed*.012)*dt,0,250.0/3.6)
		return
	var old_speed := speed
	var regen := 0.0
	if not electric.is_empty():
		var ev := Thermal.electric_demand(electric,motor,speed,gas,demand,values,false)
		electric.merge(ev,true)
		regen = ev.regen
		demand = ev.braking
	if speed < Tuning.speed_at(motor,motor.redline,gear)*.996: limiter = false
	var drive_force: float = _torque(motor,heat)*motor.ratios[gear-1]*motor.final*motor.efficiency/motor.radius
	var resistance: float = motor.rolling+motor.drag*speed*speed
	if not motor.electric and shift_left<=0:
		resistance += (1.0-gas)*motor.mass*.85*rpm/motor.redline
	var accel: float = (drive_force-resistance)/motor.mass-demand
	speed = clampf(speed+accel*dt,0,Tuning.speed_at(motor,motor.redline,gear))
	var shaft := Tuning.rpm_at(motor,speed,target_gear)
	var coupled := maxf(motor.idle,shaft)
	if shift_left>0:
		shift_left = maxf(0,shift_left-dt)
		rpm = lerpf(shift_start,coupled,smoothstep(0,1,1-shift_left/shift_duration))
		if heat.has("clutchSlip"):
			var progress := 1-shift_left/shift_duration
			rpm = lerpf(shift_start,coupled,smoothstep(.12,.79,progress))
			if progress>=.72: gear=target_gear
		if shift_left==0: gear=target_gear
	else:
		rpm = minf(motor.redline,coupled*(1+float(heat.get("clutchSlip",0))))
	limiter = rpm>=motor.redline*.9999 and gas>.8
	if not electric.is_empty():
		electric.driveKw = 0.0
		electric.regenKw = 0.0
		Thermal.step_electric(electric,motor.mass,drive_force/motor.mass,regen,accel,0,old_speed,speed,dt)
		regen_kw = electric.regenKw/dt

func point(motor: Dictionary, heat: Dictionary, ambient: float) -> Dictionary:
	var torque := _torque(motor,heat)
	var power := torque*rpm*PI/30000.0
	var wheel_power: float = 0.0 if gear==0 else power*motor.efficiency
	var stage := "idle"
	if shift_left>0: stage="shifting"
	elif limiter: stage="limit"
	elif brake>.02: stage="braking" if mode!="pull" else "absorber"
	elif gas>.02: stage="driving"
	elif speed>1: stage="rolling"
	var slip := 0.0
	if not motor.electric and gear>0:
		slip = 1.0 if shift_left>0 else maxf(0,1.0-Tuning.rpm_at(motor,speed,gear)/motor.idle)
	var input := {"rpmFraction":rpm/motor.redline,"throttle":gas if mode!="brakes" else 0.0,
		"speedKmh":speed*3.6,"brake":brake if mode!="pull" else 0.0,"slip":slip,"roadLoad":0.0,"ambient":ambient}
	var progress := 1-shift_left/maxf(.001,shift_duration)
	var selector := lerpf(shift_from,target_gear,smoothstep(.12,.79,progress))
	var output := {"manual":true,"input":input,"rpm":rpm,"gear":gear,"targetGear":target_gear,
		"shiftFrom":shift_from,"shiftProgress":progress,"gearCount":motor.gears,"selectorGear":selector,"outputRpm":speed*motor.final*60.0/(TAU*motor.radius) if gear>0 else 0.0,
		"shiftLeft":shift_left,"shifting":shift_left>0,"locked":locked_time>0,"stage":stage,
		"pedalGas":gas,"pedalBrake":brake,"powerKw":power,"powerHp":power/Tuning.KW_PER_METRIC_HP,
		"wheelPowerKw":wheel_power,"wheelPowerHp":wheel_power/Tuning.KW_PER_METRIC_HP,
		"torqueNm":torque,"suspensionPhase":0.0,"steer":0.0,"regenKw":regen_kw}
	output.merge(input)
	return output
