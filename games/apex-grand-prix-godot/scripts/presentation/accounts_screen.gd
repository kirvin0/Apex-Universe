extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Accounts = preload("res://scripts/domain/native_accounts.gd")

static func build(app) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000,460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.add_theme_constant_override("separation",18)

	var options := UI.row(content,18)
	var selection := _section(options,true)
	selection.add_child(UI.label("АКТИВНЫЙ ПИЛОТ",16,UI.GOLD))
	var active_name := UI.label(app.accounts.display_name(),39)
	active_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selection.add_child(active_name)
	var data: Dictionary = app.profile.data
	var standing := UI.label("Уровень %d   ·   Побед %d из %d" % [app.career.level(data.xp),data.wins,data.races],19,UI.MUTED)
	selection.add_child(standing)
	selection.add_child(HSeparator.new())
	selection.add_child(UI.label("Выбрать пилота",21))
	var players := OptionButton.new()
	players.custom_minimum_size.y = 50
	players.fit_to_longest_item = false
	players.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	players.accessibility_name = "Выбрать локальный профиль"
	players.add_item("Гость")
	players.set_item_metadata(0,"")
	for id in app.accounts.state.players:
		players.add_item(app.accounts.state.players[id])
		players.set_item_metadata(players.item_count-1,id)
		if id == app.accounts.state.active:
			players.select(players.item_count-1)
	selection.add_child(players)
	var proceed := UI.button("Продолжить с профилем",func(): _select(app,players.get_selected_metadata()))
	UI.slanted(proceed,true)
	selection.add_child(proceed)

	var creation := _section(options)
	creation.add_child(UI.label("Новый пилот",29))
	var location := UI.label("Карьера и настройки будут храниться на этом компьютере.",18,UI.MUTED)
	location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	creation.add_child(location)
	var nickname := LineEdit.new()
	nickname.name = "PilotName"
	nickname.custom_minimum_size.y = 50
	nickname.max_length = 28
	nickname.placeholder_text = "Имя пилота"
	nickname.accessibility_name = "Имя нового пилота"
	creation.add_child(nickname)
	var carry_guest := CheckBox.new()
	carry_guest.text = "Перенести гостевую карьеру"
	carry_guest.visible = app.accounts.state.active.is_empty()
	carry_guest.button_pressed = carry_guest.visible
	creation.add_child(carry_guest)
	var create := UI.button("Создать профиль",func(): _create(app,nickname.text,carry_guest.button_pressed))
	UI.slanted(create)
	create.disabled = true
	nickname.text_changed.connect(func(value: String): create.disabled = value.strip_edges().is_empty())
	nickname.text_submitted.connect(func(_value):
		if not create.disabled:
			_create(app,nickname.text,carry_guest.button_pressed))
	creation.add_child(create)

	var backup := _section(content)
	var actions := UI.row(backup,14)
	var heading := UI.label("Перенос профиля",25)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(heading)
	if not app.accounts.state.active.is_empty():
		actions.add_child(UI.button("Сохранить копию",func(): Transfer._choose_export(app)))
	actions.add_child(UI.button("Восстановить профиль",func(): _restore_dialog(app)))
	app.dialog("Профили пилотов",scroll)

static func _section(parent: Node,emphasis: bool = false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("1c303b") if emphasis else Color("14222d"),UI.GOLD if emphasis else UI.LINE,5)
	style.set_border_width_all(0)
	style.border_width_top = 1
	style.content_margin_left = 23
	style.content_margin_right = 23
	style.content_margin_top = 16
	style.content_margin_bottom = 17
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return UI.column(panel,10)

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
