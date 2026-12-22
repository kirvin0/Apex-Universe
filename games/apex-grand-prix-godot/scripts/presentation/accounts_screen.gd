extends RefCounted

const Cloud = preload("res://scripts/presentation/cloud_dialog.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const Transfer = preload("res://scripts/presentation/save_transfer.gd")
const Profile = preload("res://scripts/domain/native_profile.gd")
const Accounts = preload("res://scripts/domain/native_accounts.gd")

static func build(app) -> void:
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation",24)
	var left := UI.column(content,16)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.12
	var right := UI.column(content,16)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var active: String = app.accounts.state.active
	var data: Dictionary = app.profile.data
	var identity := UI.sheet(left,15,26,UI.SHEET)
	var heading := UI.row(identity,18)
	var portrait := UI.label(app.accounts.display_name().left(1).to_upper(),39,UI.ON_PRIMARY)
	portrait.custom_minimum_size = Vector2(76,76)
	portrait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait.add_theme_stylebox_override("normal",UI.box(UI.PRIMARY,Color.TRANSPARENT,38))
	heading.add_child(portrait)
	var driver := UI.column(heading,3)
	driver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.line_of(driver,"ТЕКУЩИЙ ПИЛОТ",16,UI.PRIMARY,680)
	UI.line_of(driver,app.accounts.display_name(),33,UI.TEXT,730).name = "CurrentDriver"
	var friends := UI.action(heading,"PilotFriends","Друзья",func():
		app._friends()
		app.popup.set_meta("pilot_parent",true))
	friends.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xp: Dictionary = app.career.xp_progress(data.xp)
	var level := UI.row(identity)
	UI.line_of(level,"Уровень %d" % int(xp.level),21,UI.TEXT,680)
	UI.line_of(level,UI.pilot_level_hint(xp,data.xp),18,UI.SECONDARY).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.level_bar(identity,UI.pilot_level_fraction(xp))
	var stats := UI.row(identity)
	UI.stat(stats,"Заезды",str(int(data.races)))
	UI.stat(stats,"Победы",str(int(data.wins)))
	UI.stat(stats,"Машины","%d / %d" % [data.ownedCars.size(),app.catalog.cars.size()])
	UI.stat(stats,"Баланс",UI.money(data.credits),23)
	var selection := UI.sheet(left,11,22,UI.SHEET)
	selection.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.line_of(selection,"Сменить пилота",24,UI.TEXT,680)
	UI.line_of(selection,"Профили на этом компьютере",18,UI.SECONDARY)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 152
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	selection.add_child(scroll)
	var players := UI.column(scroll,9)
	players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		UI.explanation(players,"Сейчас ты играешь как гость. Создай пилота, чтобы оставить эту карьеру под своим именем.",18)
	var backups := UI.row(left,10)
	if not active.is_empty():
		var export_btn := UI.action(backups,"ProfileExport","Сохранить копию",func(): Transfer._choose_export(app))
		export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var recover := UI.action(backups,"ProfileRestore","Восстановить из файла",func(): _restore_dialog(app))
	recover.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var online := UI.sheet(right,13,24,Color("d2dcee"))
	UI.line_of(online,"ИГРА НА ДРУГИХ УСТРОЙСТВАХ",16,UI.PRIMARY,680)
	var state := UI.line_of(online,"",25,UI.TEXT,685)
	var detail := UI.explanation(online,"")
	var links := UI.row(online,10)
	var cloud := UI.action(links,"PilotCloud","Моё облако",func():
		Cloud.open(app)
		app.popup.set_meta("pilot_parent",true))
	var login := UI.action(links,"OpenLogin","Войти в профиль",func():
		Cloud.connect_pilot(app)
		app.popup.set_meta("pilot_parent",true),true)
	for item in [cloud,login]:
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var refresh := func():
		var sync = app.pilot_cloud
		state.text = sync.status()
		state.tooltip_text = state.text
		var linked: bool = sync.links.has(active)
		detail.text = "Открой облако для этого пилота или войди в существующий профиль, чтобы загрузить карьеру." if not linked else "Прогресс, машины и настройки тюнинга синхронизируются. Управление и графика остаются на этом ПК."
		if sync.conflicts.has(active):
			detail.text = "Сохранения различаются. Открой «Моё облако» и выбери, какой прогресс оставить."
		elif sync.expired.has(active):
			detail.text = "Войди повторно, чтобы снова синхронизировать карьеру этого пилота."
		elif linked and int(sync.links[active].get("revision",0)) == 0:
			detail.text = "Открой «Моё облако», чтобы проверить первую синхронизацию."
	refresh.call()
	Cloud.watch(app,state,refresh)
	var creation := UI.sheet(right,14,24,UI.SHEET)
	creation.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.line_of(creation,"Новый пилот на этом ПК",26,UI.TEXT,685)
	UI.explanation(creation,"Выбери имя для отдельной карьеры. Другие профили сохранятся.")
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
	var tip := UI.explanation(creation,"",18)
	tip.name = "CreationHint"
	creation.add_spacer(false)
	var create := UI.action(creation,"CreatePilot","Создать профиль",func(): _create(app,nickname.text,carry_guest.button_pressed),false,55)
	var validate := func():
		var value := nickname.text.strip_edges()
		var taken := value.nocasecmp_to("Гость") == 0
		for other in app.accounts.state.players.values():
			if value.nocasecmp_to(other) == 0: taken = true
		create.disabled = taken or not Accounts.valid_name(value)
		tip.text = "Начнёшь с текущими машинами, прогрессом и настройками." if carry_guest.button_pressed else "Начнёшь с первого уровня и стартовой машины."
		if taken: tip.text = "Это имя занято. Введи другое или выбери пилота слева."
		tip.add_theme_color_override("font_color",Color("934216") if taken else UI.SECONDARY)
	nickname.text_changed.connect(func(_value): validate.call())
	carry_guest.toggled.connect(func(_on): validate.call())
	nickname.text_submitted.connect(func(_value):
		validate.call()
		if not create.disabled: create.pressed.emit())
	validate.call()
	app.dialog("Профили пилотов",content,Vector2(1460,844))
	var first := players.get_child(0) as Button
	first.grab_focus()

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
