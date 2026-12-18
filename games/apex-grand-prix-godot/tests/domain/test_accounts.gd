extends SceneTree

const Accounts = preload("res://scripts/domain/native_accounts.gd")
const Screen = preload("res://scripts/presentation/accounts_screen.gd")
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func click(control: Node, caption: String) -> bool:
	for button in control.find_children("*","Button",true,false):
		if button.text == caption or button.accessibility_name == caption:
			button.pressed.emit()
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if OS.get_name() in ["macOS", "Windows", "Linux"]:
		var suffix := "godot/app_userdata/APEX Grand Prix" if OS.get_name() == "Linux" else "Godot/app_userdata/APEX Grand Prix"
		check(OS.get_user_data_dir().replace("\\", "/").ends_with("/" + suffix), "Rebranding preserves the original pilot directory")
	var app = load("res://main.tscn").instantiate()
	var directory := "user://tests/accounts-" + Crypto.new().generate_random_bytes(8).hex_encode()
	app.accounts = Accounts.new(directory)
	root.add_child(app)
	await process_frame
	check(app.profile.path == directory.path_join("profile.json"),"Guest retains its existing career path")
	app.profile.data.credits = 3210
	check(app.profile.save(),"Save legacy guest career")
	app.settings.fps = 30
	app._save_settings()
	check(click(app.top,"Профили пилотов"),"Pilot switcher is accessible from the header")
	check(is_instance_valid(app.popup),"Pilot management opens in the native menu")
	if not is_instance_valid(app.popup):
		quit(1)
		return
	if "--capture-accounts" in OS.get_cmdline_user_args():
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("apex-accounts-dialog.png"))
	var nickname := app.popup.find_child("PilotName",true,false) as LineEdit
	nickname.text = "Pilot One"
	check(click(app.popup,"Создать профиль"),"Registration submits through the pilot dialog")
	var first: String = app.accounts.state.active
	check(Accounts.valid_id(first) and app.profile.data.credits == 3210 and app.settings.fps == 30,"Claim guest progress and settings")
	app.profile.data.credits = 4000
	check(app.profile.save(),"Pilot writes to own slot")
	Screen._create(app,"Pilot Two",false)
	var second: String = app.accounts.state.active
	check(first != second and app.profile.data.credits == 900 and app.settings.fps == 60,"Second pilot gets a separate fresh career")
	Screen._select(app,first)
	check(app.profile.data.credits == 4000 and app.settings.fps == 30,"Switch resumes the correct pilot")
	app.show_screen("races")
	check(click(app.body,app.track("drag-strip").name) and app.track_id == "drag-strip","Select Drag Strip from the actual free-race menu")
	var backup_path := directory.path_join("backup.json")
	check(Transfer.export_file(app,backup_path).ok,"Export writes a portable file")
	var backup: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	check(backup.get("player",{}).get("id","missing") == first and backup.career.credits == 4000,"Portable copy contains stable ID and progress")
	Screen._select(app,"")
	check(app.profile.data.credits == 3210 and app.settings.fps == 30,"Guest still resumes original career")
	Screen._select(app,second)
	var reopened = Accounts.new(directory)
	reopened.load_index()
	check(reopened.state.active == second and reopened.state.players.size() == 2,"Last selected pilot survives relaunch")
	app.accounts = Accounts.new(directory.path_join("another-device"))
	app._load_player()
	Screen._restore(app,backup)
	check(app.accounts.state.active == first and app.profile.data.credits == 4000 and app.settings.fps == 30,"Another installation restores the pilot identity and career")
	check(app.track_id == "drag-strip","Restoring a pilot also restores the last selected drag venue")
	var restored_directory: String = app.accounts.root
	app.queue_free()
	await process_frame
	app = load("res://main.tscn").instantiate()
	app.accounts = Accounts.new(restored_directory)
	root.add_child(app)
	await process_frame
	check(app.accounts.state.active == first and app.profile.data.credits == 4000 and app.track_id == "drag-strip","Starting the game again reopens the restored pilot and drag selection")
	app.profile.data.credits = 5000
	Screen._restore(app,backup)
	check(app.profile.data.credits == 5000 and app.accounts.state.players.size() == 1,"Restoring a duplicate cannot overwrite current progress")
	var damaged := backup.duplicate(true)
	damaged.player = {"id":"../players/path","name":"Unsafe path"}
	Screen._restore(app,damaged)
	check(app.accounts.state.players.size() == 1,"Invalid ID cannot create a slot")
	app.queue_free()
	await process_frame
	print("ACCOUNTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
