class_name NativeThermal
extends RefCounted

# Deterministic reservoir model from engineering.js and energy accounting from
# electric-drive.js. Temperatures are simulated game telemetry, in Celsius.
const SENSORS := ["coolant","oil","gearbox","clutch","brakes","damperF","damperR","motor","inverter"]
const HOT := {"coolant":118.0,"oil":142.0,"gearbox":135.0,"clutch":205.0,"brakes":620.0,"damperF":118.0,"damperR":118.0,"motor":130.0,"inverter":105.0}
const HEAT_FACTORS := {"aurora":1.02,"veloce":1.06,"nord":1.04,"kerbside":0.94,"tempest":1.03,"pinnacle":1.08,"cinder":1.12,"volt":0.97,"stratos":0.98,"apex-gt":0.96}

static func create(ambient: float = 25.0) -> Dictionary:
	var state := {"time":0.0,"powerFactor":1.0,"brakeFactor":1.0,"damperFactor":1.0}
	for key in SENSORS: state[key]=clampf(ambient,-30.0,60.0)
	return state

static func _fade(temperature: float,threshold: float,span: float,minimum: float) -> float:
	return clampf(1.0-maxf(0.0,temperature-threshold)/span,minimum,1.0)

static func _factors(state: Dictionary,electric: bool) -> void:
	state.powerFactor = minf(_fade(state.motor,130.0,95.0,0.4),_fade(state.inverter,105.0,70.0,0.4)) if electric else minf(minf(_fade(state.coolant,118.0,100.0,0.4),_fade(state.oil,142.0,120.0,0.4)),_fade(state.clutch,205.0,160.0,0.55))
	state.powerFactor=minf(state.powerFactor,_fade(state.gearbox,135.0,140.0,0.65))
	state.brakeFactor=_fade(state.brakes,620.0,650.0,0.5)
	state.damperFactor=_fade(maxf(state.damperF,state.damperR),118.0,160.0,0.65)

static func _reservoir(state: Dictionary,key: String,ambient: float,heat: float,conductance: float,dt: float) -> void:
	var start := clampf(float(state.get(key,ambient)),ambient,1100.0)
	var equilibrium := ambient+heat/conductance
	state[key]=clampf(equilibrium+(start-equilibrium)*exp(-conductance*dt),ambient,1100.0)

static func step(state: Dictionary,spec: Dictionary,effects: Dictionary,input: Dictionary,dt: float) -> void:
	if not is_finite(dt) or dt<=0.0: return
	var elapsed := minf(dt,30.0)
	var ambient := clampf(float(input.get("ambient",25.0)),-30.0,60.0)
	var rpm := clampf(float(input.get("rpmFraction",0.0)),0.0,1.2)
	var throttle := clampf(float(input.get("throttle",0.0)),0.0,1.0)
	var speed := clampf(absf(float(input.get("speedKmh",0.0))),0.0,450.0)
	var brake := clampf(float(input.get("brake",0.0)),0.0,1.0)
	var slip := clampf(absf(float(input.get("slip",0.0))),0.0,2.0)
	var road := clampf(float(input.get("roadLoad",0.0)),0.0,2.0)
	var electric: bool = spec.get("id","")=="volt" or float(spec.get("batteryKwh",0.0))>0.0
	var heat_factor := float(spec.get("engineering",{}).get("thermal",{}).get("heatFactor",HEAT_FACTORS.get(spec.get("id","aurora"),1.02)))
	var requested_work := throttle*(0.3+0.7*rpm)*float(effects.get("heat",1.0))*heat_factor
	var air := minf(2.5,speed/120.0)
	var flow := (0.18+0.65*air)*float(effects.get("cooling",1.0))+0.3*float(effects.get("fanCooling",1.0))*float(input.get("fanRatio",1.0))
	var steps := int(ceil(elapsed/0.1))
	var h := elapsed/steps
	_factors(state,electric)
	for _i in range(steps):
		var work: float=requested_work*state.powerFactor
		_reservoir(state,"coolant",ambient,(0.95 if electric else 2.5)*work+(0.0 if electric else 0.14*rpm),0.025*flow,h)
		_reservoir(state,"oil",ambient,0.0 if electric else 1.7*work+0.1*rpm,0.015*(0.25+0.75*flow),h)
		_reservoir(state,"gearbox",ambient,(0.65*work+0.16*rpm)*float(effects.get("efficiency",1.0)),0.011*(0.5+0.45*air)*float(effects.get("gearCooling",1.0)),h)
		_reservoir(state,"clutch",ambient,0.0 if electric else 0.22*work+1.65*throttle*slip,0.012*(0.5+0.4*air)*float(effects.get("clutchCooling",1.0)),h)
		_reservoir(state,"brakes",ambient,brake*speed*0.2,0.016*(1.0+air*1.35)*float(effects.get("brakeCooling",1.0)),h)
		_reservoir(state,"damperF",ambient,road*(0.12+speed/120.0)*3.2,0.014*(1.0+air*0.4)*float(effects.get("damperCooling",1.0)),h)
		_reservoir(state,"damperR",ambient,road*(0.12+speed/120.0)*(3.1+slip*0.3),0.014*(1.0+air*0.4)*float(effects.get("damperCooling",1.0)),h)
		_reservoir(state,"motor",ambient,2.4*work if electric else 0.0,0.022*flow,h)
		_reservoir(state,"inverter",ambient,1.5*work if electric else 0.0,0.022*flow,h)
		_factors(state,electric)
	state.time+=elapsed

static func electric_state(capacity_kwh: float) -> Dictionary:
	var capacity := maxf(0.001,capacity_kwh)*3600000.0
	return {"capacityJ":capacity,"energyJ":capacity,"soc":1.0,"packC":29.0,"limitKw":0.0,"driveKw":0.0,"regenKw":0.0}

static func electric_demand(ev: Dictionary,motor: Dictionary,speed: float,throttle: float,brake: float,setup: Dictionary,network_stock: bool) -> Dictionary:
	var heat := 1.0-0.65*clampf((ev.packC-53.0)/17.0,0.0,1.0)
	var charge := clampf(ev.soc/0.085,0.0,1.0)
	var limit := 1.0 if network_stock else minf(heat,charge)
	var nominal_w: float=motor.peakTorque*0.42*motor.redline*PI/30.0*motor.ecu*motor.efficiency
	ev.limitKw=nominal_w*limit/(0.89*1000.0)
	var pedal := pow(throttle,100.0/maxf(1.0,float(setup.get("pedalMap",100.0))))
	var strength := float(setup.get("regen",60.0))/100.0
	var accepts := clampf((1.0-ev.soc)/0.004,0.0,1.0)*(1.0-clampf((ev.packC-50.0)/18.0,0.0,1.0))
	var fade := clampf((speed-1.8)/5.5,0.0,1.0)
	var force_cap := minf(3000.0,145000.0*accepts/(0.74*maxf(2.0,speed)))
	var lift: float=0.0 if network_stock else force_cap/motor.mass*0.62*strength*(1.0-clampf(throttle/0.1,0.0,1.0))*fade
	var braking := maxf(brake,lift)
	var regen: float=0.0 if throttle>0.1 else minf(braking,force_cap/motor.mass*strength*fade)
	return {"limit":limit,"pedal":pedal,"braking":braking,"regen":regen}

static func step_electric(ev: Dictionary,mass: float,drive_a: float,regen_a: float,front_a: float,rear_a: float,v0: float,v1: float,dt: float) -> void:
	var speed := absf((v0+v1)*0.5)
	var contact_power := mass*(front_a+rear_a)*signf(v0)*speed
	var traction_w := minf(absf(drive_a)*mass*speed,maxf(0.0,contact_power)) if drive_a*v0>=0.0 else 0.0
	var removed_j := maxf(0.0,0.5*mass*(v0*v0-v1*v1))
	var brake_w := minf(minf(regen_a*mass*speed,maxf(0.0,-contact_power)),removed_j/dt)
	var draw_w := traction_w/0.89+620.0
	var recover_w := minf(minf(brake_w*0.74,145000.0),(ev.capacityJ-ev.energyJ)/dt)
	ev.energyJ=clampf(ev.energyJ+(recover_w-draw_w)*dt,0.0,ev.capacityJ)
	ev.soc=ev.energyJ/ev.capacityJ
	ev.driveKw+=draw_w*dt/1000.0
	ev.regenKw+=recover_w*dt/1000.0
	var heat_w := draw_w-traction_w+brake_w-recover_w
	ev.packC+=(heat_w*0.44-(ev.packC-24.0)*(55.0+speed*3.2))*dt/385000.0

static func wing_drag_factor(angle: float) -> float:
	return 1.0+(angle-10.0)*0.008+(angle*angle-100.0)*0.00025

static func adaptive_wing(base: float,authority: float,current: float,speed: float,steer: float,brake: float,dt: float) -> float:
	var fast := clampf((speed-23.0)/29.0,0.0,1.0)
	var corner := clampf(absf(steer)/0.13,0.0,1.0)
	var braking := clampf((brake-0.35)/0.60,0.0,1.0)
	var target := clampf(base+fast*(-2.5*(1.0-corner)+3.0*corner+5.5*braking)*authority/100.0,0.0,20.0)
	return lerpf(current,target,1.0-exp(-4.2*dt))
