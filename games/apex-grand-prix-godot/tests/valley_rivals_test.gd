extends SceneTree
# Stock + fully upgraded garage, shared grid and real input-only road runs.
const Rival=preload("res://scripts/roam/valley_rival.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const World=preload("res://scripts/roam/blackstone.gd")
const Book=preload("res://scripts/roam/trials.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Tune=preload("res://scripts/domain/native_tuning.gd")
const DT=1./60.
var catalog:Dictionary
var checks:=0
var failures:=0
var world:=World.new()

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		failures+=1

func upgraded(stock:Dictionary)->Dictionary:
	var setup:=Tune.factory_setup(stock)
	for key in setup.installed:setup.installed[key]=3
	for key in setup.components:
		if stock.powertrain.electric and key in ["clutch","induction"]:continue
		setup.components[key]=2
	var tuned:=Tune.tuned_car(stock,setup.installed)
	tuned.setup=setup
	tuned.powertrain=Tune.drivetrain(tuned,setup)
	return tuned

func garage(career):
	var initial:=JSON.stringify(catalog.cars)
	for factory in catalog.cars:
		var cars:=[]
		for car in [factory,upgraded(factory)]:
			var before:=JSON.stringify(car)
			var pool:={}
			for sprint in [false,true]:pool[sprint]=Rival.shortlist(catalog,car,sprint)
			var target:float=Tune.forecast(car,car.setup).topKmh
			for key in Rival.DUELS:
				var entry:Array=Book.PEOPLE[Book.EVENTS[key][5]]
				var opponent:=Rival.grid(catalog,car,key,career.car(entry[1]),pool)
				var tol:=.065 if key in ["roll","catch","draft"] else .095 if key=="grand" else .15
				var top:float=Tune.forecast(opponent,opponent.setup).topKmh
				var id:="%s %s vs %s"%[key,car.id,opponent.id]
				check(absf(top/target-1.)<=tol and opponent.id!="traccia","Pace bracket "+id)
				check(opponent.setup.installed==car.setup.installed and opponent.setup.compound==car.setup.compound,"Installed tiers "+id)
				if opponent.powertrain.electric:
					check(opponent.setup.components.get("clutch",0)==0 and opponent.setup.components.get("induction",0)==0,"EV parts "+id)
				if not cars.has(opponent.id):cars.append(opponent.id)
			check(before==JSON.stringify(car),"Do not mutate "+car.id)
		print("GRID ",factory.id," ",cars)
	check(initial==JSON.stringify(catalog.cars),"Catalog remains untouched")
	var seats:={"rows":{"3":{"car":"pinnacle"},"1":{"car":"nord"},"4":{"car":"aurora"}}}
	check(Rival.room_reference(catalog,seats).id=="nord","Use starters, independent of order")
	check(Rival.room_reference(catalog,{"rows":{"1":{}}}).is_empty(),"Old relay snapshot")
	check(Rival.level("unknown")==1,"Default for old settings")

func run(key:String,tier:String,slot:String)->float:
	var store=Profile.new(catalog)
	store.path="user://rival-%d.json"%Time.get_ticks_usec()
	if slot!="aurora":store.data.ownedCars.append(slot)
	var sim=Drive.new()
	if not sim.start_profile(world,store,Career.new(catalog,store.data),slot,world.spawn("works"),{"difficulty":tier}):
		check(false,"Start "+slot)
		return INF
	var t=sim.journey.tour
	t.enabled=true
	check(t.difficulty==tier,"Forward difficulty")
	if not t.enter(sim,key):
		check(false,"Enter "+key)
		return INF
	var bot=t.peer
	var pilot=t.pilot
	check(pilot is Rival and not is_same(sim.player.spec,bot.spec),"Own attended vehicle")
	if bot.spec.id==slot:check(bot.paint_index!=sim.player.paint_index,"Distinct paint")
	# Pace test only. Keep the player parked away from the racing line.
	# No modification of the rival's pose, velocity, control or physics.
	sim.player.place_at(-1800.,100.,0.)
	t.countdown=0.
	var hits:=0
	for i in int(t.course.limit*60.):
		t.time+=DT
		world.seconds+=DT
		t.advance_peer(sim.player,DT)
		if bot.wall_impact>.55:hits+=1
		if is_finite(t.peer_finish):break
	var elapsed:float=t.peer_finish
	print("RUN %s %s %s vs %s %.2fs top %.1fkm/h impacts %d"%[slot,key,tier,bot.spec.id,elapsed,pilot.highest*3.6,hits])
	check(is_finite(elapsed) and hits==0,"Clean finish "+key+" "+tier+" "+slot)
	check(t.result.is_empty(),"No award before player finish")
	t.clear()
	return elapsed

func duel():
	var store=Profile.new(catalog)
	store.path="user://duel-%d.json"%Time.get_ticks_usec()
	var sim=Drive.new()
	if not sim.start_profile(world,store,Career.new(catalog,store.data),"aurora",world.spawn("works"),{"difficulty":"insane"}):
		check(false,"Start a head-to-head run")
		return
	var t=sim.journey.tour
	t.enabled=true
	if not t.enter(sim,"catch"):
		check(false,"Enter a head-to-head run")
		return
	var player=preload("res://scripts/roam/line_driver.gd").new().lay(t.course.line,70.,7.9)
	var rival=t.pilot
	var maximum:float=rival.maximum
	var room:=false
	var close:=false
	for frame in 4200:
		sim.step(DT,player.controls(sim.player))
		if t.id=="":break
		if absf(rival.lane_offset)>2.35:room=true
		if absf(rival.lead_at(t.pos(sim.player)))<3.:close=true
	check(close and room and not t.bumps,"Overtake alongside a live rival, no penalty")
	check(t.result.get("won",false) and t._state.lead>=1.5,"Expert catch is winnable without contact")
	check(rival.maximum==maximum,"A close pass must not alter top speed")
	print("DUEL ",t.result," hits ",t.bumps)
	t.clear()

func passing():
	var store=Profile.new(catalog)
	store.path="user://pass-%d.json"%Time.get_ticks_usec()
	var sim=Drive.new()
	if not sim.start_profile(world,store,Career.new(catalog,store.data),"aurora",world.spawn("works"),{"difficulty":"insane"}):
		check(false,"Start a passing run")
		return
	var t=sim.journey.tour
	t.enabled=true
	if not t.enter(sim,"grand"):
		check(false,"Enter a passing run")
		return
	var slow=preload("res://scripts/roam/line_driver.gd").new().lay(t.course.line,18.,3.45)
	var behind:bool=(t.pos(t.peer)-t.pos(sim.player)).dot(t.course.line[0].direction_to(t.course.line[1]))<0.
	for frame in 900:
		sim.step(DT,slow.controls(sim.player))
	check(behind and t.pilot.along>slow.along+15. and t.bumps==0,"Faster rival overtakes the moving player cleanly")
	t.clear()

func _initialize():
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	if not world.open(false):quit(1);return
	var store=Profile.new(catalog)
	var career=Career.new(catalog,store.data)
	garage(career)
	var seat=preload("res://traccia/spec.gd").build()
	var rival=Rival.grid(catalog,seat,"catch",career.car("cinder"))
	check(rival.id=="nord" and preload("res://scripts/roam/tour_log.gd").bracket(career,seat)=="Club","Special driver seat can enter without cloning that car")
	var path:=PackedVector2Array([Vector2(0,0),Vector2(0,30),Vector2(8,30),Vector2(8,0)])
	var pilot:=Rival.new()
	pilot.lay(path)
	pilot.along=43.
	check(pilot.lead_at(Vector2(0,5))< -35. and pilot.lead_at(Vector2(8,5))>15.,"Lead follows the hairpin, not the car's facing")
	if not OS.get_cmdline_user_args().has("--garage-only"):
		for key in ["catch","chase"]:
			var last:=INF
			for tier in Rival.LEVELS:
				var elapsed:=run(key,tier,"aurora")
				check(elapsed<last-.4,"Distinct pace "+tier+" "+key)
				last=elapsed
		duel()
		passing()
		if OS.get_cmdline_user_args().has("--fleet"):
			for car in catalog.cars:
				if car.id!="aurora":
					run("catch","insane",car.id)
					run("chase","insane",car.id)
	print("VALLEY RIVALS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
