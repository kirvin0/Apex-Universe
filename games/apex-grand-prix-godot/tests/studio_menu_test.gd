extends SceneTree

const Race = preload("res://scripts/presentation/race_view.gd")
const Journey = preload("res://scripts/roam/journey_hud.gd")
const Navigation = preload("res://scripts/roam/navigator.gd")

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
	app.profile.data.ownedCars = ["aurora"]
	app._select_owned_car("aurora")
	app.show_screen("home")
	check(not app.body.has_node("NextCar"),"No empty carousel with a single car")
	for id in ["HomeMenu","HomeFriends","HomeControls","HomeGarage","HomeWorkshop","HomeService","HomePrepareRace","HomeValley","HomeOnline","FuelStop"]:
		check(app.body.has_node(NodePath(id)), "Home action "+id)
	check(app.body.has_node("HomeFirstRace") or app.body.has_node("HomeResumeCareer"),"Career entry")
	app.profile.data.ownedCars.append("volt")
	app.show_screen("home")
	var arrow = app.body.get_node("NextCar")
	arrow.grab_focus()
	check(arrow.get_meta("studio_emphasis",0.)==1.,"Focus is immediate with reduced motion")
	check(app.canvas.theme.has_icon("checked","CheckButton") and app.canvas.theme.has_icon("arrow","OptionButton"),"Studio toggles and dropdowns use explicit artwork")
	var original_rect:Rect2=arrow.get_rect()
	arrow.release_focus()
	app.settings.reduced_motion=false
	arrow.grab_focus()
	await create_timer(.3).timeout
	check(arrow.get_meta("studio_emphasis",0.)==1. and arrow.get_rect()==original_rect,"Keyboard highlight never moves the target")
	app.settings.reduced_motion=true
	arrow.pressed.emit()
	await process_frame
	check(app.selected_car=="volt" and app.settings.car=="volt","Cycle skips locked vehicles")
	check(root.gui_get_focus_owner()==app.body.get_node("NextCar"),"Arrow keeps focus")
	check(app.body.get_node("FuelStop").text.begins_with("Зарядить"),"Electric charge action")
	app.body.get_node("PreviousCar").pressed.emit()
	check(app.selected_car=="aurora" and app.body.get_node("FuelStop").text.begins_with("Заправить"),"Petrol action returns")
	app.body.get_node("HomeService").pressed.emit()
	check(app.screen=="workshop" and app.workshop.tab=="service","Direct service entry")
	app._leave_workshop()
	check(app.screen=="home","Return from service")
	app.notify("Приглашение отправлено")
	await process_frame
	check(app.toast.get_parent()==app.canvas and app.toast.size.y<=52 and app.toast.get_rect().end.y<=1041,"Menu message is fitted after wrapping and stays on screen")
	app.clear_controls()
	app.screen="settings"
	var settings_ui:=Control.new()
	app.canvas.add_child(settings_ui)
	settings_ui.size=Vector2(1920,1080)
	preload("res://scripts/presentation/settings_screen.gd").build(app,settings_ui,"hud")
	await process_frame
	await process_frame
	var picker:=settings_ui.find_child("Setting_map_corner",true,false) as OptionButton
	check(picker and picker.item_count==4,"Automatic and three explicit map positions")
	for key in ["map_corner","map_zoom","map_rotate"]:
		var field:=settings_ui.find_child("Setting_"+key,true,false) as Control
		check(field and settings_ui.get_node("SettingsFields").get_global_rect().encloses(field.get_global_rect()),"Visible without scrolling "+key)
	picker.select(3)
	picker.item_selected.emit(3)
	check(app.settings.map_corner=="bottom_right","Corner selector updates preferences")
	settings_ui.find_child("Setting_map_rotate",true,false).button_pressed=false
	check(app._flush_settings(),"Map preferences saved")
	var saved:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(saved.map_corner=="bottom_right" and not saved.map_rotate and saved.map_zoom,"Map preferences survive serialization")
	settings_ui.free()
	app.screen="race"
	var pause_ui:=VBoxContainer.new()
	app.canvas.add_child(pause_ui)
	preload("res://scripts/presentation/settings_screen.gd").build_controls(app,pause_ui)
	pause_ui.find_child("DriveTab_hud",true,false).pressed.emit()
	await process_frame
	await process_frame
	var pause_corner:=pause_ui.find_child("Setting_map_corner",true,false) as OptionButton
	check(pause_corner.selected==3 and not pause_ui.find_child("Setting_map_rotate",true,false).button_pressed,"Pause reflects main settings")
	pause_corner.item_selected.emit(0)
	pause_ui.find_child("Setting_map_rotate",true,false).button_pressed=true
	check(app.settings.map_corner=="auto" and app.settings.map_rotate,"Pause updates the same preferences")
	pause_ui.free()
	_check_hud()
	app.queue_free()
	await process_frame
	# Pending stops are released on the audio thread, not the next UI frame.
	# In headless mode many frames can pass before even one mixer callback.
	var deadline := Time.get_ticks_msec()+120
	while Time.get_ticks_msec()<deadline: await process_frame
	print("STUDIO HUD ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func _bounds(node: Control) -> Rect2:
	return Rect2(node.position,node.size*node.scale)

func _check_hud() -> void:
	var race := Race.new()
	app.race_view=race
	race.app = app
	race.source_track = app.catalog.tracks[0]
	race.source_car = app.car()
	race.sim = Race.Simulation.create(race.source_car,race.source_track,{"opponents":7,"laps":3})
	race.sim.state = "racing"
	app.notify("Восстанавливаем связь…")
	check(app.toast.get_theme_stylebox("normal") is StyleBoxEmpty,"No studio toast while loading")
	race._build_hud()
	app._process(.01)
	check(app.toast==race.driving_notices.info and app.toast.text=="Восстанавливаем связь…","Pending notice reaches the live HUD")
	app.toast.hide()
	race.pause_panel=Control.new()
	app.canvas.add_child(race.pause_panel)
	app.notify("Приглашение отправлено")
	var transient=app.toast
	check(transient.get_theme_stylebox("normal") is StyleBoxEmpty and transient.position.x<120.,"Paused feedback never creates a lower-centre panel")
	app.social._enqueue("Максим приглашает · Blackstone Valley","invites")
	app.social._show_notice(.01)
	check(not is_instance_valid(app.social.banner) and app.social.notifications.size()==1,"Hold an invitation while paused")
	race.pause_panel.free()
	race.pause_panel=null
	app._process(.01)
	app.social._show_notice(.01)
	var feed=race.driving_notices
	check(not transient.is_visible_in_tree() and app.toast==feed.info and feed.info.text=="Приглашение отправлено","Resume restores exactly one line at the left")
	app.notify("   ")
	check(feed.info.text=="Приглашение отправлено" and feed.info.visible,"Blank messages cannot replace useful feedback")
	check(not is_instance_valid(app.social.banner) and feed.social.visible and feed.social.text.contains("Максим") and feed.social.life>6.,"Friend invitations get a dedicated line")
	feed.instrument("Баланс тормозов\nПередняя ось   58 %")
	check(not _bounds(feed.hint).intersects(_bounds(feed.social)) and feed.hint.get_theme_stylebox("normal") is StyleBoxEmpty,"Transparent cockpit guidance stays clear of friends")
	feed.instrument("")
	feed.info.hide()
	check(race.instruments.find_children("*","ColorRect",true,false).is_empty(),"Tachometer has no filled backing")
	check(race.instruments.strokes.size()==2*race.instruments.TICKS,"All RPM segments are available")
	var nav := Navigation.new()
	nav.driver = nav.start_point()
	nav.navigate(nav.start_point("grove"),nav.driver)
	var journey := Journey.new()
	app.canvas.add_child(journey)
	journey.setup(nav)
	for panel in [race.standings_panel,race.timing_panel,journey.mission,journey.local,journey.series,journey.feedback]:
		check(not panel is Panel and panel.find_children("*","ColorRect",false,false).all(func(item):return item==journey.travel_bar or item.size.x<=3.),"Floating HUD only "+str(panel.name))
	for label in [journey.zone,journey.task_title,journey.task_note,race.lap_label,race.time_label,race.position_label]:
		check(label.get_theme_constant("outline_size")>0 and label.get_theme_color("font_color").v<1.,"Outlined, muted HUD ink "+str(label.name))
	check(journey.radar.relief.texture==nav.paper,"Navigator reuses the existing relief")
	var segments:=0
	for lane in nav.atlas.roads:
		if lane.visible:segments+=int(lane.points.size()/2)-1
	var paths:=0
	var decks:=false
	var tunnels:=false
	for part in journey.radar.road_sections:
		if part.kind==0:paths+=part.pts.size()-1
		if part.kind==1:decks=true
		if part.kind==2:tunnels=true
	check(paths==segments and decks and tunnels,"Trace only surveyed public roads, bridges and tunnels")
	journey.radar.refresh(.1,19.)
	check(journey.radar.to_ui(nav.driver).is_equal_approx(journey.radar.size*.5),"Navigator centres the car")
	var signs=preload("res://scripts/roam/tour_signs.gd").new()
	app.canvas.add_child(signs)
	signs.setup(race)
	check(not signs.shell is Panel and signs.shell.find_children("*","ColorRect",false,false).is_empty(),"No opaque event card")
	signs._heading("Большое кольцо","0 / 162","00:00")
	var clock_x:float=signs.clock.position.x
	for n in [1,81,161,162]:
		signs._heading("Большое кольцо","%d / 162"%n,"04:38")
		check(signs.progress.text.begins_with(str(n)) and signs.clock.position.x==clock_x,"Timing stable through progress changes")
		check(signs.progress.position.x+signs.progress.get_theme_font("font").get_string_size(signs.progress.text,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x<clock_x,"Progress and clock separated")
	signs._heading("Большое кольцо","8.3 км","")
	check(not signs.clock.visible and signs.progress.text=="8.3 км","A route to an event has distance instead of time")
	signs.queue_free()
	var visor := Rect2(1640,20,250,146)
	var safe := Rect2(20,18,1880,1044)
	var notices:=race.driving_notices
	# Seed only this HUD fixture. Neither pause nor a new message can mask an active alert.
	var vehicle:={"service":{"electric":false,"loss":{"part":.71},"initial":{"part":.69},"items":{"part":["Сцепление"]}},
		"thermal":{"coolant":121.,"oil":90.},"refused_shift":0.,"off_track":false,"powertrain":{"electric":false}}
	notices.observe(vehicle,true,false,1.,true)
	check(notices.info.text.contains("Сцепление") and notices.warning.text.contains("Перегрев"),"Service and heat have independent lines")
	notices.info.hide()
	notices.observe(vehicle,true,false,2.,true)
	check(not notices.info.visible,"A part is reported only once")
	notices.arrange({"reduced_motion":false},1030.,false)
	notices._process(.5)
	vehicle.thermal.coolant=90.
	notices.observe(vehicle,true,false,2.1,true)
	notices._process(.02)
	check(notices.is_processing(),"A resolved warning keeps fading with no second message")
	if notices.is_processing():notices._process(.4)
	check(not notices.warning.visible,"A resolved warning clears without any further driver input")
	vehicle.thermal.coolant=121.
	notices.observe(vehicle,true,false,2.8,true)
	notices.observe(vehicle,false,false,3.,true)
	check(not notices.warning.visible,"Optional warnings respect the setting")
	notices.observe(vehicle,false,true,4.,true)
	check(notices.warning.text.contains("Топливо") and notices.warning.visible,"Empty tank is always explained")
	notices.post("Новая передача   ·   Износ шестерён  +1,4 %")
	for factor in [.8,1.,1.3]:
		app.settings.hud_scale = factor
		for touch in [false,true]:
			app.settings.touch = touch
			for mode in ["chase","cockpit","chase"]:
				app.settings.hud = "full"
				app.settings.map = true
				race.camera_mode = mode
				journey.arrange(mode,app.settings)
				var cabin: bool = mode=="cockpit"
				check(race.minimap.visible and journey.pulse.visible,"Both maps enabled "+mode)
				check(race.instruments.visible!=cabin and race.standings_panel.visible,"No duplicated instruments "+mode)
				for panel in [race.minimap,journey.pulse]:
					var box := _bounds(panel)
					check(safe.encloses(box),"Safe map bounds "+mode)
					if cabin and panel==race.minimap:
						check(visor.encloses(box),"Circuit map stays on the visor "+str(box))
					elif cabin:
						check(box.size.x<=228.1 and box.size.y<=132.1,"Compact cockpit navigator")
						check(absf(box.end.y-1050.)<=.5 and box.position.x<400.,"Valley cockpit navigator stays at lower left")
						if journey.touch:
							check(not box.intersects(Rect2(50,700,300,280)),"Clear the wheel and steering arrows")
						else:
							check(box.position.x==40.,"Use the left HUD margin")
					else:
						check(not box.intersects(_bounds(race.instruments)),"Dials clear")
				check(not race.timing_panel.visible or not _bounds(race.minimap).intersects(_bounds(race.timing_panel)),"Lap clock clear")
				for line in [notices.warning,notices.info,notices.social]:
					check(safe.encloses(_bounds(line)) and not _bounds(line).intersects(_bounds(race.minimap)),"Alerts clear the map at "+mode+" x"+str(factor))
				check(not _bounds(notices.warning).intersects(_bounds(notices.social)),"Invites do not replace safety warnings")
				check(not _bounds(notices.warning).intersects(_bounds(notices.info)),"Stack clear at "+mode)
				for position in ["top_right","bottom_right","bottom_left"]:
					app.set_setting("map_corner",position)
					journey.arrange(mode,app.settings)
					for panel in [race.minimap,journey.pulse]:
						var rect:=_bounds(panel)
						check(safe.encloses(rect),"Map inside safe area "+position)
						check((rect.get_center().x<960.)==(position=="bottom_left") and (rect.get_center().y<540.)==(position=="top_right"),"Chosen corner "+position)
						check(not race.instruments.visible or not rect.intersects(_bounds(race.instruments)),"Clear the speedometer "+position)
						if touch:
							check(not rect.intersects(Rect2(50,700,300,280)) and not rect.intersects(Rect2(1535,670,325,305)),"Clear touch controls "+position)
						if panel==race.minimap:
							check(not race.timing_panel.visible or not rect.intersects(_bounds(race.timing_panel)),"Clock clear "+position)
							check(not rect.intersects(_bounds(notices.warning)),"Alert clear "+position)
				app.settings.map_corner="auto"
				for disabled in ["map","minimal"]:
					app.settings.map = disabled!="map"
					app.settings.hud = "minimal" if disabled=="minimal" else "full"
					race._update_camera_hud()
					journey.arrange(mode,app.settings)
					check(not race.minimap.visible and not journey.pulse.visible,"Both maps respect "+disabled)
	notices._process(7.)
	check(not notices.social.visible and notices.warning.visible,"Social message expires without clearing the fuel warning")
	race.overlay.queue_free()
	race.free()
	journey.queue_free()
