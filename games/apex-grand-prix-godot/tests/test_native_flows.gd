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

func check_showroom_orbit(app: Node, page: String) -> void:
	app.show_screen(page)
	var world = app.world
	var surface: Control = app.body.get_node("ShowroomInput")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	surface.gui_input.emit(press)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_RIGHT
	var covers_full_orbit := true
	var clears_studio := true
	for zoom_level in [2.4, world.distance, 13.0]:
		world.zoom(zoom_level - world.distance)
		for tilt in [0.5, 2.2, 6.5]:
			for step in 72:
				var yaw := -TAU * float(step) / 72.0
				move.relative = Vector2((world.orbit - yaw) / 0.006, (tilt - world.height) / 0.012)
				app._input(move)
				covers_full_orbit = covers_full_orbit and absf(world.orbit - yaw) < 0.0001
				var eye: Vector3 = world.to_local(world.camera.get_camera_transform().origin)
				# Stay clear of the glazing frame, wall displays, floor and hanging fixtures.
				clears_studio = clears_studio and eye.z < 6.625 and eye.x > -9.115 and eye.y > 0.07 and eye.y < 4.305
	press.pressed = false
	app._input(press)
	check(covers_full_orbit, page + " drag still covers a full turn at every zoom and tilt")
	check(clears_studio, page + " effective camera stays inside the showroom across the full orbit")
	world.orbit = -2.105
	world.height = 2.2
	world.zoom(8.0 - world.distance)
	var target: Vector3 = world.to_global(world.camera_target)
	var top: Vector3 = target + world.camera.global_basis.y
	var close_size: float = world.camera.unproject_position(target).distance_to(world.camera.unproject_position(top))
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	for click in 15:
		surface.gui_input.emit(wheel)
	var far_size: float = world.camera.unproject_position(target).distance_to(world.camera.unproject_position(top))
	check(is_equal_approx(world.distance,13.0) and far_size < close_size * 0.8,page + " scroll still zooms out near the window")

func check_workshop(app: Node) -> void:
	app.show_screen("workshop")
	var workshop = app.workshop
	workshop.set_process(false)
	var expected := {
		"engine":["pull","powerHp","torqueNm"],
		"gearing":["gearing","gear","gearbox"],
		"suspension":["suspension","damperF","contactF"],
		"chassis":["chassis","downforceFrontN","speedKmh"],
		"brakes":["brakes","brakes","brakeForceFrontN"],
		"vehicle":["vehicle","powerHp","speedKmh"]
	}
	for section in expected:
		workshop.section_buttons[section].pressed.emit()
		var definition: Array = expected[section]
		check(workshop.bench.mode == definition[0] and app.world.assembly_section == section,"Workshop opens the matching assembly and mode: " + section)
		var detail_count := 4 if section in ["engine","brakes"] else 0 if section == "vehicle" else 2
		check(workshop.camera_menu.item_count == 8 + detail_count,"S1 camera presets match the selected assembly")
		if section == "engine":
			workshop.tab_buttons.bench.pressed.emit()
			workshop.camera_menu.select(8)
			workshop.camera_menu.item_selected.emit(8)
			var motor = app.world.current_model
			var old_distance: float = app.world.distance
			workshop.expand_model.pressed.emit()
			check(workshop.inspection.visible and not app.top.visible and app.world.distance < old_distance,"Enlarged bench with active internal view")
			workshop.inspection_play.pressed.emit()
			workshop._process(.25)
			check(workshop.running and workshop.inspection_play.text == "Пауза" and workshop.motion.phase > 0,"Controls and motor remain live in inspection")
			var escape := InputEventKey.new()
			escape.keycode = KEY_ESCAPE
			escape.pressed = true
			app._input(escape)
			check(not workshop.inspection.visible and app.top.visible and workshop.running and motor == app.world.current_model and is_equal_approx(app.world.distance,old_distance),"Esc restores bench layout without reloading the motor or resetting the test")
			workshop.play_button.pressed.emit()
			workshop._reset_bench()
		for index in range(8,8+detail_count):
			workshop.camera_menu.select(index)
			workshop.camera_menu.item_selected.emit(index)
			workshop._process(0.0)
			check(app.world.detail_orbit and app.world.camera_target.is_finite(),"Service point resolves in the imported assembly")
			if section == "engine":
				var core := index < 11
				var radiator = app.world.current_model.find_child("Water radiator core",true,false)
				check(workshop.motion.core_only == core and radiator.is_visible_in_tree() != core,"Engine cut clears accessories and restores them on turbo view")
			app.world.zoom(-8.0)
			app.world.orbit_camera(Vector2(75,-420))
			check(app.world.camera.fov > 0.0 and app.world.camera.transform.is_finite(),"Service orbit is valid at minimum zoom")
		if detail_count > 0:
			workshop.camera_menu.select(1)
			workshop.camera_menu.item_selected.emit(1)
			workshop._process(0.0)
			check(not app.world.detail_orbit and not workshop.motion.core_only,"Return from inspection to general camera")
		workshop.play_button.pressed.emit()
		workshop._process(6.0)
		workshop.play_button.pressed.emit()
		if section == "gearing":
			var visible_gears := 0
			var hidden_covers := 0
			for entry in workshop.motion.entries:
				if entry.data.get("motion") == "gearshaft" and entry.node is MeshInstance3D and entry.node.is_visible_in_tree():
					visible_gears += 1
				if entry.data.has("cutawayOpacity") and not entry.node.visible:
					hidden_covers += 1
			check(visible_gears > 0 and hidden_covers > 0,"The transmission cutaway exposes the rotating gears on the Compatibility renderer")
		var elapsed: float = workshop.bench.elapsed
		workshop._process(0.25)
		check(workshop.bench.elapsed == elapsed and not workshop.running,"Pausing the selected test holds its measurements: " + section)
		for index in 2:
			var chart: Control = workshop.charts[index]
			var key: String = definition[index+1]
			check(chart._series[0].key == key and chart._readings[-1].has(key),"The visible chart uses live measurements in " + section + ": " + key)
	check(workshop.camera_menu.is_item_disabled(5) and not workshop.camera_menu.is_item_disabled(7),"Vehicle view offers the cockpit and hides axle views")
	workshop._select_section("suspension")
	check(not workshop.camera_menu.is_item_disabled(5) and workshop.camera_menu.is_item_disabled(7),"The suspension offers front and rear views")
	workshop.camera_menu.item_selected.emit(5)
	var front: float = app.world.camera_target.z
	workshop.camera_menu.item_selected.emit(6)
	check(front > 0.0 and app.world.camera_target.z < 0.0,"Axle views focus on opposing ends of the car")
	workshop._queue_value("springF",72.0)
	app.show_screen("garage")
	check(is_equal_approx(app.career.active_setup(app.selected_car).values.springF,72.0),"Leaving the workshop saves a pending adjustment")

func run() -> void:
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	# Isolate the active pilot before _ready reads settings such as reduced motion.
	app.accounts = preload("res://scripts/domain/native_accounts.gd").new("user://tests/native-ui-" + Crypto.new().generate_random_bytes(8).hex_encode())
	root.add_child(app)
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.selected_car = "aurora"
	app.viewed_index = 0
	app.show_screen("home")
	await process_frame
	check(app.screen=="home" and app.world.visible and app.world.current_id=="aurora" and app.world.current_model!=null,"Paddock shows the selected starter car in the live showroom")
	var first_race := app.body.find_child("HomeFirstRace",true,false) as Button
	check(is_instance_valid(first_race) and first_race.is_visible_in_tree() and not first_race.disabled,"A new guest finds a ready-to-play career sprint on the paddock")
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
	check_showroom_orbit(app, "home")
	check_showroom_orbit(app, "garage")
	app._set_garage_angle("body")
	check(is_equal_approx(app.world.camera.fov, 38.0) and is_equal_approx(app.world.camera.h_offset, 0.77),"Resetting to the garage overview restores its original lens and framing")
	app._set_garage_angle("cockpit")
	var eye: Dictionary = app.world.car_manifest.aurora.eye
	check(app.world.camera.position.is_equal_approx(Vector3(eye.x,eye.y,eye.z)) and is_zero_approx(app.world.camera.h_offset),"Cockpit camera uses the car's interior viewpoint")
	var ui = load("res://scripts/presentation/ui.gd")
	check(ui.font(750).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100).x > ui.font(500).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100).x,"The reference title must use its real bold font variation")
	for destination in ["garage","races","career","settings","workshop","home"]:
		app.show_screen(destination)
		await process_frame
		check(app.screen==destination and app.body.get_child_count()>0,"Native route must build: "+destination)
	check_workshop(app)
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
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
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
	app.show_screen("home")
	check(app.body.find_child("HomeFirstRace",true,false)==null,"A finished career does not keep its first-race prompt")
	app.start_engineering("practice")
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	view = app.race_view
	view.sim.begin_racing()
	view.sim.finish_session()
	check(app.profile.data.credits==paid,"Engineering practice must not pay ordinary race rewards")
	load("res://scripts/presentation/results_screen.gd")._action(view,"restart")
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
	await process_frame
	await process_frame
	view = app.race_view
	check(view.session_kind=="practice","Repeating engineering practice must preserve the unpaid session kind")
	check(app.profile.data.credits==paid,"Repeating practice cannot silently become a paid race")
	view.leave("home")
	await process_frame
	check(app.screen=="home" and app.world.visible and app.world.current_id=="aurora" and app.race_view==null,"Leaving a session restores the paddock showroom and frees the race view")
	var transfer = preload("res://scripts/presentation/save_transfer.gd")
	var transfer_options := {"practice_path":app.practice_history_path}
	var portable: Dictionary = transfer.export_envelope(app,transfer_options)
	portable.settings.quality = "low"
	portable.settings.fps = 30
	check(transfer.import_payload(app,portable,transfer_options).ok,"The native app can import a valid preferences backup")
	check(app.settings.quality=="low" and app.world.showroom_quality=="low" and root.msaa_3d==Viewport.MSAA_DISABLED and Engine.max_fps==30,"Restored graphics and frame cap apply immediately without relaunching")
	app.profile.data.programs.targetCarId = ""
	var savings_balance: float = app.profile.data.credits
	app.career_tab = "profile"
	app.show_screen("career")
	var goal := app.body.find_child("CareerSavingsGoal",true,false) as OptionButton
	var choose := app.body.find_child("CareerSetSuggestedGoal",true,false) as Button
	check(goal != null and goal.selected==0 and choose != null and choose.text.contains(app.car("nord").name),"A cleared goal remains distinct from the cheapest unowned recommendation")
	check(not app.body.find_children("*","ProgressBar",true,false).is_empty(),"The career profile and credit progress still build without a stored goal")
	if choose:
		choose.pressed.emit()
		goal = app.body.find_child("CareerSavingsGoal",true,false) as OptionButton
		check(goal != null and goal.get_item_metadata(goal.selected)=="nord" and app.profile.data.programs.targetCarId=="nord","A recommendation becomes a real goal only when chosen")
	if goal:
		goal.select(0)
		goal.item_selected.emit(0)
		check(app.profile.data.programs.targetCarId=="" and app.profile.data.credits==savings_balance,"Clearing a goal does not spend any credits")
	app.queue_free()
	await process_frame
	print("NATIVE_UI_FLOWS: ",checks," checks, ",failures," failures")
	quit(failures)
