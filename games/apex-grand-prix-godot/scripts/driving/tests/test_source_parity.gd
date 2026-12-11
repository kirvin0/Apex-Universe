extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		failures.append(message)
		push_error(message)

func controls(tick: int) -> Dictionary:
	return {"throttle":1.0 if tick<240 else 0.0 if tick<360 else 0.75 if tick<480 else 0.4,"brake":1.0 if tick>=240 and tick<360 else 0.0,
		"steer":0.24 if tick>=360 else 0.0,"handbrake":tick>=420 and tick<435,"reverse":false}

func run() -> void:
	var Vehicle=load("res://scripts/driving/native_vehicle.gd")
	var Track=load("res://scripts/driving/native_track.gd")
	if not Vehicle.can_instantiate() or not Track.can_instantiate():
		quit(1)
		return
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var reference: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/driving/tests/reference.json"))
	var inputs: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/driving/tests/driver-inputs.json"))
	var max_position_error := 0.0
	var max_speed_error := 0.0
	for test in reference.cases:
		var spec: Dictionary={}
		var raw_track: Dictionary={}
		for entry in catalog.cars:
			if entry.id==test.car: spec=entry
		for entry in catalog.tracks:
			if entry.id==test.track: raw_track=entry
		var track=Track.new(raw_track)
		var car=Vehicle.new(spec,track)
		car.network_stock=true
		var frame: Dictionary=track.at(test.startS)
		car.place_at(frame.x,frame.z,atan2(-frame.tx,frame.tz))
		var recorded: Array=inputs.get(test.get("tier",""),[])
		if test.has("tier") and recorded.size()!=600:
			check(false,"Missing reference input trace for "+str(test.tier))
			continue
		var label := str(test.car)+"/"+str(test.get("tier","pedals"))
		for tick in range(600):
			var input := controls(tick)
			if not recorded.is_empty():
				var sample: Array=recorded[tick]
				input={"throttle":sample[0],"brake":sample[1],"steer":sample[2],"handbrake":bool(sample[3]),"reverse":bool(sample[4])}
			car.step(1.0/60.0,input)
			if (tick+1)%120!=0: continue
			var expected: Dictionary=test.samples[int((tick+1)/120)-1]
			var position_error: float=car.pos.distance_to(Vector3(expected.x,expected.y,expected.z))
			var speed_error := Vector2(car.vx-expected.vx,car.vz-expected.vz).length()
			max_position_error=maxf(max_position_error,position_error)
			max_speed_error=maxf(max_speed_error,speed_error)
			check(position_error<0.35,"%s t=%d position differs from JS by %.6f m"%[label,tick+1,position_error])
			check(speed_error<0.15,"%s t=%d velocity differs from JS by %.6f m/s"%[label,tick+1,speed_error])
			check(absf(wrapf(car.yaw-expected.yaw,-PI,PI))<0.02,"%s heading matches source"%label)
			check(car.gear==int(expected.gear),"%s gearbox matches source"%label)
			check(absf(car.thermal.coolant-expected.coolant)<0.02,"%s thermal model matches source"%label)
			check(absf(car.electric.get("soc",1.0)-expected.soc)<0.0001,"%s battery energy matches source"%label)
			check(absf(car.wing_angle-expected.wing)<0.02,"%s active aero matches source"%label)
		check(car.is_finite_state(),"%s stays finite"%label)
	print("SOURCE PARITY CHECKS: %d, failures: %d, max position %.6f m, max velocity %.6f m/s"%[checks,failures.size(),max_position_error,max_speed_error])
	quit(0 if failures.is_empty() else 1)
