extends SceneTree
## Two independent native sessions over the actual relay, with separate
## profiles, maps and cars. Uses the real fixed-step brake challenge.
const Session=preload("res://scripts/network/native_online_session.gd")
const Party=preload("res://scripts/roam/convoy_events.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
var sessions:Array=[]
var parties:Array=[]
var sims:Array=[]
var catalog:Dictionary
var errors:=0
var checks:=0
var url:String

func _initialize():
	call_deferred("run")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		errors+=1

func pulse():
	for x in sessions:x.step(1./60.)

func wait_for(fn:Callable):
	for i in 250:
		pulse()
		if fn.call():return
		await create_timer(.004).timeout
	check(false,"Relay timeout: "+str(parties[0].race.state))

func setup():
	var iso:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if iso=="" or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(iso+"/"):return false
	url=OS.get_cmdline_user_args()[0]
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for i in 2:
		var w=World.new()
		if not w.open(false):return false
		var p=Profile.new(catalog)
		p.path="user://pair-%d-%d.json"%[i,Time.get_ticks_usec()]
		var s=Drive.new()
		if not s.start_profile(w,p,Career.new(catalog,p.data),"aurora",w.spawn("works")):return false
		s.journey.tour.enabled=true
		s.journey.tour.online=true
		sims.append(s)
		sessions.append(Session.new(catalog))
	return true

func connect_room():
	var h=sessions[0]
	var c=sessions[1]
	h.host({"server_url":url,"mode":"roam","car_id":"aurora","name":"Мира","style":214})
	await wait_for(func():return h.status=="waiting")
	var design:int=preload("res://scripts/presentation/livery.gd").LIMIT-3
	c.join({"server_url":url,"room":h.room,"car_id":"aurora","name":"Ян","style":design})
	await wait_for(func():return c.net.you==2)
	h.start()
	await wait_for(func():return c.net.launched)
	check(h.net.pilots[2].style==design and c.net.pilots[1].style==214,"Independent legacy and studio liveries in a shared valley")
	for x in sessions:parties.append(Party.new(x.net))

func solo_check():
	var s=sims[0]
	var t=s.journey.tour
	var host=parties[0]
	var friend=sims[1]
	var origin=friend.player.pos
	var credits=friend.journey.store.data.credits
	var attempts=friend.journey.tour.data.attempts
	check(not host.solo(s,"brake",false,"invalid") and t.online,"Failed solo start keeps room mode")
	check(host.solo(s,"grand",false,"") and t.peer!=null and not t.online,"Solo loop keeps its AI opponent")
	check(not host.offer(s,"brake",false,"","team"),"Cannot replace solo drive with a room offer")
	t.clear()
	host.tick_drive(s,false)
	check(t.online and host.consent.is_empty(),"Cancel returns to room events")
	check(friend.request_job("pit"),"Friend starts an independent job")
	check(host.solo(s,"brake",false,""),"Solo challenge alongside a friend's job")
	var driver=Driver.new().lay(t.course.line,32.,3.)
	var cash=s.journey.store.data.credits
	for i in 3600:
		pulse()
		host.tick_drive(s,false)
		if t.id=="":break
		var gas=driver.controls(s.player)
		var dst=(t.gates[1].at-t.pos(s.player)).dot(t.course.gates[1].dir)
		if dst<s.player.speed*s.player.speed/15.+2. or dst<1.:
			gas.throttle=0.
			gas.brake=1. if s.player.speed>.45 else .0
		s.step(1./60.,gas)
		if i%6==0:await process_frame
	check(t.result.get("won",false) and not t.online and s.journey.store.data.credits>cash,"Solo result and reward without waiting")
	check(friend.journey.jobs.id=="pit" and friend.player.pos==origin and friend.journey.tour.data.attempts==attempts and friend.journey.store.data.credits==credits,"No change to the other player")
	check(host.race.state.is_empty() and parties[1].race.state.is_empty() and sessions[1].connected,"No round announced")
	friend.journey.cancel()
	t.result={}
	host.tick_drive(s,false)
	check(t.online,"After results, shared rounds are available again")

func grid_check():
	# Admission fixtures only. Do not mark the courses complete.
	var s=sims[0]
	var t=s.journey.tour
	var original=t.data.duplicate(true)
	var cash=s.journey.store.data.credits
	for key in t.book.EVENTS:
		t.data.places[key]=1
		t.data.wins[key+"/1"]=1
		for alt in [false,true]:
			check(parties[0].solo(s,key,alt,"") and t.id==key and not t.online,"Personal entry "+key)
			t.clear()
			parties[0].tick_drive(s,false)
			for i in 4:
				var wide:bool=key in ["brake","match","clip","signals","loads"]
				var offset:float=i-1.5 if wide else -.5 if i%2==0 else .5
				var entered:bool=t.enter(s,key,alt,"",offset*2.85,5.8 if i>=2 and not wide else 0.)
				if key in t.book.FIELD:
					check(not entered and t.id=="","Local field activity cannot enter a shared grid "+key)
					continue
				check(entered,"Online grid "+key)
				if key=="grand":check(t.peer==null and t.gates.size()==162,"Online circuit uses human opponents")
				var pos=t.pos(s.player)
				check(s.track.obstacles.available(pos,s.player.ride_y,1.1),"Grid blocked "+key+" seat "+str(i+1)+" "+str(pos))
				t.clear()
	t.data.clear()
	t.data.merge(original)
	s.save_drive()
	check(s.journey.store.data.credits==cash,"No award for placing a car")

func drive(mode:String,owner:int,abort:=false):
	var h=parties[0]
	var c=parties[1]
	var a=parties[owner]
	var b=parties[1-owner]
	var old=sims[1-owner].resets
	var before=[sims[0].journey.store.data.credits,sims[1].journey.store.data.credits]
	check(a.offer(sims[owner],"brake",false,"cup" if mode=="team" else "",mode),"Offer by either seat")
	check(not a.solo(sims[owner],"brake",false,""),"No solo override after accepting a round")
	await wait_for(func():return b.race.phase()=="invite")
	check(not h.race.command(h.net,owner+1,{"op":"start","token":h.race.token()}),"Need two participants")
	b.tick_drive(sims[1-owner],false)
	check(sims[1-owner].resets==old,"No teleport on invitation")
	check(b.join(sims[1-owner]),"Join")
	await wait_for(func():return a.mine() and b.mine() and h.race.ranked().size()==2 and c.race.ranked().size()==2)
	check(not h.race.command(h.net,2-owner,{"op":"start","token":h.race.token()}),"Only organizer starts")
	check(a.race.request(a.net,"start"),"Start sent for the acknowledged token")
	var drivers:=[null,null]
	var starts:=[0,0]
	var finished:=[false,false]
	for i in 3400:
		pulse()
		for j in 2:
			var s=sims[j]
			var t=s.journey.tour
			var party=parties[j]
			var transition=party.tick_drive(s,false)
			if transition=="grid":drivers[j]=Driver.new().lay(t.course.line,32.,3.)
			if transition=="done":finished[j]=true
			if not drivers[j] or t.id=="":continue
			if not t.start_held and not starts[j]:starts[j]=i
			if j==1 and abort and starts[j] and i-starts[j]>110:
				party.leave(s)
				finished[j]=true
				continue
			var gas=drivers[j].controls(s.player)
			var dst=(t.gates[1].at-t.pos(s.player)).dot(t.course.gates[1].dir)
			if dst<s.player.speed*s.player.speed/15.+2.+j*3. or dst<1.:
				gas.throttle=0.
				gas.brake=1. if s.player.speed>.45 else .0
			s.step(1./60.,gas)
		if finished.all(func(value):return value):break
		if i%4==0:await process_frame
	print("ROUND ",mode," abort=",abort," starts=",starts," ",h.race.state)
	check(finished==[true,true] and starts[0]>0 and absi(starts[0]-starts[1])<=12,"Bounded countdown skew and completion")
	await wait_for(func():return c.race.phase()=="done")
	check(h.race.ranked()==c.race.ranked(),"Identical result order")
	check(h.race.team_win()!=abort,"Team needs every finish")
	for j in 2:
		var s=sims[j]
		var t=s.journey.tour
		var delta=s.journey.store.data.credits-before[j]
		check(delta==0 if abort else delta>0,"Only successful drives award credit")
		if not abort:
			t.settle_result(s.journey)
			s.save_drive()
			check(s.journey.store.data.credits==before[j]+delta,"No double reward")
			if mode=="team":check(t.data.series.cup.stage==1,"Series advancement")
			if mode=="versus":check(h.race.ranked()[0].score<h.race.ranked()[1].score,"Lower error wins")
	check(not h.race.command(h.net,2,{"op":"finish","token":h.race.token()}),"Replay rejected")
	for i in 258:
		pulse()
		if i%6==0:await process_frame

func long_round():
	# Use the live relay with an elapsed-time fixture, not a 19-minute sleep.
	var h=parties[0]
	var c=parties[1]
	var count:int=sims[0].journey.tour.book.course("grand",false).gates.size()
	check(h.offer(sims[0],"grand",false,"","versus"),"Open valley loop")
	await wait_for(func():return c.race.phase()=="invite")
	check(c.join(sims[1]),"Join valley loop")
	await wait_for(func():return h.race.ranked().size()==2)
	check(h.race.request(h.net,"start"),"Start valley loop")
	await wait_for(func():return c.race.phase()=="grid")
	for party in parties:check(party.race.request(party.net,"loaded",{"total":count}),"Send checkpoint count")
	await wait_for(func():return c.race.phase()=="run")
	check(c.race.deadline-c.net.now>3200.,"Long race clock reaches the guest")
	h.race.start_at=h.net.now-1200.
	check(h.race.request(h.net,"finish",{"gates":count,"won":true,"time":1100000,"score":1104000}),"Long result accepted")
	check(c.race.request(c.net,"finish",{"gates":count,"won":true,"time":1102000,"score":1102000}),"Guest result submitted")
	await wait_for(func():return c.race.phase()=="done")
	check(c.race.row(1).time==1100000 and c.race.ranked()[0].score==1102000,"Rank by penalized time after 1000 seconds")
	for j in 2:parties[j].release(sims[j],false)
	for i in 258:
		pulse()
		if i%6==0:await process_frame

func run():
	if not setup():quit(2);return
	await connect_room()
	if not errors:await solo_check()
	if not errors:await drive("team",1)
	if not errors:await drive("versus",0)
	if not errors:await drive("team",1,true)
	if not errors:await long_round()
	if not errors:await four_pilots()
	if not errors:grid_check()
	for x in sessions:x.leave()
	print("VALLEY ONLINE ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func four_pilots():
	var lead=sessions[0]
	var first=parties[0]
	sims[0].journey.tour.difficulty="hard"
	sims[1].journey.tour.difficulty="easy"
	check(first.offer(sims[0],"deck",false,"","versus"),"Open another event")
	for i in [3,4]:
		var guest=Session.new(catalog)
		sessions.append(guest)
		guest.join({"server_url":url,"room":lead.room,"car_id":"aurora","name":"Пилот "+str(i)})
		await wait_for(func():return guest.net.you==i and guest.net.meet.phase()=="invite")
		check(guest.net.meet.request(guest.net,"join"),"Late joiner can opt in before grid")
	check(parties[1].join(sims[1]),"Second driver")
	await wait_for(func():return first.race.ranked().size()==4)
	first.race.request(lead.net,"start")
	await wait_for(func():return sessions.all(func(x):return x.net.meet.phase()=="grid"))
	var remote=sessions[1].net.meet.state
	check(remote.get("level")=="hard" and remote.rows["1"].get("car")=="aurora","Roster and host challenge level travel with the grid")
	check(first.grid(sims[0]) and parties[1].grid(sims[1]),"Both pilots prepare their actual duel")
	var left=sims[0].journey.tour
	var right=sims[1].journey.tour
	check(left.peer!=null and right.peer!=null and left.peer.spec.id==right.peer.spec.id and left.pilot.speeds==right.pilot.speeds and left.pilot.skill>.7,"Same car and speed plan regardless of local preferences")
	sessions[2].net.meet.request(sessions[2].net,"loaded",{"total":4})
	for i in 15:
		pulse()
		await process_frame
	check(first.race.phase()=="grid","Missing fourth car holds the countdown")
	sessions[3].leave()
	sessions.pop_back()
	await wait_for(func():return first.race.phase()=="")
	check(sessions[1].connected and lead.connected,"Grid cancelled without closing the room")
	first.leave(sims[0])
	parties[1].leave(sims[1])
