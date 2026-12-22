extends SceneTree

var failures: Array[String] = []
var checks := 0
class FakeLink:
	extends RefCounted
	signal msg_received(data: Dictionary,from: int)
	signal welcome_received(data: Dictionary)
	signal peer_changed(data: Dictionary)
	signal host_gone
	var online := true
	var name := "Test driver"
	var messages: Array = []
	func send(data: Dictionary,to = "all") -> bool:
		messages.append({"data":data,"to":to})
		return true
	func poll(_dt: float) -> void: pass
	func close() -> void: online=false

const Race=preload("res://scripts/driving/native_race.gd")
const Network=preload("res://scripts/network/native_net_race.gd")
const Catalog="res://data/catalog.json"
func check(ok:bool, message:String):
	checks+=1
	if not ok:
		failures.append(message)
		push_error(message)

func _initialize():
	for fps in [30,60,120,144]:
		cruise(fps)
		convoy_gap(fps)
		convoy_resume(fps)
	contact_authority()
	late_join_pause()
	input_phase()
	for roam in [true,false]:
		corner_stall(roam)
	grid()
	restore_seat()
	for fps in [30,60,90,120,144]:
		smooth(fps,true)
		smooth(fps,false)
	for frames in [6,18,24,36,48]:
		latency(frames)
	print("Online latency: %s checks, %s failures"%[checks,failures.size()])
	quit(int(not failures.is_empty()))

func convoy_gap(fps:int):
	# Both drivers cruise at 24 m/s. TCP delivers four frames in one read.
	# The final outage lasts long enough to stop a disconnected car.
	var feed=preload("res://scripts/network/valley_motion.gd").new()
	feed.server_clock=true
	var p:Array=[]
	p.resize(feed.FIELDS)
	p.fill(0)
	p[5]=2400
	var sent:=0
	var last:=0.
	var peak:=0.
	var tail:=0.
	for i in 4*fps:
		var t:=float(i)/fps
		while sent<=90 and t>=float(sent)/30. and not (t>=1. and t<1.135):
			p[2]=sent*80
			feed.push(2*sent+2,t,p.duplicate(),roundi(sent*1000./30.))
			sent+=1
		var view=feed.sample(t)
		var z:=float(view[2])*.01
		if t>.75 and t<2.5:peak=maxf(peak,absf((z-last)*fps-24.))
		if t>3.7:tail=maxf(tail,absf(z-last))
		last=z
	print("Convoy packet gap ",fps," Hz, peak speed error m/s ",snappedf(peak,.01))
	check(peak<2.8,"Avoid a false brake pulse on short interruptions")
	check(tail<.04 and last<79.1,"Never extrapolate a disconnected car indefinitely")

func convoy_resume(fps:int):
	var feed=preload("res://scripts/network/valley_motion.gd").new()
	feed.server_clock=true
	var p:Array=[]
	p.resize(feed.FIELDS)
	p.fill(0)
	p[5]=2400
	var last:=0.
	var peak:=0.
	var sent:=0
	for i in 6*fps:
		var t:=float(i)/fps
		while sent/30.<=t:
			# One long delivery gap followed by a coalesced fresh frame.
			if sent<30 or sent>=57:
				p[2]=sent*80
				feed.push(2*sent+2,t,p.duplicate(),roundi(sent*1000./30.))
			sent+=1
		var z:=float(feed.sample(t)[2])*.01
		peak=maxf(peak,absf(z-last)*fps)
		last=z
	print("Convoy recovery ",fps," Hz, largest step m ",snappedf(peak/fps,.001))
	check(peak<46.,"No position snap after a congested connection")
	check(absf(last-24.*(6.-1./fps))<1.6,"Rejoin the moving car after the gap")
	p[20]=1
	p[2]=-45000
	feed.push(400,6.,p,6000)
	check(feed.sample(6.)[2]==-45000,"Recovery to the road is still immediate")

func grid():
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var h:=FakeLink.new()
	var c:=FakeLink.new()
	var host=Network.new(race,h,catalog,{"role":"host","sync_grid":true})
	var guest=Network.new(peer,c,catalog,{"role":"client","car":"tempest","sync_grid":true})
	host.receive({"k":"hey","n":"Player","c":"tempest","fv":Network.WHEEL_PHYSICS_VERSION,"gr":1},7)
	guest.receive(host.roster_message(7))
	h.messages.clear()
	host.start()
	for i in 480:host.step(1./60.,{"throttle":1.})
	for m in h.messages:guest.receive(m.data)
	check(host.waiting_count==1 and guest.waiting_count==1 and guest.ready_request==host.grid_round,"Synchronized start requested by the client")
	check(race.state=="countdown" and race.race_clock==0. and race.lights==0 and peer.lights==0,"Eight seconds of loading do not start a slow client's race early")
	host.receive({"k":"ready","rd":host.grid_round},42)
	host.receive({"k":"ready","rd":host.grid_round-1},7)
	check(host.waiting_count==1,"Unknown or stale ready packets cannot advance the grid")
	c.messages.clear()
	guest.step(1./60.,{"throttle":1.})
	check(c.messages.is_empty(),"No throttle packet while waiting")
	guest.ready_to_drive()
	guest.ready_to_drive()
	check(c.messages.size()==1,"A running client sends its ready message once")
	for m in c.messages:host.receive(m.data,7)
	guest.receive(host.snapshot_message())
	check(host.waiting_count==0 and guest.waiting_count==0,"Ready client releases both grids")
	for j in 330:
		h.messages.clear()
		host.step(1./60.,{"brake":1.})
		for m in h.messages:guest.receive(m.data)
	check(peer.state=="racing" and race.state=="racing","Both drivers start after everyone loaded")
	h.messages.clear()
	host.start(true)
	for m in h.messages:guest.receive(m.data)
	var known=peer.player
	for tick in 339:
		h.messages.clear()
		c.messages.clear()
		guest.step(1./60.,{"throttle":1.})
		for m in c.messages:host.receive(m.data,7)
		host.step(1./60.,{"brake":1.})
		for m in h.messages:guest.receive(m.data)
	var p:Vector3=peer.player.pos
	var v:float=peer.player.speed_kmh
	var ack:int=guest.prediction.accepted
	var history:int=guest.prediction.history.size()
	host.receive({"k":"hey","n":"Late","c":"nord","fv":Network.WHEEL_PHYSICS_VERSION,"gr":1},8)
	guest.receive(host.roster_message(7))
	print("Joining at ",v," km/h. Acks ",ack," history ",history)
	check(v>40. and ack>20 and history>20,"A moving car has active prediction history")
	check(known==peer.player and peer.player.pos.distance_to(p)<.001 and absf(peer.player.speed_kmh-v)<.01,"A third player does not reset a guest's car")
	check(guest.prediction.accepted==ack and guest.prediction.history.size()==history,"Join keeps the client's input history")
	check(peer.cars.size()==3 and host.waiting_count==0,"No second countdown for a late arrival")
	host.release(8)
	guest.receive(host.roster_message(7))
	check(known==peer.player and peer.cars.size()==2 and peer.player.pos.distance_to(p)<.001,"Leaving a running race preserves the other cars")
	host.start()
	check(host.waiting_count==1,"Rematch asks for readiness again")
	host.release(7)
	check(host.waiting_count==0,"A disconnected driver does not hold up the grid")
	host.claim(12,{"fv":Network.WHEEL_PHYSICS_VERSION})
	host.start()
	check(host.waiting_count==0,"Legacy driver with no ready handshake remains supported")
	host.claim(13,{"gr":1,"fv":Network.WHEEL_PHYSICS_VERSION})
	host.start()
	check(host.waiting_count==1,"Only capable clients participate in a mixed room")
	for i in 2760:host.step(1./60.)
	check(host.waiting_count==0 and race.light_timer>0.,"One slow peer cannot block the grid indefinitely")
	host.stop()
	guest.stop()

# Ordered packets with an intermittent stall in the host-to-client direction.
func latency(delay:int):
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var h:=FakeLink.new()
	var c:=FakeLink.new()
	var host=Network.new(race,h,catalog,{"role":"host"})
	var guest=Network.new(peer,c,catalog,{"role":"client","car":"tempest"})
	host.receive({"k":"hey","n":"Player","c":"tempest","fv":Network.WHEEL_PHYSICS_VERSION},7)
	host.start(true)
	guest.receive(host.roster_message(7))
	guest.receive(host.snapshot_message())
	h.messages.clear()
	c.messages.clear()
	var known=race.car_by_nid(1007)
	var to_host:Array=[]
	var to_client:Array=[]
	var max_step=0.
	var max_err=0.
	var steps=0
	var top=0.
	var local=peer.player
	var start=int(local.get_meta("visual_placement",0))
	for tick in 715:
		while not to_host.is_empty() and to_host[0].at<=tick:
			host.receive(to_host.pop_front().p,7)
		while not to_client.is_empty() and to_client[0].at<=tick:
			guest.receive(to_client.pop_front().p)
		host.step(1./60.,{"brake":1.})
		var before=local.pos
		guest.step(1./60.,{"throttle":1.,"steer":.05 if tick>160 and tick<200 else -.05 if tick>=200 and tick<240 else 0.})
		var step=before.distance_to(local.pos)
		max_step=maxf(max_step,step)
		max_err=maxf(max_err,local.pos.distance_to(known.pos))
		top=maxf(top,local.speed)
		if step>2:steps+=1
		for m in h.messages:
			to_client.append({"p":m.data,"at":tick+delay/2+(delay if delay and tick%70<5 else 0)})
		for m in c.messages:
			to_host.append({"p":m.data,"at":tick+delay/2})
		c.messages.clear()
		h.messages.clear()
	var resets=int(local.get_meta("visual_placement",0))-start
	print("PING ",delay*1000/60," snaps ",resets," steps>2m ",steps," max ",max_step," gap ",max_err," speed ",top," dist ",peer.session_stats.distance_meters)

	check(top>20. and guest.prediction.accepted>30,"Local vehicle responds with delayed controls (%d frames)"%delay)
	check(resets==0 and steps==0 and max_step<1.5,"No jumps in the client car during a burst (%d frames)"%delay)
	check(max_err<maxf(5.,top*(delay/120.+.17)),"Distance stays bounded by travel and latency (%d frames)"%delay)
	host.stop()
	guest.stop()

func restore_seat():
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var h:=FakeLink.new()
	var c:=FakeLink.new()
	var host=Network.new(race,h,catalog,{"role":"host","paint":7})
	var guest=Network.new(peer,c,catalog,{"role":"client","car":"tempest","paint":1})
	var hello:Dictionary=c.messages[0].data
	host.receive(hello,7)
	host.start(true)
	var old=race.car_by_nid(1007)
	old.place_at(-48.,302.,-.24)
	old.laps_done=1
	old.wheel_tyre_wear[0]=.12
	var p:Vector3=old.pos
	guest.receive(host.roster_message(7))
	guest.receive(host.snapshot_message())
	check(peer.player.paint_index==1 and peer.car_by_nid(1).paint_index==7,"Paint is a per-driver slot")
	check(peer.player.online_driver and peer.car_by_nid(1).online_driver,"Both endpoints use human bodywork")
	check(not JSON.stringify(host.roster_message(7)).contains(hello.re),"Rejoin identifiers do not enter the roster")
	host._link_closed({"reason":"retry"})
	check(host.seats.is_empty() and race.cars.size()==1,"Host socket loss removes stale guests")
	host._welcome({})
	host.receive(hello,43)
	guest._link_closed({"reason":"retry"})
	guest.receive(host.roster_message(43))
	guest.receive(host.snapshot_message())
	var where=race.car_by_nid(1043)
	check(host.seats.size()==1 and where==old,"Returning driver's car is not duplicated")
	check(where.laps_done==1 and is_equal_approx(where.wheel_tyre_wear[0],.12),"Retain lap and tyre state on network retry")
	check(where.pos.distance_to(p)<.001 and peer.player.pos.distance_to(p)<.02,"Resume from the retained pose, not the starting line")
	host.receive({"k":"hey","c":"aurora","n":"other","fv":Network.WHEEL_PHYSICS_VERSION},943)
	check(host.seats[943].nid!=1043 and host.roster_message(943).you==host.seats[943].nid,"Wrapped connection numbers do not hijack a seat")
	host.release(43)
	host.start(true)
	host.receive(hello,72)
	check(race.car_by_nid(1072)!=old and race.car_by_nid(1072).laps_done==0,"A new grid cannot restore previous race progress")
	host.stop()
	guest.stop()

func smooth(fps:int,roam:bool):
	var feed:Variant=preload("res://scripts/network/valley_motion.gd").new() if roam else preload("res://scripts/network/native_net_codec.gd").Feed.new()
	var pose:Array=[]
	pose.resize(54 if roam else 24)
	pose.fill(0.)
	if not roam:pose[0]=1007
	pose[5]=3000.
	pose[10]=3
	var sent:=0
	var last:=-INF
	var peak:=0.
	var backward:=0.
	# 108 km/h, 25 updates/sec, 120 ms base delay. Stall the ordered
	# stream by half a second and then deliver a complete backlog at once.
	for tick in 9*fps:
		var now:=tick/float(fps)
		while sent/25.+.12+.012*sin(sent*.413)+(.5 if sent%101==20 else 0.)<=now:
			pose[2]=sent*120.
			if roam:feed.push(sent+1,now,pose.duplicate(),sent*40)
			else:feed.push(now*1000.,pose.duplicate(),null,sent*40)
			sent+=1
		var m:Array=feed.sample(now) if roam else feed.sample(now*1000.,70.)
		if m.is_empty():continue
		var value:=float(m[2])*.01
		if is_finite(last):
			peak=maxf(peak,value-last)
			backward=minf(backward,value-last)
		last=value
	var context:="valley" if roam else "circuit"
	check(peak<52./fps and backward>-.01,"Bounded forward motion during a half-second stall (%s, %d Hz)"%[context,fps])
	check(last>246. and last<270.,"Follower catches up (%s, %d Hz)"%[context,fps])

# Two physical lanes on the same host clock, and a third car in the open
# world. 20 ms nominal one-way delay, ordered reads, small queuing bursts.
func cruise(fps:int):
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":1,"opponent_specs":catalog.cars})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var host=Network.new(race,FakeLink.new(),catalog,{"role":"host"})
	var guest=Network.new(peer,FakeLink.new(),catalog,{"role":"client"})
	host.receive({"k":"hey","c":"tempest","fv":Network.WHEEL_PHYSICS_VERSION},7)
	host.start(true)
	guest.receive(host.roster_message(7))
	var valley=preload("res://scripts/network/valley_motion.gd").new()
	var pkt=host.snapshot_message(false)
	var pose:Array=[]
	pose.resize(valley.FIELDS)
	pose.fill(0)
	pose[10]=3
	var last:=Vector3.ZERO
	var errors:=[[],[],[]]
	var sent:=0
	var offered:=0
	var offset:=0.
	var delay:=Vector2.ZERO
	var player=peer.car_by_nid(1)
	var bot=peer.car_by_nid(100)
	for tick in 9*fps:
		var now:=tick/float(fps)
		guest.elapsed=now
		while sent/30.+.020+.008*sin(sent*.91)+(.038 if sent%21==6 else 0.)<=now:
			pkt.ms=roundi(sent*1000./30.)
			pkt.t=roundi(sent*100./30.)
			for row in pkt.q:
				row[2]=sent*100
				row[5]=3000
			guest.receive(pkt)
			sent+=1
		while offered/25.+.020+.009*sin(offered*.89)+(.045 if offered%23==5 else 0.)<=now:
			pose[2]=offered*120
			pose[5]=3000
			valley.push(offered+1,now,pose.duplicate(),1000+offered*40)
			offered+=1
		guest._pose_cars(1./fps)
		var sampled=valley.sample(now)
		if sampled.is_empty():continue
		var point:=Vector3(player.pos.z,bot.pos.z,sampled[2]*.01)
		if tick>fps:
			for i in 3:errors[i].append(absf((point[i]-last[i])*fps-30.))
			delay+=Vector2(now-point.x/30.,now-point.z/30.)
			offset=maxf(offset,absf(point.x-point.y))
		last=point
	delay*=1000./errors[0].size()
	print("DISPLAY AGE ",fps," Hz, race / valley ms ",delay)
	check(delay.x<75. and delay.y<75. and delay.x>0. and delay.y>0.,"Keep both timelines close at low ping (%d Hz)"%fps)
	for i in 3:
		var series:Array=errors[i]
		series.sort()
		var p95:float=series[int(series.size()*.95)]
		var peak:float=series.back()
		print("CRUISE ",["peer","AI","valley"][i]," ",fps," Hz, p95 / max speed error m/s: %.3f / %.3f"%[p95,peak])
		check(p95<1.6 and peak<3.,"No jitter at constant speed (%d Hz, lane %d)"%[fps,i])
	check(offset<.02 and last.x>263. and last.z>263.,"Driver and bot stay level without an excessive buffer")
	host.stop()
	guest.stop()

func contact_authority():
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var h:=FakeLink.new()
	var host=Network.new(race,h,catalog,{"role":"host"})
	var guest=Network.new(peer,FakeLink.new(),catalog,{"role":"client"})
	host.receive({"k":"hey","c":"tempest","fv":Network.WHEEL_PHYSICS_VERSION},7)
	host.start(true)
	guest.receive(host.roster_message(7))
	guest.receive(host.snapshot_message())
	var local=peer.player
	var shown=peer.car_by_nid(1)
	shown.place_at(local.pos.x+local.forward.x*2.,local.pos.z+local.forward.z*2.,local.yaw)
	local.vx=local.forward.x*15.
	local.vz=local.forward.z*15.
	var pos:Vector3=local.pos
	var vel:=Vector2(local.vx,local.vz)
	peer.resolve_collisions()
	print("STALE GHOST push m / delta v m/s: ",pos.distance_to(local.pos)," / ",vel.distance_to(Vector2(local.vx,local.vz)))
	check(pos.distance_to(local.pos)<.001 and vel.distance_to(Vector2(local.vx,local.vz))<.001,"A delayed ghost cannot kick the predicted driver")
	check(peer.session_stats.collisions==0,"A visual overlap cannot damage the driver")
	var remote=race.car_by_nid(1007)
	remote.place_at(race.player.pos.x-race.player.forward.x*3.,race.player.pos.z-race.player.forward.z*3.,race.player.yaw)
	remote.vx=15.*remote.forward.x
	remote.vz=15.*remote.forward.z
	h.messages.clear()
	race.step(1./60.,{})
	host.broadcast()
	var events:=[0]
	peer.player_contact.connect(func(_s,_p):events[0]+=1)
	for m in h.messages:
		var packet=JSON.parse_string(JSON.stringify(m.data))
		guest.receive(packet)
		guest.receive(packet)
	peer.step(1./60.,{})
	check(local.impact>0. and local.dynamics.begins.size()==1,"A real hit drives damage, camera and audio on the next physics tick")
	var samples=preload("res://scripts/presentation/vehicle_samples.gd").new()
	check(samples.capture(remote,1./60.) and not samples.capture(shown,1./60.),"Host simulates remote physics, guest already samples ghosts")
	check(race.session_stats.collisions==1 and remote.impact>0.,"Real contact remains dynamic on the host")
	check(events[0]==1 and peer.session_stats.collisions==1,"Host impact arrives exactly once at the guest")
	host.stop()
	guest.stop()

# Drop five poses as the car starts turning, then receive a fresh pose
# (the relay deliberately replaces superseded snapshots on a slow link).
func corner_stall(roam:bool):
	var feed:Variant=preload("res://scripts/network/valley_motion.gd").new() if roam else preload("res://scripts/network/native_net_codec.gd").Feed.new()
	var pose:Array=[]
	pose.resize(54 if roam else 24)
	pose.fill(0)
	if not roam:pose[0]=1
	pose[10]=2
	var last:=Vector2.ZERO
	var facing:=0.
	var peak:=0.
	var spin:=0.
	var sent:=0
	var error:=0.
	for tick in 480:
		var now:=tick/120.
		while sent/25.+.02<=now:
			var t:=sent/25.
			sent+=1
			if t>1. and t<1.24:continue
			var angle:=maxf(0.,t-1.)
			pose[0 if roam else 1]=roundi(2000.*(cos(angle)-1.))
			pose[2]=roundi(2000.*(minf(t,1.)+sin(angle)))
			pose[3]=roundi(angle*(10000. if roam else 1000.))
			pose[4]=roundi(-2000.*sin(angle))
			pose[5]=roundi(2000.*cos(angle))
			if roam:feed.push(sent,now,pose.duplicate(),1000+roundi(t*1000.))
			else:feed.push(now*1000.,pose.duplicate(),null,1000+roundi(t*1000.))
		var m:Array=feed.sample(now) if roam else feed.sample(now*1000.,65.)
		if m.is_empty():continue
		var point:=Vector2(m[0 if roam else 1],m[2])*.01
		var heading:float=m[3]*(.0001 if roam else .001)
		if tick>100:
			peak=maxf(peak,point.distance_to(last)*120.)
			spin=maxf(spin,absf(wrapf(heading-facing,-PI,PI))*120.)
		if tick>240:error=maxf(error,absf(point.distance_to(Vector2(-20.,20.))-20.))
		last=point
		facing=heading
	print("BEND valley=",roam," peak m/s ",peak," yaw rad/s ",spin," radial error ",error)
	check(peak<29. and spin<2.8 and error<.12,"Recover around a bend without snapping sideways or spinning (valley %s)"%roam)

func late_join_pause():
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":1,"opponent_specs":catalog.cars})
	var peer=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var h:=FakeLink.new()
	var host=Network.new(race,h,catalog,{"role":"host"})
	var guest=Network.new(peer,FakeLink.new(),catalog,{"role":"client"})
	host.start(true)
	for i in 150:host.step(1./60.,{"throttle":1.})
	host.receive({"k":"hey","c":"tempest","fv":Network.WHEEL_PHYSICS_VERSION},7)
	guest.receive(host.roster_message(7))
	guest.receive(host.snapshot_message())
	var known=race.car_by_nid(guest.you)
	var gap:float=known.pos.distance_to(peer.player.pos)
	print("JOIN position error m ",gap)
	check(gap<.02,"Late join uses the assigned pose before first input")
	var shown=peer.car_by_nid(1)
	for i in 30:
		h.messages.clear()
		host.step(1./60.,{"throttle":1.})
		for m in h.messages:guest.receive(m.data)
		guest.step(1./60.)
	var reference:Vector3=shown.pos
	h.messages.clear()
	host.pause()
	for m in h.messages:guest.receive(m.data)
	for i in 180:
		h.messages.clear()
		host.step(1./60.)
		for m in h.messages:guest.receive(m.data)
		guest.step(1./60.)
	var drift:float=reference.distance_to(shown.pos)
	print("PAUSE motion m ",drift)
	check(drift<.001,"No ghost coasting while the race clock is paused")
	h.messages.clear()
	host.resume()
	for m in h.messages:guest.receive(m.data)
	var peak:=0.
	for i in 90:
		h.messages.clear()
		host.step(1./60.,{"throttle":1.})
		for m in h.messages:guest.receive(m.data)
		var prev:Vector3=shown.pos
		guest.step(1./60.)
		peak=maxf(peak,shown.pos.distance_to(prev))
	check(peak<.8 and shown.pos.distance_to(race.player.pos)<3.,"Resume reuses the buffer without catching up on the pause")
	host.stop()
	guest.stop()

# The latest applied input is acknowledged at a different phase of the
# 60 Hz simulation on the two PCs. One tick early/late at 108 km/h must
# not generate alternating kicks in the locally predicted position.
func input_phase():
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var prediction=preload("res://scripts/network/native_prediction.gd").new()
	var codec=preload("res://scripts/network/native_net_codec.gd")
	var local=race.player
	var start:Vector3=local.pos
	var peak:=0.
	for i in 180:
		local.pos.z+=1.
		var wire=codec.encode_car(local,1)
		wire[2]+=50 if i%2 else -50
		prediction.acknowledge(local,prediction.record(local),wire)
		var prev:Vector3=local.pos
		prediction.correct(local,1./60.)
		prediction.correct(local,1./60.)
		if i>15:peak=maxf(peak,local.pos.distance_to(prev)*30.)
	print("INPUT phase peak correction m/s ",peak," drift m ",local.pos.z-start.z-180.)
	check(peak<.85 and absf(local.pos.z-start.z-180.)<.08,"One tick of input skew cannot shake the predicted driver")
