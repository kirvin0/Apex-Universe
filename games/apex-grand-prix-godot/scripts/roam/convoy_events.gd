extends RefCounted
## Bridge from the convoy to the local physical trial. Only an explicit local
## offer / acceptance arms the grid. A late viewer receives standings only.
const Book=preload("res://scripts/roam/trials.gd")
const Log=preload("res://scripts/roam/tour_log.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const Page=preload("res://scripts/roam/planner.gd")
var net
var race
var consent:Dictionary={}
var prepared:=false
var submitted:=false
var started:=false
var gate:=-1
var sent:=0.
var dismissed:=""
var notified:=""
var revision:=0
var prompt:Button
var standings:Panel
var names:Array=[]
var _hud_stamp:=0.
var _ready_until:=0.
var _last_time:=0.

func _init(channel):
	net=channel
	race=net.meet

func build(view):
	prompt=Page.button(view.hud,view.app,"RoundInvite","",view.events,Rect2(590,30,740,64),true,21)
	prompt.hide()
	standings=UI.plate(view.hud,Rect2(1148,40,362,157),Color("fbfbfcef"),Page.LINE,10)
	standings.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i in 4:
		var line=Page.label(standings,"",Rect2(16,6+35*i,330,35),18,UI.ON_PRIMARY,630)
		line.clip_text=true
		names.append(line)
	standings.hide()

func matching()->bool:
	if consent.is_empty():return false
	for k in ["token","key","alt","cup","mode"]:
		if consent[k]!=race.state.get(k):return false
	return true

func mine()->bool:
	return matching() and not race.row(net.you).is_empty()

func blocked(sim,choice:Dictionary)->String:
	var trip=sim.journey
	if trip.overdue or sim.track.ruts.blocked():return "Сначала сохрани поездку"
	if trip.jobs.id!="":return "Сначала заверши текущее задание"
	if trip.tour.id!="":return "Сначала закончи заезд"
	if not net.link.online or not net.you:return "Восстанавливаем связь…"
	return Log.admit(choice.key,choice.alt,trip.tour.data,sim.player.spec,trip.energy)

# Only the challenge becomes local. Convoy poses and terrain stay connected.
func solo(sim,key:String,alt:bool,cup:String)->bool:
	if not consent.is_empty() or prepared or blocked(sim,{"key":key,"alt":alt})!="":return false
	var t=sim.journey.tour
	t.online=false
	if t.enter(sim,key,alt,cup):return true
	t.online=true
	return false

func offer(sim,key:String,alt:bool,cup:String,mode:String)->bool:
	if race.phase() in race.LIVE or not consent.is_empty():return false
	var choice={"key":key,"alt":alt,"cup":cup,"mode":mode,"token":Crypto.new().generate_random_bytes(12).hex_encode()}
	if not race.valid_event(choice) or blocked(sim,choice)!="":return false
	return arm(choice,"offer")

func join(sim)->bool:
	if race.phase()!="invite" or blocked(sim,race.state)!="" or not consent.is_empty():return false
	return arm(race.state,"join")

func arm(choice:Dictionary,op:String)->bool:
	consent={"key":choice.key,"alt":choice.alt,"cup":choice.cup,"mode":choice.mode,"token":choice.token}
	prepared=false
	submitted=false
	started=false
	gate=-1
	sent=-1.
	_ready_until=net.now+5.
	dismissed=""
	revision+=1
	if race.request(net,op,consent):return true
	consent={}
	return false

func leave(sim):
	if mine() and race.phase() in race.LIVE:race.request(net,"leave")
	dismissed=race.token()
	release(sim,true)

func release(sim,aborted:bool):
	var t=sim.journey.tour
	if prepared and aborted:
		if t.id!="" or t.team_pending:
			t.clear()
			sim.journey.drift.reset()
		elif submitted:t.result={}
	consent={}
	prepared=false
	started=false
	submitted=false
	revision+=1

func grid(sim)->bool:
	var t=sim.journey.tour
	if blocked(sim,consent)!="":return false
	var cup:String=consent.cup
	if cup!="" and Log.series_stage(cup,t.data)!=consent.key:cup=""
	var seats:Array=race.state.rows.keys()
	seats.sort()
	var lane:float=seats.find(str(net.you))-(seats.size()-1)*.5
	# Non-contact grid. Wide pads fit four abreast, narrow trails use
	# two staggered rows to keep all cars out of roadside obstacles.
	var back:=0.
	if seats.size()>2 and consent.key not in ["brake","match","clip","signals","loads"]:
		var idx:=seats.find(str(net.you))
		lane=-.5 if idx%2==0 else .5
		if idx>=2:back=5.8
	if not t.enter(sim,consent.key,consent.alt,cup,lane*2.85,back):return false
	prepared=true
	t.start_held=true
	t.team_pending=consent.mode=="team"
	t.countdown=4.
	return race.request(net,"loaded",{"total":t.gates.size()})

func tick_drive(sim,paused:bool)->String:
	var t=sim.journey.tour
	if consent.is_empty():
		# Keep local scoring through the result page, including mid-drive joins.
		if not t.online and t.id=="" and t.result.is_empty():t.online=true
		return ""
	if not mine():
		if not prepared and net.now<_ready_until and race.phase() not in ["grid","run"]:return ""
		release(sim,true)
		return "cancel"
	if race.phase()=="invite":return ""
	if race.phase()=="grid" and not prepared:
		if grid(sim):return "grid"
		leave(sim)
		return "cancel"
	if not prepared:
		leave(sim)
		return "cancel"
	if race.phase()=="grid":return ""
	if race.phase()=="run":
		if t.id=="" and t.result.is_empty():
			leave(sim)
			return "cancel"
		if not started:
			t.countdown=maxf(0.,race.start_at-net.now)
			t.start_held=t.countdown>0.
			started=not t.start_held
			_last_time=net.now
			if not started:return ""
		if t.id!="":
			if paused:
				t.time+=maxf(0.,net.now-_last_time)
				if t.time>t.course.limit:t.finish(sim.journey,false,"Время вышло")
			elif gate!=t.taken.size() and net.now-sent>=.22:
				gate=t.taken.size()
				sent=net.now
				race.request(net,"progress",{"gates":gate})
		_last_time=net.now
		if not t.result.is_empty() and race.row(net.you).status=="driving" and (not submitted or net.now-sent>1.):
			submitted=true
			sent=net.now
			race.request(net,"finish",{"gates":t.taken.size(),"won":t.result.won,
				"score":roundi(t.result.metric*1000.),"time":roundi(t.result.time*1000.)})
	if race.phase()=="done":
		if t.id!="":t.finish(sim.journey,false,"Время вышло")
		if not t.result.is_empty():t.result.round=race.token()
		if t.team_pending and not t.result.is_empty():
			if not race.team_win():
				if t.result.won:t.result.detail="Не все участники прошли этап"
				t.result.won=false
			t.settle_result(sim.journey)
		t.peer=null
		t.pilot=null
		sim.save_drive()
		release(sim,false)
		return "done"
	return ""

func summary(r:Dictionary)->String:
	match r.status:
		"ready":return "Готов"
		"loaded":return "На старте"
		"left":return "Выбыл"
		"out":return "Сход"
		"ok":
			if race.state.key=="grand":return Log.lap_time(int(r.score))
			return ("%.3f м" if race.state.key in ["survey","brake"] else "%.3f с")%(r.score*.001)
	return "%d / %d"%[r.gates,r.total]

func tick(view):
	var sim=view.sim
	var paused:=is_instance_valid(view.pause_panel)
	var board=view.pause_panel.get_node_or_null("ValleyEvents") if paused else null
	if not consent.is_empty() and not prepared and (not board or is_instance_valid(view.app.popup)):
		leave(sim)
	var action:=tick_drive(sim,paused)
	if action=="grid":
		view._resume()
		if is_instance_valid(view.pause_panel):leave(sim)
	elif action=="cancel":
		view.app.notify("Заезд прерван. Можно собрать группу заново")
	elif action=="done":
		if not paused and not is_instance_valid(view.app.popup):view.events()
	if not is_instance_valid(prompt):return
	if net.now<_hud_stamp:return
	_hud_stamp=net.now+.12
	var invite:bool=sim.journey.tour.online and sim.journey.jobs.id=="" and race.phase()=="invite" and dismissed!=race.token() and not mine()
	prompt.visible=invite
	if invite:
		prompt.text="%s   ·   %s"%["Вместе" if race.state.mode=="team" else "Соперничество",Book.EVENTS[race.state.key][1]]
		if not view.display.touch:prompt.text+="   ·   "+view.interaction_hint()
		if notified!=race.token() and not paused:
			notified=race.token()
			view.app.notify(race.row(race.state.owner).name+" приглашает в заезд «"+Book.EVENTS[race.state.key][1]+"»")
	standings.visible=race.phase() in ["grid","run"] and mine()
	if standings.visible:
		var rows:Array=race.ranked()
		standings.size.y=15+35*rows.size()
		for i in 4:
			names[i].visible=i<rows.size()
			if i>=rows.size():continue
			var r:Dictionary=rows[i]
			names[i].text="%s    ·    %s"%[r.name,summary(r)]
			names[i].modulate=UI.PRIMARY if is_same(r,race.row(net.you)) else UI.TEXT
