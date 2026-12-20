extends SceneTree
## Repeatable driver inputs on the four-contact race and free-drive solvers.
## No speed or heading correction after placement. Each car has its own fresh tyres.
const Rig = preload("res://tests/physics_06a/rig.gd")
const Ground = Rig.Ground
const DT := Rig.DT
var lab := Rig.new()

func _initialize() -> void:
	call_deferred("run")

func turn(id: String, mode: String, material := -1, tc := -1.0, direction := 1.0) -> Dictionary:
	var road = Rig.Strip.new() if material < 0 else Rig.Yard.new()
	if material >= 0:
		road.surface = material
	var car = lab.create(id, road, 18.0)
	car.is_player = true
	var panel = car.enable_driver_panel()
	car.begin_service({})
	if tc >= 0.0:
		panel.values.tc = tc
	var peak := 0.0
	var settled := 0.0
	var lateral := 0.0
	var spin := 0.0
	var heading := 0.0
	var side_after := 0.0
	var friction := 0.0
	for tick in range(-30, 192):
		var active := tick >= 0 and tick < 72
		var pedal := 0.17
		var turn_input := 0.0
		if active:
			turn_input = 0.35
			pedal = 0.2 if tick < 24 else 1.0
			if mode == "key":
				turn_input = 1.0
			elif mode == "bend":
				turn_input = 0.19
				pedal = 0.28
		var prior: float = car.yaw
		car.step(DT, {"steer":direction * turn_input, "throttle":pedal})
		heading += angle_difference(prior,car.yaw)
		var beta := rad_to_deg(atan2(absf(car.lateral_speed),maxf(2.5,absf(car.forward_speed))))
		peak = maxf(peak,beta)
		if active:
			lateral += absf(car.last_lat_accel)/72.0
			spin = maxf(spin,absf(car.kap_r))
		if tick == 102:
			side_after = beta
		if tick >= 72 and (beta > 2.0 or absf(car.omega) > 0.12):
			settled = (tick-71)*DT
		for wheel in car.dynamics.wheels:
			if wheel.normal <= 0.001:
				continue
			var use := Vector2(wheel.fx / (wheel.normal*wheel.mu.x),wheel.fy / (wheel.normal*wheel.mu.y))
			friction = maxf(friction,use.length())
	lab.expect(car.is_finite_state() and friction <= 1.0001, id+" friction ellipse")
	return {"peak":peak,"after":side_after,"settled":settled,"g":lateral,"spin":spin,"yaw":heading,"v":car.forward_speed}

# A short wet verge under just one side of the car. Ground sampling and
# tread drying use the same path as a Valley drive.
class Verge extends Rig.Yard:
	func base_material(point:Vector2, patch:Rig.Ground.Patch) -> void:
		var cover := smoothstep(-0.4,0.4,point.x)*smoothstep(4.0,5.0,point.y)*(1.0-smoothstep(14.0,15.0,point.y))
		patch.material(Ground.ROAD,Ground.WET,cover,0.0,1.0,0.0)

func shoulder(id:String) -> void:
	var car = lab.create(id,Verge.new(),17.0)
	var split := false
	var recovery := false
	var peak := 0.0
	for tick in 160:
		car.step(DT,{"throttle":0.60 if tick < 60 else 0.15})
		var left = car.wheels[0]
		var right = car.wheels[1]
		if left.patch.ground != right.patch.ground and left.mu.x < right.mu.x*0.85:
			split = true
		if split and left.patch.ground == Ground.ROAD and left.water_film > right.water_film:
			recovery = true
		peak = maxf(peak,absf(car.slip))
	lab.rows[id+"/verge"] = [peak,car.slip,car.pos.z]
	lab.expect(split and recovery and peak < 0.2 and absf(car.slip) < 0.04 and car.pos.z > 30.0,id+" split surface and return")

func parking(id:String) -> void:
	var car = lab.create(id,Rig.Strip.new(),2.5)
	var scrub := 0.0
	var rebound := 0.0
	var lock := 0.0
	for tick in 120:
		car.step(DT,{"steer":1.0 if tick<72 else 0.0,"throttle":0.11})
		if tick>=48 and tick<72:
			for wheel in car.dynamics.wheels:
				scrub = maxf(scrub,absf(wheel.sideways))
			lock = car.steer
		if tick>=96:
			rebound = maxf(rebound,absf(car.last_lat_accel))
	lab.rows[id+"/parking"] = [scrub,rebound,lock]
	lab.expect(lock>0.5 and scrub<0.24 and rebound<0.18,id+" parking without scrubbing or oscillation")

func steering_centre(id:String) -> void:
	# Release from a previous turn for a second, then give a 100 ms tap
	# at 130 km/h. The sign of a sub-microradian residual must not change
	# the response once the car is running straight.
	var rack = lab.create(id,Rig.Strip.new()).dynamics
	rack.dt = DT
	var speed := 130.0/3.6
	var target := Rig.Car.max_steer_angle(lab.fleet[id].phys,speed)
	for direction in [-1.0,1.0]:
		var straight := 0.0
		var returned : float = -direction*target
		for i in 60:
			returned = rack.steer(returned,0.,speed,0.)
		lab.expect(absf(returned)<0.000001,id+" return to centre")
		for i in 6:
			straight = rack.steer(straight,direction*target,speed,0.)
			returned = rack.steer(returned,direction*target,speed,0.)
			lab.expect(absf(straight-returned)<0.00001,id+" consistent tap after release")
		var catch : float = rack.steer(0.,direction*target,speed,direction*2.5)
		lab.expect(absf(catch)>absf(rack.steer(0.,direction*target,speed,0.)),id+" fast correction in a slide")

func transitions(id:String) -> void:
	for name in ["lane","trail"]:
		var car = lab.create(id,Rig.Strip.new(),24.0)
		car.is_player = true
		car.enable_driver_panel()
		car.begin_service({})
		var peak := 0.0
		var reversal := false
		var initial := 0.0
		for i in range(-30,168):
			var action := {"throttle":0.17}
			if i>=0:
				if name=="lane" and i<32:
					action = {"steer":1.0 if i<16 else -1.0,"throttle":1.0}
				if name=="trail" and i<72:
					action = {"steer":0.40,"brake":0.5 if i<42 else 0.0}
			car.step(DT,action)
			if i==0:initial=car.steer
			if i>=16 and i<=22 and car.steer<0.0:reversal=true
			peak=maxf(peak,absf(car.slip))
		lab.rows[id+"/"+name]=[rad_to_deg(peak),initial,car.forward_speed]
		if name=="lane":
			lab.expect(initial>0.0 and initial<0.03 and reversal,id+" progressive lock with prompt countersteer")
		lab.expect(peak<deg_to_rad(10.0) and absf(car.slip)<0.02 and car.forward_speed>8.0,id+" "+name+" recovery")

func corner_limits() -> void:
	# Same driver and vehicle. Vary only the road or the condition of the rubber.
	for state in ["stock","soft","worn","hot","pressure","wet","gravel"]:
		var road := Rig.Yard.new()
		if state=="wet":road.surface=Ground.WET
		if state=="gravel":road.surface=Ground.GRAVEL
		var car = lab.create("aurora",road,22.0)
		if state=="soft":car.setup.compound="soft"
		if state=="worn":car.wheel_tyre_wear.fill(0.7)
		if state=="hot":car.wheel_tyre_temp.fill(146.0)
		if state=="pressure":
			car.setup.values.pressureF=36.0
			car.setup.values.pressureR=36.0
		var force := 0.0
		for i in 60:
			car.step(DT,{"throttle":0.24,"steer":0.55})
			if i>=24:force+=absf(car.last_lat_accel)/36.0
		lab.rows["capacity/"+state]=force
	var stock:float=lab.rows["capacity/stock"]
	lab.expect(lab.rows["capacity/soft"]>stock,"soft tyre response")
	for state in ["worn","hot","pressure","wet","gravel"]:
		lab.expect(lab.rows["capacity/"+state]<stock*0.96,state+" must reduce cornering")
	lab.expect(lab.rows["capacity/gravel"]<lab.rows["capacity/wet"],"loose gravel vs wet road")

func run() -> void:
	corner_limits()
	for id in lab.fleet:
		parking(id)
		steering_centre(id)
		transitions(id)
		var exit := turn(id,"exit")
		var bend := turn(id,"bend")
		var key := turn(id,"key")
		var mirror := turn(id,"exit",-1,-1.0,-1.0)
		lab.rows[id] = [exit,bend,key]
		lab.expect(exit.peak < 9.0 and exit.after < 4.0 and exit.settled < 0.75,id+" dry exit")
		lab.expect(exit.g > 0.55 and exit.yaw > 0.42 and exit.v > 12.0,id+" retain cornering and drive")
		lab.expect(key.peak < 12.0 and key.after < 5.0,id+" digital exit")
		lab.expect(bend.peak < 3.0 and bend.g > 0.35,id+" quiet bend")
		lab.expect(absf(mirror.yaw+exit.yaw)<0.002 and absf(mirror.peak-exit.peak)<0.1,id+" left/right")
	for id in ["nord","tempest","kerbside","volt"]:
		shoulder(id)
	for id in ["tempest","pinnacle","cinder"]:
		var raw := turn(id,"exit",-1,0.0)
		var full := turn(id,"exit",-1,1.0)
		lab.rows[id+"/tc"] = [raw,full]
		lab.expect(raw.peak > 15.0 and raw.spin > full.spin and full.peak < 8.0,id+" TC off / full")
		var on_road := turn(id,"exit",Ground.ROAD)
		lab.expect(absf(on_road.peak-lab.rows[id][0].peak)<0.5,id+" valley road parity")
	lab.finish(self)
