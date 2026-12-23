extends SceneTree

var errors: Array[String] = []
var checks := 0
class LobbyApp:
	extends Node
	var catalog: Dictionary
	var online_session
	var selected_car := "aurora"
	var track_id := "apex-park"
	var laps := 1
	var opponents := 0
	var difficulty := "normal"
	var transmission := "auto"
	var popup: Control
	func track() -> Dictionary:
		return catalog.tracks[0]
	func dialog(_title: String,content: Control) -> VBoxContainer:
		popup=Control.new()
		add_child(popup)
		var column:=VBoxContainer.new()
		popup.add_child(column)
		column.add_child(content)
		return column

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		errors.append(message)
		push_error(message)

func run() -> void:
	var Link=load("res://scripts/network/native_net_link.gd")
	var Network=load("res://scripts/network/native_net_race.gd")
	var Race=load("res://scripts/driving/native_race.gd")
	if not Link.can_instantiate() or not Network.can_instantiate():
		quit(1)
		return
	var relay_url := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size()>0 else "ws://127.0.0.1:8123/ws"
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var room: String=Link.room_code()
	var host_link=Link.new({"url":relay_url,"role":"host","room":room,"name":"Native host","autoReconnect":false})
	var client_link=Link.new({"url":relay_url,"role":"client","room":room,"name":"Native client","autoReconnect":false})
	var host_race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var client_race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":0})
	var host=Network.new(host_race,host_link,catalog,{"role":"host","paint":7,"style":539})
	var client=Network.new(client_race,client_link,catalog,{"role":"client","car":"volt","paint":1,"style":21})
	check(host_link.open(),"Native host opens WebSocketPeer")
	var start := Time.get_ticks_msec()
	while host_link.welcome.is_empty() and Time.get_ticks_msec()-start<4000:
		host.step(0.01,{})
		await create_timer(0.01).timeout
	check(not host_link.welcome.is_empty(),"Existing Python relay welcomes native host")
	check(client_link.open(),"Native client opens WebSocketPeer")
	start=Time.get_ticks_msec()
	while client.roster.is_empty() and Time.get_ticks_msec()-start<4000:
		host.step(0.01,{})
		client.step(0.01,{})
		await create_timer(0.01).timeout
	check(not client.roster.is_empty() and host.seats.size()==1,"Native peers exchange hello and roster through original relay")
	if client.roster.is_empty():
		host.stop()
		client.stop()
		quit(1)
		return
	host.start(true)
	for i in range(220):
		host.step(1.0/60.0,{"throttle":1.0})
		client.step(1.0/60.0,{"throttle":0.9})
		await create_timer(0.005).timeout
	var remote=host_race.car_by_nid(client.you)
	check(remote!=null and remote.paint_index==1 and client_race.car_by_nid(1).paint_index==7,"Circuit peers keep independent garage paint")
	check(remote!=null and remote.style_index==21 and client_race.car_by_nid(1).style_index==539,"Circuit liveries reach both peers")
	# The full studio selection is still one scalar, including the upper
	# precision boundary of a saved JSON profile. Repaint without rejoining.
	var studio=preload("res://scripts/presentation/livery.gd")
	host.set_paint(7,studio.LIMIT-1)
	client.set_paint(1,studio.LIMIT-2)
	for _i in 60:
		host.step(1./60.,{"throttle":1.})
		client.step(1./60.,{"throttle":.9})
		await create_timer(.005).timeout
		if remote.style_index==studio.LIMIT-2 and client_race.car_by_nid(1).style_index==studio.LIMIT-1:break
	check(remote.style_index==studio.LIMIT-2 and client_race.car_by_nid(1).style_index==studio.LIMIT-1,"Custom numbers, independent decals and factory switches survive relay")
	check(remote!=null and remote.speed>2.0,"Authoritative host drives the remote car from real WebSocket inputs")
	check(client.snapshots>30 and host.sent>30,"Snapshots and inputs flow repeatedly at configured cadence")
	check(client_race.state=="racing" and client_race.race_clock>2.0,"Guest follows host state and clock")
	check(client_race.player.pos.distance_to(remote.pos)<9.0,"Client prediction reconciles to authoritative car")
	check(host_link.rtt>=0.0 and client_link.rtt>=0.0,"Transport receives relay ping responses")
	# Brake the host only, observe the interpolated copy from the client's car.
	var peer=client_race.car_by_nid(host_race.player.nid)
	var Wheels=load("res://scripts/presentation/vehicle_geometry.gd")
	var Road=load("res://scripts/presentation/rendered_road.gd")
	Road.configure(client_race.track,catalog.tracks[0])
	var smoke=load("res://scripts/presentation/wheel_spray.gd").new(client_race.track)
	var marks=load("res://scripts/presentation/apex_park_tyre_marks.gd").new(client_race.track)
	root.add_child(smoke)
	root.add_child(marks)
	var carrier=Node3D.new()
	root.add_child(carrier)
	var model=load("res://assets/cars/%s-race.glb"%peer.spec.id).instantiate()
	carrier.add_child(model)
	var wheels=Wheels.bind(model,peer.spec)
	var locked=0
	for tick in 45:
		host.step(1./60.,{"handbrake":true})
		client.step(1./60.,{})
		Wheels.ground_carrier(carrier,wheels,peer,client_race.track)
		Wheels.apply(wheels,peer,1./60.,client_race.track)
		smoke.advance(1./60.)
		smoke.sample_car(peer,wheels,client_race.player,1./60.)
		marks.deposit(peer,wheels,client_race.player.pos,1./60.)
		if peer.kap_r<-.22: locked+=1
		await create_timer(.005).timeout
	print("Remote lock ",locked," frames, mist ",smoke.batches[2].multimesh.visible_instance_count," marks ",marks.sequence)
	check(locked>10 and smoke.batches[2].visible and not smoke.batches[0].visible,"Actual remote car smokes from host slip")
	check(marks.sequence>0,"Actual remote car leaves skid marks")
	smoke.free()
	carrier.free()
	marks.free()
	# Exercise targeted reliable contact delivery on the same socket as
	# replaceable motion snapshots. No client-side geometric hit is needed.
	var impacts:=[0]
	client_race.player_contact.connect(func(_value,_point):impacts[0]+=1)
	var lead=host_race.player
	remote.place_at(lead.pos.x-lead.forward.x*3.,lead.pos.z-lead.forward.z*3.,lead.yaw)
	remote.vx=lead.vx+lead.forward.x*12.
	remote.vz=lead.vz+lead.forward.z*12.
	host.step(1./60.,{})
	start=Time.get_ticks_msec()
	while impacts[0]==0 and Time.get_ticks_msec()-start<2000:
		client.step(1./60.,{})
		await create_timer(.005).timeout
	check(impacts[0]==1 and client_race.player.impact>.1,"Host-confirmed body impact arrives through the real relay")
	client.stop()
	# The relay drains its writer and socket before announcing a departure.
	# Wait on the real transport, independent of the platform's frame cadence.
	start=Time.get_ticks_msec()
	while not host.seats.is_empty() and Time.get_ticks_msec()-start<4000:
		host.step(1.0/60.0,{})
		await create_timer(0.005).timeout
	check(host.seats.is_empty(),"Relay leave removes the native remote seat")
	host.stop()
	# Drive the actual native lobby controls and the session facade against the
	# same relay. This verifies the create/join/start/leave actions without a UI
	# window or a second implementation of their callbacks.
	var Lobby=load("res://scripts/presentation/lobby_screen.gd")
	if not Lobby.can_instantiate():
		quit(1)
		return
	var host_app:=LobbyApp.new()
	host_app.catalog=catalog
	root.add_child(host_app)
	var host_lobby=Lobby.build(host_app)
	host_lobby.server_edit.text=relay_url
	host_lobby.name_edit.text="Lobby host"
	host_lobby._create()
	start=Time.get_ticks_msec()
	while not host_app.online_session.connected and Time.get_ticks_msec()-start<4000:
		host_app.online_session.step(0.01,{})
		await create_timer(0.005).timeout
	check(host_app.online_session.connected,"Lobby create control opens a real native room")
	var guest_app:=LobbyApp.new()
	guest_app.catalog=catalog
	root.add_child(guest_app)
	var guest_lobby=Lobby.build(guest_app)
	guest_lobby.server_edit.text=relay_url
	guest_lobby.name_edit.text="Lobby guest"
	guest_lobby.room_edit.text=host_app.online_session.room
	guest_lobby._join()
	start=Time.get_ticks_msec()
	while (guest_app.online_session.net==null or guest_app.online_session.net.roster.is_empty()) and Time.get_ticks_msec()-start<4000:
		host_app.online_session.step(0.01,{})
		guest_app.online_session.step(0.01,{})
		await create_timer(0.005).timeout
	check(guest_app.online_session.ready,"Lobby join control receives the authoritative field")
	check(host_lobby.roster_list.item_count==2 and guest_lobby.roster_list.item_count==2,"Lobby roster controls display both real peers")
	host_lobby._start()
	for i in range(20):
		host_app.online_session.step(0.02,{})
		guest_app.online_session.step(0.02,{})
		await create_timer(0.005).timeout
	check(host_app.online_session.race.state=="countdown" and guest_app.online_session.race.state=="countdown","Lobby start enters the same host-owned countdown on both peers")
	guest_lobby._leave()
	check(guest_app.online_session.net==null and guest_lobby.start_button.disabled,"Lobby leave closes the guest and clears its actions")
	host_lobby._leave()
	# The same server must support an invitation to Blackstone Valley
	# without accidentally booting a fallback circuit on the guest.
	var leader=host_app.online_session
	var pilot=guest_app.online_session
	leader.host({"server_url":relay_url,"mode":"roam","car_id":"aurora","site":"factory","paint":7})
	start=Time.get_ticks_msec()
	while leader.status!="waiting" and Time.get_ticks_msec()-start<5000:
		leader.step(.016)
		await create_timer(.01).timeout
	check(leader.room.begins_with("V-") and leader.valley and leader.connected,"Host creates a valley invitation")
	pilot.join({"room":leader.room,"car_id":"volt","server_url":relay_url,"paint":1})
	start=Time.get_ticks_msec()
	while pilot.roster.is_empty() and Time.get_ticks_msec()-start<5000:
		leader.step(.016)
		pilot.step(.016)
		await create_timer(.01).timeout
	check(pilot.valley and pilot.race==null and pilot.net.you==2 and leader.net.pilots.size()==2,"Code selects the correct room and unique slots")
	check(pilot.net.pilots[1].p==7 and leader.net.pilots[2].p==1,"Valley sends both garage finishes")
	leader.start()
	start=Time.get_ticks_msec()
	while not pilot.net.launched and Time.get_ticks_msec()-start<4000:
		leader.step(.016)
		pilot.step(.016)
		await create_timer(.01).timeout
	check(pilot.net.launched and pilot.net.location=="factory","Guest receives leader's starting point")
	var run=load("res://scripts/roam/drive.gd").new()
	run.open(load("res://tests/valley_range.gd").new(),catalog.cars[0],Vector3.ZERO)
	run.player.paint_index=5
	for i in 68:
		run.step(.016,{"throttle":1.})
		leader.net.offer(run.player,false)
		leader.step(.016)
		pilot.step(.016)
		await create_timer(.006).timeout
	check(pilot.net.feeds.has(1) and pilot.net.feeds[1].sequence>=5,"Valley poses cross real WebSocket connections")
	if pilot.net.feeds.has(1):
		var state:Array=pilot.net.feeds[1].sample(pilot.net.now)
		check(state.size()==54 and state[2]>100,"Pose includes moving chassis and four tyres")
		var bad=state.duplicate()
		bad[1]=NAN
		check(not pilot.net._accept(1,{"q":65000,"p":bad}),"Reject malformed remote state")
		check(not leader.net._accept(1,{"q":2,"p":state}),"A peer cannot replace the local pilot")
	check(pilot.net.pilots[1].p==5,"A finish change is visible without restarting the drive")
	var rut_position:Vector2=await shared_terrain(leader,pilot,run,catalog)
	var terrain_id:String=leader.net.soil.token
	# The reconnect must not create another car, even if the relay drains
	# the guest's old socket later than the new connection.
	for side in [pilot,leader]:
		var old_id:int=side.link.id
		var other=pilot if side==leader else leader
		var untouched:int=other.link.id
		side.link.socket.close(1000,"Simulating a network interruption")
		start=Time.get_ticks_msec()
		while Time.get_ticks_msec()-start<5500:
			leader.step(.016)
			pilot.step(.016)
			if side.link.id!=old_id and pilot.net.you==2 and leader.net.pilots.size()==2 and pilot.net.pilots.size()==2:break
			await create_timer(.01).timeout
		check(side.link.id!=old_id and pilot.net.launched and pilot.net.you==2 and leader.net.pilots.size()==2,"Same guest slot after retry of "+side.role)
		check(other.connected and other.link.id==untouched,"Other driver stays connected during "+side.role+" retry")
		check(pilot.net.pilots.get(1,{}).get("p")==5 and leader.net.pilots.get(2,{}).get("p")==1,"Paint retained after retry of "+side.role)
	# Another session using the same display name cannot displace this host.
	var stranger=Link.new({"url":relay_url,"room":leader.room,"role":"host","name":leader.link.name,"autoReconnect":false})
	stranger.open()
	start=Time.get_ticks_msec()
	while stranger.state!="down" and Time.get_ticks_msec()-start<2500:
		stranger.poll(.016)
		leader.step(.016)
		pilot.step(.016)
		await create_timer(.01).timeout
	check(stranger.state=="down" and stranger.welcome.is_empty() and leader.connected and pilot.connected,"Room code alone cannot resume an active host")
	stranger.close()
	# Leave the old socket open on the server while the genuine leader
	# rejoins. Waiting for the idle timeout would take more than a minute.
	var former=leader.link.socket
	var previous_id:int=leader.link.id
	var previous_pilot:int=pilot.link.id
	leader.link.socket=null
	leader.link._down({"code":1006})
	start=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<4700:
		former.poll()
		leader.step(.016)
		pilot.step(.016)
		if leader.connected and pilot.connected and leader.link.id!=previous_id and pilot.net.you==2 and leader.net.pilots.size()==2:break
		await create_timer(.01).timeout
	check(leader.connected and leader.link.id!=previous_id and leader.net.pilots.size()==2,"Host can resume while the original socket is still open")
	check(pilot.connected and pilot.link.id==previous_pilot and pilot.net.launched and pilot.net.you==2 and pilot.net.pilots.size()==2,"Pilot stays connected throughout half-open host recovery")
	check(pilot.net.pilots.get(1,{}).get("p")==5 and leader.net.pilots.get(2,{}).get("p")==1,"Two paints remain after half-open recovery")
	former.close()
	check(terrain_id!="" and terrain_id==leader.net.soil.token and terrain_id==pilot.net.soil.token,"Ground survives host and guest reconnection")
	var fresh=load("res://tests/valley_range.gd").new()
	run.open(fresh,catalog.cars[0],Vector3(8.,0.,20.))
	run.player.paint_index=5
	start=Time.get_ticks_msec()
	while fresh.ruts.delta(rut_position)>-.01 and Time.get_ticks_msec()-start<1600:
		leader.net.offer(run.player,true)
		leader.step(.016)
		pilot.step(.016)
		await create_timer(.009).timeout
	check(fresh.ruts.delta(rut_position)<-.01,"Fresh driver world recovers the first rut from server after takeover")
	pilot.leave()
	leader.leave()
	host_app.queue_free()
	guest_app.queue_free()
	await process_frame
	print("LIVE RELAY CHECKS: %d, failures: %d"%[checks,errors.size()])
	quit(0 if errors.is_empty() else 1)

# Two independent physics worlds exchange wheel deformation via the real
# relay. The distant driver's car is never rendered on the observer.
func shared_terrain(leader,pilot,driver,catalog):
	var Valley=load("res://tests/valley_range.gd")
	var Ground=load("res://scripts/roam/ground.gd")
	var Ruts=load("res://scripts/roam/ruts.gd")
	var second=load("res://scripts/roam/drive.gd").new()
	var model=catalog.cars.filter(func(spec):return spec.id==pilot.net.me.c)[0]
	second.open(Valley.new(),model,Vector3(-8.,0.,20.))
	second.player.paint_index=pilot.net.me.p
	driver.track.lane=Ground.BOG
	second.track.lane=Ground.BOG
	driver.place(Vector3(1400.,0.,20.))
	pilot.net.soil.bind(second.track)
	var a=driver.track.ruts
	var b=second.track.ruts
	check(a.shared and b.shared and leader.net.soil.token==pilot.net.soil.token,"Both clients negotiated one terrain bank")
	for i in 48:
		second.step(.016,{"throttle":1.})
		pilot.net.offer(second.player,false)
		leader.net.offer(driver.player,true)
		pilot.step(.016)
		leader.step(.016)
		await create_timer(.007).timeout
	var mark:=Vector2.ZERO
	var low:=0.
	for id in b.hot:
		var page=b.hot[id]
		for k in page.ink:
			var idx:int=k/Ruts.FIELDS
			var at:=Vector2(id.x*32+(idx&31),id.y*32+(idx>>5))*.1
			if b.delta(at)<low:
				low=b.delta(at)
				mark=at
	check(low<-.01,"Guest tyres cut real depressions")
	check(a.hot.is_empty(),"No distant map flooding")
	driver.place(Vector3(8.,0.,20.))
	var start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<2100:
		pilot.net.offer(second.player,true)
		leader.net.offer(driver.player,true)
		pilot.step(.016)
		leader.step(.016)
		if a.delta(mark)<-.01 and b.outgoing.is_empty() and pilot.net.soil.revision==leader.net.soil.revision:break
		await create_timer(.009).timeout
	var original=Ground.Patch.new()
	var copy=Ground.Patch.new()
	second.track.sample(mark,original)
	driver.track.sample(mark,copy)
	print("Shared ground at ",mark," rut: ",original.rut," / ",copy.rut,", packed: ",original.packed," / ",copy.packed)
	check(copy.rut>.01 and absf(copy.rut-original.rut)<.004 and absf(copy.height-original.height)<.004,"Late arrival feels same physical rut")
	check(absf(copy.packed-original.packed)<.005 and absf(copy.pore_water-original.pore_water)<.005 and absf(copy.churn-original.churn)<.005,"Wheel reads matching moisture and compaction")
	check(a.outgoing.is_empty() and not a.received.is_empty(),"Remote edits notify a stationary viewer and never echo")
	var edit_count:int=a.edited
	if leader.net.feeds.has(2):
		var other=load("res://scripts/roam/valley_vehicle.gd").new(second.player.spec,driver.track)
		var motion=leader.net.feeds[2]
		for i in 12:motion.pose(other,load("res://scripts/network/valley_motion.gd").pack(second.player,false),.016)
	check(a.edited==edit_count,"Rendering the other car cannot dig a second rut")
	# Dig a second path with the leader while the guest watches.
	b.received.clear()
	for i in 26:
		driver.step(.016,{"throttle":.8})
		leader.net.offer(driver.player,false)
		pilot.net.offer(second.player,true)
		pilot.step(.016)
		leader.step(.016)
		await create_timer(.008).timeout
	var arrived:=false
	for tile in b.received:
		if tile.x>0:arrived=true
	check(arrived,"Leader's wheels also reach the stationary guest")
	return mark
