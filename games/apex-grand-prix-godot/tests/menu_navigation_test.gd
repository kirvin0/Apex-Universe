extends SceneTree

var checks := 0
var failures := 0
var app

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",message)

func _run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Use an isolated test profile")
		quit(2)
		return
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.settings.reduced_motion = true
	app.settings.quality = "low"
	check(app.screen=="home","Launch directly into the studio")

	# Keep the preview aligned with the control canvas when a window is resized.
	var normal=Vector2(1920,1080)
	app.show_screen("start")
	app._controls()
	var panel=app.canvas.get_node("MenuBackdrop")
	var dim=app.popup.get_node("DialogShade")
	for extent in [Vector2(2560,1080),Vector2(1280,1024),normal]:
		var ratio=minf(extent.x/normal.x,extent.y/normal.y)
		app.canvas.scale=Vector2.ONE*ratio
		app.canvas.position=(extent-normal*ratio)*0.5
		for layer in [panel,dim]:
			app._cover_viewport(layer)
			check(layer.get_global_rect().grow(.1).encloses(Rect2(Vector2.ZERO,extent)),"Full backdrop "+str(extent))
	app._close_dialog()
	app._layout()
	app.show_screen("home")
	# Landing, filtered search, direct links and focus recovery.
	var routes={}
	for item in app.Routes.ITEMS:
		check(not routes.has(item[0]),"Unique destination "+item[0])
		routes[item[0]]=true
		check(not app.Routes.matches(item[1]).is_empty(),"Search "+item[1])
	app.body.get_node("FirstDrive").pressed.emit()
	check(app.popup.find_children("Intro*","Button",true,false).size()==5,"Optional first drive guide")
	app.popup.find_child("IntroGuide",true,false).pressed.emit()
	app.popup.find_child("GuideTab2",true,false).pressed.emit()
	app.popup.find_child("GuideCabin",true,false).pressed.emit()
	app._close_dialog()
	check(root.gui_get_focus_owner()==app.popup.find_child("GuideTab2",true,false),"Cabin shortcuts return to same guide tab")
	app._close_dialog()
	app.body.get_node("HomeMenu").pressed.emit()
	check(app.screen=="start","Directory from home")
	var key:=InputEventKey.new()
	key.keycode=KEY_K
	key.pressed=true
	key.ctrl_pressed=true
	app._input(key)
	var field=app.popup.find_child("SearchQuery",true,false)
	check(root.gui_get_focus_owner()==field,"Search takes keyboard focus")
	field.text_changed.emit("zzzzzzzz")
	field.text_submitted.emit("zzzzzzzz")
	check(app.screen=="start" and is_instance_valid(app.popup),"No match leaves search open")
	field.text_changed.emit("ЗЕРКАЛА")
	check(app.popup.find_child("Jump_detail",true,false)!=null,"Find a graphics subpage")
	field.text_submitted.emit("ЗЕРКАЛА")
	await process_frame
	check(app.screen=="settings" and app.graphics_page=="detail","Open detail options directly")
	check(app.body.find_child("Setting_gfx_mirror-tier",true,false)!=null,"Mirror control is visible")
	app.body.get_node("SettingsBack").pressed.emit()
	check(app.screen=="start","Return to directory")
	app._open_free_race()
	var laps=app.body.get_node("QuickRace0")
	laps.select(2)
	laps.item_selected.emit(2)
	check(app.laps==5 and app.settings.laps==5,"Immediate distance and settings")
	var count=app.body.get_node("QuickRace1")
	count.select(0)
	count.item_selected.emit(0)
	check(app.opponents==0 and app.body.get_node("QuickRace2").disabled,"No opponents hides difficulty changes")
	app._toggle_race_options()
	app._toggle_race_options()
	check(app.laps==5 and app.body.get_node("QuickRace1").selected==0,"Expanded view remembers quick choices")
	app._open_menu_section("settings")
	app.body.get_node("SettingsBack").pressed.emit()
	check(app.screen=="races" and app.laps==5 and app.opponents==0,"Settings back to configured race")
	app._open_current_garage(true)
	app._toggle_design()
	app._open_menu_section("settings")
	app._back_from_menu()
	check(app.screen=="garage" and app.garage_design and app.garage_from_races,"Resume paint from settings")
	app._back_from_menu()
	app._back_from_menu()
	check(app.screen=="races","Paint detour still returns to race")
	app.career_tab="contracts"
	app.show_screen("career")
	var choices=app.body.find_children("PrepareDaily_*","Button",true,false)
	check(choices.size()==3,"Daily offers have their own race links")
	var career=preload("res://scripts/presentation/career_screen.gd")
	check(career._contract_track(app,"drag-record")=="drag-strip" and career._contract_track(app,"new-track") in ["sierra-alta","port-aurora"],"Eligible contract tracks")
	var saved_track=app.settings.get("track_id","")
	choices[0].pressed.emit()
	check(app.screen=="races" and app.opponents>=1 and app.settings.get("track_id","")==saved_track,"Prepare daily without starting or changing favourites")
	app.show_screen("home")
	app.open_valley()
	var plan=app.body.get_node("ValleyPlan")
	plan._index()
	var all=app.popup.find_children("Destination_*","Button",true,false)
	check(all.size()==plan.nav.sites.size(),"All starting points")
	for site in all:
		var id=str(site.name).trim_prefix("Destination_")
		if id!=plan.nav.chosen:
			site.pressed.emit()
			check(plan.nav.chosen==id and not is_instance_valid(app.popup),"Select a place without launching")
			break
	plan._tab(true)
	plan._index()
	check(app.popup.find_children("Destination_*","Button",true,false).size()==plan.Jobs.SITE.size(),"All job starts")
	app._close_dialog()
	plan.events()
	var board=app.canvas.get_node("ValleyEvents")
	board.panel.get_node("Page1").pressed.emit()
	check(board.page==1 and board.key==board.list[6],"Jump to second event page")
	board.panel.get_node("Prev").pressed.emit()
	check(board.page==0 and board.key==board.list[0],"Return via arrows")
	board.panel.get_node("List3").pressed.emit()
	check(board.list.size()==20 and board.key=="hoist","Local activities tab")
	board.panel.get_node("Event_shunt").pressed.emit()
	check(board.key=="shunt" and not board.alt,"Open the gallery from the board")
	board.panel.get_node("List0").pressed.emit()
	check(board.list.size()==41 and board.page==0,"Return to all activities")
	app.Routes.search(app)
	check(not is_instance_valid(app.popup),"Event screen owns navigation")
	app._back_from_menu()
	await process_frame
	check(app.screen=="valley" and not app.canvas.has_node("ValleyEvents"),"Close events to the map")
	app.show_screen("home")
	app._quick_workshop()
	var was=app.workshop.setup.duplicate(true)
	app.workshop._find_parameter("давление")
	var pressure=app.popup.find_child("Find_pressureF",true,false)
	if pressure:pressure.pressed.emit()
	check(pressure!=null and not is_instance_valid(app.popup),"Open front tyre regulator")
	await process_frame
	var control=app.workshop.pane.find_child("Adjust_pressureF",true,false)
	check(control!=null and root.gui_get_focus_owner()==control,"Focus the requested parameter")
	check(app.workshop.setup==was,"Locating a regulator must not tune the car")
	app.workshop._select_tab("service")
	app._open_menu_section("settings")
	app._back_from_menu()
	check(app.screen=="workshop" and app.workshop.tab=="service","Return to exact workshop tab")
	app.show_screen("home")
	var settings=preload("res://scripts/presentation/settings_screen.gd")
	var paused:=VBoxContainer.new()
	settings.build_controls(app,paused)
	app.dialog("Настройки заезда",paused,Vector2(1420,875))
	for id in ["controls","graphics","detail","light","audio","hud"]:
		paused.find_child("DriveTab_"+id,true,false).pressed.emit()
		check(paused.find_children("Setting_*","Control",true,false).size()>=2,"Drive options "+id)
	app._close_dialog()
	app._save_transfer()
	check(is_instance_valid(app.popup),"Backup tools")
	app._close_dialog()
	app._accounts()
	check(app.popup.find_child("OpenLogin",true,false)!=null,"Login available on first visit")
	app._close_dialog()
	app.body.get_node("FuelStop").pressed.emit()
	check(is_instance_valid(app.popup),"Energy station")
	app._close_dialog()
	# A headless frame can finish before the mixer consumes a pending stop.
	# Hold only weak references and verify the Ogg streams actually unload.
	var tracks: Array[WeakRef] = []
	for player in app._menu_audio.music:
		tracks.append(weakref(player.stream))
	app.queue_free()
	await process_frame
	var deadline := Time.get_ticks_msec()+500
	while tracks.any(func(track):return track.get_ref()!=null) and Time.get_ticks_msec()<deadline:
		await process_frame
	check(tracks.all(func(track):return track.get_ref()==null),"Menu music released after shutdown")
	print("MENU NAVIGATION %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
