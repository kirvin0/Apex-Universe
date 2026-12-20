extends SceneTree
## Run the actual entry scene with isolated saves and a local launcher mailbox.
const Accounts = preload("res://scripts/domain/native_accounts.gd")
const Pilots = preload("res://scripts/presentation/accounts_screen.gd")

var app
var directory := "user://tests/start-" + Crypto.new().generate_random_bytes(8).hex_encode()
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _load_game() -> void:
	app = load("res://main.tscn").instantiate()
	app.accounts = Accounts.new(directory)
	app.screen = "start"
	root.add_child(app)
	app.settings.master = 0.0
	app.settings.reduced_motion = true

func _esc() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_ESCAPE
	app._input(event)

func _run() -> void:
	_load_game()
	await process_frame
	var menu = app.body.get_node("StartMenu")
	check(menu.get_node("ActivePilot").text == "Гость" and app.world.current_model != null,"Native guest menu shows the selected car")
	menu.get_node("Continue").pressed.emit()
	check(app.screen == "home" and app.body.has_node("HomeMenu"),"Continue opens the original paddock")
	_esc()
	check(app.screen == "start","Escape from the paddock opens the start menu")
	app.body.get_node("StartMenu/Preferences").pressed.emit()
	check(app.screen == "settings","Global settings open")
	check(root.disable_3d == app.FrameBudget.uses_metal(),"Flat settings screen skips 3D only on Metal")
	_esc()
	check(app.screen == "start","Settings return to the menu that opened them")
	check(not root.disable_3d,"Returning to the showroom restores 3D")
	app.show_screen("garage")
	app.top.get_node("Menu_start").pressed.emit()
	check(app.screen == "start","MOTERRAIN button available from the garage")
	menu = app.body.get_node("StartMenu")
	menu.get_node("QuitGame").pressed.emit()
	check(app.popup.find_child("ConfirmQuit",true,false) != null,"Explicit exit confirmation")
	_esc()
	check(not is_instance_valid(app.popup) and app.screen == "start","Escape only closes the dialog")
	app.profile.data.credits = 1760
	menu.get_node("Players").pressed.emit()
	var name_field := app.popup.find_child("PilotName",true,false) as LineEdit
	name_field.text = "Артём"
	name_field.text_changed.emit(name_field.text)
	name_field.text_submitted.emit(name_field.text)
	var first: String = app.accounts.state.active
	check(not first.is_empty() and app.screen == "start" and app.profile.data.credits == 1760,"Claim guest progress without leaving the menu")
	app.profile.data.credits = 7100
	app.settings.fps = 30
	menu = app.body.get_node("StartMenu")
	menu.get_node("SavePlayer").pressed.emit()
	check(menu.get_node("SaveStatus").text.contains("Последнее сохранение"),"Manual save updates the timestamp")
	Pilots._create(app,"Ира",false)
	check(app.profile.data.credits == 900 and app.settings.fps == 60,"New pilot has separate settings and career")
	app.profile.data.credits = 1140
	app.body.get_node("StartMenu/Players").pressed.emit()
	app.popup.find_child("Pilot_"+first,true,false).pressed.emit()
	check(app.profile.data.credits == 7100 and app.settings.fps == 30,"One click switches to the saved pilot")
	Pilots._create(app,"артём",false)
	check(app.accounts.state.active == first and app.accounts.state.players.size() == 2,"Case-insensitive duplicate cannot replace an existing career")
	app.queue_free()
	await process_frame
	_load_game()
	await process_frame
	check(app.accounts.state.active == first and app.profile.data.credits == 7100 and app.settings.fps == 30,"Relaunch restores active pilot, career and settings")
	Pilots._select(app,"")
	check(app.profile.data.credits == 1760,"The original guest career is still available")
	app.save_readable = false
	app.body.get_node("StartMenu/QuitGame").pressed.emit()
	app.popup.find_child("ConfirmQuit",true,false).pressed.emit()
	check(app.popup.find_child("DiscardQuit",true,false) != null,"Failed save requires separate confirmation before discarding progress")
	_esc()
	app.save_readable = true
	_test_updates()
	app.queue_free()
	await create_timer(.25).timeout
	print("START_MENU: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _test_updates() -> void:
	var updates = app.updates
	var menu := app.body.get_node("StartMenu") as Control
	var button := menu.get_node("CheckUpdates") as Button
	var box := ProjectSettings.globalize_path(directory.path_join("apex-session-"+"b".repeat(32)))
	DirAccess.make_dir_recursive_absolute(box)
	var request := box.path_join("request.txt")
	var restart := box.path_join("restart")
	updates._on_release(0,200,PackedStringArray(),'{"tag_name":"v1.0.0"}'.to_utf8_buffer())
	check(updates.state == "current","Standalone builds never offer an older release")
	updates._on_release(0,200,PackedStringArray(),'{"tag_name":"v90.1.0"}'.to_utf8_buffer())
	check(updates.state == "release" and button.text == "Открыть релизы","Newer standalone release is visible")
	var prior_channel: bool = updates.apex_channel
	updates.apex_channel = true
	_report(box,"current")
	updates.attach(box)
	check(menu.version_line.text.contains("MOTERRAIN  ·  02020202"),"Windows identifies the MOTERRAIN update channel")
	for phase in ["checking","offline","limited","pending","current"]:
		_report(box,phase)
		var status: String = menu.get_node("VersionStatus").text
		check(not status.contains("GitHub") and not status.is_empty(),"Windows menu uses the server channel for "+phase)
		if phase == "offline":
			check(status.contains("MOTERRAIN") and not button.disabled,"Offline server allows retry")
	updates.apex_channel = prior_channel
	check(updates.state == "current" and updates.running == "02020202","Launcher reports actual installed revision")
	button.pressed.emit()
	check(FileAccess.get_file_as_string(request) == "check" and button.disabled,"Check does not install")
	updates._read_status()
	check(updates.state == "checking","Do not reuse the last report while the command is pending")
	DirAccess.remove_absolute(request)
	_report(box,"available")
	check(button.text == "Обновить" and menu.get_node("VersionStatus").text.contains("3.4.5"),"Show incoming version before installing")
	button.pressed.emit()
	check(FileAccess.get_file_as_string(request) == "install","Update explicitly requests installation")
	DirAccess.remove_absolute(request)
	_report(box,"checking")
	updates._deadline = -1
	updates._process(.5)
	check(updates.state == "failed" and updates.is_processing(),"A delayed response can still arrive after timeout")
	for step in ["scanning","downloading","building","verifying"]:
		_report(box,step)
		check(button.disabled and updates.state == step,"Do not accept a second request during " + step)
	_report(box,"downloading",63,1050000000)
	check(button.disabled and button.text.contains("63 %"),"Windows download percentage comes from received bytes")
	_report(box,"available",0,1050000000)
	check(menu.get_node("VersionStatus").text.contains("1050 МБ"),"The size is visible before accepting a large update")
	_report(box,"available",0,1050000000,1050000000)
	check(updates.description().contains("Полная загрузка"),"Warn explicitly if nothing can be reused")
	_report(box,"available",0,23400000,1050000000)
	check(updates.description().contains("23,4 МБ"),"Display only the download size")
	_report(box,"available",0,35200,1050000000)
	check(updates.description().contains("36 КБ"),"Small patches never round down to zero")
	_report(box,"available",0,0,1050000000)
	check(updates.description().contains("на диске"),"Fully reusable files need no download")
	_report(box,"available",0,0,0,3)
	check(updates.description().contains("файлов — 3"),"Mac displays the changed game paths")
	_report(box,"pending")
	check(not button.disabled and updates.description().contains("ещё не опубликована"),"An unpublished build is not reported as up to date")
	for step in ["offline","failed","blocked","busy","invalid","limited","readonly","activation_failed"]:
		_report(box,step)
		check(not button.disabled and button.text == "Повторить" and not updates.restart_after_exit(),"No restart on " + step)
		button.pressed.emit()
		check(FileAccess.get_file_as_string(request) == "check","Retry refreshes status")
		DirAccess.remove_absolute(request)
	_report(box,"ready")
	check(button.text == "Перезапустить","Restart only when ready")
	button.pressed.emit()
	check(app.popup.find_child("ConfirmRestart",true,false) != null,"Restart requires confirmation")
	_esc()
	check(not FileAccess.file_exists(restart),"Cancellation leaves the game running")
	check(updates.restart_after_exit() and FileAccess.get_file_as_string(restart) == "restart","Restart survives an immediate exit")

func _report(box: String, state: String, percent := 0, bytes := 0, full_bytes := 0, files := 0) -> void:
	var file := FileAccess.open(box.path_join("state.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"state":state,"version":"3.4.5","revision":"abababab","running":"02020202","percent":percent,"bytes":bytes,"full_bytes":full_bytes,"files":files}))
	file.close()
	app.updates._read_status()
