extends SceneTree

var checks := 0
var failures := 0
var native := DisplayServer.get_name() != "headless"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func wait_mode(mode: int) -> bool:
	if not native: return true
	for i in 150:
		await process_frame
		if DisplayServer.window_get_mode() == mode:
			return true
	return false

func create_app() -> Node:
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	return app

func picker(app: Node) -> OptionButton:
	app.show_screen("settings")
	var graphics := app.body.find_child("SettingsTab_graphics",true,false) as Button
	check(graphics != null and graphics.text == "Экран и графика","Display has a plainly named settings tab")
	if graphics == null: return null
	graphics.pressed.emit()
	return app.body.find_child("Setting_window_mode",true,false) as OptionButton

func f11(echo := false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F11
	key.physical_keycode = KEY_F11
	key.pressed = true
	key.echo = echo
	root.push_input(key)

func finish() -> void:
	if native:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	print("DISPLAY FLOW (",DisplayServer.get_name(),"): ",checks," checks, ",failures," failures")
	await create_timer(.2).timeout
	quit(1 if failures else 0)

func run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/"):
		push_error("Isolated profile not verified; did not start game")
		quit(2)
		return
	if native:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	var app := create_app()
	var option := picker(app)
	await process_frame
	check(option != null and option.get_item_text(1) == "Полный экран" and option.get_item_text(0) == "В окне" and option.selected == 0,"Display mode starts with both clearly labelled choices")
	if option == null:
		app.queue_free()
		await finish()
		return
	var parent: Node = option
	while is_instance_valid(parent) and not parent is ScrollContainer:
		parent = parent.get_parent()
	check(parent is ScrollContainer and parent.get_global_rect().encloses(option.get_global_rect()),"Full screen is reachable without scrolling on 16:9")
	if not native:
		# Use a fixed display to exercise both the actual settings menu and
		# the render viewport without resizing a developer's physical screen.
		app.hardware.configure_device(app.settings,Vector2i(2880,1800),"Apple M1",true,8,8,"metal","Apple M1",60.,"mobile")
		var profile:=app.body.find_child("Setting_quality",true,false) as OptionButton
		var scale:=app.body.find_child("Setting_gfx_scale",true,false) as OptionButton
		var status:=app.body.find_child("RenderResolution",true,false) as Label
		profile.select(0)
		profile.item_selected.emit(0)
		check(app.settings.quality_auto and is_equal_approx(root.scaling_3d_scale,.67) and root.msaa_3d==Viewport.MSAA_2X,"Auto sets 67% and 2x in the actual game")
		check("67%" in scale.get_item_text(0) and "60 FPS" in status.text,"Graphics menu shows the selected automatic scale and frame goal")
		profile.select(3)
		profile.item_selected.emit(3)
		check(not app.settings.quality_auto and is_equal_approx(root.scaling_3d_scale,1.) and "67%" not in scale.get_item_text(0),"Manual High restores native scale and its label")
	option.select(1)
	option.item_selected.emit(1)
	check(await wait_mode(DisplayServer.WINDOW_MODE_FULLSCREEN),"Choosing full screen switches the Windows window mode")
	check(app.settings.window_mode == "fullscreen","Choosing full screen updates preferences")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(saved.window_mode == "fullscreen","Full screen is saved immediately")
	app.queue_free()
	await process_frame
	if native:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await wait_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	app = create_app()
	check(await wait_mode(DisplayServer.WINDOW_MODE_FULLSCREEN),"Startup applies the saved full-screen mode")
	option = picker(app)
	check(option != null and option.selected == 1,"Graphics menu reflects full screen after restart")
	f11(true)
	await process_frame
	check(app.settings.window_mode == "fullscreen","Holding F11 does not continually toggle")
	f11()
	await process_frame
	check(app.settings.window_mode == "window" and option.selected == 0 and await wait_mode(DisplayServer.WINDOW_MODE_WINDOWED),"F11 returns to windowed mode and synchronizes the selector")
	option.select(1)
	option.item_selected.emit(1)
	await wait_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	option.select(0)
	option.item_selected.emit(0)
	check(app.settings.window_mode == "window" and await wait_mode(DisplayServer.WINDOW_MODE_WINDOWED),"Windowed mode can be restored using the menu too")
	saved = JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(saved.window_mode == "window","Returning to windowed mode is also saved immediately")
	app.queue_free()
	await finish()