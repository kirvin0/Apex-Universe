extends SceneTree
## Real sockets, three native clients. Fix the two trajectories up to the
## first contact so that the organiser stall and impact are reproducible.
const Session=preload("res://scripts/network/native_online_session.gd")
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Vehicle=preload("res://scripts/roam/valley_vehicle.gd")
var sessions:Array=[]
var sims:Array=[]
var failed:=false

func _initialize():
	call_deferred("run")

func check(ok:bool,what:String):
	if not ok:
		failed=true
		push_error(what)

func spin(test:Callable):
	var until:=Time.get_ticks_msec()+9000
	while Time.get_ticks_msec()<until:
		for s in sessions:s.step(.01)
		if test.call():return
		await create_timer(.009).timeout
	check(false,"Timed out waiting for room")

# Drive through the real fixed-step inputs and presentation buffer. A received
# acknowledgement alone doesn't mean a second driver's car has changed.
func controls():
	var driver=sims[0]
	var peers:=[]
	for i in [1,2]:
		var car=Vehicle.new(driver.player.spec,sims[i].track)
		car.remote=true
		peers.append(car)
	for state in [
		[{"ignition":true,"neutral":true,"lever_press":true},false,0,true,"power off, N, parking"],
		[{"ignition":true},true,0,true,"restart in neutral"],
		[{"shift_down":true},true,-1,true,"reverse with parking"],
		[{"lever_press":true},true,-1,false,"release in reverse"],
		[{"shift_up":true},true,0,false,"neutral from reverse"],
		[{"shift_up":true},true,1,false,"forward"]
	]:
		var first:=true
		var seen:=false
		var until:=Time.get_ticks_msec()+4000
		while not seen and Time.get_ticks_msec()<until:
			driver.step(1./60.,state[0] if first else {"brake":1.})
			first=false
			for s in sessions:s.step(1./60.)
			sessions[0].net.offer(driver.player,false)
			seen=true
			for j in 2:
				var net=sessions[j+1].net
				if not net.feeds.has(1):
					seen=false
					continue
				var feed=net.feeds[1]
				var p=feed.sample(net.now)
				if p.is_empty():
					seen=false
					continue
				var car=peers[j]
				feed.pose(car,p,1./60.)
				if car.engine_running!=state[1] or car.selector!=state[2] or car.reverse!=(state[2]<0) or car.parking!=state[3] or car.handbrake!=state[3]:seen=false
			await create_timer(.014).timeout
		check(seen,"Both peers must see "+state[4])
		if not seen:return
		print("PASS two Valley peers: ",state[4])

func coatings(url:String,catalog:Dictionary):
	var host=sessions[0]
	var guest=sessions[1]
	var film=sims[1].player.film
	film.soil=Vector4(.12,.34,.56,.78)
	film.screen=.5
	film.sweep_history.resize(576)
	film.sweep_history.fill(1.)
	film.sweep_history[101]=.11
	var dirty:String=film.snapshot()
	await spin(func():return guest.net.now>=maxf(guest.net._due,guest.net._coat_due))
	guest.net.offer(sims[1].player,true)
	await spin(func():return host.net.pilots[2].get("coat")==dirty and sessions[2].net.pilots[2].get("coat")==dirty)
	# Malformed appearance packets and another driver's slot cannot affect the host.
	guest.link.send({"k":"valley-film","i":1,"c":"aurora","coat":"xyz"},"host")
	guest.link.send({"k":"valley-film","i":1,"c":"volt","coat":""},"host")
	var late:=Session.new(catalog)
	sessions.append(late)
	late.join({"server_url":url,"room":host.room,"car_id":"aurora","name":"Late driver"})
	await spin(func():return late.net.you==4 and late.net.launched and late.net.pilots[2].get("coat")==dirty)
	check(host.net.pilots[1].get("coat","")=="" and host.net.pilots[2].get("coat")==dirty,"Reject invalid film")
	await spin(func():return guest.net.now>=guest.net._due)
	film.clean()
	guest.net.offer(sims[1].player,true)
	await spin(func():return host.net.pilots[2].get("coat")=="" and sessions[2].net.pilots[2].get("coat")=="" and late.net.pilots[2].get("coat")=="")
	late.leave()
	sessions.pop_back()
	await spin(func():return host.net.pilots.size()==3)
	if not failed:print("PASS parked dirt, peer relay, late join and clean update")

func run():
	var url:=OS.get_cmdline_user_args()[0]
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var at:=Vector3.ZERO
	for i in 3:
		var w=World.new()
		if not w.open(false):
			quit(2)
			return
		at=w.spawn("works")
		at.y=0.
		var s=Drive.new()
		s.open(w,catalog.cars[0],at)
		sims.append(s)
		sessions.append(Session.new(catalog))
	var h=sessions[0]
	h.host({"server_url":url,"mode":"roam","car_id":"aurora","name":"Convoy QA"})
	await spin(func():return h.status=="waiting")
	for i in [1,2]:
		var g=sessions[i]
		g.join({"server_url":url,"room":h.room,"car_id":"aurora","name":"Driver "+str(i)})
		await spin(func():return g.net.you==i+1)
	h.start()
	await spin(func():return sessions.all(func(s):return s.net.launched))
	check(sessions.all(func(s):return s.net.server_motion),"Motion not negotiated")
	if "--controls" in OS.get_cmdline_user_args():
		await controls()
		for s in sessions:s.leave()
		if not failed:print("VALLEY MOTION OK")
		quit(1 if failed else 0)
		return
	var begin:=Time.get_ticks_usec()
	var last:=0.
	var before:=-1
	var progress:=-1
	var velocities:={}
	var start_hit:=-1.
	var a=sessions[1].net
	var b=sessions[2].net
	while not failed:
		var t:=(Time.get_ticks_usec()-begin)*.000001
		var dt:=t-last
		last=t
		if t>4. or (start_hit>0. and t>start_hit+.28):break
		if t>=.5 and before<0 and a.feeds.has(3):before=a.feeds[3].sequence
		if t>=1. and progress<0 and before>=0:progress=a.feeds[3].sequence-before
		for i in 3:
			if i==0 and t>=.5 and t<1.:continue
			var sim=sims[i]
			var car=sim.player
			var s=sessions[i]
			s.step(dt)
			if not velocities.has(i):
				car.pos.x=at.x+(12. if i==0 else 0.)
				car.pos.z=at.z+(-18.+7.*t if i==2 else 0.)
				car.vz=7. if i==2 else 0.
				car.vx=0.
				sim.track.seconds=t
			s.net.offer(car,false)
			if s.net.contacts>0:
				if not velocities.has(i):
					velocities[i]=car.vz
					if start_hit<0.:start_hit=t
				sim.step(dt,{})
		await create_timer(.008).timeout
	print("Server ticks during 500 ms organiser stall ",progress,"  ack ",[a.last_ack,b.last_ack],
		"  impacts ",[a.contacts,b.contacts],"  event ",[a.last_hit,b.last_hit],"  m/s ",velocities)
	check(progress>=16,"Guest motion stopped with organiser")
	check(a.last_ack>20 and b.last_ack>20,"Missing acknowledgements")
	check(a.contacts==1 and b.contacts==1 and a.last_hit==b.last_hit,"Expected exactly one shared hit")
	check(velocities.get(1,0.)>1. and velocities.get(2,7.)<6.,"Wrong impulse directions")
	check(h.net.contacts==0,"Unrelated pilot received contact")
	if not failed:await controls()
	if not failed:await coatings(url,catalog)
	for s in sessions:s.leave()
	if not failed:print("VALLEY MOTION OK")
	quit(1 if failed else 0)
