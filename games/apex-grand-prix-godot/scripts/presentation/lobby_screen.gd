extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Session = preload("res://scripts/network/native_online_session.gd")
var app
var session
var content: VBoxContainer
var server_edit: LineEdit
var name_edit: LineEdit
var room_edit: LineEdit
var car_select: OptionButton
var host_plays: CheckBox
var status_label: Label
var roster_list: ItemList
var rooms_select: OptionButton
var create_button: Button
var join_button: Button
var start_button: Button
var leave_button: Button
var room_label: Label
var copy_button: Button
var invite_entry: VBoxContainer
var browser_section: VBoxContainer
var room_actions: HBoxContainer

static func build(owner_app):
	var controller = new()
	controller._build(owner_app)
	return controller

func _field(parent: Node,title: String,control: Control) -> void:
	var column := UI.column(parent,6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(UI.label(title,17,UI.MUTED))
	control.accessibility_name = title
	control.custom_minimum_size.y = 46
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(control)

func _section(parent: Node,title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("14222d"),UI.LINE,5)
	style.set_border_width_all(0)
	style.border_width_top = 1
	style.content_margin_left = 21
	style.content_margin_right = 21
	style.content_margin_top = 17
	style.content_margin_bottom = 17
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var section := UI.column(panel,11)
	if not title.is_empty():
		section.add_child(UI.label(title,28))
	return section

func _build(owner_app) -> void:
	app = owner_app
	if app.online_session == null:
		app.online_session = Session.new(app.catalog)
		var pilots = app.get("accounts")
		if pilots and not pilots.state.active.is_empty():
			app.online_session.config["name"] = pilots.display_name().left(14)
	session = app.online_session

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1050,534)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content = UI.column(scroll,16)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := UI.row(content,16)
	var entry := _section(details,"Пилот и машина")
	entry.custom_minimum_size.x = 460
	name_edit = LineEdit.new()
	name_edit.name = "OnlineName"
	name_edit.max_length = 14
	name_edit.text = str(session.config.get("name","Пилот"))
	_field(entry,"Имя пилота",name_edit)

	car_select = OptionButton.new()
	car_select.name = "OnlineCar"
	for spec in app.catalog.cars:
		car_select.add_item(spec.name)
		car_select.set_item_metadata(car_select.item_count-1,spec.id)
		if spec.id == session.config.get("car_id",app.selected_car):
			car_select.select(car_select.item_count-1)
	_field(entry,"Машина",car_select)


	entry.add_child(HSeparator.new())
	create_button = UI.button("Создать комнату",_create)
	UI.slanted(create_button,true)
	create_button.name = "OnlineCreate"
	host_plays = CheckBox.new()
	host_plays.name = "OnlineHostPlays"
	host_plays.text = "Участвовать в гонке как пилот"
	host_plays.button_pressed = bool(session.config.get("host_plays",true))
	entry.add_child(host_plays)
	entry.add_child(create_button)

	var room := _section(details,"")
	room.custom_minimum_size.x = 505
	var room_header := UI.row(room,10)
	room_label = UI.label("",27)
	room_label.name = "OnlineRoomStatus"
	room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_header.add_child(room_label)
	copy_button = UI.button("Копировать код",_copy_room)
	UI.slanted(copy_button)
	room_header.add_child(copy_button)

	status_label = UI.label("",18,UI.MUTED)
	status_label.name = "OnlineStatus"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 46
	room.add_child(status_label)
	roster_list = ItemList.new()
	roster_list.name = "OnlineRoster"
	roster_list.accessibility_name = "Участники комнаты"
	roster_list.custom_minimum_size = Vector2(0,126)
	roster_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_list.add_theme_font_size_override("font_size",17)
	roster_list.select_mode = ItemList.SELECT_SINGLE
	room.add_child(roster_list)
	room_actions = UI.row(room,10)
	start_button = UI.button("Начать гонку",_start)
	UI.slanted(start_button,true)
	start_button.name = "OnlineStart"
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_actions.add_child(start_button)
	leave_button = UI.button("Выйти",_leave)
	UI.slanted(leave_button)
	leave_button.name = "OnlineLeave"
	room_actions.add_child(leave_button)

	invite_entry = UI.column(room,5)
	var connection := UI.row(invite_entry,9)
	room_edit = LineEdit.new()
	room_edit.name = "OnlineRoom"
	room_edit.max_length = 8
	room_edit.placeholder_text = "Код приглашения"
	room_edit.text = session.room
	room_edit.custom_minimum_size = Vector2(196,46)
	room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_edit.accessibility_name = "Код приглашения"
	connection.add_child(room_edit)
	join_button = UI.button("Войти по коду",_join)
	UI.slanted(join_button)
	join_button.name = "OnlineJoin"
	connection.add_child(join_button)
	room_edit.text_submitted.connect(func(_text: String):
		if not join_button.disabled:
			_join())
	browser_section = UI.column(room,6)
	browser_section.add_child(UI.label("Открытые комнаты",17,UI.MUTED))
	var browser_row := UI.row(browser_section,10)
	rooms_select = OptionButton.new()
	rooms_select.name = "OnlineRooms"
	rooms_select.accessibility_name = "Найденные комнаты"
	rooms_select.item_selected.connect(_choose_room)
	rooms_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser_row.add_child(rooms_select)
	var refresh := UI.button("Обновить список",_refresh)
	refresh.name = "OnlineRefresh"
	browser_row.add_child(refresh)

	var server_options := CheckButton.new()
	server_options.text = "Другой адрес сервера"
	content.add_child(server_options)
	var address := UI.column(content,4)
	server_edit = LineEdit.new()
	server_edit.name = "OnlineServer"
	server_edit.text = str(session.config.get("server_url",Session.DEFAULT_URL))
	server_edit.placeholder_text = "ws://127.0.0.1:8123/ws"
	_field(address,"Адрес подключения",server_edit)
	address.hide()
	server_options.toggled.connect(func(expanded: bool):
		address.visible = expanded
		if expanded:
			server_edit.grab_focus.call_deferred())

	app.dialog("Заезд с друзьями",scroll)
	if is_instance_valid(app.popup):
		app.popup.set_meta("lobby_controller",self)
	session.status_changed.connect(_render_status)
	session.roster_changed.connect(_render_roster)
	session.rooms_changed.connect(_render_rooms)
	_render_status(session.status)
	_render_roster(session.roster)
	_render_rooms(session.rooms)

func _copy_room() -> void:
	if session.room.is_empty():
		return
	DisplayServer.clipboard_set(session.room)
	copy_button.text = "Код скопирован"

func _config() -> Dictionary:
	return {"server_url":server_edit.text.strip_edges(),"name":name_edit.text.strip_edges() if not name_edit.text.strip_edges().is_empty() else "Пилот",
		"room":room_edit.text.strip_edges().to_upper(),"car_id":car_select.get_item_metadata(car_select.selected),"host_plays":host_plays.button_pressed,
		"track_id":app.track_id,"mode":app.track().get("mode","circuit"),"laps":app.laps,"opponents":app.opponents,"difficulty":app.difficulty,"transmission":app.transmission}

func _create() -> void:
	var options := _config()
	# Creating always picks a fresh invite code; joining uses the entered code.
	options.room=""
	session.host(options)
	room_edit.text=session.room
	_render_status(session.status)

func _join() -> void:
	session.join(_config())
	_render_status(session.status)

func _refresh() -> void:
	session.refresh_rooms(server_edit.text.strip_edges())

func _choose_room(index: int) -> void:
	var code := str(rooms_select.get_item_metadata(index))
	if not code.is_empty(): room_edit.text=code

func _start() -> void:
	session.start()

func _leave() -> void:
	session.leave()
	_render_status("off")
	_render_roster({})

func _render_status(value: String) -> void:
	if not is_instance_valid(status_label): return
	var messages := {"off":"Создай комнату или введи код приглашения.","connecting":"Подключение к серверу…","joining":"Получаем состав участников…","waiting":"Ожидаем старт хоста.",
		"countdown":"Стартовая последовательность…","racing":"Гонка идёт","paused":"Гонка на паузе","finished":"Заезд завершён","retry":"Связь прервана. Подключаемся снова…",
		"waiting-for-host":"Ждём кадры от хоста…","host-gone":"Хост закрыл комнату.","room-full":"В комнате уже восемь пилотов.","drag-duel":"Драг-комната занята: в дуэли участвуют два пилота.",
		"refused":"Сервер отклонил подключение. Проверь код комнаты.","bad-url":"Укажи адрес сервера ws:// или wss://.","closed":"Соединение закрыто.","invalid-room":"Введи код комнаты.","browse-failed":"Не удалось получить список комнат.","browse-timeout":"Сервер не ответил на запрос комнат.","missing-catalog":"Не удалось загрузить машины и трассы."}
	status_label.text=str(messages.get(value,value))
	if value in ["refused","bad-url"] and not session.error_text.is_empty(): status_label.text=session.error_text
	if value=="waiting" and session.role=="host": status_label.text="Комната открыта. Пригласи пилотов и начни гонку."
	var has_room: bool = not session.role.is_empty() and (session.connected or value in ["connecting","joining","waiting","retry","waiting-for-host","countdown","racing","paused","finished"])
	room_label.text = "Комната "+session.room if has_room and not session.room.is_empty() else "Войти в комнату"
	status_label.visible = value != "off"
	invite_entry.visible = not has_room
	browser_section.visible = not has_room
	roster_list.visible = has_room
	room_actions.visible = has_room
	copy_button.visible = has_room and not session.room.is_empty()
	if not copy_button.visible: copy_button.text = "Копировать код"
	start_button.disabled=session.role!="host" or not session.connected or session.race==null or session.race.cars.is_empty() or session.race.state not in ["idle","finished"]
	leave_button.disabled=session.role.is_empty()
	var locked: bool = not session.role.is_empty() and session.connected
	create_button.disabled=locked
	join_button.disabled=locked
	car_select.disabled=locked
	host_plays.disabled=locked

func _render_roster(value: Dictionary) -> void:
	if not is_instance_valid(roster_list): return
	roster_list.clear()
	for entry in value.get("s",[]):
		var car_name := str(entry.get("c",""))
		for spec in app.catalog.cars:
			if spec.id==car_name:
				car_name=spec.name
				break
		var kind := "ИИ" if entry.get("k","")=="a" else "пилот"
		roster_list.add_item(str(entry.get("n","Пилот"))+" · "+car_name+" · "+kind)
	if roster_list.item_count == 0:
		roster_list.add_item("Участников пока нет",null,false)
		roster_list.set_item_custom_fg_color(0,UI.MUTED)
	_render_status(session.status)

func _render_rooms(values: Array) -> void:
	if not is_instance_valid(rooms_select): return
	rooms_select.clear()
	rooms_select.add_item("Нажми «Обновить список»" if values.is_empty() else "Выбери комнату")
	rooms_select.set_item_metadata(0,"")
	for room_data in values:
		var code := str(room_data.get("code",room_data.get("room","")))
		rooms_select.add_item(str(room_data.get("title",code))+" · "+code+" · "+str(room_data.get("players",0)))
		rooms_select.set_item_metadata(rooms_select.item_count-1,code)
