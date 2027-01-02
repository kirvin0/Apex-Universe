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

func approach_coverage():
	var counts:=[0,0,0,0]
	for distance in [Traffic.HIGHWAY,3490.,6450.,10500.]:
		var here:=flow.roads.sample(0,distance)
		for mode in [1,2,3]:
			var traffic:=Traffic.new()
			traffic.roads=flow.roads
			traffic.density=mode
			traffic._rng.seed=471128
			traffic._seats=[{"dir":here.dir,"pos":here.pos}]
			traffic._populate(2200.)
			var ahead:=0
			var unique:={}
			for c:Dictionary in traffic.fleet:
				unique[c.id]=true
				var dv:Vector3=c.pos-here.pos
				if c.sample.road==here.road and dv.length_squared()<250.*250. and here.dir.dot(Vector2(dv.x,dv.z))>0.:
					ahead+=1
			counts[mode]+=ahead
			check(unique.size()==Traffic.COUNTS[mode] and unique.size()==traffic.fleet.size() and unique.size()<=180,"Population or ID budget")
			if mode==3:check(ahead>0,"Empty dense start at "+str(distance))
	check(counts[3]>counts[2] and counts[2]>counts[1],"Local densities indistinguishable")
	print("TRAFFIC ahead across four starts ",counts)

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

class TrafficSettings:
	var settings:={}
	var saves:=0
	func _save_settings():
		saves+=1

func traffic_menu():
	const Planner=preload("res://scripts/roam/planner.gd")
	var prefs:=TrafficSettings.new()
	var panel:=Control.new()
	root.add_child(panel)
	var area:=Rect2(0,0,277,55)
	var menu:=Planner.density_selector(panel,prefs,null,area)
	check(menu.item_count==4 and menu.selected==2,"Planner defaults to normal")
	menu.select(3)
	menu.item_selected.emit(3)
	check(prefs.settings.traffic==3 and prefs.saves==1,"Choose dense before departure")
	menu.free()
	var manager:=Traffic.new()
	manager.density=3
	manager.fleet=[{"id":1001}]
	var paused:=Planner.density_selector(panel,prefs,{"sim":{"civil":manager}},area)
	for mode in [1,2,3]:
		paused.select(mode)
		paused.item_selected.emit(mode)
		check(manager.density==mode and manager.fleet.size()==1,"Choosing a mode must bypass Off")
	manager.authoritative=false
	manager.density=1
	paused._process(DT)
	check(paused.disabled and paused.selected==1,"Follow the room leader with the map open")
	paused.item_selected.emit(0)
	check(manager.density==1 and prefs.settings.traffic==3 and prefs.saves==4,"Guest cannot change traffic or local preference")
	manager.authoritative=true
	paused._process(DT)
	check(not paused.disabled,"A promoted leader can choose traffic")
	panel.free()

func live_density_switches():
	var traffic:=Traffic.new()
	traffic.prepare(world,2,471128)
	var host:=Drive.new()
	var spec:Dictionary=career.car("aurora")
	host.civil=traffic
	host.open(world,spec,world.spawn("factory"))
	traffic.begin(host.player)
	var original:={}
	for c in traffic.fleet:original[c.id]=c.seed
	traffic.set_density(3)
	for i in 120:host.step(DT,BRAKE)
	var grown:=traffic.fleet.size()
	check(grown>original.size(),"Normal to dense did not admit any cars")
	for c in traffic.fleet:
		if original.get(c.id)==c.seed:original.erase(c.id)
		else:check(c.pos.distance_to(host.player.pos)>700.,"Dense increase spawned in sight")
	check(original.is_empty(),"Normal to dense replaced existing cars")
	traffic.set_density(1)
	for i in 120:host.step(DT,BRAKE)
	check(traffic.fleet.size()<grown and traffic.fleet.size()>=Traffic.COUNTS[1],"Dense to sparse did not retire distant cars")

	# Resume through the planner without a world reload. Three spread-out
	# drivers together cover every old route entrance within 1530 metres.
	var seats:=[Traffic.Contact.player(host.player,true)]
	for shared in [false,true]:
		traffic.set_density(0)
		check(traffic.fleet.is_empty(),"Off retained the previous population")
		if shared:
			for site in ["strip","fen"]:
				var peer:=Drive.new()
				peer.open(world,spec,world.spawn(site))
				var seat:=Traffic.Contact.player(peer.player,true)
				seat.id=seats.size()+1
				seats.append(seat)
				traffic.peers.append(seat)
		else:
			traffic.set_density(1)
			traffic.set_density(2)
		traffic.set_density(3)
		var seen:={}
		var nearest:=INF
		for i in 120:
			host.step(DT,BRAKE)
			for c in traffic.fleet:
				if seen.has(c.id):continue
				seen[c.id]=true
				for seat in seats:nearest=minf(nearest,c.pos.distance_to(seat.pos))
		var label:="Resume (%d players)"%seats.size() if shared else "Solo resume"
		check(traffic.fleet.size()==Traffic.COUNTS[3] and seen.size()==traffic.fleet.size(),label+" missing dense fleet")
		check(nearest>=110. and nearest<700.,label+" unsafe or distant spawn")
		check(traffic.impacts==0,label+" unexpected contact")
		print(label," cars=",traffic.fleet.size()," nearest=",nearest)
	var before_guest:=traffic.fleet.size()
	traffic.authoritative=false
	traffic.set_density(0)
	check(traffic.density==3 and traffic.fleet.size()==before_guest,"Guest changed host traffic")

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
	traffic_menu()
	identical_inputs()
	approach_coverage()
	population()
	live_density_switches()
	events()
	stations()
	racing()
	print("CIVIL modes ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
