extends SceneTree
const Session=preload("res://scripts/network/native_online_session.gd")
class Loopback extends Session:
	var local_url:String
	func _use_traccia():
		super()
		assert(local_url.begins_with("ws://127.0.0.1:"))
		link.relays=[local_url]

class Grant extends RefCounted:
	var seat:int
	var ticket:String
	var nonce:String
	func available():return seat in [1,2]

var data:Dictionary
var clients=[]
var errors=0

func _initialize():
	data=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	call_deferred("test")
func check(ok,msg):
	if not ok:errors+=1
	print("OK " if ok else "FAIL ",msg)
func wait_for(pred,msg,ms=6000):
	var started=Time.get_ticks_msec()
	var last=started
	while not pred.call():
		var now=Time.get_ticks_msec()
		if now-started>ms:
			for driver in clients:print(driver.status," ",driver.error_text," ",driver.role)
			check(false,msg)
			return false
		for driver in clients:
			driver.step((now-last)*.001,{"throttle":.78})
			if driver.net and not driver.valley:driver.net.ready_to_drive()
		last=now
		await create_timer(.009).timeout
	check(true,msg)
	return true
func user(n,route):
	var p=Loopback.new(data)
	var g=Grant.new()
	g.seat=n
	g.ticket=OS.get_environment("TEST_PASS_"+str(n))
	g.nonce=OS.get_environment("TEST_NONCE_"+str(n))
	p.entitlement=g
	p.local_url=route
	p.relays=[route]
	clients.append(p)
	return p
func clear():
	for p in clients:p.leave()
	clients.clear()
func test():
	var rejected=Session.new(data)
	check(not rejected.host({"car_id":"traccia","name":"test owner"}),"unlinked names do not unlock")
	for valley in [false,true]:
		var route=OS.get_cmdline_user_args()[int(valley)]
		var mode="roam" if valley else "circuit"
		var cfg={"car_id":"traccia","mode":mode,"sync_grid":true,"opponents":2}
		var invalid=user(1,route)
		invalid.entitlement.ticket=OS.get_environment("TEST_PASS_2")
		invalid.host(cfg)
		await wait_for(func():return invalid.status=="refused" or invalid.status=="closed","wrong session denied "+mode)
		clear()
		var a=user(1,route)
		var b=user(2,route)
		a.host(cfg)
		if not await wait_for(func():return a.connected and (valley or a.ready),"host "+mode):clear();continue
		cfg.room=a.room
		b.join(cfg)
		if valley:
			if await wait_for(func():return b.net.pilots.size()==2 and a.net.pilots.size()==2,"both cars visible in convoy"):
				check(b.net.pilots[1].owner==1 and b.net.pilots[2].owner==2,"different verified seats")
				a.start()
				await wait_for(func():return b.net.launched and a.net.server_motion and b.net.server_motion,"shared Valley started")
				var car={"spec":{"id":"traccia"},"film":preload("res://scripts/roam/coating.gd").new()}
				car.film.screen=.62
				b.net._offer_coat(car,255)
				await wait_for(func():return a.net.pilots[2].get("windows")==255 and a.net.pilots[2].get("coat")==car.film.snapshot(),"guest glass and dirt")
				car.film.clean()
				a.net._offer_coat(car,255<<8)
				await wait_for(func():return b.net.pilots[1].get("windows")==65280,"host passenger window")
				await wait_for(func():return b.net.now>=b.net._coat_due,"next glass sample")
				b.net._offer_coat(car,0)
				await wait_for(func():return a.net.pilots[2].get("windows")==0 and a.net.pilots[2].get("coat")=="","remote shut and washed")
		else:
			if await wait_for(func():return b.ready and a.race.cars.size()>=4 and b.race.cars.size()>=4,"two racers and bots"):
				check(a.race.player.has_rack and b.race.player.has_rack,"players have Traccia")
				var panel=b.race.player.driver_panel
				check(panel and panel.adjust("distribution_dial",1) and panel.values.rearPhase==1,"4WS control")
				check(a.race.player.driver_panel and a.race.player.driver_panel.values.rearPhase==0,"independent 4WS")
				check(a.race.player.get_meta("traccia_seat")==1 and b.race.player.get_meta("traccia_seat")==2,"race owner IDs")
				check(a.race.cars.filter(func(c):return c.has_rack).size()==2,"bots get stock rivals")
				a.start()
				await wait_for(func():return a.race.state=="racing" and b.race.state=="racing","race launch",11000)
				await wait_for(func():return a.race.player.speed>1 and b.race.player.speed>1,"both driving on authority")
		clear()
	print("Traccia failures ",errors)
	quit(1 if errors else 0)
