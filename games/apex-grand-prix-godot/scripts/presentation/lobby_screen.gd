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
var mode_select:OptionButton
var place_select:OptionButton
var place_box:VBoxContainer
var map_id:=""
var map_hint:Label
var mode_valley:=false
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
var planned_friend: Dictionary = {}
var selected_model:TextureRect
var selected_name:Label
var drive_type:Label
var trip_heading:Label
var last_model:=""

func _show_selected(_slot:int=-1):
	if not is_instance_valid(selected_model) or not is_instance_valid(car_select) or car_select.selected<0:return
	var id:String=car_select.get_item_metadata(car_select.selected)
	if id==last_model:return
	last_model=id
	selected_name.text=car_select.get_item_text(car_select.selected)
	if id=="traccia":drive_type.text="298 л. с.   /   RWD   /   4WS"
	var path:="res://assets/thumbnails/"+id+".png"
	selected_model.texture=load(path) if ResourceLoader.exists(path) else null
	for car in app.catalog.cars:
		if car.id==id:
			drive_type.text=str(car.get("powertrain",{}).get("drive",""))
			break


func invite_on_create(person: Dictionary):
	planned_friend=person
	server_edit.clear()
	create_button.text="Создать и пригласить"
	var note:=UI.label("Пригласить   ·   "+str(person.name),19,UI.PRIMARY)
	note.clip_text=true
	note.name="PlannedFriend"
	create_button.get_parent().add_child(note)

static func build(owner_app):
	var controller = new()
	controller._build(owner_app)
	return controller

func _field(parent: Node,title: String,control: Control) -> void:
	var column := UI.column(parent,6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(UI.label(title,17,UI.SECONDARY))
	control.accessibility_name = title
	control.custom_minimum_size.y = 46
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(control)

func _section(parent: Node,title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("f3f5f9") if not title.is_empty() else UI.PANEL,Color.TRANSPARENT,9,0)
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
	if app.get("traccia"):
		session.entitlement=app.traccia
		app.traccia.changed.connect(_access_changed)
	if session.role.is_empty() and session.config.get("server_url","").is_empty() and Session.Pool.ENDPOINTS[1] in session.relays:
		Session.Pool.backup_status()
	if app.get("social") and app.social.registered() and session.role.is_empty() and session.config.get("name","") in ["","Пилот",app.accounts.display_name().left(14)]:
		session.config["name"]=str(app.social.info.self.name).left(14)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1110,590)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content = UI.column(scroll,16)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := UI.row(content,16)
	var entry := _section(details,"Создать комнату")
	trip_heading=entry.get_child(0)
	entry.custom_minimum_size.x = 460
	if app.has_method("enter_valley"):
		mode_valley=app.screen=="valley" or session.valley
		mode_select=OptionButton.new()
		mode_select.name="OnlineMap"
		mode_select.add_item("Blackstone Valley    ·    Свободная езда")
		mode_select.set_item_metadata(0,"blackstone-valley")
		for course in app.catalog.tracks:
			mode_select.add_item(course.name+"    ·    "+("Драг" if course.get("mode")=="drag" else "Гонка"))
			mode_select.set_item_metadata(mode_select.item_count-1,course.id)
		_choose_map("blackstone-valley" if mode_valley else session.config.get("track_id",app.track_id) if not session.role.is_empty() else app.track_id)
		mode_select.item_selected.connect(_mode)
		_field(entry,"Карта",mode_select)
		place_select=OptionButton.new()
		place_select.name="OnlineStartPoint"
		var initial:=_site()
		for place in Session.Convoy.Map.survey().launch:
			place_select.add_item(place.name)
			place_select.set_item_metadata(place_select.item_count-1,place.id)
			if place.id==initial:place_select.select(place_select.item_count-1)
		_field(entry,"Место встречи",place_select)
		place_box=place_select.get_parent()
		place_box.visible=mode_valley
	name_edit = LineEdit.new()
	name_edit.name = "OnlineName"
	name_edit.max_length = 14
	name_edit.text = str(session.config.get("name","Пилот"))
	_field(entry,"Имя пилота",name_edit)

	car_select = OptionButton.new()
	car_select.name = "OnlineCar"
	car_select.item_selected.connect(_show_selected)
	_cars()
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
	map_hint=UI.label("",17,UI.SECONDARY)
	map_hint.name="ConvoyMeetingPoint"
	map_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	entry.add_child(map_hint)
	entry.add_child(create_button)

	var room := _section(details,"")
	room.custom_minimum_size.x = 505
	var preview:=UI.row(room,17)
	selected_model=TextureRect.new()
	selected_model.name="SelectedVehicle"
	selected_model.custom_minimum_size=Vector2(175,91)
	selected_model.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	selected_model.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	selected_model.mouse_filter=Control.MOUSE_FILTER_IGNORE
	preview.add_child(selected_model)
	var words:=UI.column(preview,4)
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	words.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	words.add_child(UI.label("ТВОЯ МАШИНА",15,UI.PRIMARY))
	selected_name=UI.title("",29)
	words.add_child(selected_name)
	drive_type=UI.label("",17,UI.SECONDARY)
	words.add_child(drive_type)
	_show_selected()
	room.add_child(HSeparator.new())
	var room_header := UI.row(room,10)
	room_label = UI.label("",27)
	room_label.name = "OnlineRoomStatus"
	room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_header.add_child(room_label)
	copy_button = UI.button("Копировать код",_copy_room)
	UI.slanted(copy_button)
	room_header.add_child(copy_button)

	status_label = UI.label("",18,UI.SECONDARY)
	status_label.name = "OnlineStatus"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 46
	room.add_child(status_label)
	if app.has_method("_friends"):
		var friends := UI.button("Друзья",func():app._friends())
		friends.name="LobbyFriends"
		room.add_child(friends)
		var update := func():
			var total: int = app.social.count()
			friends.text="Друзья   ·   %d в сети" % app.social.online() if app.social.registered() else "Друзья и приглашения"
			if total: friends.text+="     •     Новых  %d" % total
		app.social.changed.connect(update)
		friends.tree_exiting.connect(func():
			if is_instance_valid(app.social) and app.social.changed.is_connected(update):app.social.changed.disconnect(update),CONNECT_ONE_SHOT)
		update.call()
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
	invite_entry.add_child(UI.label("Код от друга",18,UI.SECONDARY))
	var connection := UI.row(invite_entry,9)
	room_edit = LineEdit.new()
	room_edit.name = "OnlineRoom"
	room_edit.max_length = 8
	room_edit.placeholder_text = "Введи код"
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
	browser_section.add_child(UI.label("Открытые комнаты",17,UI.SECONDARY))
	var browser_row := UI.row(browser_section,10)
	rooms_select = OptionButton.new()
	rooms_select.name = "OnlineRooms"
	rooms_select.fit_to_longest_item=false
	rooms_select.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	rooms_select.custom_minimum_size=Vector2(230,49)
	rooms_select.accessibility_name = "Найденные комнаты"
	rooms_select.item_selected.connect(_choose_room)
	rooms_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser_row.add_child(rooms_select)
	var refresh := UI.button("Обновить список",_refresh)
	refresh.name = "OnlineRefresh"
	browser_row.add_child(refresh)

	var server_options := CheckButton.new()
	server_options.text = "Указать сервер вручную"
	server_options.tooltip_text="Оставь выключенным для автоматического подключения и приглашений"
	content.add_child(server_options)
	var address := UI.column(content,4)
	server_edit = LineEdit.new()
	server_edit.name = "OnlineServer"
	server_edit.text = str(session.config.get("server_url",Session.DEFAULT_URL))
	server_edit.placeholder_text = "Автоматически · MOTERRAIN / Render"
	_field(address,"Адрес подключения",server_edit)
	server_options.button_pressed = not server_edit.text.is_empty()
	address.visible = server_options.button_pressed
	server_options.toggled.connect(func(expanded: bool):
		address.visible = expanded
		if expanded:
			server_edit.grab_focus.call_deferred()
		else:
			server_edit.clear())

	app.dialog("Заезд с друзьями",scroll)
	if is_instance_valid(app.popup):
		app.popup.set_meta("lobby_controller",self)
	session.status_changed.connect(_render_status)
	session.roster_changed.connect(_render_roster)
	session.rooms_changed.connect(_render_rooms)
	_render_status(session.status)
	_render_roster(session.roster)
	_render_rooms(session.rooms)
	if is_instance_valid(mode_select) and not mode_select.disabled:mode_select.grab_focus()
	elif start_button.visible and not start_button.disabled:start_button.grab_focus()

func _access_changed():
	if is_instance_valid(car_select) and session.role.is_empty():_cars()

func _cars():
	var chosen:String=session.config.get("car_id",app.selected_car) if not session.role.is_empty() else app.selected_car
	if car_select.selected>=0:chosen=car_select.get_item_metadata(car_select.selected)
	car_select.clear()
	for spec in app.catalog.cars:
		if mode_valley and spec.id not in app.profile.data.ownedCars:continue
		car_select.add_item(spec.name)
		car_select.set_item_metadata(car_select.item_count-1,spec.id)
		if spec.id==chosen:car_select.select(car_select.item_count-1)
	if session.entitlement and session.entitlement.available():
		car_select.add_item("Traccia  ·  T0%d"%session.entitlement.seat)
		car_select.set_item_metadata(car_select.item_count-1,"traccia")
		if chosen=="traccia":car_select.select(car_select.item_count-1)
	_show_selected()

func _choose_map(id:String):
	for i in mode_select.item_count:
		if mode_select.get_item_metadata(i)==id:
			map_id=id
			mode_valley=i==0
			mode_select.select(i)
			return

func _mode(index:int):
	_choose_map(mode_select.get_item_metadata(index))
	_cars()
	_render_status(session.status)

func _site()->String:
	if session.valley and session.net:return session.net.location
	if is_instance_valid(place_select) and place_select.selected>=0:return place_select.get_item_metadata(place_select.selected)
	if app.get("valley_nav") and app.get("screen")=="valley":return app.valley_nav.chosen
	return "factory"

func _copy_room() -> void:
	if session.room.is_empty():
		return
	DisplayServer.clipboard_set(session.room)
	copy_button.text = "Код скопирован"

func _config() -> Dictionary:
	var track:Dictionary=app.track()
	for course in app.catalog.tracks:
		if course.id==map_id:track=course
	var mode:String="roam" if mode_valley else track.get("mode","circuit")
	var chosen:String=car_select.get_item_metadata(car_select.selected)
	return {"server_url":server_edit.text.strip_edges(),"name":name_edit.text.strip_edges() if not name_edit.text.strip_edges().is_empty() else "Пилот",
		"sync_grid":app.has_method("start_online_race"),"room":room_edit.text.strip_edges().to_upper(),"car_id":chosen,"paint":app.paint_index(chosen) if app.has_method("paint_index") else 0,"style":app.style_index(chosen) if app.has_method("style_index") else 0,"host_plays":host_plays.button_pressed,
		"track_id":"blackstone-valley" if mode_valley else track.id,"mode":mode,"site":_site(),"laps":app.laps,"opponents":0 if mode=="drag" else app.opponents,"difficulty":app.difficulty,"transmission":app.transmission}

func _create() -> void:
	var options := _config()
	if not planned_friend.is_empty() and not options.server_url.is_empty():
		app.notify("Для приглашения друга оставь автоматический выбор сервера.")
		return
	# Creating always picks a fresh invite code; joining uses the entered code.
	options.room=""
	if session.host(options) and not planned_friend.is_empty():
		app.social.schedule_invite(session,planned_friend)
		planned_friend={}
		create_button.text="Создать комнату"
		create_button.get_parent().get_node("PlannedFriend").queue_free()
	room_edit.text=session.room
	_render_status(session.status)

func join_invite(code:String, venue:String) -> void:
	# Invitations carry a room id, never a remote URL. Both trusted relays
	# remain eligible, including after a handoff to another host.
	server_edit.clear()
	_choose_map("blackstone-valley" if code.begins_with("V-") else venue)
	_cars()
	room_edit.text=code
	if session.entitlement and session.entitlement.available():
		# The limited car only exists in the network selector. Keep the
		# invite filled in and let its owner select a car before joining.
		car_select.select(car_select.item_count-1)
		_show_selected()
		join_button.grab_focus()
		app.notify("Выбери машину и нажми «Войти по коду». Код уже введён.")
		return
	_join()

func _join() -> void:
	var invite:=room_edit.text.strip_edges().to_upper()
	if is_instance_valid(mode_select) and mode_valley!=invite.begins_with("V-"):
		_mode(0 if invite.begins_with("V-") else 1)
	if car_select.selected<0:return
	session.join(_config())
	_render_status(session.status)

func _refresh() -> void:
	session.refresh_rooms(server_edit.text.strip_edges())

func _choose_room(index: int) -> void:
	var code := str(rooms_select.get_item_metadata(index))
	if not code.is_empty(): room_edit.text=code
	if not code.is_empty():join_button.grab_focus()

func _start() -> void:
	session.start()

func _leave() -> void:
	if app.has_method("request_room_exit"):app.request_room_exit(_finish_leave)
	else:_finish_leave()

func _finish_leave() -> void:
	session.leave()
	_render_status("off")
	_render_roster({})

func _render_status(value: String) -> void:
	if not is_instance_valid(status_label): return
	var messages := {"owner-required":"Для Traccia нужны профиль владельца и автоматический сервер.","off":"Создай комнату или введи код приглашения.","connecting":"Подключение к серверу…","joining":"Получаем состав участников…","waiting":"Ожидаем старт хоста.",
		"countdown":"Стартовая последовательность…","racing":"Гонка идёт","paused":"Гонка на паузе","finished":"Заезд завершён","retry":"Связь прервана. Подключаемся снова…",
		"waiting-for-host":"Ждём кадры от хоста…","host-gone":"Восстанавливаем связь с комнатой…","room-full":"В комнате уже восемь пилотов.","drag-duel":"Драг-комната занята: в дуэли участвуют два пилота.",
		"refused":"Сервер отклонил подключение. Проверь код комнаты.","bad-url":"Укажи адрес сервера ws:// или wss://.","closed":"Соединение закрыто.","invalid-room":"Введи код комнаты.","browse-failed":"Не удалось получить список комнат.","browse-timeout":"Сервер не ответил на запрос комнат.","missing-catalog":"Не удалось загрузить машины и трассы."}
	messages["convoy-full"]="В долине уже четыре пилота."
	messages["wrong-version"]="Проверь код комнаты и обнови игру у обоих пилотов."
	messages["connecting"]="Ищем комнату по коду…" if session.role=="client" else "Проверяем связь с серверами…"
	if not session.config.get("server_url","").is_empty():messages["connecting"]="Подключаемся к выбранному серверу…"
	if value=="retry" and session.config.get("server_url","").is_empty():messages["retry"]="Связь прервалась. Ищем доступный сервер…"
	if mode_valley:
		messages["waiting"]="Ждём выезда ведущего. Карта откроется автоматически."
		messages["racing"]="Открываем Blackstone Valley…"
	status_label.text=str(messages.get(value,value))
	if value in ["refused","bad-url"] and not session.error_text.is_empty(): status_label.text=session.error_text
	if value=="waiting" and session.role=="host": status_label.text="Комната открыта. Пригласи пилотов и начни гонку."
	if mode_valley and value=="waiting" and session.role=="host":status_label.text="Приглашай друзей. К поездке можно присоединиться и после выезда."
	if mode_valley and value=="waiting" and session.role=="client" and not session.connected:status_label.text="Комната пока недоступна. Проверь код. Повторяем подключение…"
	var has_room: bool = not session.role.is_empty() and (session.connected or value in ["connecting","joining","waiting","retry","waiting-for-host","countdown","racing","paused","finished"])
	trip_heading.text="Твой экипаж" if has_room else "Создать комнату"
	room_label.text = "Комната "+session.room if has_room and not session.room.is_empty() else "Войти в комнату"
	status_label.visible = value != "off"
	invite_entry.visible = not has_room
	browser_section.visible = not has_room
	roster_list.visible = has_room
	room_actions.visible = has_room
	copy_button.visible = has_room and not session.room.is_empty()
	if not copy_button.visible: copy_button.text = "Копировать код"
	start_button.disabled=session.role!="host" or not session.connected or session.race==null or session.race.cars.is_empty() or session.race.state not in ["idle","finished"]
	if not mode_valley and session.net and session.net.get("dedicated")==true and session.net.roster.is_empty():start_button.disabled=true
	if mode_valley:start_button.disabled=session.role!="host" or not session.connected or session.net==null or session.net.pilots.is_empty()
	start_button.text="Выехать в долину" if mode_valley else "Начать гонку"
	start_button.visible=session.role=="host"
	leave_button.disabled=session.role.is_empty()
	var locked:bool=has_room and value!="waiting-for-host"
	if is_instance_valid(mode_select):
		mode_select.disabled=locked
		host_plays.visible=not mode_valley
		map_hint.visible=mode_valley and not has_room
		map_hint.text="До 4 пилотов. Каждый едет на своей машине."
		place_box.visible=mode_valley
		place_select.disabled=locked
		if session.valley and session.net:
			for i in place_select.item_count:
				if place_select.get_item_metadata(i)==session.net.location:place_select.select(i)
	create_button.disabled=locked or car_select.selected<0
	join_button.disabled=locked
	car_select.disabled=locked
	host_plays.disabled=locked

func _render_roster(value: Dictionary) -> void:
	if not is_instance_valid(roster_list): return
	if is_instance_valid(mode_select) and session.role=="client" and not value.is_empty():
		_choose_map("blackstone-valley" if session.valley else value.get("g",{}).get("tk",map_id))
	roster_list.clear()
	for entry in value.get("s",[]):
		var car_name := str(entry.get("c",""))
		for spec in app.catalog.cars:
			if spec.id==car_name:
				car_name=spec.name
				break
		if car_name=="traccia":car_name="Traccia · T0%d"%int(entry.get("owner",0))
		var kind := "ИИ" if entry.get("k","")=="a" else "пилот"
		roster_list.add_item(str(entry.get("n","Пилот"))+" · "+car_name+" · "+kind)
	if roster_list.item_count == 0:
		roster_list.add_item("Участников пока нет",null,false)
		roster_list.set_item_custom_fg_color(0,UI.SECONDARY)
	_render_status(session.status)

func _render_rooms(values: Array) -> void:
	if not is_instance_valid(rooms_select): return
	rooms_select.clear()
	rooms_select.add_item("Обнови список" if values.is_empty() else "Выбери комнату")
	rooms_select.set_item_metadata(0,"")
	for room_data in values:
		var code := str(room_data.get("code",room_data.get("room","")))
		rooms_select.add_item(str(room_data.get("title",code))+" · "+code+" · "+str(room_data.get("players",0)))
		rooms_select.set_item_metadata(rooms_select.item_count-1,code)
