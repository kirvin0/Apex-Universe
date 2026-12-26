extends RefCounted
## Physical ticks own progression. The pause sheet and the in-world invite
## call the same entry point. No live attempts are deserialised.
const Book=preload("res://scripts/roam/trials.gd")
const Log=preload("res://scripts/roam/tour_log.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
const Vehicle=preload("res://scripts/roam/valley_vehicle.gd")
const Rival=preload("res://scripts/roam/valley_rival.gd")
var difficulty:="normal"
var pools:Dictionary={}
var book
var data:Dictionary
var enabled:=false
var online:=false
var team_pending:=false
var start_held:=false
var id:=""
var alt:=false
var series:=""
var last:=""
var offer:=""
var route:=""
var destination:=Vector2.INF
var route_alt:=false
var route_cup:=""
var transferring:=false
var course:Dictionary
var result:Dictionary={}
var gates:Array=[]
var taken:Dictionary={}
var current:=0
var metres:=0.
var time:=0.
var bumps:=0
var penalty:=0.
var reason:=""
var note:=""
var hold:=0.
var prev:Vector2
var velocity:Vector2
var sight:=Vector2.UP
var peer
var pilot
var peer_key:=""
var delayed:=0.
var peer_finish:=INF
var stalled:=0.
var stuck:=0.
var ambient:=0.
var scan:=0.
var seen:Dictionary={}
var countdown:=0.
var _wait:=0.
var _start_car:=""
var _group:=""
var _goal:=""
var _state:Dictionary={}

func _init(world,records):
	book=Book.new(world.atlas if "atlas" in world else {})
	data=records.tour

func match_car(catalog:Dictionary,spec:Dictionary):
	pools.clear()
	for sprint in [false,true]:pools[sprint]=Rival.shortlist(catalog,spec,sprint)

static func pos(car)->Vector2:
	return Vector2(car.pos.x,car.pos.z)

func nearest(at:Vector2,known:=false)->String:
	var d:=INF
	var target:=""
	for key in book.starts:
		if known and not Log.open(data,key):continue
		var m:=at.distance_squared_to(book.starts[key])
		if m<d:
			target=key
			d=m
	return target

func clear():
	team_pending=false
	start_held=false
	id=""
	route=""
	destination=Vector2.INF
	route_alt=false
	route_cup=""
	transferring=false
	offer=""
	gates=[]
	taken.clear()
	peer=null
	peer_key=""
	pilot=null
	result={}
	countdown=0.

func guide_to(key:String,variant:bool,cup:String):
	route=key
	route_alt=variant
	route_cup=cup
	destination=book.course(key,variant).line[0]
	offer=""
	seen.erase(key)
	result={}

func dismiss(key:String):
	seen[key]=true
	if route==key:route=""
	offer=""

func enter(sim,key:String,variant:=false,cup:="",lateral:=0.,back:=0.,match_state:Dictionary={})->bool:
	var trip=sim.journey
	if not enabled or id!="" or trip.jobs.id!="" or not book.starts.has(key):return false
	if online and key in Book.FIELD:return false
	if Log.admit(key,variant,data,sim.player.spec,trip.energy)!="":return false
	if cup!="" and (not Book.SERIES.has(cup) or Log.series_stage(cup,data)!=key):return false
	var plan:Dictionary=book.course(key,variant)
	var driver=Driver.new().lay(plan.line)
	var origin=driver.departure()
	if online and (lateral!=0. or back!=0.):
		var axis:Vector2=plan.line[0].direction_to(plan.line[1])
		var offset:Vector2=axis.orthogonal()*lateral-axis*back
		origin.x+=offset.x
		origin.z+=offset.y
	if not sim.travel(origin):return false
	clear()
	id=key
	last=key
	route=""
	_start_car=sim.player.spec.id
	_group=Log.bracket(trip.career,sim.player.spec)
	alt=variant
	series=cup
	course=plan
	gates=plan.gates.duplicate(true)
	current=0
	time=0.
	metres=0.
	hold=0.
	penalty=0.
	reason=""
	bumps=0
	_wait=0.
	prev=pos(sim.player)
	velocity=Vector2.ZERO
	peer_finish=INF
	stalled=0.
	stuck=0.
	note=""
	_state={}
	data.attempts+=1
	data.places[id]=1
	trip._dirty=true
	trip.drift.reset()
	configure(sim,match_state)
	countdown=1.6
	if course.rival.size()>1:spawn(trip,sim.track,id,course.rival,false,sim.player,match_state)
	return true

func configure(sim,match_state:Dictionary={}):
	var handicap:=0.
	if series!="":handicap=clampf(data.series.get(series,{}).get("score",0)*.01,0.,1.8)
	if online or id in Rival.DUELS:handicap=0.
	var pace:float=sim.player.spec.forecast.powerKw
	_state={"spent":0.,"speed":0.,"last":0.,"beat":0.,"error":0.,"smooth":0.,"deep":0.,"spin":0.,"loss":[0.,0.],"hits":0,"style":0.,"side":0,"switch":false,"close":0.,"form":0.,"lead":0.,"peak":0.,"pause":0.,"photo":0.,"trace":[],"gap":0.,"bias":handicap,"reference":0.,"measures":[],"minimum":clampf(10.+pace*.018,11.,21.)}
	course.pace={"tandem":15.,"rut":12.,"escort":14.}.get(id,16.)
	var tier:=Rival.level(match_state.get("level","normal") if online else difficulty)
	if id=="shore":course.opposite=book.road_gate("reed-gate",52,-1 if alt else 1,14.)
	course.delay=.6+handicap
	if id=="deck":course.delay=[1.65,1.15,.45,0.][tier]
	match id:
		"grand":
			course.delay=[1.15,.55,.18,0.][tier]
			if online:course.rival=PackedVector2Array()
		"draft":
			course.delay=0.
		"rut":
			if not online and not sim.player.online_driver:sim.track.ruts.reset_corridor(course.line,10.)
			course.delay=0.
			course.rival=course.rival.slice(1)
			_state.pause=3.
		"chase":
			course.rival=course.rival.slice(2 if not alt else 3)
			course.delay=handicap
		"catch":
			course.rival=course.rival.slice(2)
			course.delay=0.
		"roll":
			course.delay=0.
			for i in course.rival.size():
				var d:Vector2=(course.line[mini(i+1,course.line.size()-1)]-course.line[maxi(0,i-1)]).normalized()
				course.rival[i]+=d.orthogonal()*3.5
		"escort":
			course.rival[0]-=(course.line[1]-course.line[0]).normalized()*7.
		"search":
			var back:PackedVector2Array=course.line.duplicate()
			back.reverse()
			course.rival=back
			course.delay=INF
		"tandem":
			if not alt:
				course.rival=course.rival.slice(1)
				course.delay=0.
			else:course.delay=1.4
		"pace":
			var costs:=[]
			var cost:=0.
			for j in range(1,course.line.size()-1):
				var a:Vector2=course.line[j]-course.line[j-1]
				var b:Vector2=course.line[j+1]-course.line[j]
				cost+=a.length()/minf(24.,sqrt(3.2*a.length()/maxf(.001,absf(a.angle_to(b)))))
				if costs.size()<5 and course.line[j]==gates[costs.size()].at:
					costs.append(cost)
					cost=0.
			_state.costs=costs
		"photo":
			for g in gates:g.label="Снимок"
		"signals":
			for i in gates.size():gates[i].label=["Въезд","Склад","Развилка","Весовая","Финиш"][i]
		"return":
			gates[0].label="Вышка"
			gates[1].label="Назад"

func scan_world(trip,player,p:Vector2,key:String):
	if data.solo or trip.jobs.id!="" or peer:return
	if seen.has("next") and player.track.seconds<seen.next:return
	var closest:=INF
	var found:=""
	var plan:Dictionary
	var f:=Vector2(player.forward.x,player.forward.z)
	for k in book.starts:
		if k in Book.FIELD and k!="draft":continue
		if seen.has("seen/"+k):continue
		var distance:=p.distance_to(book.starts[k])
		# The motorway loop and the runway sit in neighbouring districts.
		# Do not activate the interchange crew from the runway spawn.
		if distance>210. or distance<42.:continue
		var score:=distance-36.*f.dot(p.direction_to(book.starts[k]))
		if score>=closest:continue
		var candidate:Dictionary=book.course(k,false)
		if candidate.line.size()<5:continue
		if candidate.line[0].distance_to(p)<48.:continue
		plan=candidate
		closest=score
		found=k
	if found=="":
		transfer(trip,player,p,f)
		return
	var line:PackedVector2Array=plan.line
	if found in ["search","escort"]:line.reverse()
	if found=="deck":line=book.deck(false)
	if found=="deck":line=line.slice(0,line.size()/2+5)
	elif found=="escort" or found=="search":
		line=line.slice(maxi(0,line.size()-26))
		if p.distance_to(line[0])<50.:return
	elif found!="chase":line=line.slice(0,mini(48,line.size()))
	spawn(trip,player.track,found,line,true,player)
	seen["seen/"+found]=true
	seen.next=player.track.seconds+37.
	peer_finish=INF
	ambient=0.

func transfer(trip,player,p:Vector2,f:Vector2):
	# Away from the player, keep only a departure clock and road index.
	# Once in visual range the same physical pilot drives the remaining road.
	var best:=INF
	var chosen:=""
	var first:=0
	for k in book.transfers:
		var line:PackedVector2Array=book.transfers[k]
		var who:int=Book.EVENTS[k][5]
		var elapsed:=fposmod(player.track.seconds+who*25.+data.attempts*7.,161.)
		var i:=floori(elapsed*1.35)
		if i>=line.size()-6 or seen.get("link/"+k,-1.)>player.track.seconds:continue
		var dist:=p.distance_to(line[i])
		var facing:=f.dot(p.direction_to(line[i]))
		if dist<(125. if facing>.5 else 78.) or dist>233.:continue
		var score:=dist-34.*facing
		if score<best:
			best=score
			chosen=k
			first=i
	if chosen=="":return
	spawn(trip,player.track,chosen,book.transfers[chosen].slice(first),true,player)
	transferring=true
	seen["link/"+chosen]=player.track.seconds+161.
	seen.next=player.track.seconds+45.
	peer_finish=INF
	ambient=0.

func adjust_peer(player,input,dt):
	var delta:=pos(player)-pos(peer)
	var along:=delta.dot(Vector2(peer.forward.x,peer.forward.z))
	if id=="roll" and current==0:
		var target:=18.+clampf(along*.5,-4.,4.)
		input.throttle=clampf(.17+(target-peer.speed)*.29,0.,1.)
		input.brake=clampf((peer.speed-target-.55)*.32,.0,1.)
	if id in ["escort","search"] or (id=="tandem" and alt):
		if id in ["escort","search"] and delta.length()<62.:
			# Follow the chosen fork instead of forcing the player to stay on
			# the suggested road. Keep only the portion behind the leader.
			var tail:Array=_state.trace
			if tail.is_empty() or pos(player).distance_to(tail.back())>3.:
				tail.append(pos(player))
				if tail.size()>24:tail.pop_front()
			if tail.size()>=4 and (pilot.offset>2. or delta.length()>15.):
				var seek:int=0
				for i in tail.size():
					if pos(peer).distance_squared_to(tail[i])<pos(peer).distance_squared_to(tail[seek]):seek=i
				var direction:Vector2=tail[mini(seek+3,tail.size()-1)]-pos(peer)
				var error:=Vector2(peer.forward.x,peer.forward.z).angle_to(direction)
				input.steer=clampf(error*1.6-peer.omega*.13,-1.,1.)
				if absf(error)>.53 and peer.speed>6.:input.throttle=0.;input.brake=.32
		if delta.length()>62. or (along<2. and delta.length()<18.) or delta.length()<6.:
			input.throttle=0.
			input.brake=.72 if peer.speed>.6 else .0
			input.handbrake=true
			stalled=0.
		elif peer.speed>player.speed+clampf((delta.length()-12.)*.55,-2.,12.):
			input.throttle=0.
			input.brake=.22 if peer.speed>1. else 0.
	if (id=="tandem" or (id=="" and not transferring and peer_key in ["tandem","clip"])) and peer.speed>11.:
		var turn:=int(pilot.along/68.)
		var section:=fmod(pilot.along,68.)
		var s:=1. if turn%2 else -1.
		if section>19. and section<33. and absf(pilot.offset)<5.:
			input.steer=clampf(input.steer+s*.59,-1.,1.)
			input.handbrake=section<23.
			input.throttle=.86
		elif absf(peer.lateral_speed)>2.:input.steer=clampf(input.steer-peer.omega*.23,-1.,1.)

func spawn(trip,world,key:String,line:PackedVector2Array,practice:bool,player,match_state:Dictionary={}):
	transferring=false
	var event:Array=Book.EVENTS[key]
	var info:Array=Book.PEOPLE[event[5]]
	var spec:Dictionary=trip.career.car(info[1])
	var compete:=key in Rival.DUELS or (practice and key not in ["tandem","clip","search","escort","rut"])
	# Shared events run one common scenario on every client. A private
	# challenge inside a room follows the same grid as an offline start.
	if compete:
		var reference:Dictionary=Rival.room_reference(trip.career.catalog,match_state) if online else player.spec
		if not reference.is_empty():spec=Rival.grid(trip.career.catalog,reference,key,spec,{} if online else pools)
	var car=Vehicle.new(spec,world)
	car.driver_name=info[0]
	car.nid=61+event[5]
	car.num=car.nid
	if online:car.paint_index=1+event[5]
	elif car.spec.id==player.spec.id:
		car.paint_index=1+posmod(player.paint_index+2+event[5],9)
	if compete:
		pilot=Rival.new()
		pilot.prepare(line,spec,key,match_state.get("level","normal") if online else difficulty,alt and not practice,practice)
	else:
		var best:Dictionary=data.people.get(str(event[5]),{})
		var rate:float=clampf(player.spec.forecast.powerKw/600.,.2,1.)
		var skill:=minf(.65,best.get("clean",0)*.06+rate*.22)
		if online:skill=.22
		var speed:=float(course.get("pace",13.)) if not practice else 14.
		var lat:float=[3.9,4.4,3.55,3.8][event[5]]
		pilot=Driver.new()
		pilot.stop_at_end=practice
		pilot.lay(line,speed+skill,lat+skill)
	var place=pilot.departure()
	var dir:Vector2=(line[1]-line[0]).normalized()
	var at:Vector2=line[0]
	if not practice and at.distance_to(course.line[0])<3.:at+=dir.orthogonal()*3.45-dir*2.6
	car.place_at(at.x,at.y,place.y)
	peer=car
	peer_key=key
	delayed=0. if practice else float(course.get("delay",1.25))
	stalled=0.
	stuck=0.

func control(input:Dictionary,dt:float)->Dictionary:
	if not start_held:
		if id=="" or (countdown<=0. and _state.get("pause",.0)<=0.):return input
		countdown=maxf(0.,countdown-dt)
	# Grid control may hold the service brake, but must never fabricate a
	# rising edge on the driver's latching parking lever.
	return {"brake":1.,"throttle":0.,"handbrake":bool(input.get("handbrake",false))}

func encounter(trip,player,dt:float):
	scan-=dt
	if scan>0.:return
	scan=.24
	var p:=pos(player)
	var key:=nearest(p)
	if key=="":return
	var distance:=p.distance_to(book.starts[key])
	if not online:scan_world(trip,player,p,key)
	if peer and pos(peer).distance_to(p)<82.:
		var person:=str(Book.EVENTS[peer_key][5])
		var history:Dictionary=data.people.get(person,{})
		if not history.get("met",0):
			history.met=1
			data.people[person]=history
			trip._dirty=true
	if peer and (data.solo or pos(peer).distance_to(p)>340.):
		peer=null
		peer_key=""
	if trip.jobs.id!="":
		offer=""
		return
	for k in book.starts:
		if seen.has(k) and p.distance_squared_to(book.starts[k])>14400.:seen.erase(k)
		if not data.places.has(k) and p.distance_to(book.starts[k])<(25. if k in Book.HIDDEN else 56.):
			data.places[k]=1
			trip._dirty=true
			if not data.quiet and k==key:trip.push(Book.EVENTS[k][1],"Замедлись у старта, чтобы посмотреть условия")
			if k in Book.HIDDEN:trip._prize("Открыт новый маршрут",Book.EVENTS[k][1],55,18)
	if route!="":
		key=route
		distance=p.distance_to(destination)
	elif player.ride_y>29.9 and absf(p.x+1371.)<24. and p.y>=1257. and p.y<1294.:
		key="deck"
		distance=0.
	if offer!=key:offer=""
	if key in seen or not Log.open(data,key):offer="";return
	if data.quiet and route!=key:offer="";return
	if distance<26. and player.speed<6.:offer=key
	elif distance>34. or player.speed>9.:offer=""

func advance_peer(player,dt:float):
	if not peer or countdown>0.:return
	if delayed>0.:
		delayed-=dt
		return
	var peer_before:=pos(peer)
	var input:Dictionary=pilot.drive(peer,player,dt,current) if pilot is Rival else pilot.controls(peer)
	if pilot.along>pilot.total-2.:
		if peer_finish==INF and id not in ["grand","deck","chase","shore","roll","catch","draft"]:peer_finish=time
		input={"handbrake":true,"brake":.75 if peer.speed>1. else 0.}
	else:
		stalled=stalled+dt if peer.speed<.55 and input.throttle>.2 else .0
		if stalled>1.65:stuck=1.05;stalled=0.
		if stuck>0.:
			input={"brake":.47,"steer":-input.steer,"reverse":true}
			stuck-=dt
		adjust_peer(player,input,dt)
		var delta:=pos(player)-pos(peer)
		var f:=Vector2(peer.forward.x,peer.forward.z)
		if not pilot is Rival and delta.dot(f)>0. and delta.length()<8. and absf(delta.cross(f))<2.2 and peer.speed>player.speed:
			input.throttle=0.
			input.brake=.46
	peer.step(dt,input)
	if id in ["grand","deck","chase","shore","roll","catch","draft"] and not is_finite(peer_finish):
		var finish_gate:Dictionary=course.opposite if id=="shore" else gates.back()
		if pass_gate(finish_gate,peer_before,pos(peer),peer.ride_y) and pilot.along>pilot.total*.75:
			peer_finish=time
	if id!="" and not _state.has("crossed") and peer_finish==INF and player.pos.distance_squared_to(peer.pos)<32.:
		var closing:=Vector2(player.vx-peer.vx,player.vz-peer.vz).length()
		if Vehicle.Sweeps.pair(player,peer,true,dt) and closing>2.2:_state.contact=true
	peer.dynamics.finish(peer)
	player.track.prepare(player.ride_y)

func targets()->Array:
	if id=="":return []
	var list:=[]
	for i in range(current,maxi(current+1,course.free)):
		if not taken.has(i) and i<gates.size():list.append(i)
	return list

static func pass_gate(g:Dictionary,a:Vector2,b:Vector2,y:float)->bool:
	if is_finite(g.y) and absf(y-g.y)>1.55:return false
	if g.dir==Vector2.ZERO:return b.distance_to(g.at)<=g.r
	var before:float=(a-g.at).dot(g.dir)
	var after:float=(b-g.at).dot(g.dir)
	return before<=0. and after>0. and a.lerp(b,-before/(after-before)).distance_to(g.at)<g.r

func recover(at:Vector3,from:Vector3)->float:
	if id.is_empty():return 0.
	var jump:=Vector2(from.x,from.z).distance_to(Vector2(at.x,at.z))
	var base:float={"grand":8.,"deck":13.,"chase":13.,"catch":13.}.get(id,10.)
	var delay:=base+clampf(jump/24.,0.,18.)
	penalty+=delay
	prev=Vector2(at.x,at.z)
	velocity=Vector2.ZERO
	_state.contact=false
	_state.recoveries=int(_state.get("recoveries",0))+1
	_state.recovery_time=float(_state.get("recovery_time",0.))+delay
	return delay

func tick(trip,car,dt:float):
	if not enabled:return
	if id=="":
		if online and not result.is_empty():return
		if result.is_empty():encounter(trip,car,dt)
		if peer:
			ambient+=dt
			if ambient<110.:advance_peer(car,dt)
		return
	if start_held or countdown>0.:return
	if _state.has("crossed"):
		time+=dt
		advance_peer(car,dt)
		note="Финиш   ·   Штраф %.1f с   ·   Ждём соперника"%penalty
		if is_finite(peer_finish) or time>=_state.crossed+penalty:
			time=_state.crossed
			complete(trip,car)
		return
	if _state.pause>0.:
		_state.pause-=dt
		advance_peer(car,dt)
		return
	var p:=pos(car)
	var motion:=p.distance_to(prev)
	if _start_car!=car.spec.id or motion>maxf(3.,car.speed*dt*2.+1.):
		finish(trip,false,"Машина перемещена")
		return
	time+=dt
	metres+=motion
	_wait-=dt
	if peer:advance_peer(car,dt)
	if (car.wall_impact>.55 or _state.get("contact",false)) and _wait<=0.:
		bumps+=1
		penalty+=4.
		reason="Контакт с препятствием  +4 с"
		_wait=.8
	_state.contact=false
	var v:=Vector2(car.vx,car.vz)
	_state.g=lerpf(_state.get("g",.0),v.distance_to(velocity)/maxf(dt,.001)/9.81,1.-exp(-dt*5.))
	velocity=v
	if time>course.limit and id in ["escort","search"] and peer and (pilot.offset>8. or stuck>0. or stalled>1.):
		course.limit+=12.
	if time>course.limit or trip.energy.left<=0.:
		finish(trip,false,"Время вышло" if time>course.limit else "Нет запаса энергии")
		return
	var block:=progress(trip,car,dt)
	if id=="":return
	var stopping:=false
	for i in targets():
		if block or car.airborne:break
		var g:Dictionary=gates[i]
		if not pass_gate(g,prev,p,car.ride_y):continue
		if g.stop:
			stopping=true
			if car.speed>.55 or (g.has("face") and Vector2(car.forward.x,car.forward.z).dot(g.face)<.74):
				hold=0.
				note="Остановись в боксе по стрелке"
				continue
			hold+=dt
			if hold<.72:continue
		if not accept(trip,car,i) or id=="":break
		hold=0.
		taken[i]=true
		while taken.has(current):current+=1
		if current>=gates.size():complete(trip,car)
		break
	if not stopping:hold=.0
	prev=p

func progress(trip,car,dt)->bool:
	if id in Book.FIELD:return Book.Runs.tick(self,trip,car,dt)
	var p:=pos(car)
	var speed:float=car.speed
	var f:=Vector2(car.forward.x,car.forward.z)
	var beta:=atan2(car.lateral_speed,maxf(.01,car.forward_speed))
	var s:=_state
	var gap:=p.distance_to(pos(peer)) if peer else 0.
	var g:Dictionary=gates[current]
	match id:
		"grand":
			var remaining:float=gates.back().distance-g.distance+p.distance_to(g.at)
			note="До финиша %.1f км"%(remaining*.001) if remaining>=1000. else "До финиша %d м"%roundi(remaining)
			if peer:
				var lead:float=gates.back().distance-remaining-pilot.along
				note+="   ·   "+("Мира на финише" if is_finite(peer_finish) else "Отрыв %d м"%roundi(lead) if lead>=0. else "Мира впереди на %d м"%roundi(-lead))
			if penalty>0.:note+="   ·   +%d с"%roundi(penalty)
		"deck":
			note=["Заезд на правую рампу","Поверни налево на верхней площадке","Спуск по второй рампе","К финишу под пролётом"][current]
		"bays":
			note="Любой порядок, въезд по стрелке" if current<3 else "Остановись в погрузочном боксе"
		"signals":
			note="Зелёный створ   ·   "+g.label
			if current+1<gates.size():note+="    /    Далее "+("налево" if g.dir.cross(gates[current+1].at-g.at)<0 else "направо")
		"loads":
			note="Две рампы в любом порядке   ·   Остановись для погрузки" if current<2 else ("На весы носом на запад" if alt else "На весы носом на восток")
			if not taken.is_empty() and s.g>.76 and _wait<=0.:
				s.smooth+=dt
				if s.smooth>.17:
					penalty+=2.
					s.smooth=0.
					reason="Резкая перегрузка  +2 с"
					_wait=1.
			else:s.smooth=0.
		"tandem","clip":
			var sliding:bool=absf(beta)>.15 and absf(beta)<1.02 and car.forward_speed>5. and absf(car.omega)<2.
			var eligible:bool=sliding and _wait<=0. and absf(beta)<.97
			if id=="clip":
				note="Метки  %d / 2   ·   %s   ·   В заносе быстрее 18 км/ч"%[s.hits,g.get("label","Выход")]
			else:
				var followed:bool=(pos(peer)-p).dot(f)>0.
				var sync:bool=pilot.offset>6. or (gap>3.7 and gap<27. and followed!=alt)
				var arc:float=atan2(peer.lateral_speed,maxf(.1,peer.forward_speed))
				if eligible and sync:
					s.style+=dt*(1. if signf(arc)==signf(beta) else .62)
					if s.side and s.side!=signi(int(beta*100.)):s.switch=true
					s.side=signi(int(beta*100.))
				if sync:s.close+=dt
				note="%s   ·   %d м   ·   Синхронно %.1f с   ·   %s"%["Веди" if alt else "За Львом",roundi(gap),s.style,"Есть перекладка" if s.switch else "Смени сторону"]
		"rut","survey":
			for wheel in car.wheels:
				if wheel.load_n>0. and absf(wheel.slip_speed)>2.:s.spin+=dt*.25
			note="Пробуксовка %.1f с   ·   Выбери колею или прямую"%s.spin if id=="rut" else "Путь %d м   ·   "%roundi(metres)+("К весовой" if current==3 else "Порядок замеров свободный")
		"chase","shore","catch","roll":
			var ahead:float=pilot.lead_at(p) if id in ["chase","catch"] else (p-pos(peer)).dot(f)
			if id=="roll" and current==0:
				if absf(ahead)<6. and gap<10. and absf(speed-peer.speed)<3.2 and speed>12.:s.form+=dt
				else:s.form=maxf(.0,s.form-dt*.72)
				note="Рядом с Кирой   ·   %.0f км/ч   ·   Строй %.1f / 1 с"%[peer.speed*3.6,s.form]
			elif id=="shore":
				var left:float=maxf(.0,pilot.total-pilot.along-20.)
				note=("Кира уже на финише" if is_finite(peer_finish) else "Кире до финиша %.0f м"%left)+"   ·   "+("Западный берег" if alt else "Через мост")
			elif id=="catch":
				s.lead=s.lead+dt if ahead>2. and speed>8. and car.forward_speed>6. else .0
				if ahead< -1.:note="Кира впереди на %.0f м   ·   Обойди без контакта"%(-ahead)
				elif ahead<=2.:note="Бок о бок   ·   Оторвись более чем на 2 м"
				else:note="Отрыв %.0f м   ·   Удержание %.1f / 1,5 с"%[ahead,minf(s.lead,1.5)]
			else:
				note="Соперница на финише" if is_finite(peer_finish) else ("Отрыв %d м"%roundi(ahead) if ahead>0. else "До соперницы %d м"%roundi(-ahead))
				if s.gap!=.0:note+="   ·   Отсечка %+.1f с"%s.gap
		"pace":
			if current==0:note="Задай свой темп на первом секторе"
			else:
				var diff:float=s.target-time
				note="До отсечки %+.1f с   ·   Ошибка %.1f с"%[diff,s.error]
				if speed<1.:s.error+=dt*1.5
		"search":
			note="Синие ленты у старого лесовоза" if alt else "Двойная колея к раздвоенной сосне"
			if current==1:note="Ищи остановившийся "+peer.spec.name
			if current==2:note="Выведи экипаж   ·   %d м"%roundi(gap)
		"escort":
			note="Вернись за Мирой   ·   %d м"%roundi(gap) if gap>60. else "Мира следует за тобой   ·   %d м"%roundi(gap)
		"islets","return":
			var sink:=0.
			for wheel in car.wheels:
				if wheel.patch.ground in [10,11] or wheel.patch.water>.06:sink+=wheel.sunk*.25
			if sink>.024:s.deep+=dt
			if sink>.024 or speed<3.:s.loss[mini(1,current)]+=dt
			note="В глубокой грязи %.1f с   ·   "%s.deep+(("К вышке" if current==0 else "Назад по колее или в обход") if id=="return" else "Выбирай плотный грунт")
		"photo":
			note="Поверни камеру как на снимке   ·   H — подсказка"
			if p.distance_to(g.at)<=g.r and sight.dot(g.view)>.942 and speed<2.:s.photo+=dt
			else:s.photo=0.
			return s.photo<.75
		"brake":
			note="До створа набери %d км/ч"%(120 if alt else 100)
			if current:
				var axis:Vector2=course.gates[1].dir
				var remain:float=(g.at-p).dot(axis)
				note="Стоп-линия   ·   %+.1f м   /   Вход %.0f км/ч"%[remain,s.speed]
				if remain< -27.:finish(trip,false,"Слишком позднее торможение")
				elif speed<.5:
					if remain>25.:finish(trip,false,"Остановился слишком рано")
					elif absf((g.at-p).cross(axis))<=18.:
						s.error=absf(remain)
						g.dir=Vector2.ZERO
						g.r=31.
					else:finish(trip,false,"Остановка за пределами полосы")
				return speed>=.5
		"match":
			note="Попытка 1   ·   Минимум %.0f км/ч в среднем"%(s.minimum*3.6)
			if current==4:note="Развернись за створом и зайди на него с обратной стороны"
			elif current>4:note="Сектор %.2f / %.2f с   ·   Ошибка %.2f с"%[time-s.last,s.measures[8-current],s.error]
	return false

func accept(trip,car,index)->bool:
	if id in Book.FIELD:return Book.Runs.accept(self,trip,car,index)
	var s:=_state
	var g:Dictionary=gates[index]
	var speed:float=car.speed
	var p:=pos(car)
	match id:
		"tandem":
			if index==4 and (s.style<.33 or not s.switch or absf(car.lateral_speed)>maxf(2.,speed*.18) or bumps>0):
				finish(trip,false,"Контакт в паре" if bumps else "Смени сторону заноса рядом с напарником" if not s.switch else "Задержись в заносе рядом с напарником" if s.style<.33 else "Выровняй машину на выходе")
				return false
		"clip":
			if index<3:
				var f:=Vector2(car.forward.x,car.forward.z)
				var corner:Vector2=p+f*car.spec.body.L*(.48 if g.front else -.48)
				var side:Vector2=f.orthogonal()*car.spec.body.W*.5
				var distance:=minf(g.at.distance_to(corner+side),g.at.distance_to(corner-side))
				var angle:=absf(atan2(car.lateral_speed,maxf(.1,car.forward_speed)))
				if distance<=3.8 and angle>.15 and angle<1.05 and car.forward_speed>5. and _wait<=0. and absf(car.omega)<2.:
					s.hits+=1
					s.error+=distance
				else:reason="Угол кузова прошёл мимо";_wait=.85
			elif s.hits<2 or bumps>0:
				finish(trip,false,"Нужно две точные метки без удара")
				return false
		"roll":
			if index==0 and s.form<1.:
				finish(trip,false,"Строй распался. Повтори без штрафа")
				return false
		"chase":
			var line_index:int=pilot.route.find(g.at)
			if line_index>=0:s.gap=(pilot.along-pilot.distance[line_index])/maxf(peer.speed,5.)
		"pace":
			if index==0:s.beat=time/s.costs[0]
			else:s.error+=absf(time-s.target)
			if index+1<gates.size():s.target=time+s.beat*s.costs[index+1]
		"search":
			if index==1:
				delayed=0.
				peer_finish=INF
			if index==2 and pos(peer).distance_to(p)>48.:return false
		"escort":
			if index==1 and pos(peer).distance_to(p)>46.:return false
		"photo":s.photo=.0
		"brake":
			if index==0:
				s.speed=speed*3.6
				if s.speed<(120. if alt else 100.):
					finish(trip,false,"Недобор скорости на входе")
					return false
		"match":
			var split:float=time-s.last
			s.last=time
			if index==3:s.first=time
			if index<4:s.measures.append(split)
			else:
				if index==4:s.turn=time
				else:s.error+=absf(split-s.measures[7-index+1])
			if index==3 and metres/time<s.minimum:
				finish(trip,false,"Недостаточный средний темп")
				return false
	return true

func complete(trip,car):
	if id in Book.FIELD:
		Book.Runs.complete(self,trip)
		return
	var s:=_state
	var metric:=time+penalty
	var detail:=reason if reason!="" else "Чистая линия"
	if int(s.get("recoveries",0))>0:detail+="   ·   Эвакуация %d раз  +%.0f с"%[s.recoveries,s.recovery_time]
	var fail:=""
	match id:
		"grand","deck","chase","shore","roll","catch":
			if peer and penalty>0. and not is_finite(peer_finish) and not s.has("crossed"):
				s.crossed=time
				return
			if time+penalty>=peer_finish:
				fail="%s быстрее на %.1f с"%[peer.driver_name,time+penalty-peer_finish]
				if penalty>0.:fail+="   ·   Штраф +%d с"%roundi(penalty)
			if id=="catch" and (s.lead<1.5 or bumps>0 or car.speed<8.):fail="Удерживай отрыв в движении без контакта"
		"tandem":
			metric+=maxf(0.,6.-s.style)
			detail="В паре %.1f с   ·   Перекладка"%s.style
		"clip":metric+=s.error;detail="Точных меток %d из 3"%s.hits
		"survey":metric=metres+penalty*10.;detail="Маршрут %.0f м"%metres
		"rut":metric+=s.spin;detail="Пробуксовка %.1f с"%s.spin
		"pace","match":
			metric=s.error+penalty
			detail="Сумма отклонений %.2f с"%metric
			if metric>(9. if alt else 16.):fail=detail
			if id=="match" and metres/time<s.minimum*.8:fail="Темп ниже зачётного"
		"brake":
			metric=s.error+penalty*2.+maxf(.0,140.-s.speed)*.03
			detail="До линии %.2f м   ·   %.0f км/ч"%[s.error,s.speed]
			if s.error>12. or bumps:fail="Неточная остановка или контакт"
		"islets","return":
			metric+=s.deep*1.55
			detail="Дольше на пути "+("к вышке" if s.loss[0]>s.loss[1] else "назад") if id=="return" else "В глубокой грязи %.1f с"%s.deep
	if fail!="":finish(trip,false,fail)
	else:finish(trip,true,detail,metric)

func finish(trip,success:bool,detail:String,metric:=0.):
	if id=="":return
	var key:=id
	dismiss(key)
	id=""
	trip.drift.reset()
	var won:=success and metres>12. and time>1. and taken.size()==gates.size()
	result={"id":key,"won":won,"detail":detail,"time":time,"metric":metric,"cash":Vector2i.ZERO,"series":"","record":false,"bonus":0}
	if team_pending:
		trip._dirty=true
		return
	settle_result(trip)

func settle_result(trip):
	if result.is_empty() or result.has("settled"):return
	result.settled=true
	team_pending=false
	var key:String=result.id
	var won:bool=result.won
	var detail:String=result.detail
	var metric:float=result.metric
	if won:
		var margin:=maxf(.0,peer_finish-time) if is_finite(peer_finish) else maxf(0.,(pilot.total-pilot.along)/maxf(4.,peer.speed)) if peer else .0
		var award:=Log.award(data,key,alt,_start_car,roundi(metric*1000),margin,series,bumps==0,peer!=null,_group)
		result.merge(award,true)
		trip._prize(Book.EVENTS[key][1],detail,award.cash.x,award.cash.y)
	else:
		data.lost=key
		trip._dirty=true
		if not peer:return
		var person:=str(Book.EVENTS[key][5])
		var history:Dictionary=data.people.get(person,{})
		history.loss=history.get("loss",0)+1
		data.people[person]=history
	trip._dirty=true
