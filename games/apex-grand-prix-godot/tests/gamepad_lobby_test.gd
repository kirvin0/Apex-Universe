extends SceneTree
var app
var failures:=0
var checks:=0
func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(what)
func _initialize():call_deferred("go")
func go():
	var isolate:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolate.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolate+"/"):
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.settings.reduced_motion=true
	app.show_screen("start")
	await process_frame
	await press(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="FreeDrive","D-pad reaches Free Drive")
	await press(JOY_BUTTON_A)
	check(app.screen=="valley","A opens the map")
	if app.screen!="valley":quit(1);return
	var page=app.body.get_node("ValleyPlan")
	var nav=page.nav
	var original:String=nav.chosen
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(nav.chosen!=original,"Next site without mouse")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(nav.chosen==original,"Previous site")
	await axis(JOY_AXIS_RIGHT_X,.73)
	await axis(JOY_AXIS_RIGHT_X,0.)
	check(page.chart.pad_pointer.x>page.chart.size.x*.5,"Right stick moves the map pointer")
	page.chart.pad_pointer=page.chart.size*Vector2(.44,.8)
	await press(JOY_BUTTON_RIGHT_STICK)
	check(nav.pin.is_finite(),"R3 pins a route")
	await press(JOY_BUTTON_X)
	check(not nav.pin.is_finite(),"X clears only the route")
	var zoom:float=nav.zoom
	await axis(JOY_AXIS_TRIGGER_RIGHT,.88)
	await axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	check(nav.zoom>zoom,"Right trigger zooms in")
	await press(JOY_BUTTON_Y)
	check(is_instance_valid(app.popup) and app.popup.has_meta("lobby_controller"),"Y opens Friends")
	var lobby=app.popup.get_meta("lobby_controller")
	var modes=lobby.mode_select
	check(modes.item_count==5 and lobby._config().site==original and lobby.mode_valley,"Free drive lobby keeps its meeting point")
	modes.grab_focus()
	await press(JOY_BUTTON_A)
	check(modes.get_popup().visible,"A opens the map drop-down")
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_A)
	check(not modes.get_popup().visible and lobby.map_id=="apex-park","D-pad and A select a circuit")
	for i in [3,0,1,2,4,0]:
		lobby._mode(i)
		await process_frame
		var conf=lobby._config()
		check(conf.track_id==modes.get_item_metadata(i),"Room uses selected map")
		if i==0:
			check(conf.mode=="roam" and lobby.place_select.is_visible_in_tree() and lobby.place_select.item_count==12,"All twelve meeting points available")
			for k in 12:
				lobby.place_select.select(k)
				check(lobby._config().site==lobby.place_select.get_item_metadata(k),"Meeting place %s"%k)
		else:
			check(not lobby.place_select.is_visible_in_tree() and conf.mode==app.catalog.tracks[i-1].get("mode","circuit"),"No valley options on circuit")
			if conf.mode=="drag":check(conf.opponents==0,"Drag is a duel")
	lobby.room_edit.text="V-"
	lobby.join_button.pressed.emit()
	check(app.online_session.status=="invalid-room","Typo does not start a broken link")
	await press(JOY_BUTTON_B)
	check(not is_instance_valid(app.popup) and not app.online_session.valley and app.screen=="valley","B dismisses an incomplete invite without leaving map")
	await press(JOY_BUTTON_B)
	check(app.screen=="start","B goes back to start")
	await press(JOY_BUTTON_A)
	check(app.screen=="home","A continues")
	var before:float=app.world.orbit
	await axis(JOY_AXIS_RIGHT_X,.65)
	await axis(JOY_AXIS_RIGHT_X,0.)
	check(absf(app.world.orbit-before)>.008,"Can rotate the car in the showroom")
	await press(JOY_BUTTON_Y)
	check(is_instance_valid(app.popup) and not app.popup.get_meta("lobby_controller").mode_valley,"Friends on home starts on selected race")
	await press(JOY_BUTTON_B)
	check(not is_instance_valid(app.popup) and app.screen=="home","B closes lobby")
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(root.gui_get_focus_owner()!=null,"Fresh screen gets controller focus")
	await press(JOY_BUTTON_A)
	check(app.screen=="races","Open race setup with the controller")
	await press(JOY_BUTTON_B)
	check(app.screen=="home","Return from race setup without starting")
	app.queue_free()
	for k in 6:await process_frame
	print("PAD AND LOBBY ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)

func axis(which:JoyAxis,value:float):
	var a:=InputEventJoypadMotion.new()
	a.device=6
	a.axis=which
	a.axis_value=value
	Input.parse_input_event(a)
	Input.flush_buffered_events()
	for i in 5:await process_frame

func press(k:JoyButton):
	for state in [true,false]:
		var b=InputEventJoypadButton.new()
		b.device=6
		b.button_index=k
		b.pressed=state
		Input.parse_input_event(b)
		Input.flush_buffered_events()
		await process_frame
	for i in 3: await process_frame
