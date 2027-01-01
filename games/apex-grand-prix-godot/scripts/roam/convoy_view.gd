extends RefCounted
## Remote rigs interpolate the room clock. Only the server can apply contact
## impulses. Solving against a delayed visual rig would hit the driver twice.
const Vehicle=preload("res://scripts/roam/valley_vehicle.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const Grime=preload("res://scripts/roam/grime.gd")
const HUD=preload("res://scripts/presentation/race_instruments.gd")
const Page=preload("res://scripts/roam/planner.gd")
const Optics=preload("res://scripts/roam/optics.gd")
var session
var net
var events
var tags:Dictionary={}
var strip:Control
var state:Label
var meeting_button:Button
var meeting_hint:Label
var wait:=0.
var models:=preload("res://scripts/roam/convoy_models.gd").new()

func _init(channel):
	session=channel
	net=channel.net
	events=preload("res://scripts/roam/convoy_events.gd").new(net)

func meeting(field,origin:Vector3)->Vector3:
	if net.you<=1:return origin
	# Use a validated snapshot only during initial placement. Always snap
	# to a local recovery road, even if the host is on water or in the air.
	var occupied:=PackedVector2Array()
	if net.feeds.has(1):
		var pose:Array=net.feeds[1].sample(net.now)
		if not pose.is_empty():
			var at:=Vector2(pose[0],pose[2])*.01
			occupied.append(at)
			var road:Vector3=field.recovery(at)
			if at.distance_to(Vector2(road.x,road.z))<5.:road.y=pose[3]*.0001
			origin=road
	for slot in net.feeds:
		if slot==1 or slot==net.you:continue
		var point:Array=net.feeds[slot].sample(net.now)
		if not point.is_empty():occupied.append(Vector2(point[0],point[2])*.01)
	return offset(field,origin,net.you-1,occupied)

func offset(field,origin:Vector3,slot:int,occupied:=PackedVector2Array())->Vector3:
	# Each client reconstructs the earlier seats in order. Never let a
	# rejected shoulder fold a later car back onto the host or another seat.
	var host:=Vector2(origin.x,origin.z)
	var back:=Vector2(sin(origin.y),-cos(origin.y))*7.4
	var taken:=PackedVector2Array()
	taken.append(host)
	var spot:=host
	for i in range(1,slot+1):
		# Keep earlier seats deterministic even when their actual drivers
		# have already appeared in the local snapshot.
		if i==slot:taken.append_array(occupied)
		var target:=host+back*i
		var road:Vector3=field.recovery(target,taken)
		spot=Vector2(road.x,road.z)
		if spot.distance_to(target)>4.5:
			for guess:Vector2 in [target,host-back*i,target+back.orthogonal(),target-back.orthogonal()]:
				if not field.separated(guess,taken) or not field.clear_pad(guess):continue
				if absf(field.field_height(guess)-field.field_height(host))>1.6:continue
				spot=guess
				break
		taken.append(spot)
	return Vector3(spot.x,origin.y,spot.y)

func build(view):
	events.build(view)
	strip=HUD.floating(view.hud,Rect2(1540,30,340,36))
	strip.name="ConvoyStatus"
	state=Page.label(strip,"",Rect2(0,0,340,36),20,HUD.GUIDE,690,true)
	HUD.ink(state,HUD.GUIDE)

func arrange(cabin:bool,touch:bool,zoom:=1.,navigator:Control=null):
	var right:=HUD.RIGHT
	if navigator and navigator.visible and navigator.position.y<100.:
		right=navigator.position.x-18.
	elif not navigator and touch and not cabin:
		right=1445.
	var factor:=clampf(zoom,.85,1. if cabin else 1.3)
	strip.scale=Vector2.ONE*factor
	strip.position.x=roundf(right-strip.size.x*factor)
	events.standings.scale=strip.scale
	events.standings.position=Vector2(right-events.standings.size.x*factor,strip.position.y+strip.size.y*factor+4.).round()

func _remove(view,i:int):
	var id:int=view.sim.cars[i].nid
	var binding:Dictionary=view.wheel_nodes[i]
	if binding.has("convoy_grime"):binding.convoy_grime.show_coating(false)
	var parent:Node3D=view.car_nodes[i]
	parent.hide()
	# Retain material references until the render server has processed the
	# instance removals, including when a peer departs between frames.
	parent.set_meta("departing_rig",view.wheel_nodes[i])
	parent.queue_free()
	for finish in view.wheel_nodes[i].shell_paints:view.car_paints.erase(finish)
	view.car_nodes.remove_at(i)
	view.wheel_nodes.remove_at(i)
	view.sim.cars.remove_at(i)
	if tags.has(id):
		tags[id].hide()
		tags[id].queue_free()
		tags.erase(id)

func forget(view):
	events.leave(view.sim)
	view.sim.journey.tour.peer=null
	view.meet_visuals()
	while view.sim.cars.size()>1:_remove(view,view.sim.cars.size()-1)
	view.guide.friends.clear()
	for tag in tags.values():
		if is_instance_valid(tag):tag.queue_free()
	tags.clear()

func _add(view,slot:int):
	var who:Dictionary=net.pilots[slot]
	var spec=preload("res://traccia/spec.gd").build() if who.c=="traccia" else view.app.car(who.c)
	var car:=Vehicle.new(spec,view.field)
	if who.c=="traccia":
		car.set_meta("traccia_seat",int(who.get("owner",0)))
		car.set_meta("relief",who.get("relief",""))
	car.driver_name=who.n
	car.nid=slot
	car.remote=true
	car.online_driver=true
	car.paint_index=int(who.get("p",0))
	car.style_index=int(who.get("style",0))
	car.num=slot
	view._append_car(car,view.sim.cars.size())
	view.sim.cars.append(car)
	var parts:Array=view.wheel_nodes.back().landscape_finishes
	Optics.bind(parts,view.terrain,view.camera.environment,view.quality_key)
	for m in parts:
		if m and Optics.FINISHES.values().has(m.shader):view.city.lights.bind(m)
	var tag:=Page.label(view.hud,"",Rect2(0,0,312,43),20,Color("91e7ff"),760)
	tag.name="Friend"+str(slot)
	tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tag.add_theme_constant_override("outline_size",6)
	tag.add_theme_color_override("font_outline_color",Color("06141bda"))
	tag.hide()
	tags[slot]=tag
	net.feeds[slot].discontinuity=true
	return car

func _coat(view,slot:int,car,rig:Dictionary,delta:float):
	if rig.has("traccia"):rig.traccia.receive_windows(net.pilots[slot].get("windows",0),delta)
	var data:String=net.pilots[slot].get("coat","")
	if rig.get("convoy_coat","")==data:return
	if not car.film.restore(data):return
	if not rig.has("convoy_grime"):
		var layer:=Grime.new()
		layer.attach(rig,rig.get("valley_glass",[]),null,view.speckles,car.film,car.spec.id)
		rig.convoy_grime=layer
	rig.convoy_coat=data
	rig.convoy_grime.apply(car.film)

func tick(view,delta:float):
	var sim=view.sim
	events.tick(view)
	var parked:bool=sim.state!="racing" or is_instance_valid(view.pause_panel)
	# Keep broadcasting positions, but prevent other cars from spoiling a personal run.
	var personal:bool=sim.journey.jobs.id!="" or (not sim.journey.tour.online and sim.journey.tour.id!="")
	var windows:=0
	if sim.player.spec.id=="traccia" and view.player_index<view.wheel_nodes.size():
		var player_rig:Dictionary=view.wheel_nodes[view.player_index]
		if player_rig.has("traccia"):windows=player_rig.traccia.window_state()
	var trial:bool=personal or (events.mine() and events.race.phase() in ["grid","run"])
	var protected_drive:bool=sim.get("civil")!=null and (sim.civil.exempt or sim.civil.resume_grace>0.)
	net.offer(sim.player,parked,trial,windows,protected_drive)
	sim.player.nid=net.you
	if sim.get("civil"):
		net.civil.tick(net,sim.civil,sim.player,parked,trial or protected_drive,delta)
	var poses:={}
	var near:={}
	var friends:Dictionary=view.guide.friends
	friends.clear()
	var local:=Vector2(sim.player.pos.x,sim.player.pos.z)
	for slot in net.feeds:
		if slot==net.you or not net.pilots.has(slot):continue
		var point:Array=net.feeds[slot].sample(net.now)
		if point.is_empty():continue
		var p:=Vector2(point[0],point[2])*.01
		friends[slot]={"at":p,"name":net.pilots[slot].n,"heading":point[3]*.0001}
		if p.distance_squared_to(local)<810000.:poses[slot]=point
	# Preserve the local cockpit, instruments and audio during joins/swaps.
	for i in range(sim.cars.size()-1,0,-1):
		var other=sim.cars[i]
		if other==view.visual_peer:continue
		var slot:int=other.nid
		if slot not in poses or net.pilots[slot].c!=other.spec.id:
			_remove(view,i)
		else:
			var pilot:Dictionary=net.pilots[slot]
			other.driver_name=pilot.n
			other.style_index=int(pilot.get("style",0))
			view._update_paint(other,view.wheel_nodes[i],int(pilot.get("p",0)))
			near[slot]=other
			_coat(view,slot,other,view.wheel_nodes[i],delta)
	# Finish at most one incoming vehicle per frame. Already-present cars,
	# the map, steering, the socket and the driver's camera never wait for it.
	var attached:=false
	for slot in poses:
		if not near.has(slot):
			if attached:continue
			near[slot]=_add(view,slot)
			_coat(view,slot,near[slot],view.wheel_nodes.back(),delta)
			attached=true
		net.feeds[slot].pose(near[slot],poses[slot],0. if parked else delta)
	view.field.prepare(sim.player.ride_y)
	wait+=delta
	if wait>.14:
		wait=0.
		if is_instance_valid(meeting_button):_refresh_meeting(view)
		if view.in_atlas and is_instance_valid(view.pause_panel):
			var map=view.pause_panel.get_node_or_null("ValleyPlan")
			if map:map.chart.queue_redraw()
		if not session.connected or not net.you:state.text="Восстанавливаем связь…"
		elif net.pilots.size()==1:state.text="Код   "+session.room+"     ·     1 / 4"
		elif friends.is_empty():state.text="Пилот загружается…"
		else:state.text="Вместе   %d / 4     ·     %d мс"%[net.pilots.size(),roundi(session.link.rtt)]

func project(view):
	var screen:Vector2=view.get_viewport().get_visible_rect().size
	var factor:=minf(screen.x/1920.,screen.y/1080.)
	for i in range(1,view.sim.cars.size()):
		var car=view.sim.cars[i]
		if car==view.visual_peer or not tags.has(car.nid):continue
		var pt:Vector3=car.pos+Vector3.UP*2.35
		var tag:Label=tags[car.nid]
		var distance:float=car.pos.distance_to(view.sim.player.pos)
		view.car_nodes[i].visible=distance>1.8
		var behind:bool=view.camera.is_position_behind(pt)
		tag.visible=not behind and distance<320.
		if not tag.visible:continue
		var origin:Vector2=(view.camera.unproject_position(pt)-screen*.5)/factor+Vector2(960,540)
		tag.position=origin-Vector2(156,43)
		tag.text="%s   ·   %d м"%[car.driver_name,roundi(distance)]

func panel(view,parent:Control):
	var box:=UI.plate(parent,Rect2(1256,311 if view.sim.journey.jobs.id=="" else 611,606,238),UI.PANEL,UI.LINE,15)
	Page.label(box,"Вместе в долине    "+session.room,Rect2(32,14,541,52),26,UI.PRIMARY,710)
	var copy:=Page.button(box,view.app,"CopyInvite","Код",func():DisplayServer.clipboard_set(session.room),Rect2(32,139,104,64))
	copy.pressed.connect(func():view.app.notify("Код скопирован"))
	Page.button(box,view.app,"ConvoyFriends","Пригласить друга",view.app._friends.bind("friends"),Rect2(146,139,258,64),false,20)
	meeting_hint=Page.label(box,"",Rect2(32,69,542,53),21,UI.TEXT,535)
	meeting_button=Page.button(box,view.app,"MeetFriend","К другу",_meet.bind(view),Rect2(414,139,159,64),true)
	_refresh_meeting(view)

func _refresh_meeting(view):
	var busy:bool=view.sim.journey.jobs.id!="" or view.sim.journey.tour.id!="" or events.mine()
	meeting_button.disabled=not session.connected or view.guide.friends.is_empty() or view._depleted() or busy
	if not session.connected:meeting_hint.text="Восстанавливаем связь…"
	elif busy:meeting_hint.text="Для встречи сначала заверши задание."
	elif view.guide.friends.is_empty():meeting_hint.text="Друг может войти по приглашению или коду."
	else:
		var person:Dictionary=view.guide.friends.values()[0]
		var car:Vector3=view.sim.player.pos
		meeting_hint.text="%s    ·    %s от тебя"%[person.name,view.guide.units(person.at.distance_to(Vector2(car.x,car.z)))]

func _meet(view):
	if view.guide.friends.is_empty() or view.sim.journey.jobs.id!="" or view.sim.journey.tour.id!="" or events.mine():return
	var person:Dictionary=view.guide.friends.values()[0]
	var busy:=PackedVector2Array()
	for peer:Dictionary in view.guide.friends.values():busy.append(peer.at)
	var road:Vector3=view.field.recovery(person.at)
	if not view.field.separated(Vector2(road.x,road.z),busy):
		road.y=person.heading
		road=offset(view.field,road,1,busy)
	if view.sim.travel(road):
		view.guide.navigate(person.at,Vector2(road.x,road.z))
		view._resume()
	else:view.pause_front()
