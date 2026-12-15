extends SceneTree
## Same inputs, powertrain, heat and time base as the interactive workshop.
const Bench = preload("res://scripts/engineering/native_bench.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for car in catalog.cars:
		var id: String = car.id
		for mode in ["pull","gearing","brakes","vehicle"]:
			var b = Bench.new(car,{},{"mode":mode,"manual":true})
			if not b.frame().get("manual",false):
				push_error("No manual stand for "+id+" "+mode)
				quit(1)
				return
			var initial: Dictionary = b.step(.5)
			check(initial.throttle==0 and initial.speedKmh==0 and initial.powerKw==0,id+" idle")
			b.set_pedals(1,0)
			var loaded: Dictionary = b.step(2)
			var sensor := "motor" if id=="volt" else "coolant"
			if mode=="brakes":
				check(loaded.speedKmh>30 and loaded.gear==0,id+" rollers")
				b.set_pedals(0,1)
				var brake: Dictionary = b.step(.25)
				check(brake.speedKmh<loaded.speedKmh and brake.brakeForceN>0 and brake.thermal.brakes>25,id+" braking")
				check(absf(brake.brakeForceN-brake.brakeForceFrontN-brake.brakeForceRearN)<.01,id+" bias")
				var rest: Dictionary=b.step(8)
				check(rest.speedKmh==0 and rest.brakeForceN==0 and b.step(4).thermal.brakes<rest.thermal.brakes,id+" stopped")
				b.set_pedals(1,0)
				b.step(5)
				b.set_pedals(1,1)
				var cold: Dictionary=b.step(.3)
				check(b.set_live_values({"brakeBias":65.0}) and not b.set_live_values({"brakeForce":200.0}),id+" live brake setup")
				var warm: Dictionary=b.step(3)
				check(absf(warm.brakeForceFrontN/warm.brakeForceN-.65)<.001 and warm.thermal.brakes>cold.thermal.brakes,id+" bias preserves heat")
				var faded: Dictionary=b.step(45)
				check(faded.thermal.brakeFactor<1 and faded.brakeForceN<cold.brakeForceN,id+" brake fade")
				b.set_pedals(0,0)
				check(b.step(30).thermal.brakeFactor>faded.thermal.brakeFactor,id+" brake recovery")
			else:
				check(loaded.rpm>initial.rpm and loaded.powerKw>0 and loaded.thermal[sensor]>25,id+" load")
				if mode!="pull" and id!="volt":
					check(b.shift(1) and not b.shift(1),id+" single shift")
					var cut: Dictionary=b.step(.04)
					check(cut.shifting and cut.torqueNm==0,id+" power cut")
					check(cut.selectorGear>1 and cut.selectorGear<2 and cut.outputRpm>0,id+" selector travel")
					var next: Dictionary=b.step(.13)
					check(next.gear==2 and next.rpm<loaded.rpm and next.speedKmh>loaded.speedKmh*.96,id+" matching rpm")
					b.step(10)
					check(not b.shift(-1),id+" over-rev lock")
					b.set_pedals(0,1)
					b.step(4)
					check(b.shift(-1) and b.step(.25).gear==1,id+" downshift after braking")
				else:
					check(not b.shift(1),id+" fixed gear")
				b.set_pedals(0,0)
				var coast: Dictionary=b.step(1)
				check(coast.throttle<.001 and coast.rpm<b.model.redline,id+" lift")
				if mode=="pull":
					check(coast.thermal.gearbox==25 and coast.thermal.clutch==25,id+" isolated motor")
				elif id=="volt":
					check(coast.regenKw>0 and b.samples[-1].regenKw>0,id+" recovery on lift")
			b.reset()
			check(b.elapsed==0 and b.samples.size()==1 and b.frame().thermal.brakes==25 and b.frame().throttle==0,id+" reset")
		var hot = Bench.new(car,{},{"mode":"pull","manual":true})
		hot.set_pedals(1,0)
		var stress: Dictionary = hot.step(115)
		check(stress.thermal.powerFactor<1 and not stress.finished and hot.samples.size()<=201,id+" thermal derating")
		hot.set_pedals(0,0)
		check(hot.step(100).thermal.powerFactor>stress.thermal.powerFactor,id+" recovery")
		print(id, " power factor at 115 s: ", stress.thermal.powerFactor)
	var a = Bench.new(catalog.cars[0],{},{"mode":"gearing","manual":true})
	var b = Bench.new(catalog.cars[0],{},{"mode":"gearing","manual":true})
	for rig in [a,b]: rig.set_pedals(.73,0)
	a.step(8)
	for n in 240: b.step(1.0/30)
	check(a.ticks==b.ticks and a.thermal==b.thermal and a.samples==b.samples,"Fixed time step")
	print("MANUAL ROLLER ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
