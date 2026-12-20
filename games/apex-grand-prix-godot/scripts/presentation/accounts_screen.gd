extends RefCounted

const Cloud = preload("res://scripts/presentation/cloud_dialog.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Accounts = preload("res://scripts/domain/native_accounts.gd")

static func build(app) -> void:
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 1054
	content.add_theme_constant_override("separation",18)
	var options := UI.row(content,22)
	var selection := _section(options)
	selection.add_child(UI.label("На этом компьютере",26))
	var data: Dictionary = app.profile.data
	var stats := "Уровень %d   ·   Заезды %d   ·   Победы %d" % [app.career.level(data.xp),data.races,data.wins]
	selection.add_child(UI.label(stats,18,UI.SECONDARY))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 231
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	selection.add_child(scroll)
	var players := UI.column(scroll,9)
	players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var active: String = app.accounts.state.active
	var slots: Array = [""]
	slots.append_array(app.accounts.state.players.keys())
	slots.erase(active)
	slots.push_front(active)
	for id in slots:
		var selected: bool = id == active
		var pilot: String = app.accounts.state.players.get(id,"Гость")
		var choice := UI.button(pilot,_select.bind(app,id))
		choice.name = "Pilot_" + id if id else "Guest"
		choice.tooltip_text = pilot
		choice.accessibility_name = ("Текущий пилот " if selected else "Выбрать пилота ") + pilot
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.clip_text = true
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		choice.custom_minimum_size.y = 65
		var tint := UI.PRIMARY if selected else UI.SECONDARY
		for key in ["normal","hover","pressed"]:
			var fill := Color("eceffd") if selected else Color("f0f2f7")
			var tile := UI.box(fill if key == "normal" else fill.lightened(.09),UI.PRIMARY if selected else UI.LINE,10)
			tile.content_margin_left = 58
			tile.content_margin_right = 130 if selected else 53
			choice.add_theme_stylebox_override(key,tile)
		UI.glyph(choice,"friends",Rect2(18,20,25,25),tint)
		if selected:
			var badge := UI.label("Активен",17,UI.PRIMARY)
			choice.add_child(badge)
			badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT,Control.PRESET_MODE_MINSIZE,21)
		else:
			var arrow := UI.glyph(choice,"arrow",Rect2(0,0,25,25),tint)
			arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT,Control.PRESET_MODE_KEEP_SIZE,20)
		players.add_child(choice)
	if slots.size() == 1:
		var hint := UI.label("Карьера гостя сохранится и после создания нового профиля.",18,UI.SECONDARY)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		players.add_child(hint)

	var creation := _section(options)
	creation.add_child(UI.label("Новый пилот",28))
	var location := UI.label("У каждого пилота своя карьера и настройки на этом устройстве.",19,UI.SECONDARY)
	location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	creation.add_child(location)
	var nickname := LineEdit.new()
	nickname.name = "PilotName"
	nickname.custom_minimum_size.y = 60
	nickname.max_length = 28
	nickname.placeholder_text = "Имя пилота"
	nickname.accessibility_name = "Имя нового пилота"
	creation.add_child(nickname)
	var carry_guest := CheckBox.new()
	carry_guest.text = "Скопировать прогресс гостя"
	carry_guest.tooltip_text = "Скопировать карьеру, тренировки и настройки в новый профиль"
	carry_guest.visible = active.is_empty() and app.save_readable
	carry_guest.button_pressed = carry_guest.visible
	carry_guest.custom_minimum_size.y = 44
	creation.add_child(carry_guest)
	creation.add_spacer(false)
	var create := UI.button("Создать профиль",func(): _create(app,nickname.text,carry_guest.button_pressed),true)
	create.custom_minimum_size.y = 58
	create.disabled = true
	nickname.text_changed.connect(func(value: String): create.disabled = value.strip_edges().is_empty())
	nickname.text_submitted.connect(func(_value):
		if not create.disabled:
			_create(app,nickname.text,carry_guest.button_pressed))
	creation.add_child(create)

	var cloud := _section(content)
	content.move_child(cloud.get_parent(),0)
	var sync_row := UI.row(cloud,14)
	var state := UI.label(app.pilot_cloud.status(),19,UI.SECONDARY)
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state.clip_text = true
	Cloud.watch(app,state,func(): state.text = app.pilot_cloud.status())
	var synced:=UI.column(sync_row,4)
	synced.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	synced.add_child(UI.label("Онлайн-профиль",23))
	synced.add_child(state)
	sync_row.add_child(UI.button("Друзья",func(): app._friends()))
	sync_row.add_child(UI.button("Моё облако",func(): Cloud.open(app),not active.is_empty()))
	var login := UI.button("Войти в профиль",func(): Cloud.connect_pilot(app),active.is_empty())
	login.name = "OpenLogin"
	sync_row.add_child(login)
	var backup := _section(content)
	var actions := UI.row(backup,14)
	var heading := UI.label("Резервная копия",23)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(heading)
	if not active.is_empty():
		actions.add_child(UI.button("Сохранить копию",func(): Transfer._choose_export(app)))
	actions.add_child(UI.button("Восстановить профиль",func(): _restore_dialog(app)))
	app.dialog("Профили пилотов",content,Vector2(1280,874))

static func _section(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("f3f5f9"),Color.TRANSPARENT,9,0)
	style.content_margin_left = 23
	style.content_margin_right = 23
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return UI.column(panel,13)

static func _select(app, id: String) -> void:
	if id == app.accounts.state.active:
		app._close_dialog()
		return
	if not app._before_player_change(): return
	if not id.is_empty():
		var reader = Profile.new(app.catalog)
		if not reader.load_from(app.accounts.directory_for(id).path_join("profile.json")):
			app.notify("Не удалось прочитать карьеру этого пилота.")
			return
	_finish(app,app.accounts.select(id))

static func _create(app, nickname: String, carry_guest: bool) -> void:
	if nickname.strip_edges().nocasecmp_to("Гость") == 0:
		app.notify("Имя «Гость» уже занято. Выберите другое имя.")
		return
	if not app._before_player_change(): return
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
	picker.filters = PackedStringArray(["*.json ; Профиль MOTERRAIN"])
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
	if not app._before_player_change(): return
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
