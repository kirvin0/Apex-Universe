extends SceneTree
# Run via test_dual_relay.py or with -- live for a private WSS smoke test.
const Session = preload("res://scripts/network/native_online_session.gd")
const Pool = preload("res://scripts/network/relay_pool.gd")
var catalog: Dictionary
var failures:=0
var checks:=0
var live:=false
var urls:Array
const Drive=preload("res://scripts/roam/drive.gd")
const Valley=preload("res://tests/valley_range.gd")
const Ground=preload("res://scripts/roam/ground.gd")
const Ruts=preload("res://scripts/roam/ruts.gd")
var driver
var visitor
var third:Session
var host:Session
var guest:Session

func _initialize():
	call_deferred("run")

func check(ok:bool,description:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(description)
	return ok

func until(test:Callable,timeout:=6500)->bool:
	var start:=Time.get_ticks_msec()
	var last:=start
	while not test.call():
		var now:=Time.get_ticks_msec()
		if now-start>timeout:return false
		var dt:=float(now-last)*.001
		last=now
		if driver!=null:
			guest.net.offer(driver.player,true)
		if third!=null:
			third.step(dt)
			if visitor!=null:third.net.offer(visitor.player,true)
		host.step(dt,{"throttle":0.7})
		guest.step(dt,{"throttle":0.7})
		await create_timer(.005).timeout
	return true

func together()->bool:
	return host.connected and guest.connected and not guest.roster.is_empty() and host.link.url==guest.link.url

func pair(mode:String,pin:="",only_backup:=false)->bool:
	guest.leave()
	host.leave()
	host.relays=urls.duplicate()
	guest.relays=[urls[1],urls[0]]
	if only_backup:host.relays[0]="ws://127.0.0.1:1/ws"
	host.host({"server_url":pin,"name":"APEX host","mode":mode,"site":"factory","car_id":"aurora","paint":7,"opponents":0})
	if not check(await until(func():return host.connected,65000 if live else 6500),"Host connects: "+mode):
		return false
	if not pin.is_empty():check(host.link.url==pin,"Manual server stays pinned")
	if only_backup:check(host.link.url==urls[1],"Offline primary falls back")
	guest.join({"room":host.room,"name":"APEX guest","car_id":"volt","paint":1})
	if not check(await until(together,65000 if live else 6500),"Guest follows the invitation across endpoints"):
		return false
	print("Paired ",mode," at ",host.link.url)
	if mode=="roam":
		check(host.net.pilots.size()==2 and guest.net.you==2,"Exactly two pilots")
		check(guest.net.pilots[1].p==7 and host.net.pilots[2].p==1,"Garage colours")
		check(not host.net.soil.token.is_empty() and guest.net.soil.token==host.net.soil.token,"Shared terrain bank")
		host.start()
		check(await until(func():return guest.net.launched and guest.net.location=="factory"),"Valley launch")
	else:
		host.start()
		check(await until(func():return guest.race.state in ["countdown","racing"]),"Race start")
		check(host.net.participants==2 if host.net.dedicated else host.net.seats.size()==1,"Exactly one guest seat")
	return true

func run():
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	host=Session.new(catalog)
	guest=Session.new(catalog)
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="live":
		live=true
		urls=Pool.ENDPOINTS.duplicate()
	elif args.size()==3 and args[0].begins_with("ws://127.0.0.1:") and args[1].begins_with("ws://127.0.0.1:"):
		urls=[args[0],args[1]]
	else:
		quit(2)
		return
	if not live and args[2]=="circuit":
		for mode in ["roam","circuit"]:
			if await pair(mode):await split_route(mode)
		if await pair("circuit"):
			await cut_race()
		finish()
		return
	if not live:
		# A cold endpoint must not block or receive an admission request.
		var ok_body:='{"ok":true,"protocol":"apex-v1"}'.to_utf8_buffer()
		Pool._probe_complete(HTTPRequest.RESULT_SUCCESS,503,PackedStringArray(),ok_body)
		check(Pool.backup_status()==Pool.UNAVAILABLE,"HTTP 503 backs off without a WebSocket handshake")
		Pool._probe_complete(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),"<html>Starting...</html>".to_utf8_buffer())
		check(Pool.backup_status()==Pool.UNAVAILABLE,"Warm-up page is not a game server")
		Pool._probe_complete(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),ok_body)
		check(Pool.backup_status()==Pool.AVAILABLE,"Ready backup eligible again")
	await pair("circuit",urls[1])
	await pair("roam",urls[0])
	if live:
		await pair("roam",urls[1])
		await pair("circuit")
		await pair("roam")
	else:
		await refusals()
		await pair("roam","",true)
		if await pair("roam"):
			var invite:=host.room
			var initial:String=host.link.url
			var soil:String=host.net.soil.token
			# A brief client outage must not move the room.
			guest.link.socket.close()
			check(await until(func():return guest.link.state!="up"),"Disconnect seen")
			check(await until(together) and guest.link.url==initial and guest.net.soil.token==soil,"Rejoin in place")
			var mark:Vector2=await drive_in_mud()
			var original:float=driver.track.ruts.delta(mark)
			var start:=Time.get_ticks_msec()
			print("STOP_TEST_RELAY ",urls.find(initial))
			if check(await until(func():return together() and host.link.url!=initial and guest.net.launched,10500),"Survive relay shutdown"):
				print("Failover ms ",Time.get_ticks_msec()-start)
				check(guest.room==invite and host.room==invite,"Same invite")
				check(host.link.relay_changes==1 and guest.link.relay_changes==1,"One switch per peer")
				check(host.net.pilots.size()==2 and guest.net.pilots.size()==2 and guest.net.location=="factory","Keep convoy and location")
				check(not host.net.soil.token.is_empty() and host.net.soil.token==guest.net.soil.token,"Fresh shared terrain authority")
				check(guest.net.soil.token!=soil,"Migrated to a new terrain bank")
				await check_ground(mark,original)
			driver=null
		guest.leave()
		host.leave()
		host.host({"mode":"circuit"})
		host.leave()
		host.step(.5)
		check(host.link==null and host.status=="off","Cancelled probe stays cancelled")
	finish()

func split_route(mode:String):
	var original:String=host.link.url
	var code:=host.room
	var alternate=urls[1-urls.find(original)]
	# Only the host loses its route. Its guests still have a live socket.
	# Following a new host by code alone could admit an unrelated room.
	host.link.relays.erase(original)
	host.link.socket.close()
	var success=await until(func():return together() and host.link.url==alternate and (host.net.pilots.size()==2 if mode=="roam" else host.net.seats.size()==1),8500)
	if check(success,"All pilots follow a unilateral transfer"):
		check(host.room==code and guest.room==code and host.role=="host" and guest.role=="client","Keep leader on backup")
		check(guest.link.relay_changes==1 and host.link.relay_changes==1,"Exactly one move")
		if mode=="roam":check(guest.net.soil.token==host.net.soil.token and guest.net.launched,"Ground restored on backup")
		else:check(guest.race.state in ["countdown","racing"],"Grid survives the move")

func refusals():
	third=Session.new(catalog)
	third.relays=[host.link.url]
	third.host({"room":host.room,"mode":"roam"})
	check(await until(func():return third.status=="refused",1800),"Busy code must be refused")
	check(not third.connected and third.link.retry_at<0. and together(),"No second room or takeover")
	third.leave()
	third.relays=urls.duplicate()
	third.join({"room":"NOJOIN88"})
	check(await until(func():return third.status=="waiting",1900),"Missing code checks both and waits for host")
	third.leave()
	third.relays=["ws://127.0.0.1:1/ws","ws://127.0.0.1:2/ws"]
	third.host({"mode":"roam"})
	check(await until(func():return third.status=="retry",7100),"Both servers offline: bounded retries")
	third.leave()
	third=null

func drive_in_mud()->Vector2:
	driver=Drive.new()
	var spec=catalog.cars.filter(func(c):return c.id=="volt")[0]
	driver.open(Valley.new(),spec,Vector3(0.,0.,20.))
	driver.track.lane=Ground.BOG
	driver.player.paint_index=1
	for i in 42:
		driver.step(.016,{"throttle":.8})
		guest.net.offer(driver.player,false)
		guest.step(.016)
		host.step(.016)
		await create_timer(.007).timeout
	var grid=driver.track.ruts
	check(await until(func():return grid.outgoing.is_empty() and guest.net.soil.revision>0),"Old server accepts tyre marks")
	var at:=Vector2.ZERO
	var depth:=0.
	for id in grid.hot:
		for k in grid.hot[id].ink:
			var cell:int=k/Ruts.FIELDS
			var pos:=Vector2(id.x*32+(cell&31),id.y*32+(cell>>5))*.1
			if grid.delta(pos)<depth:
				at=pos
				depth=grid.delta(pos)
	check(depth<-.01,"Guest tyres leave real depressions")
	return at

func check_ground(at:Vector2,depth:float):
	visitor=Drive.new()
	visitor.open(Valley.new(),catalog.cars[0],Vector3(4.,0.,20.))
	visitor.track.lane=Ground.BOG
	check(visitor.track.ruts.delta(at)==0.,"New arrival has no old terrain cache")
	third=Session.new(catalog)
	third.relays=urls.duplicate()
	third.join({"room":host.room,"name":"Late driver","car_id":catalog.cars[0].id})
	check(await until(func():return third.connected and visitor.track.ruts.delta(at)<-.01),"Late driver receives migrated rut")
	check(absf(visitor.track.ruts.delta(at)-depth)<.004 and absf(driver.track.ruts.delta(at)-depth)<.004,"No repeated wheel pass")
	print("Rut before / after migration (m) ",depth," / ",visitor.track.ruts.delta(at))
	third.leave()
	third=null
	visitor=null
	guest.net.soil.welcome({"terrain":"1234567890abcdef"},"other trip")
	check(driver.track.ruts.hot.is_empty(),"Reused invite never carries another convoy's ruts")

func cut_race():
	if not check(await until(func():return host.race.state=="racing" and guest.race.state=="racing",8000),"Green flag"):return
	var car=host.race.car_by_nid(host.net.seats.values()[0].nid)
	var grid:Vector3=car.pos
	if not check(await until(func():return car.pos.distance_to(grid)>4.),"Guest is driving"):return
	var initial:String=host.link.url
	var invite:=host.room
	var before:Vector3=car.pos
	var start:=Time.get_ticks_msec()
	print("STOP_TEST_RELAY ",urls.find(initial))
	if not check(await until(func():return together() and host.link.url!=initial and host.net.seats.size()==1 and not guest.net.host_down and guest.race.state=="racing",10500),"Recover race on other server"):return
	print("Race failover ms ",Time.get_ticks_msec()-start)
	check(host.room==invite and guest.room==invite,"Same race code")
	check(host.race.state=="racing" and host.race.cars.size()==2 and guest.race.cars.size()==2,"No restart or duplicate cars")
	check(is_same(host.race.car_by_nid(host.net.seats.values()[0].nid),car) and car.paint_index==1,"Recover actual guest vehicle")
	check(car.pos.distance_to(before)<3. and car.pos.distance_to(grid)>3.,"Preserve track position")
	var at_return:Vector3=car.pos
	check(await until(func():return car.pos.distance_to(at_return)>4. and car.remote_input.get("throttle",0.)>.4),"Control after reconnect")

func finish():
	guest.leave()
	host.leave()
	print("DUAL RELAY CHECKS: ",checks,", failures: ",failures)
	quit(1 if failures else 0)
