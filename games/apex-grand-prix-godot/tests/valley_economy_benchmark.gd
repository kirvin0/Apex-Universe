extends SceneTree
## Supply -- race, career, valley, contracts, spin, series or outings. An isolated user://
## is mandatory. Limit both disciplines to the same fixed game-time budget.
## Includes grid time, failed drives, age of parts and the last unfinished run.
const Routes=preload("res://tests/valley_routes.gd")
const TourPilot=preload("res://scripts/roam/line_driver.gd")
const TourLedger=preload("res://scripts/roam/tour_log.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const World=preload("res://scripts/roam/blackstone.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Journey=preload("res://scripts/roam/journey.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Wear=preload("res://scripts/engineering/part_wear.gd")
const Race=preload("res://scripts/driving/native_race.gd")
const Driver=preload("res://scripts/driving/native_ai.gd")
const Measure=preload("res://scripts/domain/native_rewards.gd")
const DT:=1./60.
var world:=World.new()
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var profile:=NativeProfile.new(catalog)
var career:=NativeCareer.new(catalog,profile.data)
var drive:=Drive.new()
var ticks:=0
var budget:=3600*60
var workshop:=0
var fuel:=0
var total_used:=0.
var origin:=0.
var bought:=0.
var unlocked:=0.
var errors:=0
var runs:=[]
var car_id:="aurora"
var cli:=""
var tier:="normal"
var best_affordable:=0.
var first_purchase:={}
var start_ticks:=0

func _initialize():
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var root_dir:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if root_dir.is_empty() or not user.begins_with(root_dir+"/"):
		push_error("Valley measurement requires an isolated QA profile")
		quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	cli=args[0] if not args.is_empty() else "valley"
	if args.size()>1:budget=roundi(float(args[1])*60.)
	if args.size()>2:tier=args[2]
	print("RUN ",cli," simulation seconds ",budget*DT," pilot ",tier)
	profile.path="user://measure-valley.json"
	origin=profile.data.credits
	if cli not in ["race","career"] and not world.open(false):
		push_error("Could not load valley")
		quit(2)
		return
	var loop:=0
	while ticks<budget and errors==0:
		start_ticks=ticks
		if cli in ["race","career"]:
			circuit(loop)
		elif cli in ["series","outings"]:
			outing(loop)
		else:
			backroad(loop)
		if ticks==start_ticks:
			push_error("Clock stopped during run "+str(loop))
			errors+=1
			break
		loop+=1
	var net:int=profile.data.credits-origin
	var everything:={"route":cli,"controller":tier,"time":ticks*DT,"gross":net+fuel+workshop,"energy":total_used,"fuel":fuel,
		"service":workshop,"net":net,"xp":profile.data.xp,"unlock":unlocked,"first":first_purchase,"runs":runs}
	var out:=OS.get_environment("APEX_CAPTURE")
	if not out.is_empty():
		var f:=FileAccess.open(out+"/economy-"+cli+"-"+tier+".json",FileAccess.WRITE)
		f.store_string(JSON.stringify(everything,"\t"))
		f.close()
	print("INCOME ",cli," t ",ticks*DT," gross ",net+fuel+workshop," fuel ",fuel," service ",workshop," net ",net," XP ",profile.data.xp," first ",first_purchase)
	quit(1 if errors>0 else 0)

func check(ok:bool,message:String)->void:
	if not ok:
		push_error(message)
		errors+=1

func tick()->void:
	ticks+=1
	if ticks%30==0:
		if profile.data.xp>=1440 and unlocked==0.:unlocked=ticks*DT
		if profile.data.credits>=4500 and best_affordable==0.:best_affordable=ticks*DT

func service(asset:String,earned:Vector2i,ok:bool,place:int,hits:int,spent:float)->void:
	var reserve:=Energy.new(car_id,profile.data)
	var to:=reserve.capacity
	var cost:=reserve.quote(to)
	var damage:=Wear.new(car_id,career.active_setup(car_id),profile.data.get("service",{}))
	var due:=damage.due()
	var labour:=0
	for key in due:labour+=damage.price(key)
	if not due.is_empty():
		check(damage.replace_all(profile,career.active_setup(car_id),due),"Service failed")
	if to>reserve.left+Energy.EMPTY:
		check(reserve.purchase(profile,to),"Refuelling failed")
	workshop+=labour
	fuel+=cost
	total_used+=spent
	if unlocked==0. and profile.data.xp>=1440:unlocked=ticks*DT
	if bought==0. and career.car_status("veloce").canBuy:
		# Buy on a fork of the *persisted* wallet. Leave the starter car and
		# money in the hourly run for a comparable hour behind its wheel.
		var probe:=NativeProfile.new(catalog)
		check(probe.load_from(profile.path),"No persisted checkpoint")
		probe.path="user://owned-veloce.json"
		var market:=NativeCareer.new(catalog,probe.data)
		check(probe.transact(func():return market.purchase_car("veloce")),"Could not buy Veloce")
		check(probe.load_from(probe.path) and "veloce" in probe.data.ownedCars,"Purchase did not survive reloading")
		bought=ticks*DT
		first_purchase={"time":bought,"runs":runs.size()+1,"cash":profile.data.credits,"xp":profile.data.xp,"balance":probe.data.credits}
	var r:={"id":asset,"time":(ticks-start_ticks)*DT,"position":place,"cleanHits":hits,"succeeded":ok,"cr":earned.x,"xp":earned.y,
		"fuel":cost,"used":spent,"service":labour,"balance":profile.data.credits,"totalXp":profile.data.xp}
	runs.append(r)
	print("DRIVE %d %s %d s %.2f litres position %d hits %d income %d +%d XP costs %d / %d balance %d XP %d finished %s"%[
		runs.size(),asset,int(r.time),spent,place,hits,earned.x,earned.y,cost,labour,profile.data.credits,profile.data.xp,ok])

func circuit(i:int)->void:
	var setup:=Journey.prepare(career,car_id)
	var layout:Dictionary=catalog.tracks[0]
	var options:={"laps":2,"opponents":7,"difficulty":"normal","transmission":"auto","playerLast":true,
		"opponent_specs":catalog.cars,"seed":1+i}
	var entry:Dictionary={}
	if cli=="career":
		entry=career.event("club-sprint")
		check(career.event_status(entry.id,car_id).canEnter,"Starter must qualify")
		career.record_event_start(entry.id)
		options.opponents=entry.opponents
		options.laps=entry.laps
		options.difficulty=career.event_difficulty(entry,"normal")
	var sim=Race.create(setup,layout,options)
	var car=sim.player
	car.enable_driver_panel()
	var energy:=Energy.new(car_id,profile.data)
	energy.plan(layout,sim.laps,setup.powertrain.ecu)
	car.begin_service(profile.data.get("service",{}),energy)
	var pilot=Driver.new(car,sim.track,{"tier":tier,"jitter":0.0,"seed":1867+i})
	var before:=Vector2i(profile.data.credits,profile.data.xp)
	while ticks<budget and sim.state!="finished" and sim.clock<440.:
		var action:Dictionary=pilot.update(DT,sim.cars,{"state":sim.state,"lights_out":sim.lights_out,"clock":sim.clock})
		sim.step(DT,action)
		tick()
	check(car.service.save_run(profile),"Circuit service save")
	var ok:bool=sim.state=="finished"
	if ok:
		var result:Dictionary={}
		for row in sim.results():
			if row.get("is_player",false):result=row.duplicate(true)
		result.merge({"session_id":"measure-"+str(i),"carId":car_id,"trackId":layout.id,"mode":"circuit",
			"position":car.position,"participants":sim.cars.size(),"opponents":sim.cars.size()-1,"laps":sim.laps,
			"difficulty":options.difficulty,"eventId":entry.get("id",""),"rewardScale":entry.get("rewardScale",1.0),"bestLapMs":car.best_lap,
			"dragTimeMs":car.drag_time_ms,"falseStart":car.false_start,"offTrackSeconds":sim.session_stats.off_track_seconds,
			"collisions":sim.session_stats.collisions,"resets":sim.session_stats.resets,"driftSeconds":sim.session_stats.drift_seconds,
			"distanceKm":sim.session_stats.distance_meters/1000.,"topSpeedKmh":sim.session_stats.top_speed_kmh},true)
		var receipt=Measure.new(profile,career).complete(result,"",car.service)
		check(receipt.ok,"No reward for a valid result")
	var delta:=Vector2i(profile.data.credits,profile.data.xp)-before
	service(layout.id,delta,ok,car.position,sim.session_stats.collisions,energy.used)

func outing(i:int)->void:
	if i>0 and cli=="series":
		var loaded:=NativeProfile.new(catalog)
		check(loaded.load_from(profile.path),"No intermediate series save")
		profile=loaded
		career=NativeCareer.new(catalog,profile.data)
	var before:=Vector2i(profile.data.credits,profile.data.xp)
	drive=Drive.new()
	if not drive.start_profile(world,profile,career,car_id,world.spawn("works")):
		check(false,"Outing not available")
		return
	var t=drive.journey.tour
	t.enabled=true
	var cup:="industrial" if cli=="series" else ""
	var key:String=TourLedger.series_stage(cup,t.data) if cup!="" else ["shunt","hoist","crossdock","radar","weave","runup"][i%6]
	# Accept the same menu transfer that a player can use, without refunds.
	# Count eight seconds for selecting a card, including a failed retry.
	for n in mini(budget-ticks,480):tick()
	if not t.enter(drive,key,false,cup):
		check(false,"Refused "+key)
		return
	var pilot=TourPilot.new().lay(t.course.line,{"shunt":7.,"hoist":11.,"crossdock":8.,"signals":14.,"deck":19.,"tandem":16.}.get(key,24.),4.7 if key=="deck" else 4.2 if key=="tandem" else 3.4)
	if key=="weave":
		var path:=PackedVector2Array([t.course.line[0]])
		for g in t.gates:path.append(g.at)
		path.append(t.course.line[-1])
		pilot.lay(t.book.dense(path),25.,5.)
	var last:=0
	var seen:=ticks
	var pulse:=-100
	var arc:=0
	while ticks<budget and t.id!="":
		var car=drive.player
		var action:Dictionary=pilot.controls(car)
		if t.current<t.gates.size():
			var g:Dictionary=t.gates[t.current]
			var dist:float=t.pos(car).distance_to(g.at)
			if key=="shunt" and t.current>=2:
				action=(preload("res://tests/valley_manoeuvres.gd").back_into_bay(car)) if t.current==2 or dist>2.65 else {"handbrake":true}
			elif g.stop and dist<g.r*.73:action={"brake":1.,"handbrake":true}
			elif g.stop and dist<g.r+16. and car.speed*car.speed>maxf(.0,dist-1.6)*7.:
				action.throttle=0.
				action.brake=.72
			elif key=="tandem":
				if t.time<.72:action={"brake":1.}
				if pilot.along>72.+arc*58. and car.speed>13. and ticks-pulse>126 and arc<2:
					pulse=ticks
					arc+=1
				if ticks-pulse<32:
					action.steer=.64 if arc%2==0 else -.64
					action.throttle=.84
					action.handbrake=true
			elif key=="runup":
				pilot.lane_offset=12. if t.current==3 else 0.
				action.throttle=1. if t.current<3 else 0.
				action.brake=1. if t.current==3 and car.speed>15. else 0.
			elif key=="radar":
				var goal:=float(t.book.Runs.radar(t.current,false))/3.6
				action.throttle=clampf(.17+(goal-car.speed)*.38,0.,1.)
				action.brake=clampf((car.speed-goal-1.)*.36,0.,1.)
		drive.step(DT,action)
		tick()
		if t.current>last:
			last=t.current
			seen=ticks
		if ticks-seen>60*23 or (pilot.along>=pilot.total-.3 and key!="shunt" and not t.gates.back().stop and t.id!=""):
			t.finish(drive.journey,false,"Выход из заезда")
			break
	print("ATTEMPT ",key," gates ",t.current," drift ",t._state.style," switch ",t._state.switch," hits ",t.bumps," outcome ",t.result.get("detail","time budget"))
	check(drive.save_drive(),"Outing save")
	var earned:=Vector2i(profile.data.credits,profile.data.xp)-before
	service(key,earned,t.result.get("won",false),0,drive.collisions,drive.journey.energy.used)

func backroad(i:int)->void:
	var job:String=["night","forest","pit","range"][i%4] if cli!="spin" else "night"
	var pro:=cli=="contracts"
	var alt:=job=="pit" and (pro or i%8>=4) or (job=="range" and pro)
	var settings:Dictionary={"forest":[10.2,2.0],"pit":[14.4,2.4] if alt else [17.,3.8],
		"range":[13.2,2.4] if alt else [23.,4.2]}
	var start:=world.spawn(Jobs.SITE[job])
	var before:=Vector2i(profile.data.credits,profile.data.xp)
	drive=Drive.new()
	if not drive.start_profile(world,profile,career,car_id,start):
		check(false,"Garage refused the starter")
		return
	var trip:=drive.journey
	var pilot
	if job=="night":
		pilot=Routes.Slalom.new()
	else:
		pilot=Routes.run(world,job,alt,settings[job][0],settings[job][1])
	check(drive.request_job(job,pro),"No mission offer")
	var movement:=0
	var max_time:float=19. if job=="night" else (pilot.total/4.+30.)
	while ticks<budget and not trip.jobs.id.is_empty() and drive.race_clock<max_time:
		drive.step(DT,pilot.controls(drive.player))
		tick()
		if drive.player.speed>1.3:movement=ticks
		if ticks-maxi(movement,start_ticks)>480:break
		if job!="night" and (pilot.offset>18. or pilot.along+2.>=pilot.total):break
	check(drive.save_drive(),"Drive save")
	var earned:=Vector2i(profile.data.credits,profile.data.xp)-before
	service(job,earned,not trip.last_job.is_empty(),0,drive.collisions,trip.energy.used)
