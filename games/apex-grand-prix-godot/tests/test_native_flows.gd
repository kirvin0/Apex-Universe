extends SceneTree
var checks := 0
var failures := 0

func check(condition: bool,message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/native-ui-profile.json"
	app.settings_path = "user://tests/native-ui-settings.json"
	app.practice_history_path = "user://tests/native-ui-practice.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.selected_car = "aurora"
	app.viewed_index = 0
	app.show_screen("home")
	await process_frame
	check(app.screen=="home" and app.world.visible and app.world.current_id=="aurora" and app.world.current_model!=null,"Paddock shows the selected starter car in the live showroom")
	app.show_screen("garage")
	await process_frame
	check(app.world.current_model != null and app.world.visible,"Native garage must instantiate and show the actual car")
	var surface := app.body.get_node_or_null("ShowroomInput") as Control
	check(is_instance_valid(surface),"Garage must expose an interactive model area")
	if surface:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		var move := InputEventMouseMotion.new()
		move.relative = Vector2(60,12)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		var starting_yaw: float = app.world.orbit
		surface.gui_input.emit(press)
		app._input(move)
		check(not is_equal_approx(app.world.orbit,starting_yaw),"Dragging with the left button rotates the garage model")
		press.pressed = false
		app._input(press)
		starting_yaw = app.world.orbit
		app._input(move)
		check(is_equal_approx(app.world.orbit,starting_yaw),"Releasing the button stops rotating the garage model")
	var ui = load("res://scripts/presentation/ui.gd")
	check(ui.font(750).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100).x > ui.font(500).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100).x,"The reference title must use its real bold font variation")
	for destination in ["garage","races","career","settings","workshop","home"]:
		app.show_screen(destination)
		await process_frame
		check(app.screen==destination and app.body.get_child_count()>0,"Native route must build: "+destination)
	for tab in ["leagues","events","contracts","venues","profile"]:
		app.career_tab = tab
		app.show_screen("career")
		await process_frame
		check(app.body.get_child_count()>4,"Career section must build: "+tab)
	var before: Dictionary = app.profile.data.duplicate(true)
	app._view_car(1)
	app._choose_viewed()
	check(app.profile.data.credits==before.credits and app.selected_car=="aurora","Unavailable car cannot charge or select")
	app.profile.data.ownedCars.append("veloce")
	app._view_car(0)
	app.catalog_rows.get_node("Car1").pressed.emit()
	check(app.selected_car=="veloce" and app.world.current_id=="veloce","One click selects an owned car from the catalog")
	app._view_car(3)
	app.show_screen("home")
	check(app.selected_car=="veloce" and app.world.current_id=="veloce" and app.world.current_model!=null,"Paddock follows the owned selection after previewing a locked car")
	app._flush_settings()
	var stored_settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(stored_settings.car=="veloce","The owned selection persists in the active pilot's settings")
	app._view_car(0)
	app.opponents = 1
	app.active_event = {}
	app._start_race()
	await process_frame
	var view = app.race_view
	check(view != null and view.car_nodes.size()==2,"Native race must contain the player and real opponent models")
	view._pause()
	check(view.sim.state=="paused","Pause must stop solo physics")
	view._resume()
	check(view.sim.state!="paused","Resume must restore the previous race state")
	view.sim.begin_racing()
	view.sim.player.finished = true
	view.sim.player.position = 1
	view._finished(view.sim.results())
	var paid: float = app.profile.data.credits
	check(paid>before.credits,"Race finish must award and persist progression")
	view._finished(view.sim.results())
	check(app.profile.data.credits==paid,"Duplicate finish callbacks must never award twice")
	view.leave("garage")
	await process_frame
	app.start_engineering("practice")
	await process_frame
	view = app.race_view
	view.sim.begin_racing()
	view.sim.finish_session()
	check(app.profile.data.credits==paid,"Engineering practice must not pay ordinary race rewards")
	load("res://scripts/presentation/results_screen.gd")._action(view,"restart")
	await process_frame
	await process_frame
	view = app.race_view
	check(view.session_kind=="practice","Repeating engineering practice must preserve the unpaid session kind")
	check(app.profile.data.credits==paid,"Repeating practice cannot silently become a paid race")
	view.leave("home")
	await process_frame
	check(app.screen=="home" and app.world.visible and app.world.current_id=="aurora" and app.race_view==null,"Leaving a session restores the paddock showroom and frees the race view")
	app.queue_free()
	await process_frame
	print("NATIVE_UI_FLOWS: ",checks," checks, ",failures," failures")
	quit(failures)
