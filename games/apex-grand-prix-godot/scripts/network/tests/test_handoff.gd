extends SceneTree
# Use temporary sessions only. The optional WSS tests never stop a service.
const Session=preload("res://scripts/network/native_online_session.gd")
const Pool=preload("res://scripts/network/relay_pool.gd")
var catalog:Dictionary
var pilots:Array=[]
var url:String
var checks:=0
var failed:=0

func _initialize():
	call_deferred("run")

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failed+=1
		print("Failed at ",url," ",label, " ",pilots.map(func(p):return [p.role,p.status,p.error_text,p.link.state if p.link else "off"]))
		push_error(label)
	return ok

func until(test:Callable,ms:=4500)->bool:
	var start:=Time.get_ticks_msec()
	var last:=start
	while not test.call():
		var now:=Time.get_ticks_msec()
		if now-start>ms:return false
		for p in pilots:p.step(minf(.05,(now-last)*.001),{"throttle":.68})
		last=now
		await create_timer(.007).timeout
	return true

func join(code:String,id:String,paint:int):
	var p=Session.new(catalog)
	pilots.append(p)
	p.join({"room":code,"car_id":id,"paint":paint,"name":"Driver "+str(paint),"server_url":url})
	return p

func clear_all():
	for p in pilots:p.leave()
	pilots.clear()

func transfer(mode:String,lobby:bool):
	var roam:=mode=="roam"
	var a:=Session.new(catalog)
	pilots.append(a)
	a.host({"mode":mode,"site":"factory","server_url":url,"host_plays":not lobby,"opponents":1 if not roam else 0})
	if not check(await until(func():return a.connected,62000),"Leader connected"):return
	if not check(a.link.welcome.get("handoff")==1,"Relay negotiates leadership transfer"):return
	var code:=a.room
	check(a.last_participant(),"Bots do not count as participants")
	var b=join(code,"volt",5)
	if not check(await until(func():return not b.roster.is_empty()),"First driver seated"):return
	var c=join(code,"aurora",2)
	if not check(await until(func():return not c.roster.is_empty() and b.roster.s.size()==c.roster.s.size()),"Second driver seated"):return
	check(not a.last_participant() and not c.last_participant(),"Multiple participants")
	var bid:int=b.link.id
	var cid:int=c.link.id
	var token:String=a.net.soil.token if roam else ""
	var car
	var prior:=0.
	if not lobby:
		a.start()
		if roam:
			check(await until(func():return b.net.launched and c.net.launched),"All driving")
		else:
			if not check(await until(func():return b.race.race_clock>.95 and c.race.state=="racing",9500),"Race moving"):return
			car=b.race.player
			prior=b.race.race_clock
			a.pause()
			check(await until(func():return b.race.state=="paused" and c.race.state=="paused"),"Paused before departure")
	a.leave()
	if not check(await until(func():return b.role=="host" and c.role=="client" and not c.roster.is_empty() and c.roster.s.size()==(2 if roam else 3)),"Elect the first remaining driver"):return
	check(b.link.id==bid and c.link.id==cid and b.room==code and c.room==code,"Same sockets and invitation")
	check(b.net.role=="host" and b.link.role=="host" and b.connected and c.connected,"Consistent authority")
	check(not b.last_participant(),"Second driver still present")
	if roam:
		check(b.net.soil.token==token and c.net.soil.token==token and b.net._trip==c.net._trip,"Keep server terrain and trip")
		check(b.net.you==1 and b.net.pilots[1].c=="volt" and c.net.pilots[1].p==5,"Promote the correct Valley car")
		check(b.net.location=="factory" and c.net.location=="factory","Keep meeting point")
	else:
		check(b.race.network_role=="host" and b.race.ai.size()==1,"Rebuild opponent controller")
		check(b.race.player.spec.id=="volt" and b.race.player.paint_index==5,"Retain race car")
		if not lobby:
			check(is_same(car,b.race.player) and b.race.race_clock>=prior,"Clock and local car survive")
			check(await until(func():return c.race.race_clock>prior+.55 and b.race.state=="racing"),"Resume paused race")
			check(b.race.car_by_nid(c.net.you).speed>1.0,"Client input still drives its vehicle")
	if lobby:
		b.start()
		check(await until(func():return c.net.launched if roam else c.race.state=="countdown"),"New leader can start")
	var d=join(code,"veloce",3)
	if not check(await until(func():return not d.roster.is_empty() and d.roster.s.size()==(3 if roam else 4)),"Late join through original code"):return
	b.leave()
	if not check(await until(func():return c.role=="host" and c.net.role=="host" and c.link.id==cid),"Second transition"):return
	check(c.room==code and not c.last_participant(),"Same room after repeated exits")
	d.leave()
	if not check(await until(func():return c.last_participant()),"Final participant gets warning"):return
	check(c.connected and c.room==code,"Room remains live with one player")
	c.leave()
	var late=join(code,"aurora",1)
	check(await until(func():return late.status=="waiting"),"Last exit deletes room")
	check(not late.connected,"No ghost host after last exit")

func lost_host():
	var a:=Session.new(catalog)
	pilots.append(a)
	a.host({"server_url":url,"mode":"roam"})
	if not check(await until(func():return a.connected),"Connected before outage"):return
	var b=join(a.room,"volt",1)
	if not check(await until(func():return not b.roster.is_empty()),"Joined before outage"):return
	var token:String=b.net.soil.token
	print("Outage ",url)
	var lost_at:=Time.get_ticks_msec()
	a.link.auto_reconnect=false
	a.link.socket.close()
	if not check(await until(func():return b.last_participant(),12500),"Elect on unexpected socket loss"):return
	print("After detection and recovery window, total ms ",Time.get_ticks_msec()-lost_at)
	a.link.auto_reconnect=true
	a.link.open()
	check(await until(func():return a.role=="client" and a.connected and b.net.pilots.size()==2),"Returning founder rejoins as guest")
	check(b.role=="host" and token==b.net.soil.token,"Former key cannot displace new leader")

func run():
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or (args[0]!="live" and not args[0].begins_with("ws://127.0.0.1:")):
		quit(2)
		return
	var targets:Array=Pool.ENDPOINTS if args[0]=="live" else [args[0]]
	if args.size()>1 and args[0]=="live" and args[1] in Pool.ENDPOINTS:targets=[args[1]]
	for target in targets:
		url=target
		for mode in ["roam","circuit"]:
			for lobby in [true,false]:
				print("Handoff ",url," ",mode," lobby ",lobby)
				await transfer(mode,lobby)
				clear_all()
		await lost_host()
		clear_all()
	print("HANDOFF ",checks," checks, ",failed," failures")
	quit(int(failed>0))
