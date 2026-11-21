extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Accounts = preload("res://scripts/domain/native_accounts.gd")

static func build(app) -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",16)
	var active_panel := PanelContainer.new()
	active_panel.add_theme_stylebox_override("panel",UI.box(Color("272c2d"),UI.LINE,3))
	content.add_child(active_panel)
	var active_row := UI.row(active_panel,20)
	active_row.add_child(UI.label("СЕЙЧАС ЗА РУЛЁМ",15,UI.MUTED))
	active_row.add_child(UI.label(app.accounts.display_name(),29,UI.GOLD))
	content.add_child(UI.label("Профили хранятся на этом устройстве. Для переноса сохрани копию.",21,UI.MUTED))
	var selection := UI.row(content,14)
	var players := OptionButton.new()
	players.custom_minimum_size = Vector2(320,52)
	players.add_item("Гость")
	players.set_item_metadata(0,"")
	for id in app.accounts.state.players:
		players.add_item(app.accounts.state.players[id])
		players.set_item_metadata(players.item_count-1,id)
		if id == app.accounts.state.active: players.select(players.item_count-1)
	selection.add_child(players)
	selection.add_child(UI.button("Продолжить",func(): _select(app,players.get_selected_metadata()),true))
	content.add_child(HSeparator.new())
	content.add_child(UI.label("Новый пилот",25))
	var creation := UI.row(content,14)
	var nickname := LineEdit.new()
	nickname.name = "PilotName"
	nickname.custom_minimum_size = Vector2(320,52)
	nickname.max_length = 28
	nickname.placeholder_text = "Имя пилота"
	creation.add_child(nickname)
	var carry_guest := CheckBox.new()
	carry_guest.text = "Продолжить гостевую карьеру"
	carry_guest.visible = app.accounts.state.active.is_empty()
	carry_guest.button_pressed = carry_guest.visible
	creation.add_child(UI.button("Создать профиль",func(): _create(app,nickname.text,carry_guest.button_pressed)))
	nickname.text_submitted.connect(func(_value): _create(app,nickname.text,carry_guest.button_pressed))
	content.add_child(carry_guest)
	content.add_child(HSeparator.new())
	var backup := UI.row(content,14)
	if not app.accounts.state.active.is_empty():
		backup.add_child(UI.button("Сохранить копию",func(): Transfer._choose_export(app)))
	backup.add_child(UI.button("Восстановить профиль",func(): _restore_dialog(app)))
	app.dialog("Профили пилотов",content)

static func _select(app, id: String) -> void:
	if id == app.accounts.state.active:
		app.show_screen("career")
		return
	app._before_player_change()
	if not id.is_empty():
		var reader = Profile.new(app.catalog)
		if not reader.load_from(app.accounts.directory_for(id).path_join("profile.json")):
			app.notify("Не удалось прочитать карьеру этого пилота.")
			return
	_finish(app,app.accounts.select(id))

static func _create(app, nickname: String, carry_guest: bool) -> void:
	app._before_player_change()
	var saved := Transfer.export_envelope(app)
	var career: Dictionary = saved.career if carry_guest else Profile.new(app.catalog).data
	var history: Dictionary = saved.practice if carry_guest else {"version":1,"records":[]}
	var preferences: Dictionary = saved.settings if carry_guest else {}
	_finish(app,app.accounts.create_player(nickname,career,preferences,history))

static func _restore_dialog(app) -> void:
	var picker := FileDialog.new()
	picker.title = "Выбери резервную копию профиля"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = true
	picker.filters = PackedStringArray(["*.json ; Профиль APEX"])
	app.add_child(picker)
	picker.file_selected.connect(func(path: String):
		picker.queue_free()
		var file := FileAccess.open(path,FileAccess.READ)
		if not file or file.get_length() > Transfer.MAX_BYTES:
			app.notify("Не удалось открыть копию профиля.")
			return
		_restore(app,JSON.parse_string(file.get_as_text())))
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered(Vector2i(960,640))

static func _restore(app, raw) -> void:
	var checked := Transfer.validate_payload(raw,app.catalog)
	if not checked.ok:
		app.notify(checked.message)
		return
	var player = raw.get("player")
	if not player is Dictionary or not Accounts.valid_id(player.get("id")) or not Accounts.valid_name(player.get("name")):
		app.notify("Для сохранений без профиля используй импорт в настройках.")
		return
	app._before_player_change()
	var prefs := Transfer._settings(checked.settings,app.settings) if checked.has_settings else {}
	_finish(app,app.accounts.create_player(player.name,checked.career,prefs,checked.practice if checked.has_practice else {"version":1,"records":[]},player.id))

static func _finish(app, result: Dictionary) -> void:
	if not result.ok:
		app.notify(result.message)
		return
	if not app._load_player():
		app.notify("Не удалось загрузить карьеру.")
		return
	app._after_player_change()
	app.notify("Профиль пилота · " + app.accounts.display_name())
