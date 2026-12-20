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
	race.app = app
	race.source_track = app.catalog.tracks[0]
	race.source_car = app.car()
	race.sim = Race.Simulation.create(race.source_car,race.source_track,{"opponents":7,"laps":3})
	race.sim.state = "racing"
	race._build_hud()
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
					if cabin:
						check(visor.encloses(box),"Visor safe area "+str(box))
					else:
						check(not box.intersects(_bounds(race.instruments)),"Dials clear")
				check(not race.timing_panel.visible or not _bounds(race.minimap).intersects(_bounds(race.timing_panel)),"Lap clock clear")
				for disabled in ["map","minimal"]:
					app.settings.map = disabled!="map"
					app.settings.hud = "minimal" if disabled=="minimal" else "full"
					race._update_camera_hud()
					journey.arrange(mode,app.settings)
					check(not race.minimap.visible and not journey.pulse.visible,"Both maps respect "+disabled)
	race.overlay.queue_free()
	race.free()
	journey.queue_free()
