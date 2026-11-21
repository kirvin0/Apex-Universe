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

static func build(owner_app):
	var controller = new()
	controller._build(owner_app)
	return controller

func _field(parent: Node,title: String,control: Control) -> void:
	var column := UI.column(parent,5)
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_child(UI.label(title,18,UI.MUTED))
	control.custom_minimum_size.y=44
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_child(control)

func _build(owner_app) -> void:
	app=owner_app
	if app.online_session==null:
		app.online_session=Session.new(app.catalog)
		var pilots=app.get("accounts")
		if pilots and not pilots.state.active.is_empty():
			app.online_session.config["name"]=pilots.display_name().left(14)
	session=app.online_session
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(900,480)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	content=UI.column(scroll,10)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	server_edit=LineEdit.new()
	server_edit.name="OnlineServer"
	server_edit.text=str(session.config.get("server_url",Session.DEFAULT_URL))
	server_edit.placeholder_text="ws://127.0.0.1:8123/ws"
	var pilot_panel := PanelContainer.new()
	content.add_child(pilot_panel)
	var identity := UI.row(pilot_panel,16)
	name_edit=LineEdit.new()
	name_edit.name="OnlineName"
	name_edit.max_length=14
	name_edit.text=str(session.config.get("name","Пилот"))
	_field(identity,"Имя пилота",name_edit)
	car_select=OptionButton.new()
	car_select.name="OnlineCar"
	for spec in app.catalog.cars:
		car_select.add_item(spec.name)
		car_select.set_item_metadata(car_select.item_count-1,spec.id)
		if spec.id==session.config.get("car_id",app.selected_car): car_select.select(car_select.item_count-1)
	_field(identity,"Машина",car_select)
	var connection := UI.row(content,12)
	room_edit=LineEdit.new()
	room_edit.name="OnlineRoom"
	room_edit.max_length=8
	room_edit.placeholder_text="Код комнаты"
	room_edit.text=session.room
	room_edit.custom_minimum_size=Vector2(210,48)
	room_edit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	connection.add_child(room_edit)
	create_button=UI.button("Создать комнату",_create,true)
	create_button.name="OnlineCreate"
	connection.add_child(create_button)
	join_button=UI.button("Войти по коду",_join)
	join_button.name="OnlineJoin"
	connection.add_child(join_button)
	host_plays=CheckBox.new()
	host_plays.name="OnlineHostPlays"
	host_plays.text="Участвовать в гонке за рулём при создании комнаты"
	host_plays.button_pressed=bool(session.config.get("host_plays",true))
	content.add_child(host_plays)
	room_label=UI.label("",24,UI.GOLD)
	room_label.name="OnlineRoomStatus"
	var room_panel := PanelContainer.new()
	room_panel.add_theme_stylebox_override("panel",UI.box(Color("242a2b"),UI.LINE,3))
	content.add_child(room_panel)
	var room_info := UI.column(room_panel,4)
	room_info.add_child(room_label)
	status_label=UI.label("",20,UI.MUTED)
	status_label.name="OnlineStatus"
	status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	room_info.add_child(status_label)
	roster_list=ItemList.new()
	roster_list.name="OnlineRoster"
	roster_list.custom_minimum_size=Vector2(0,100)
	roster_list.select_mode=ItemList.SELECT_SINGLE
	room_info.add_child(roster_list)
	var browser_row := UI.row(content,12)
	rooms_select=OptionButton.new()
	rooms_select.name="OnlineRooms"
	rooms_select.add_item("Комнаты в локальной сети")
	rooms_select.set_item_metadata(0,"")
	rooms_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rooms_select.item_selected.connect(_choose_room)
	browser_row.add_child(rooms_select)
	var refresh:=UI.button("Обновить",_refresh)
	refresh.name="OnlineRefresh"
	browser_row.add_child(refresh)
	var actions := UI.row(content,12)
	start_button=UI.button("Начать гонку",_start,true)
	start_button.name="OnlineStart"
	start_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(start_button)
	leave_button=UI.button("Выйти из комнаты",_leave)
	leave_button.name="OnlineLeave"
	leave_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(leave_button)
	var server_options := CheckButton.new()
	server_options.text = "Настроить адрес сервера"
	content.add_child(server_options)
	var address := UI.column(content,4)
	_field(address,"Адрес подключения",server_edit)
	address.hide()
	server_options.toggled.connect(address.set_visible)
	app.dialog("Заезд с друзьями",scroll)
	if is_instance_valid(app.popup): app.popup.set_meta("lobby_controller",self)
	session.status_changed.connect(_render_status)
	session.roster_changed.connect(_render_roster)
	session.rooms_changed.connect(_render_rooms)
	_render_status(session.status)
	_render_roster(session.roster)
	_render_rooms(session.rooms)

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
	room_label.text="Комната "+session.room if not session.room.is_empty() else ""
	room_label.visible = not session.room.is_empty()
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
	roster_list.visible = roster_list.item_count>0
	_render_status(session.status)

func _render_rooms(values: Array) -> void:
	if not is_instance_valid(rooms_select): return
	rooms_select.clear()
	rooms_select.add_item("Комнаты в локальной сети" if values.is_empty() else "Выбери комнату")
	rooms_select.set_item_metadata(0,"")
	for room_data in values:
		var code := str(room_data.get("code",room_data.get("room","")))
		rooms_select.add_item(str(room_data.get("title",code))+" · "+code+" · "+str(room_data.get("players",0)))
		rooms_select.set_item_metadata(rooms_select.item_count-1,code)
