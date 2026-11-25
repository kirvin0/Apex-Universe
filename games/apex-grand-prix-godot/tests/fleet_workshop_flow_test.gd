extends SceneTree
var failures := 0
func check(ok: bool, what: String):
	if not ok:
		push_error(what)
		failures += 1
func _initialize():
	call_deferred("run")
func run():
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.profile.path="user://tests/fleet-workshop-profile.json"
	app.settings_path="user://tests/fleet-workshop-settings.json"
	app.practice_history_path="user://tests/fleet-workshop-practice.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.opponents=1
	for car_id in OS.get_cmdline_user_args():
		app.profile.data.ownedCars.append(car_id)
		app.show_screen("garage")
		var index: int=app.catalog.cars.map(func(spec):return spec.id).find(car_id)
		await process_frame
		app._view_car(index)
		app._choose_viewed()
		app.show_screen("home")
		check(app.world.current_id==car_id, "Selected car in paddock: "+car_id)
		app.show_screen("workshop")
		for section in ["engine","gearing","suspension","chassis","brakes","vehicle"]:
			app.workshop.section_buttons[section].pressed.emit()
			await process_frame
			check(app.world.current_model!=null and app.world.assembly_section==section, "Workshop assembly: "+car_id+"/"+section)
		check(app.world.current_model.find_child("cluster_screen",true,false)!=null or app.world.current_model.find_child("pedal_throttle",true,false)!=null,"Updated cabin on rollers: "+car_id)
		for session in ["practice","race"]:
			if session=="practice":app.start_engineering(session)
			else:app._start_race()
			while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card): await process_frame
			await process_frame
			check(app.race_view!=null and app.selected_car==car_id,"Session starts: "+car_id+"/"+session)
			for frame in 8: await process_frame
			app.race_view.leave("garage")
			await process_frame
	print("FLEET_WORKSHOP_FLOW ",OS.get_cmdline_user_args()," failures ",failures)
	app.queue_free()
	await process_frame
	quit(failures)
