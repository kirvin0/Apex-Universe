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
	grid()
	restore_seat()
	for fps in [30,60,90,120,144]:
		smooth(fps,true)
		smooth(fps,false)
	for frames in [6,18,24,36,48]:
		latency(frames)
	print("Online latency: %s checks, %s failures"%[checks,failures.size()])
	quit(int(not failures.is_empty()))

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
