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

func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/network/native_net_race.gd"):
		push_error("Native race network is missing")
		quit(1)
		return
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		failures.append(message)
		push_error(message)

func run() -> void:
	var Race=load("res://scripts/driving/native_race.gd")
	var Network=load("res://scripts/network/native_net_race.gd")
	var Codec=load("res://scripts/network/native_net_codec.gd")
	if not Network.can_instantiate() or not Codec.can_instantiate():
		quit(1)
		return
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0,"skip_countdown":true})
	var link:=FakeLink.new()
	var host=Network.new(race,link,catalog,{"role":"host"})
	host.receive({"k":"hey","n":"Remote","c":"volt","p":3},7)
	check(race.cars.size()==2,"A remote seat adds its real car to the native race")
	var remote=race.car_by_nid(1007)
	check(remote!=null and remote.spec.id=="volt" and remote.remote,"Stable seat id and car architecture are preserved")
	check(link.messages.any(func(value):return value.data.k=="ros"),"Host publishes source-compatible roster")
	host.receive({"k":"in","t":1000,"b":0,"q":-250,"h":0,"r":0,"p":0},7)
	check(remote.remote_input.throttle==1.0 and remote.remote_input.steer== -0.25,"Host decodes scaled remote controls")
	var before_reset:Vector3=remote.pos
	host.receive({"k":"in","p":1,"r":1},7)
	check(remote.pos==before_reset and remote.remote_input.reverse,"Legacy reset bit cannot move a remote car, reverse still works")
	for i in range(120): host.step(1.0/60.0,{})
	check(remote.remote_parked and remote.remote_input.get("brake",0.0)==1.0,"Stale remote input parks after 1.4 seconds")
	var wire: Array=Codec.encode_car(remote,remote.nid)
	check(wire.size()==24 and wire[0]==1007,"Snapshots retain original 24-field wire format")
	check(link.messages.any(func(value):return value.data.k=="snap"),"Host emits authoritative snapshots")
	var feed=Codec.Feed.new()
	var old_frame:=wire.duplicate()
	old_frame[3]=3100
	var next_frame:=wire.duplicate()
	next_frame[3]= -3100
	feed.push(1000.0,old_frame)
	feed.push(1100.0,next_frame)
	var sampled: Array=feed.sample(1150.0,100.0)
	check(absf(absf(float(sampled[3])/1000.0)-PI)<0.05,"Interpolation crosses yaw wrap by the short arc")
	var extrapolated: Array=feed.sample(10000.0,0.0)
	check(absf(extrapolated[1]-next_frame[1])<=absf(next_frame[4])*0.1201,"Prediction stops after 120 ms")
	var client_race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var client_link:=FakeLink.new()
	var client=Network.new(client_race,client_link,catalog,{"role":"client","car":"volt"})
	client.receive(host.roster_message(7),0)
	check(client_race.player.nid==1007 and client_race.player.is_player,"Client binds prediction to its seat")
	check(client_race.cars.any(func(car):return car.ghost),"Other clients remain authoritative ghosts")
	var packet: Dictionary=host.snapshot_message()
	client.receive(packet,0)
	check(client_race.state==race.state,"Client follows host race state")
	client.step(1.0/30.0,{"throttle":0.8,"steer":0.4,"reset":true,"horn":true})
	check(client_link.messages.any(func(value):return value.data.k=="in" and value.data.p==8),"Client sends horn without obsolete recovery bit")
	check(client_link.messages.any(func(value):return value.data.k=="in" and value.data.t==800),"Client transmits controls at 30 Hz")
	var predicted=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0,"skip_countdown":true})
	predicted.network_role="client"
	predicted.player.network_stock=true
	var frame: Dictionary=predicted.track.at(100.0)
	var offset: float=predicted.track.half_width+3.5
	predicted.player.place_at(frame.x+frame.rx*offset,frame.z+frame.rz*offset,atan2(-frame.tx,frame.tz))
	predicted.player.vx=frame.tx*20.0
	predicted.player.vz=frame.tz*20.0
	predicted.player.ar_rel=0.4
	predicted.player.kap_r=0.7
	predicted.step(1.0/60.0,{"throttle":0.8,"handbrake":true})
	check(predicted.session_stats.distance_meters>0.0 and predicted.session_stats.top_speed_kmh>0.0,"Client prediction records actual local distance and top speed")
	check(predicted.session_stats.off_track_seconds>0.0 and predicted.session_stats.drift_seconds>0.0,"Client prediction records off-road and drift exposure")
	check(predicted.race_clock==0.0,"Client statistics do not advance the authoritative clock")
	predicted.respawn()
	check(predicted.session_stats.resets==1,"Client local reset is counted")
	var Vehicle=load("res://scripts/driving/native_vehicle.gd")
	var ghost=Vehicle.new(catalog.cars[0],predicted.track)
	ghost.ghost=true
	ghost.place_at(predicted.player.pos.x+predicted.player.forward.x*2.0,predicted.player.pos.z+predicted.player.forward.z*2.0,predicted.player.yaw)
	predicted.cars.append(ghost)
	predicted.player.vx=predicted.player.forward.x*10.0
	predicted.player.vz=predicted.player.forward.z*10.0
	predicted.resolve_collisions()
	check(predicted.session_stats.collisions==1 and predicted.player.impact>0.0,"Client local impact contributes collision statistics")
	predicted.player.is_player=false
	var spectator_distance: float=predicted.session_stats.distance_meters
	predicted.step(1.0/60.0,{"throttle":1.0})
	check(predicted.session_stats.distance_meters==spectator_distance,"Spectating never accrues player statistics")
	for i in range(100): client.step(1.0/60.0,{"throttle":1.0})
	check(client.host_down,"Client detects a stalled authoritative feed")
	race.session_stats.merge({"distance_meters":2500.0,"off_track_seconds":20.0,"drift_seconds":12.0,"top_speed_kmh":180.0,"resets":3,"collisions":4,"last_collision_clock":50.0},true)
	race.telemetry.append({"time":50.0})
	host.start(true)
	check(race.session_stats.distance_meters==0.0 and race.session_stats.off_track_seconds==0.0 and race.session_stats.drift_seconds==0.0,"Each online start clears previous distance and exposure statistics")
	check(race.session_stats.top_speed_kmh==0.0 and race.session_stats.resets==0 and race.session_stats.collisions==0,"Each online start clears previous speed and incident statistics")
	check(race.telemetry.is_empty(),"Each online start begins a fresh telemetry trace")
	host.release(7)
	check(race.car_by_nid(1007)==null,"A departing seat is removed without resetting other cars")
	check(not host.wheel_physics and not packet.has("ty") and not packet.has("fx"),"Old peers use the original stock model and snapshot")
	host.receive({"k":"hey","fv":Network.WHEEL_PHYSICS_VERSION,"c":"volt"},8)
	host.start(true)
	client.receive(host.roster_message(8))
	var enhanced=race.car_by_nid(1008)
	var remote_start_brake_temperature: float=enhanced.thermal.brakes
	check(not enhanced.network_stock and not client_race.player.network_stock,"Two native peers use identical enhanced physics")
	enhanced.wheel_tyre_temp[3]=112.4
	enhanced.wheel_tyre_core[3]=81.2
	enhanced.wheel_tyre_pressure[3]=30.84
	enhanced.wheel_tyre_wear[3]=0.0725
	packet=host.snapshot_message()
	client.receive(packet)
	var received=client_race.player
	check(is_equal_approx(received.wheel_tyre_temp[3],112.4) and is_equal_approx(received.wheel_tyre_core[3],81.2)
		and is_equal_approx(received.wheel_tyre_pressure[3],30.84) and is_equal_approx(received.wheel_tyre_wear[3],0.0725),"Client receives the authoritative state of the loaded tyre")
	for sample in packet.ty:
		if int(sample[0])==received.nid:
			sample[13]=330
			sample[16]=-1
	client.receive(packet)
	check(is_equal_approx(received.wheel_tyre_temp[3],112.4),"An invalid wheel packet cannot partially overwrite temperatures")
	race.player.kap_r=-.31
	race.player.af_rel=.16
	race.player.wheel_load_ratio[0]=1.25
	race.player.contact[1]=0.
	race.player.wall_impact=.54
	var motion: Dictionary=host.snapshot_message(false)
	check(motion.q[0].size()==24 and motion.has("fx") and not motion.has("ty"),"Axle slip follows poses without changing the legacy wire")
	var ghost_car=client_race.car_by_nid(race.player.nid)
	client.elapsed+=.3
	client.receive(JSON.parse_string(JSON.stringify(motion)))
	client.elapsed+=.14
	client._pose_cars(.016)
	check(ghost_car.ghost and ghost_car.remote and not ghost_car.remote_parked,"An online rival is a visible remote participant")
	check(is_equal_approx(ghost_car.kap_r,-.31) and is_equal_approx(ghost_car.af_rel,.16) and is_equal_approx(ghost_car.wall_impact,.54),"Remote lock, understeer and barrier contact follow host")
	check(is_equal_approx(ghost_car.wheel_load_ratio[0],1.25) and is_zero_approx(ghost_car.wheel_load_ratio[2]),"Remote axle lift and individual loads survive quantization")
	check(is_zero_approx(received.kap_r),"Snapshots never replace the local tyre simulation")
	client.elapsed+=.45
	client._pose_cars(.016)
	check(ghost_car.remote_parked,"Lost snapshots cannot spray indefinitely")
	motion.fx[0][1]=999999
	client.receive(motion)
	client.elapsed+=.14
	client._pose_cars(.016)
	check(is_zero_approx(ghost_car.kap_r) and not ghost_car.remote_parked,"Reject invalid contact and clear old slip on recovery")
	var interpolated=Codec.Feed.new()
	interpolated.push(0.,wire,[0,0,0,0,100,100,100,100,0])
	interpolated.push(100.,wire,[0,-300,0,0,100,100,100,100,0])
	check(is_equal_approx(interpolated.sample(150.,100.)[25],-150.),"Slip is interpolated with the car, not ahead of it")
	host.receive({"k":"hey","c":"aurora","fv":2},9)
	client.receive(host.roster_message(8))
	check(race.player.network_stock and client_race.player.network_stock and not host.snapshot_message().has("ty"),"An older peer switches the whole room to compatible prediction")
	host.release(9)
	enhanced.thermal.brakes=630.0
	host.start(true)
	check(not race.player.network_stock and is_zero_approx(enhanced.wheel_tyre_wear[3]),"Following grid restores enhanced simulation and fresh tyres")
	check(enhanced.thermal.brakes==remote_start_brake_temperature,"Restarted room clears previous brake heat before the first lap")
	print("NETWORK CHECKS: %d, failures: %d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
