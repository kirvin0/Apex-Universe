extends SceneTree

var app
var checks := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_test")
	create_timer(110.0).timeout.connect(func():quit(2))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func control(id: String):
	var target = app.popup if is_instance_valid(app.popup) else app.body
	return target.find_child(id,true,false)

func press(id: String) -> void:
	var item = control(id)
	check(item is Button and item.is_visible_in_tree() and not item.disabled,"Accessible action "+id)
	if item is Button and not item.disabled: item.pressed.emit()

func _test() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").trim_suffix("/")
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").begins_with(isolated+"/"):
		push_error("Use an isolated test profile")
		quit(2)
		return
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size = Vector2i(1280,720)
	app.settings.reduced_motion = true
	app.settings.ui = 0
	app.settings.master = 0
	app.profile.path = "user://inside-check.json"
	app.settings_path = "user://inside-prefs.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.profile.data.ownedCars = ["aurora","tempest","volt"]
	app.selected_car = "tempest"
	app.profile.data.service = {"tempest":{"oil@0":.81,"gear1@0":.74,"turbo@0":.25}}
	app.show_screen("home")
	var full = app.settings.quality
	app.show_screen("settings")
	press("SettingsTab_hud")
	control("Setting_menu_brightness").value = .75
	var veil = app.canvas.get_node("MenuBrightness")
	check(veil.visible and is_equal_approx(veil.color.a,.25) and veil.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Dim without eating input")
	app._flush_settings()
	check(is_equal_approx(float(JSON.parse_string(FileAccess.get_file_as_string(app.settings_path)).menu_brightness),.75),"Brightness persists")
	app.set_setting("menu_brightness",1.3)
	check(not veil.visible and app.settings.quality==full,"Clamp brightness without changing scene quality")
	app.set_setting("menu_brightness",.95)
	app.show_screen("home")
	app._open_current_garage()
	var original: Dictionary = app.profile.data.duplicate(true)
	press("GarageCompare")
	var right = control("CompareChoice1")
	right.select(1)
	right.item_selected.emit(1)
	await process_frame
	check(control("CompareChoice0").selected != 1 and control("CompareChoice1").selected == 1,"Independent comparison selectors")
	app._close_dialog()
	check(app.profile.data==original and app.selected_car=="tempest","Comparison is read only")
	control("GarageSort").item_selected.emit(3)
	check(app.garage_sort==3 and app.selected_car=="tempest","Sorting keeps the active car")
	app._view_car(1)
	check(app.selected_car=="tempest" and control("GarageBuyCar").disabled,"Inspecting a locked car does not equip it")
	press("GarageEarn")
	check(app.screen=="career" and app.profile.data.programs.targetCarId==app.catalog.cars[1].id,"Save goal for this pilot")
	press("CareerVisitTarget")
	check(app.screen=="garage" and app.viewed_index==1 and app.profile.data.credits==original.credits,"Goal visits the locked car without buying")
	app.career_tab="season"
	app.show_screen("career")
	for page in ["events","contracts","venues","profile","leagues","season"]:
		press("CareerTab_"+page)
		await process_frame
		check(app.career_tab==page and control("CareerGoalCard") != null,"Persistent target on "+page)
		var clip = control("CareerPages")
		check(clip.get_child(0).size.x <= clip.size.x + 1,"Career content fits "+page)
	press("SeasonEvents")
	control("CalendarFilter").item_selected.emit(5)
	check(control("LeagueStage_club-sprint")==null,"Drag filter hides sprint")
	control("CalendarFilter").item_selected.emit(0)
	check(control("LeagueStage_club-sprint")!=null,"Restoring all stages")
	press("CalendarPrepare_club-sprint")
	check(app.screen=="briefing","Quick preparation still opens the briefing")
	app._leave_briefing()
	app.selected_car = "tempest"
	app.show_screen("home")
	press("HomeWorkshop")
	var w = app.workshop
	var base: Dictionary = w.setup.duplicate(true)
	press("ChooseGoal")
	press("Goal_drift")
	check(w.setup==base,"Previewing a goal leaves the car intact")
	press("ApplyGoal")
	check(w.setup!=base,"Applying changes the active setup")
	w._save_dialog()
	press("SaveSetup")
	w._undo()
	check(w.setup==base,"Undo restores the original setup")
	w._select_tab("saved")
	press("Diff0")
	app._close_dialog()
	check(w.setup==base,"Closing a saved setup comparison is safe")
	w._select_tab("service")
	press("FirstDue")
	check(w.section=="vehicle" and w.service_panel.options.size()==2,"Show only the two worn parts")
	press("ServiceOrder")
	check(w.service_panel.options.size()>2 and app.profile.data.credits==original.credits,"Restore full inventory for free")
	app.show_screen("home")
	app._accounts()
	var field = control("PilotName")
	field.text="Гость"
	field.text_changed.emit(field.text)
	check(control("CreatePilot").disabled,"Reserved guest name")
	field.text="Мила"
	field.text_changed.emit(field.text)
	check(not control("CreatePilot").disabled,"Valid local pilot")
	press("PilotFriends")
	press("ExistingProfile")
	app._close_dialog()
	check(control("PlayByCode")!=null,"Return to friends after sign-in dialog")
	app._close_dialog()
	check(control("CurrentDriver")!=null,"Return from friends to the original pilot panel")
	if is_instance_valid(app.popup):app._close_dialog()
	app.social.set_process(false)
	app.social.info={"registered":true,"self":{"name":"Мила","id":"11111111"},"friends":[{"name":"Илья","id":"22222222","online":true},{"name":"Лена","id":"33333333","online":false}],"incoming":[],"outgoing":[],"blocked":[],"invites":[]}
	app._friends("friends")
	var friends = app.popup.get_meta("friends_screen")
	friends.quick_filter.text="леНА"
	friends._filter()
	check(control("Row_friends_33333333")!=null and control("Row_friends_22222222")==null,"Case-insensitive filter")
	friends.only_online.button_pressed=true
	friends._filter()
	check(control("ResetFilter")!=null,"Online-only empty state")
	press("ResetFilter")
	check(control("Row_friends_33333333")!=null and control("Row_friends_22222222")!=null,"Restore roster")
	app._close_dialog()
	app.queue_free()
	await process_frame
	print("INTERIOR PAGES ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)
