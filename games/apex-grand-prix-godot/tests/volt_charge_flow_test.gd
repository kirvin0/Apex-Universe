extends SceneTree
## Real grid, local application/profile and simulated transport. No live room.
const Link=preload("res://tests/online_latency_test.gd").FakeLink
const Session=preload("res://scripts/network/native_online_session.gd")
const Race=preload("res://scripts/driving/native_race.gd")
const Net=preload("res://scripts/network/native_net_race.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Dash=preload("res://scripts/presentation/cockpit_dashboard.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
var checks:=0
var failures:=0
var app

func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize():
	call_deferred("run")

func session(role:String):
	var s=Session.new(app.catalog)
	s.role=role
	s.link=Link.new()
	s.race=Race.create(app.car(),app.track(),{"opponents":0,"laps":2})
	s.net=Net.new(s.race,s.link,app.catalog,{"role":role,"car":"volt"})
	return s

func tick(host,s,controls:Dictionary):
	if host==s:
		s.step(1./60.,controls)
		return
	# Deliver snapshots as well as inputs so the guest never enters
	# the disconnect safeguard (automatic braking after 1.5 seconds).
	s.link.messages.clear()
	host.link.messages.clear()
	s.step(1./60.,controls)
	for packet in s.link.messages:host.net.receive(packet.data,7)
	host.step(1./60.,{"throttle":1.})
	for packet in host.link.messages:s.net.receive(packet.data)

func play(client:bool,opening:float):
	var host=session("host")
	var s=session("client") if client else host
	if client:
		host.net.receive({"k":"hey","n":"Guest","c":"volt","fv":Net.WHEEL_PHYSICS_VERSION},7)
		s.net.receive(host.net.roster_message(7))
		host.link.messages.clear()
	host.net.start()
	if client:
		for packet in host.link.messages:s.net.receive(packet.data)
	app.start_online_race(s)
	var view=app.race_view
	view.set_process(false)
	var c=s.race.player
	check(c.is_player and c.spec.id=="volt" and c.service==null,"Local stock grid")
	for other in s.race.cars:
		if other!=c:check(other.online_charge==null,"Other driver has no claim on our profile")
	for i in 12:tick(host,s,{})
	var meter=Energy.meter(c)
	check(meter and absf(meter.left-opening)<1.e-6,"Personal charge restored and countdown free")
	if not meter:
		quit(1)
		return opening
	s.race.begin_racing()
	if client:host.race.begin_racing()
	var start_j:float=c.electric.energyJ
	for i in 340:tick(host,s,{"throttle":1.})
	var low:float=meter.left
	for i in 28:tick(host,s,{"brake":.8})
	check(not s.net.host_down,"Still connected when braking")
	var left:float=meter.left
	check(left>low and left<opening,"Braking recovers some of the energy spent")
	check(absf(opening-left-(start_j-c.electric.energyJ)/3600000.)<.000001,"Only measured net power is charged")
	s.race.respawn()
	check(meter.left==left,"Road recovery does not reset battery")
	var dash=Dash.new()
	dash.set_readings(c)
	view._update_hud()
	check(dash.readings.battery==view.instruments.fuel and dash.readings.battery==Energy.charge_percent(left/82.),"Both screens show the same personal charge")
	dash.free()
	if client:
		s.race.finish_session()
		check(absf(app.profile.data.tanks.volt.left-left)<1.e-6,"Client finish saved before lobby")
	else:
		var before:Dictionary=app.profile.data.tanks.duplicate(true)
		var path:String=app.profile.path
		app.profile.path=path+"/not-a-folder"
		check(not view._save_service() and before==app.profile.data.tanks,"Unwritable profile rolls back")
		app.profile.path=path
		check(view._save_service() and view._save_service(),"Failed settlement retries once")
		host.net.start(true)
		check(absf(Energy.meter(c).left-left)<1.e-6,"Grid restart keeps personal charge")
		for i in 175:s.step(1./60.,{"throttle":1.})
		check(Energy.meter(c).left<left,"Rematch has a fresh interval")
		left=Energy.meter(c).left
	view._leave_race("home")
	await process_frame
	await process_frame
	var loaded=Profile.new(app.catalog)
	check(loaded.load_from(app.profile.path) and absf(loaded.data.tanks.volt.left-left)<1.e-6,"Exit is durable and never double-billed")
	check(app.body.get_node("FuelStop").text.contains(Energy.new("volt",loaded.data).display()),"Home shows the saved battery")
	check(loaded.data.tanks.aurora.left==16.5 and loaded.data.tanks.volt.spent==7,"No cross-car refill or spontaneous charge purchase")
	if client:host.leave()
	return left

func run():
	var path:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if path.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(path+"/"):
		push_error("Isolated profile required")
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.settings.quality="low"
	app.settings.camera="chase"
	app.active_event={}
	app.track_id="apex-park"
	if "volt" not in app.profile.data.ownedCars:app.profile.data.ownedCars.append("volt")
	app._select_owned_car("volt")
	app.profile.data.tanks={"volt":{"left":82.,"spent":7},"aurora":{"left":16.5}}
	check(app.profile.save(),"Initial profile")
	var left:float=await play(false,82.)
	await play(true,left)
	check(Energy.charge_percent(1.)==100 and Energy.charge_percent(.999)==99 and Energy.charge_percent(0.)==0,"Only a full battery displays 100%")
	app.queue_free()
	await process_frame
	await process_frame
	print("VOLT_CHARGE_FLOW ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
