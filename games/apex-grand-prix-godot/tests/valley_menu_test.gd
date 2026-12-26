extends SceneTree
# Exercise the real menus on an isolated guest. Never consume a pilot's fuel
# or write tests to the default profile, even when run directly from Godot.
const Guide=preload("res://scripts/roam/navigator.gd")
const Book=preload("res://scripts/roam/planner.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
var errors:=0
var checks:=0
var app

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		errors+=1

func _initialize():
	var isolate:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	var own:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if isolate.is_empty() or not own.begins_with(isolate+"/"):
		push_error("Isolated profile required")
		quit(2)
		return
	call_deferred("_test")

func key(code:Key):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=code
		e.physical_keycode=code
		root.push_input(e,true)
	await process_frame

func pad(code:JoyButton):
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.button_index=code
		e.pressed=down
		root.push_input(e,true)
	await process_frame

func reach(g:Guide):
	var count:=0
	for to in g.sites:
		for start in g.sites:
			if to==start:continue
			g.navigate(g.start_point(to),g.start_point(start))
			var direct:=g.start_point(to).distance_to(g.start_point(start))
			check(g.route.size()>1 and g.distance>=direct-.1 and g.distance<18000.,"No road between "+start+" and "+to)
			count+=1
	g.navigate(Vector2.INF,g.start_point())
	print("Checked ",count," routes")

func _test():
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	app.settings.quality="low"
	app.settings.camera="chase"
	app.settings.reduced_motion=true
	app.show_screen("start")
	await process_frame
	app.body.get_node("StartMenu/FreeDrive").grab_focus()
	await key(KEY_ENTER)
	check(app.screen=="valley","Start screen to valley")
	if app.screen!="valley":quit(1);return
	var p=app.profile
	check(p.data.ownedCars==["aurora"],"New garage")
	var plan=app.body.get_node("ValleyPlan")
	var g:Guide=app.valley_nav
	reach(g)
	plan.events()
	var card=app.canvas.get_node("ValleyEvents")
	card.select("deck")
	var before_tier:String=app.settings.get("difficulty","normal")
	card.panel.get_node("RivalLevel").pressed.emit()
	check(app.settings.difficulty!=before_tier and app.difficulty==app.settings.difficulty,"Valley changes driver difficulty")
	var new_tier:String=app.difficulty
	card.select("brake")
	check(not card.panel.has_node("RivalLevel"),"No opponent setting on a braking drill")
	card.close()
	await process_frame
	plan.panel.get_node("ValleyGarage").pressed.emit()
	check(app.popup.find_children("Take_*","Button",true,false).size()==1,"Only owned cars in the menu")
	await key(KEY_ESCAPE)
	plan._choose("veloce")
	check(app.selected_car=="aurora","Cannot drive a car on sale")
	plan.panel.get_node("ValleyTune").pressed.emit()
	check(app.screen=="workshop","Open tyre setup")
	await key(KEY_ESCAPE)
	check(app.screen=="valley" and app.valley_nav==g,"Keep map on return")
	plan=app.body.get_node("ValleyPlan")
	plan.get_node("SelectJobs").pressed.emit()
	for id in Jobs.JOBS:
		plan.chart.visit.emit(Jobs.SITE[id])
		for mode in ["Advanced","Regular"]:
			plan.panel.get_node(mode).pressed.emit()
			check(g.job==id and g.pro==(mode=="Advanced"),"Start choice and difficulty for "+id)
			await process_frame
	plan.get_node("SelectSites").pressed.emit()
	plan.chart.visit.emit("strip")
	# Empty tank, no cash. Apply the same existing crew policy as in races.
	check(p.transact(func():
		p.data.credits=0
		p.data.tanks={"aurora":{"left":0.0}}
		return true),"Empty-tank fixture")
	plan.refresh()
	plan.panel.get_node("ValleyGo").pressed.emit()
	check(is_instance_valid(app.popup) and app.screen=="valley","No launch on an empty tank")
	var buy=app.popup.find_child("ConfirmFuel",true,false)
	check(not buy.disabled,"Request crew support with no money")
	var menu_tank=app.popup.find_child("Station",true,false).trip
	check(menu_tank.delivery and menu_tank.quote(10.)==ceili(Energy.Market.average_cents(7,menu_tank.market_slot)*.2-.000001),"Lobby fuel markup on a 10 l Aurora order")
	buy.pressed.emit()
	await process_frame
	check(p.data.credits==0 and p.data.tanks.aurora.left>0,"Crew aid active")
	var first=Book.tank_for(app).left
	await key(KEY_ESCAPE)
	check(app.screen=="start","Back to main menu")
	app.show_screen("home")
	app.body.get_node("HomeValley").pressed.emit()
	plan=app.body.get_node("ValleyPlan")
	g=app.valley_nav
	plan.chart.visit.emit("strip")
	plan.panel.get_node("ValleyGo").pressed.emit()
	var view=app.race_view
	for i in 2000:
		await process_frame
		if not is_instance_valid(view):break
		if view.cabin_ready:break
	if not is_instance_valid(view) or not view.cabin_ready:
		push_error("Valley did not load")
		quit(1)
		return
	view.set_process(false)
	app.radio.select(1)
	await key(KEY_T)
	check(app.radio.driving and app.radio.station==2,"Radio station from the driver seat")
	var song_before:String=app.radio.title()
	await key(KEY_Y)
	check(app.radio.title()!=song_before,"Radio track from the driver seat")
	app.radio.select(0)
	var s=view.sim
	var j=s.journey
	check(j.tour.difficulty==new_tier and s.settings.difficulty==new_tier,"Valley launch carries the selected driver level")
	view.events("chase")
	var duel=view.pause_panel.get_node("ValleyEvents")
	duel.panel.get_node("RivalLevel").pressed.emit()
	check(j.tour.difficulty==app.settings.difficulty and j.tour.difficulty!=new_tier,"Paused event sheet updates the next duel")
	for i in 2:duel.panel.get_node("RivalLevel").pressed.emit()
	check(app.difficulty==before_tier and j.tour.difficulty==before_tier,"Cycle all four levels")
	duel.close()
	await process_frame
	check(s.laps==0 and s.state=="racing" and s.cars.size()==1,"Start driving without a grid, countdown or laps")
	check(j.energy.left<=first and j.energy.left>first-.02,"Tank follows menu")
	view.orbit.orbit({"position":Vector3(0,2,6),"target":Vector3.ZERO},Vector3.ZERO,.1,Vector2.RIGHT,false)
	var aim:Vector2=view.orbit.aim
	await pad(JOY_BUTTON_TOUCHPAD)
	check(view.in_atlas and s.state=="paused","Touchpad opens the atlas")
	await pad(JOY_BUTTON_RIGHT_STICK)
	check(view.orbit.aim==aim and g.pin.is_finite(),"Map owns R3 while driving is suspended")
	await pad(JOY_BUTTON_X)
	check(not g.pin.is_finite(),"Clear the temporary map marker before resuming")
	await pad(JOY_BUTTON_TOUCHPAD)
	check(not view.in_atlas and s.state=="racing" and view.orbit.aim==aim,"Atlas restores the saved chase angle")
	await pad(JOY_BUTTON_RIGHT_STICK)
	check(view.orbit.aim==Vector2.ZERO,"Driving owns R3 after leaving atlas")
	j.tour.offer="brake"
	view._update_hud()
	await pad(JOY_BUTTON_A)
	check(is_instance_valid(view.pause_panel) and view.pause_panel.has_node("ValleyEvents"),"Cross opens event conditions before sounding the horn")
	if is_instance_valid(view.pause_panel):await key(KEY_ESCAPE)
	check(s.state=="racing" and not is_instance_valid(view.cockpit_presentation.horn),"Event confirmation did not beep or consume another action")
	for _i in 120:
		s.step(1./60.,{"throttle":1.})
	view._update_visuals(.016)
	view._update_hud()
	check(s.player.speed>6 and s.distance_m>4 and j.energy.left<first,"Drive after emergency aid")
	# Stop safely at a failed temporary terrain read. M and Esc cannot
	# silently bypass it or charge the resting car. Clearing the fault
	# permits retry and restores the same session.
	var prior=s.track.ruts
	var marker:=Vector2i(444,333)
	var centre=s.player.pos
	prior.cold[marker]=Vector3i.ZERO
	prior.page_at(marker)
	view._update_hud()
	check(s.state=="paused" and view.pause_panel.has_node("RetryTerrain"),"Temporary surface storage pause")
	await key(KEY_M)
	await key(KEY_ESCAPE)
	check(s.state=="paused" and not view.in_atlas and s.player.pos==centre,"Cannot bypass pending read")
	var samples:=PackedFloat32Array()
	samples.resize(prior.SIZE*prior.SIZE*prior.FIELDS)
	prior._back_up(marker,samples.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
	view.pause_panel.get_node("RetryTerrain").pressed.emit()
	check(s.state=="racing" and s.player.pos==centre and not prior.blocked(),"Continue with the original profile")
	await key(KEY_C)
	check(view.camera_mode=="cockpit" and not view.instruments.visible and view.display.pulse.visible,"Cockpit navigation without duplicate dials")
	var cockpit_map:Control=view.display.pulse
	var face:=Rect2(cockpit_map.position,cockpit_map.size*cockpit_map.scale)
	check(face.position.y>900. and face.end.x<600.,"Lower left in free drive")
	view.display._message({"title":"Перевал","detail":"Маршрут пройден","credits":325,"xp":14})
	view.driving_notices.post("Сцепление   ·   Износ 72 %")
	view._update_hud()
	var award:Control=view.display.feedback
	var wear:Control=view.driving_notices.info
	check(award.visible and award.position.y+award.size.y*award.scale.y<face.position.y,"Trip feedback above map")
	check(wear.visible and wear.position.y+wear.size.y*wear.scale.y<award.position.y,"Service notice above trip feedback")
	for m in ["hood","tv","chase"]:
		await key(KEY_C)
		check(view.camera_mode==m and view.instruments.visible,"Camera "+m)
	await key(KEY_F7)
	check(view.display.monitor.visible,"Independent wheel data")
	await key(KEY_F7)
	await key(KEY_ESCAPE)
	check(s.state=="paused" and p.data.tanks.aurora.left==j.energy.left,"Pause persists usage")
	check(view.pause_panel.get_node("SwitchDrive").disabled,"No choice with one car")
	view.pause_panel.get_node("Atlas").pressed.emit()
	var menu=view.pause_panel.get_node("ValleyPlan")
	menu.get_node("SelectJobs").pressed.emit()
	menu.chart.visit.emit("pit")
	menu.panel.get_node("AcceptHere").pressed.emit()
	check(j.jobs.id=="pit" and s.state=="racing","Take order without teleport")
	check(g.target=="lower" and g.marker.is_finite(),"Point to the bottom of the quarry")
	await key(KEY_C)
	view._update_hud()
	check(view.display.needle.visible and view.display.pulse.visible,"Mission cue and compact navigator in the cockpit")
	var offset:=Vector2(g.marker.x-s.player.pos.x,g.marker.y-s.player.pos.z)
	var heading:=Vector2(s.player.forward.x,s.player.forward.z).angle_to(offset)
	check(absf(angle_difference(heading,view.display.needle.rotation))<.003,"Bearing relative to the cabin")
	await key(KEY_M)
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.panel.get_node("GuideToGoal").pressed.emit()
	check(g.linked_target=="lower" and g.route.size()>12 and g.distance>offset.length(),"Road itinerary to the marked start")
	await key(KEY_M)
	view._update_hud()
	app.settings.map=false
	view._update_camera_hud()
	view._update_hud()
	check(not view.display.pulse.visible and view.display.needle.visible and view.display.needle.color==view.display.Atlas.BLUE,"Road itinerary with the minimap hidden")
	await key(KEY_ESCAPE)
	app.settings.map=true
	view._update_camera_hud()
	var at=s.player.pos
	view.pause_panel.find_child("Abandon",true,false).pressed.emit()
	check(j.jobs.id=="" and s.player.pos==at and s.state=="racing","Cancel here")
	check(not g.pin.is_finite() and g.route.is_empty(),"Clear only the job route after cancel")
	await key(KEY_M)
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.get_node("SelectJobs").pressed.emit()
	menu.chart.visit.emit("grove")
	menu.panel.get_node("ValleyGo").pressed.emit()
	check(j.jobs.running and g.target=="" and view.display.needle.visible and view.display.task_distance.text=="Север","Forest search keeps the route secret")
	await key(KEY_M)
	menu=view.pause_panel.get_node("ValleyPlan")
	check(not menu.panel.has_node("GuideToGoal"),"Cannot plot an undiscovered clue")
	menu.chart.pin(g.start_point("factory"))
	menu.panel.get_node("Abandon").pressed.emit()
	check(g.pin.is_finite() and g.route.size()>4 and j.jobs.id=="","Personal route survives abandonment")
	await key(KEY_M)
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.chart.pin(Vector2.INF)
	await key(KEY_M)
	var before=j.energy.left
	check(j.tour.enter(s,"brake"),"Start a valley event without an active job")
	await key(KEY_ESCAPE)
	check(not view.pause_panel.has_node("Abandon"),"An event does not expose a nonexistent job")
	var before_reset=s.resets
	view.pause_panel.get_node("TowDrive").pressed.emit()
	check(j.tour.id=="brake" and j.tour.penalty>0.,"Return to the road preserves an active event")
	await key(KEY_ESCAPE)
	view.pause_panel.get_node("RestartDrive").pressed.emit()
	check(s.state=="racing" and j.energy.left==before and s.resets==before_reset+2,"Tow and restart cannot undo fuel consumption")
	await key(KEY_M)
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.get_node("SelectSites").pressed.emit()
	menu.chart.visit.emit("pit")
	menu.panel.get_node("ValleyGo").pressed.emit()
	check(g.chosen=="pit" and j.energy.left==before,"Travel without resetting fuel")
	view.pause_front()
	view.pause_panel.get_node("FuelDrive").pressed.emit()
	check(not app.popup and s.state=="racing" and g.pinned_stop()!="" and j.energy.left==before,"Pause away from a pump only sets a route")
	view.open_atlas()
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.get_node("Roadside").pressed.emit()
	for key_id in Guide.Stops.SITES:
		check(app.popup.find_child("Route_"+key_id,true,false)!=null,"Service route "+key_id)
	var prices:Label=app.popup.find_child("MarketClock",true,false)
	var tick:int=prices.get_meta("slot")
	for stop in Energy.Market.SITES:
		var price=app.popup.find_child("Route_"+stop,true,false).get_node("Detail")
		check(price.text.begins_with(s.journey.energy.station_price(stop,tick)) and price.text.contains("Лучшая цена")==(Energy.Market.cheapest(s.journey.energy.rate,tick)==stop),"Route price "+stop)
	app.popup.find_child("Route_lake_wash",true,false).pressed.emit()
	check(g.pinned_stop()=="lake_wash" and not g.route.is_empty(),"Choose wash without travel")
	menu.chart.pin(Vector2.INF)
	view._resume()
	s.place(Guide.Stops.bay("east"))
	view._update_hud()
	check(view._at_pump.visible,"Station interaction")
	await pad(JOY_BUTTON_A)
	check(app.popup!=null and s.state=="paused","Controller opens the station")
	if app.popup:
		var order=app.popup.find_child("Station",true,false)
		var unit=order.trip.station_price("east",order.trip.market_slot)
		check(not order.trip.delivery and order.trip.station_id=="east" and order.get_node("UnitPrice").text.begins_with(unit),"Local tariff in pump dialog")
		app._close_dialog()
	view._resume()
	s.place(Guide.Stops.bay("west_wash"))
	s.player.film.soil=Vector4.ONE
	view._update_hud()
	await key(KEY_ENTER)
	check(app.popup!=null and app.popup.find_child("PayOrder",true,false).disabled,"No wash on credit")
	app._close_dialog()
	view._resume()
	s.place(s.origin)
	view._update_hud()
	# Use the actual controls and room event state without connecting the UI fixture.
	var room={"meet":preload("res://scripts/network/valley_round.gd").new(),"you":1,"link":{"online":true},"pilots":{1:{},2:{}},"now":0.}
	view.crew=preload("res://scripts/roam/convoy_view.gd").new({"net":room})
	view.crew.build(view)
	j.tour.online=true
	var party=view.crew.events
	var lead_row={"name":"Длинное имя участника","status":"run","gates":162,"total":162}
	var second={"name":"Ян","status":"run","gates":81,"total":162}
	party.display_rows([lead_row,second],second)
	check(not view.crew.strip is Panel and not party.standings is Panel,"Group and scores have no paper backing")
	check(party.names[0].clip_text and party.scores[0].text=="162 / 162" and party.names[0].get_rect().end.x<party.scores[0].position.x,"Long names leave room for gate progress")
	check(party.names[1].get_theme_color("font_color")!=party.names[0].get_theme_color("font_color"),"Local driver highlighted")
	party.display_rows([second],second)
	check(not party.names[1].visible and not party.scores[1].visible and party.names[0].text=="Ян","Departed drivers leave no ghost rows")
	for control in [party.prompt,view.event_signs.invite,view._at_pump,view.pause_button]:
		for mode in ["normal","hover","pressed","disabled","focus"]:
			check(control.get_theme_stylebox(mode) is StyleBoxEmpty,"Floating action "+str(control.name)+" "+mode)
	room.meet.state={"phase":"invite","token":"round-1","owner":2,"rows":{"2":second},"key":"brake","mode":"team"}
	party.tick(view)
	check(party.prompt.visible and party.prompt.text.contains("Ян") and party.prompt.text.contains("Вместе") and party.prompt.text.contains("Enter"),"One actionable invitation contains the sender, mode and key")
	view._at_pump.text="Enter   ·   Заправиться"
	view._at_pump.show()
	var feed=view.driving_notices
	feed.actions(party.prompt,view._at_pump)
	feed.post("Пора заменить   ·   Сцепление")
	for factor in [.8,1.,1.3]:
		feed.arrange({"hud_scale":factor,"reduced_motion":true},680.,false)
		check(party.prompt.position.y+party.prompt.size.y*party.prompt.scale.y<=681. and party.prompt.position.x==40.,"Invitation stays above the map")
		check(view._at_pump.position.y+view._at_pump.size.y*view._at_pump.scale.y<party.prompt.position.y and feed.info.position.y+feed.info.size.y*feed.info.scale.y<view._at_pump.position.y,"Prompts and warnings never overlap")
	room.meet.state.clear()
	room.now+=.2
	party.tick(view)
	check(not party.prompt.visible,"Expired invitation is no longer actionable")
	view._at_pump.hide()
	feed.actions(null)
	view.events("brake")
	var board=view.pause_panel.get_node("ValleyEvents")
	check(board.panel.has_node("Solo") and board.panel.has_node("Team") and board.panel.has_node("Versus"),"Three room choices")
	board.panel.get_node("List3").pressed.emit()
	check(board.panel.has_node("Solo") and not board.panel.has_node("Team") and not board.panel.has_node("Versus"),"Personal field activities in a room")
	board.panel.get_node("List0").pressed.emit()
	board.select("brake")
	board.panel.get_node("Solo").pressed.emit()
	check(board.confirm and j.tour.id=="","Personal confirmation before moving")
	board.panel.get_node("Solo").pressed.emit()
	check(j.tour.id=="brake" and not j.tour.online and s.state=="racing","Solo start from room menu")
	view.open_atlas()
	menu=view.pause_panel.get_node("ValleyPlan")
	menu.get_node("SelectJobs").pressed.emit()
	check(menu.panel.get_node("ValleyGo").disabled and not menu.panel.has_node("AcceptHere"),"Atlas cannot cancel a running challenge")
	view._resume()
	view.events()
	view.pause_panel.get_node("ValleyEvents").panel.get_node("Abandon").pressed.emit()
	view.crew.events.tick_drive(s,false)
	check(j.tour.online and j.tour.id=="","Back to shared events")
	view.crew=null
	j.tour.online=false
	await key(KEY_ESCAPE)
	view.grime.show_coating(true)
	check(view.grime.active and not view.grime.faces.is_empty(),"Car carries body and wheel deposits into unloading")
	view.pause_panel.get_node("LeaveDrive").pressed.emit()
	await process_frame
	check(app.screen=="valley" and absf(p.data.tanks.aurora.left-before)<1e-6 and g.job=="","Exit returns to the map")
	await key(KEY_ESCAPE)
	check(app.screen=="home" and not is_instance_valid(app.race_view),"Return to paddock")
	var saved:=NativeProfile.new(app.catalog)
	check(saved.load_from(p.path) and is_equal_approx(Energy.new("aurora",saved.data).left,before) and saved.data.credits==0,"Persistent profile")
	app.queue_free()
	for i in 12:await process_frame
	print("VALLEY UI ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
