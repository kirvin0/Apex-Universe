extends SceneTree
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
const Book=preload("res://scripts/roam/trials.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const Log=preload("res://scripts/roam/tour_log.gd")
const Tour=preload("res://scripts/roam/tour.gd")
var failed:=0
var checks:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",label)
func _initialize():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var profile=Profile.new(catalog)
	profile.path="user://tour-%s.json"%Time.get_ticks_usec()
	var career=Career.new(catalog,profile.data)
	var w=Map.new()
	if not w.open(false):quit(1);return
	var s=Drive.new()
	if not s.start_profile(w,profile,career,"aurora",w.spawn("works")):quit(1);return
	var t=s.journey.tour
	t.enabled=true
	var trip=s.journey
	# Optional full-length regression with two vehicles, using only driving
	# inputs. Run this script with -- --grand-lap to include the slow lap.
	if OS.get_cmdline_user_args().has("--grand-lap"):
		var balance=profile.data.credits
		var fuel=trip.energy.left
		if not t.enter(s,"grand"):quit(1);return
		var driver=Driver.new().lay(t.course.line,36.,5.1)
		for frame in 74000:
			s.step(1./60.,driver.controls(s.player))
			if t.id=="":break
		print("VALLEY LAP ",t.result," fuel spent ",fuel-trip.energy.left," distance ",t.metres)
		expect(t.result.get("won",false) and t.taken.size()==162,"All timing lines and a clean pass")
		expect(t.metres>19000. and trip.energy.left<fuel,"Full distance on the original tank")
		expect(profile.data.credits==balance+2635 and t.result.get("cash")==Vector2i(2635,817),"First victory prize")
		quit(1 if failed else 0)
		return
	expect(t.book.starts.size()==Book.EVENTS.size() and t.book.starts.has("grand"),"all events")
	expect(Log.lap_time(1102407)=="18:22.407","long lap display")
	var full=trip.energy.left
	trip.energy.left=5.
	expect(not t.enter(s,"grand"),"fuel reserve for 19.5 km")
	trip.energy.left=full
	expect(t.book.transfers.size()==4,"four district links")
	for key in t.book.transfers:
		var line:PackedVector2Array=t.book.transfers[key]
		expect(line[-1].distance_to(t.book.starts[key])<68.,"near destination "+key)
		for i in range(1,line.size()):
			expect(line[i-1].distance_to(line[i])<=18.,"continuous transfer "+key)
	t.guide_to("brake",true,"cup")
	expect(t.destination!=t.book.starts.brake and t.destination==t.book.course("brake",true).line[0],"variant start")
	expect(t.route_alt and t.route_cup=="cup","preserve stage and variant")
	t.dismiss("brake")
	expect(t.route=="","cancel recommendation")
	t.clear()
	var old=Log.clean(null)
	expect(old.wins.is_empty() and not old.solo and not old.quiet,"legacy pilot")
	var migrated=Log.clean({"best":{"deck/1/aurora":39851},"wins":{"deck/1":2},"places":{"bays":1},"series":{"industrial":{"stage":1}}})
	var different=Log.award(migrated,"deck",false,"aurora",46200,0.,"",true,false,"C")
	expect(different.record and different.bonus==0,"legacy wins keep medal but allow a first class record")
	expect(migrated.best["deck/1/aurora"]==39851 and migrated.best["deck/1/aurora/C"]==46200,"do not assign a legacy time to a different setup")
	migrated=Log.clean(migrated)
	expect(Log.series_stage("industrial",migrated)=="deck" and Log.open(migrated,"bays"),"legacy stage and discovery persist")
	expect(migrated.best["deck/1/class/C"]==46200 and migrated.wins["deck/1"]==3,"class board reload")
	var deck=t.book.course("deck",false).gates[1]
	expect(not Tour.pass_gate(deck,deck.at-Vector2.RIGHT,deck.at+Vector2.RIGHT,24.),"floor below")
	expect(not Tour.pass_gate(deck,deck.at+Vector2.RIGHT,deck.at-Vector2.RIGHT,30.8),"reverse")
	expect(Tour.pass_gate(deck,deck.at-Vector2.RIGHT,deck.at+Vector2.RIGHT,30.8),"upper")
	for key in Book.EVENTS:
		var old_fuel=trip.energy.left
		var balance=profile.data.credits
		expect(not Log.open(t.data,key) if key in Book.HIDDEN else Log.open(t.data,key),"entry "+key)
		t.data.places[key]=1
		t.dismiss(key)
		var was=s.player.pos
		t.encounter(trip,s.player,.3)
		expect(t.id=="" and s.player.pos==was,"refuse "+key)
		expect(t.enter(s,key),"start "+key)
		expect(not s.request_job("night"),"old job excluded "+key)
		expect(not t.enter(s,key),"duplicate launch "+key)
		t.countdown=0.
		t.time=t.course.limit+.1
		t._state.pause=0.
		s.step(1./60.,{})
		expect(t.id=="" and not t.result.get("won",true),"timeout "+key)
		expect(profile.data.credits==balance,"no pay "+key)
		t.clear()
		expect(t.enter(s,key),"retry "+key)
		var prior_penalty:float=t.penalty
		var stage_before:int=t.gates.size()
		s.respawn()
		expect(t.id==key and t.penalty>prior_penalty and t.gates.size()==stage_before,"recover in place with a penalty "+key)
		expect(profile.data.credits==balance and t.prev==Vector2(s.player.pos.x,s.player.pos.z),"no payout or phantom gate on recovery "+key)
		s.restart()
		expect(t.id=="","explicit restart leaves event "+key)
		for alt in [false,true]:
			expect(t.enter(s,key,alt),"variant "+key)
			if t.id=="":continue
			var car=s.player
			var line=t.course.line
			if key=="grand":
				expect(t.peer!=null and t.gates.back().at==line[0],"closed circuit with rival")
				expect(absf(t.gates.back().distance-19500.)<50. and t.gates.size()<512,"valley perimeter")
			var maxd:=0.
			for i in range(1,line.size()):maxd=maxf(maxd,line[i].distance_to(line[i-1]))
			expect(maxd<=15.,"continuous "+key+str(alt))
			var clear=w.obstacles.available(Tour.pos(car),car.ride_y,1.8)
			expect(clear,"spawn "+key+" "+str(alt))
			for g in t.gates:
				var y=w.field_height(g.at) if not is_finite(g.y) else g.y
				expect(w.obstacles.available(g.at,y,1.1),"gate open "+key+str(g.at))
			# Feed the judges measured-condition fixtures. This does not substitute for the real driving runs.
			t.countdown=0.
			t.time=0.
			t.metres=0.
			t._state.pause=.0
			t._state.hits=3
			t._state.style=3.
			t._state.switch=true
			t._state.form=2.
			t._state.lead=4.
			t._state.gap=2.
			t._state.speed=135.
			t._state.minimum=9.
			for i in t.gates.size():
				var g=t.gates[i]
				var delta=Vector2.RIGHT if g.dir==Vector2.ZERO else g.dir
				var ok=Tour.pass_gate(g,g.at-delta,g.at+delta,0. if not is_finite(g.y) else g.y)
				expect(ok,"gate "+key+str(i))
				if g.dir!=Vector2.ZERO:expect(not Tour.pass_gate(g,g.at+delta,g.at-delta,0. if not is_finite(g.y) else g.y),"direction "+key)
				t.metres+=150.
				t.time+=6.
				if key=="pace" and i>0:t.time=t._state.target
				car.vx=car.forward.x*39.
				car.vz=car.forward.z*39.
				if key in Book.FIELD:
					var speed:=0. if g.stop else 81.
					if key=="crossdock" and not g.stop:speed=22.
					if key=="ranger" and not g.stop:speed=45. if Book.Runs.quick_gate(i,alt) else 18.
					if key=="runup":speed=0. if g.stop else 52. if i==3 else 115.
					if key=="radar":speed=float(Book.Runs.radar(i,alt))
					t._state.form=350.
					t._state.style=2.
					if key=="draft":t._state.lead=-4. if i<=1 else 12.
					car.vx=car.forward.x*speed/3.6
					car.vz=car.forward.z*speed/3.6
				if key=="shunt" and i%4==2:
					car.vx=-car.forward.x*2.
					car.vz=-car.forward.z*2.
				if key in ["escort","search"]:t.peer.pos=car.pos
				if key=="clip" and i<3:t._state.hits=3
				expect(t.accept(trip,car,i),"judge "+key+str(i))
				t.taken[i]=true
				t.current+=1
			var funds=profile.data.credits
			t.complete(trip,car)
			expect(t.result.get("won",false),"complete "+key+" "+str(t.result))
			t.finish(trip,true,"extra",1.)
			expect(s.save_drive() and profile.data.credits==funds+t.result.cash.x,"single pay "+key)
			funds=profile.data.credits
			var reload=Profile.new(catalog)
			expect(reload.load_from(profile.path) and reload.data.credits==funds,"reload "+key)
			var d=reload.data.native.valley.tour
			expect(d.wins.get(Log.code(key,alt))==1 and d.best.has(Log.code(key,alt)+"/aurora"),"record "+key)
			t.clear()
			var division=Log.bracket(career,car.spec)
			expect(d.best.has(Log.code(key,alt)+"/class/"+division),"class board "+key)
			expect(d.best.has(Log.code(key,alt)+"/aurora/"+division),"car within class "+key)
			expect(Log.medal(key,alt,Log.clean(d))==0,"no rediscovery after load "+key)
		expect(trip.energy.left<=old_fuel,"no refuel "+key)
	t.online=true
	for k in Book.FIELD:expect(not t.enter(s,k),"local entry unavailable in legacy rooms "+k)
	t.online=false
	for name in Book.SERIES:
		var d=Log.clean({})
		for stage in 3:
			var key=Log.series_stage(name,d)
			expect(key==Book.SERIES[name][stage+1],"order "+name)
			Log.award(d,key,false,"aurora",10000,1.,name,stage!=1)
			d=Log.clean(d)
		expect(d.series[name].cups==1 and d.series[name].final>0 and d.series[name].stage==0,"final "+name)
	print("EVENT LOGIC ",checks," checks, ",failed," failures")
	quit(1 if failed>0 else 0)
