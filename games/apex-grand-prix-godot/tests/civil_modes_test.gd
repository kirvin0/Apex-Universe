extends SceneTree
# Exercise real free-drive, tour, service, career and circuit entry points.
# No engine, body, AI, gate, result or wallet state is patched by this test.
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Traffic=preload("res://scripts/roam/civil_traffic.gd")
const Race=preload("res://scripts/driving/native_race.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const Stops=preload("res://scripts/roam/roadside.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const DT:=1./60.
const BRAKE:={"brake":1.}
var world:=World.new()
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var profile:=Profile.new(catalog)
var career:=Career.new(catalog,profile.data)
var drive:=Drive.new()
var flow:=Traffic.new()
var checks:=0
var failures:=0

func check(ok:bool,msg:String):
	checks+=1
	if ok:return
	if failures<18:push_error(msg)
	failures+=1

func hold(ticks:int):
	for i in ticks:drive.step(DT,BRAKE)

func identical_inputs():
	# Sample the unmodified vehicle alongside the one with the new system.
	# This is the dry runway, outside the civil graph, so no collision is due.
	var stock:=Drive.new()
	var probe:=Drive.new()
	var start:=world.spawn("strip")
	var spec:Dictionary=career.car("aurora")
	stock.open(world,spec,start)
	probe.civil=flow
	probe.open(world,spec,start)
	flow.begin(probe.player)
	for mode in [0,2]:
		if mode:
			flow.set_density(mode)
			flow.begin(probe.player)
		for frame in 270:
			var action:={"throttle":.81 if frame<178 else 0.,"brake":.52 if frame>191 else 0.,
				"steer":.014*sin(frame*.053),"handbrake":false}
			stock.step(DT,action.duplicate())
			probe.step(DT,action.duplicate())
			var a=stock.player
			var b=probe.player
			check(a.pos==b.pos and a.vx==b.vx and a.vz==b.vz and a.yaw==b.yaw and
				a.omega==b.omega and a.gear==b.gear and a.rpm==b.rpm,"Control mismatch at "+str(frame))
		check(stock.distance_m>10. and stock.distance_m==probe.distance_m and flow.impacts==0,"Real drive distance")
		if not mode:check(flow.fleet.is_empty() and flow.physical==0,"Off leaked active cars")
	print("CONTROLS 540 fixed steps, stock/off/on, distance ",stock.distance_m)
	flow.set_density(0)

func population():
	drive.civil=flow
	flow.set_density(3)
	check(drive.start_profile(world,profile,career,"aurora",world.spawn("highway")),"Garage entry")
	drive.journey.tour.enabled=true
	flow.begin(drive.player)
	var spawn:=flow.roads.sample(0,Traffic.HIGHWAY)
	check(spawn.pos.distance_to(drive.player.pos)<1. and
		spawn.dir.dot(Vector2(drive.player.forward.x,drive.player.forward.z))>.999,"Wrong side of motorway")
	check(flow.fleet.size()==Traffic.COUNTS[3],"Dense population")
	var ids:={}
	var visible:={}
	for c in flow.fleet:
		var gap:float=c.pos.distance_to(drive.player.pos)
		check(gap>45. and not ids.has(c.id),"Unsafe departure or duplicate vehicle")
		ids[c.id]=true
		if gap<400.:visible[c.id]=true
	check(not visible.is_empty(),"No nearby traffic to test density")
	flow.set_density(1)
	check(flow.fleet.size()==ids.size(),"Immediate deletion on reduction")
	hold(75)
	for c in flow.fleet:visible.erase(c.id)
	check(visible.is_empty() and flow.fleet.size()<ids.size(),"Visible traffic changed on reduction")
	var reduced:=flow.fleet.size()
	flow.set_density(3)
	hold(105)
	check(flow.fleet.size()>reduced,"No replacement vehicles on increase")
	var blocked:Dictionary
	for c in flow.fleet:
		if c.sample.road=="bypass" and c.sample.change:blocked=c
		if ids.has(c.id):continue
		check(c.pos.distance_to(drive.player.pos)>700.,"Vehicle added in sight")
	# Explicit travel to a currently occupied point must use a safe recovery.
	check(not blocked.is_empty(),"Missing occupied road")
	if not blocked.is_empty():
		var site:=Vector3(blocked.pos.x,atan2(-blocked.dir.x,blocked.dir.y),blocked.pos.z)
		check(drive.travel(site),"Travel request")
		check(drive.player.pos.distance_to(blocked.pos)>5.5,"Occupied restart")
	flow.set_density(0)
	hold(12)
	check(flow.fleet.is_empty() and flow.physical==0 and flow.impacts==0,"Off after live transition")
	check(drive.travel(world.spawn("strip")),"Runway entry")
	flow.set_density(1)
	flow.begin(drive.player)
	check(flow.fleet.size()==Traffic.COUNTS[1],"Sparse population")
	print("DENSITY visible retained, ",ids.size()," -> ",reduced," -> off -> ",flow.fleet.size())

func events():
	var journey=drive.journey
	var population_before:=flow.fleet.size()
	check(drive.request_job("range") and journey.jobs.running,"Runway job admission")
	var before:Vector3=flow.fleet[0].pos
	var litres:float=journey.energy.left
	for frame in 300:drive.step(DT,{"throttle":1.})
	check(flow.exempt and flow.impacts==0 and not flow._seats[0].solid,"Job protection")
	check(flow.fleet[0].pos.distance_to(before)>4. and flow.fleet.size()==population_before,"Shared population paused")
	check(journey.energy.left<litres and journey.jobs.spent>0.,"Mission consumption")
	check(not journey.refuel(drive.player,journey.energy.left+.01),"Remote fuel purchase")
	journey.cancel()
	hold(1)
	check(not flow.exempt and flow.resume_grace>0. and not flow._seats[0].solid,"Unsafe return from job")
	hold(100)
	check(flow.resume_grace<=0. and flow._seats[0].solid,"Contacts did not resume")
	for job in ["night","pit","forest"]:
		check(drive.travel(world.spawn(Jobs.SITE[job])),"Travel "+job)
		check(drive.request_job(job) and journey.jobs.running,"Start "+job)
		hold(4)
		check(flow.exempt and not flow._seats[0].solid,"Traffic during "+job)
		journey.cancel()
		hold(1)
		check(not flow.exempt,"Exit "+job)
	var tour=journey.tour
	var bank:float=profile.data.credits
	for event in ["grand","brake","roll"]:
		var entered:bool=tour.enter(drive,event)
		check(entered,"Tour entry "+event)
		if not entered:continue
		if event=="grand":check(tour.peer!=null,"Missing original rival")
		for i in 145:drive.step(DT,{"throttle":.85})
		check(tour.id==event and flow.exempt and not flow._seats[0].solid,"Unprotected event "+event)
		check(not drive.request_job("night"),"Conflicting task entered")
		drive.restart()
		hold(1)
		check(tour.id=="" and not flow.exempt and flow.resume_grace>0.,"Exit tour "+event)
	check(flow.impacts==0 and profile.data.credits==bank,"Unexpected impact or prize")
	print("EVENTS 4 jobs and 3 tour entries, ",flow.fleet.size()," persistent cars")

func stations():
	for id in Stops.SITES:
		if Stops.SITES[id].kind!=Stops.FUEL:continue
		check(drive.travel(Stops.bay(id)),"Travel to "+id)
		hold(35)
		check(drive.journey.stop_key(drive.player)==id,"Lost stop "+id)
		var total:float=drive.journey.energy.left+.01
		check(drive.save_drive(),"Record fuel use "+id)
		var offer=drive.journey.fuel_offer(drive.player)
		var cost:int=offer.quote(total)
		var balance:float=profile.data.credits
		check(drive.journey.refuel(drive.player,total,false,offer),"Fuel purchase "+id)
		check(absf(drive.journey.energy.left-total)<.00001 and profile.data.credits==balance-cost,"Fuel accounting "+id)
	var reopened:=Profile.new(catalog)
	check(reopened.load_from(profile.path),"Reopen isolated profile")
	check(reopened.data.credits==profile.data.credits and
		absf(reopened.data.tanks.aurora.left-drive.journey.energy.left)<.00001,"Fuel state after save")
	for key in ["scale","tyres","start"]:
		var row:Array=drive.bays.stops[key]
		check(drive.travel(Vector3(row[0],row[4],row[1])),"Reach workshop "+key)
		hold(100)
		check(drive.bays.offered,"Workshop invitation "+key)
		if key=="tyres":
			check(drive.bays.parked(drive),"Tyre post")
			continue
		check(drive.bays.command(drive),"Workshop command "+key)
		if key=="start":
			hold(2)
			check(flow.exempt and drive.bays.lane.state=="count","Timed brake lane")
			check(drive.bays.command(drive),"Cancel brake run")
			drive.restart()
			hold(1)
			check(not flow.exempt,"Resume after brake run")
	print("SERVICES 3 top-ups, scale, tyres and test lane")

func racing():
	var regular:=career.event("club-sprint")
	check(career.event_status(regular.id,"aurora").canEnter,"Starter career eligibility")
	var count:=flow.fleet.size()
	var now:=flow.time
	for event in [{},regular]:
		var options:={"skip_countdown":true,"traffic":3,"opponents":2}
		var track:Dictionary=catalog.tracks[0]
		if not event.is_empty():
			options.event=event
			options.opponents=event.opponents
			options.mode=event.mode
			track=catalog.tracks.filter(func(t):return t.id==event.trackId)[0]
		var race=Race.create(career.car("aurora"),track,options)
		for i in 90:race.step(DT,{"throttle":.8})
		check(not ("civil" in race) and race.cars.size()==options.opponents+1 and
			race.ai.size()==options.opponents and race.race_clock>1.,"Unexpected race participants")
	check(flow.fleet.size()==count and flow.time==now,"Valley tick in circuit")
	print("RACES standalone and career grids isolated")

func _initialize():
	profile.path="user://tests/civil-%d.json"%Time.get_ticks_usec()
	if not world.open(false):
		push_error(world.load_error)
		quit(1)
		return
	flow.prepare(world,0,471128)
	identical_inputs()
	population()
	events()
	stations()
	racing()
	print("CIVIL modes ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
