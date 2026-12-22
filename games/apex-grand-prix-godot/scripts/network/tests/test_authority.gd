extends SceneTree
const Session=preload("res://scripts/network/native_online_session.gd")
var catalog:Dictionary
var pilots:=[]
var hold_grid:=false
var address:String
var failures:=0

func _initialize():
	address=OS.get_cmdline_user_args()[0]
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	call_deferred("run")

func wait_for(predicate:Callable,label:String,limit:=4500)->bool:
	var start:=Time.get_ticks_msec()
	var last:=start
	while not predicate.call():
		var now:=Time.get_ticks_msec()
		if now-start>limit:
			failures+=1
			print("FAIL ",label)
			for p in pilots:
				if p.net:print([p.status,p.error_text,p.role,p.net.role,p.link.state,p.net.snapshots,p.race.state,p.race.race_clock])
			return false
		for p in pilots:
			p.step((now-last)*.001,{"brake":1.} if hold_grid else {"throttle":.78})
			if p.net:p.net.ready_to_drive()
		last=now
		await create_timer(.007).timeout
	print("PASS ",label)
	return true

func check(cond:bool,label:String):
	if not cond:failures+=1
	print("PASS " if cond else "FAIL ",label)

func driver():
	var p:=Session.new(catalog)
	pilots.append(p)
	if address=="auto":p.relays=Session.Pool.ENDPOINTS.duplicate()
	else:p.relays=[address]
	return p

func run():
	var a=driver()
	var b=driver()
	a.host({"car_id":"aurora","opponents":2,"name":"Race test","sync_grid":true})
	if await wait_for(func():return a.ready and a.net.dedicated,"server owns room",8000):
		b.refresh_rooms(a.link.url)
		if await wait_for(func():return b._browse_ok,"public room query answered"):
			check(b.rooms.is_empty(),"private invite codes never listed")
		b.join({"room":a.room,"car_id":"volt","paint":4,"sync_grid":true})
		if await wait_for(func():return b.ready and a.roster.s.size()==4 and b.net.snapshots>0,"two clients, two bots"):
			check(a.net.role=="client" and b.net.role=="client" and a.race.ai.is_empty() and b.race.ai.is_empty(),"no client AI or host physics")
			check(a.net.you!=b.net.you and b.race.player.paint_index==4,"independent seats and liveries")
			b.link.send({"k":"manage","action":"start"},"host")
			b.link.send({"k":"snap","st":2,"q":[]},"host")
			var start:=Time.get_ticks_msec()
			await wait_for(func():return Time.get_ticks_msec()-start>280,"unauthorised packet window")
			check(a.race.state=="idle","guest cannot start or forge snapshot")
			a.start()
			if await wait_for(func():return a.race.race_clock>1.3 and b.race.race_clock>1.3,"grid, countdown and simulation",11000):
				check(a.net.prediction.accepted>5 and b.net.prediction.accepted>5 and b.race.player.speed>1.,"predicted controls acknowledged")
				check(b.race.car_by_nid(100).speed>1.,"server AI moves")
				var witness=a.race.car_by_nid(b.net.you)
				b.step(.017,{"neutral":true})
				await wait_for(func():return witness.selector==0 and witness.forward_speed>1.,"peer sees N while rolling")
				b.step(.017,{"shift_down":true})
				await wait_for(func():return witness.selector==-1 and b.race.player.selector==-1 and witness.forward_speed>0.,"server confirms moving R without reversing momentum")
				b.step(.017,{"ignition":true,"neutral":true})
				await wait_for(func():return not witness.engine_running and witness.selector==0,"peer sees ignition off and neutral")
				b.step(.017,{"ignition":true})
				await wait_for(func():return witness.engine_running and witness.selector==0,"peer sees restart in neutral")
				var before:float=b.race.race_clock
				var identity:int=b.net.you
				var local=b.race.player
				a.pause()
				await wait_for(func():return b.race.state=="paused","pause")
				a.leave()
				await wait_for(func():return b.role=="host" and b.race.race_clock>before+.5,"creator exit, clock continues")
				check(b.net.you==identity and b.race.player==local and b.net.role=="client" and b.last_participant(),"no migration of simulation")
				var c=driver()
				c.join({"room":b.room,"car_id":"nord"})
				await wait_for(func():return c.ready and c.race.race_clock>before,"late driver joins in motion")
				var old_id:int=c.link.id
				c.link.socket.close()
				await wait_for(func():return c.connected and c.link.id!=old_id and not c.net.awaiting_pose and c.race.state=="racing","return to same server after drop",8000)
				check(c.race.player.spec.id=="nord" and b.net.participants==2,"no duplicate after reconnect")
				c.leave()
				await wait_for(func():return b.last_participant(),"last human warning")
				b.start()
				await wait_for(func():return b.race.state=="countdown" and b.race.race_clock<.01,"new organiser rematch")
	for p in pilots:p.leave()
	pilots.clear()
	var spectator=driver()
	spectator.host({"track_id":"drag-strip","host_plays":false,"opponents":0})
	if await wait_for(func():return spectator.connected and spectator.net.dedicated,"server spectator room"):
		var first=driver()
		var second=driver()
		first.join({"room":spectator.room,"car_id":"aurora"})
		second.join({"room":spectator.room,"car_id":"volt"})
		if await wait_for(func():return spectator.ready and spectator.roster.s.size()==2 and first.ready and second.ready,"two drag seats plus spectator"):
			check(spectator.net.you==0 and first.net.you!=second.net.you,"spectator does not drive")
			hold_grid=true
			spectator.start()
			if await wait_for(func():return first.race.state=="racing" and second.race.state=="racing","drag server countdown",8500):
				var peer=second.race.car_by_nid(first.net.you)
				first.step(.017,{"lever_press":true,"neutral":true})
				await wait_for(func():return peer.parking and peer.selector==0,"park latch and neutral at second client")
				first.step(.017,{"shift_down":true})
				await wait_for(func():return peer.parking and peer.reverse,"explicit reverse at rest at second client")
				first.step(.017,{"ignition":true})
				await wait_for(func():return not peer.engine_running and peer.parking and peer.reverse,"parked in reverse with ignition off")
				var old_link:int=first.link.id
				first.link.socket.close()
				if await wait_for(func():return first.connected and first.link.id!=old_link and not first.net.awaiting_pose and first.race.state=="racing","restore parked driver after drop",9000):
					check(not first.race.player.engine_running and first.race.player.parking and first.race.player.selector==-1,"recovered power, latch and reverse")
					await wait_for(func():return second.race.car_by_nid(first.net.you)!=null,"parked driver returns to peer")
					peer=second.race.car_by_nid(first.net.you)
				first.step(.017,{"ignition":true})
				await wait_for(func():return peer.engine_running and peer.parking and peer.reverse,"restart without clearing selected gear")
				first.step(.017,{"lever_press":true})
				await wait_for(func():return not peer.parking and peer.reverse,"release parking without losing reverse")
	for p in pilots:p.leave()
	pilots.clear()
	print("Authority failures ",failures)
	quit(1 if failures else 0)
