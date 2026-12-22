extends Control
## One menu shared by the native launchers and standalone packages.
const UI = preload("res://scripts/presentation/ui.gd")
const Career = preload("res://scripts/domain/native_career.gd")
const PALE := Color("485260")
const BORDER := Color("c8cdd8")
var app
var status_line: Label
var version_line: Label
var update_action: Button
var saved_line: Label

static func frame_car(world, id: String) -> void:
	var bounds: Dictionary = world.car_manifest.get(id,{}).get("bounds",{})
	var length := float(bounds.get("max",[0,1.5,2.2])[2])-float(bounds.get("min",[0,1.5,-2.2])[2])
	var roof := float(bounds.get("max",[0,1.5,2.2])[1])
	world.distance = maxf(6.8,length*1.75)
	world.height = 1.33
	world.orbit = -.72
	world.camera_target = Vector3(0,roof*.48,0)
	world.orbit_offset = Vector2(-world.distance*.19,-.17)
	world._camera_pose()

func _label(value: String, rect: Rect2, points: int, tint: Color = UI.TEXT, weight: int = 530, right := false) -> Label:
	var label := UI.label(value,points,tint)
	label.add_theme_font_override("font",UI.font(weight))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	if right: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(label,self,rect)
	return label

func _action(id: String, caption: String, icon: String, rect: Rect2, method: Callable, flat := false) -> Button:
	var item := UI.button(caption,method)
	item.name = id
	item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.add_theme_font_size_override("font_size",22)
	for state in ["normal","hover","pressed","focus","disabled"]:
		var fill := UI.PANEL
		if flat: fill = Color.TRANSPARENT
		if state == "hover" or state == "pressed": fill = UI.HOVER
		var box := UI.box(fill,Color.TRANSPARENT if flat else BORDER,12)
		if state == "focus":
			box = UI.box(Color.TRANSPARENT,UI.PRIMARY,12,2)
			box.draw_center = false
		box.content_margin_left = 60
		box.content_margin_right = 13
		item.add_theme_stylebox_override(state,box)
	UI.glyph(item,icon,Rect2(21,(rect.size.y-25)*.5,25,25),PALE)
	UI.place(item,self,rect)
	return item

func build(owner_app) -> void:
	app = owner_app
	name = "StartMenu"
	size = Vector2(1920,1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.rule(self,Rect2(0,0,1920,1080),UI.PANEL)
	app._picture(self,"res://assets/brand/logo.png",Rect2(86,54,332,77))
	version_line = _label("",Rect2(901,55,616,32),21,UI.TEXT,650,true)
	status_line = _label("",Rect2(786,91,731,40),19,PALE,490,true)
	status_line.name = "VersionStatus"
	update_action = _action("CheckUpdates","","refresh",Rect2(1546,59,290,67),_update)
	update_action.add_theme_font_size_override("font_size",19)
	app.updates.changed.connect(_refresh)
	_refresh()
	_pilot()
	var proceed := UI.button("К машине",app.show_screen.bind("home"),true)
	proceed.name = "Continue"
	proceed.alignment = HORIZONTAL_ALIGNMENT_LEFT
	proceed.add_theme_font_size_override("font_size",32)
	proceed.add_theme_font_override("font",UI.font(760))
	UI.slanted(proceed,true)
	UI.place(proceed,self,Rect2(88,539,536,86))
	_label(str(app.car().name),Rect2(91,485,532,40),22,UI.PRIMARY,650)
	UI.glyph(proceed,"arrow",Rect2(464,25,42,42),UI.ON_PRIMARY)

	_action("Players","Профили","friends",Rect2(88,644,259,66),app._accounts)
	_action("SavePlayer","Сохранить","save",Rect2(365,644,259,66),_save)
	saved_line = _label("",Rect2(90,720,564,39),18,PALE)
	saved_line.name = "SaveStatus"
	_saved_at()
	_action("Backup","Сохранение и перенос","save",Rect2(70,796,551,62),app._save_transfer,true)
	_action("QuitGame","Выйти из игры","power",Rect2(70,938,551,62),_confirm.bind(false),true)
	UI.rule(self,Rect2(677,181,1,811),BORDER)
	UI.place(UI.title("Все разделы",52),self,Rect2(736,164,535,85))
	var routes=preload("res://scripts/presentation/menu_routes.gd")
	var search:=_action("Find","Поиск по меню        Ctrl + K","search",Rect2(1390,170,445,62),routes.search.bind(app))
	search.add_theme_font_size_override("font_size",21)
	var columns:=[
		["Заезды",["race","HomePrepareRace","Трасса, круги и практика"],["season","Career","Этапы, очки и награды"],["valley","FreeDrive","Blackstone Valley"],["online","HomeOnline","Создать комнату или войти"],["friends","Friends","Приглашения и заявки"]],
		["Автомобиль",["garage","Garage","Коллекция и покупка"],["design","GarageStyle","Цвет кузова и винил"],["tune","Workshop","Настройка узлов"],["bench","Bench","Проверка машины"],["service","Service","Износ и замена деталей"]],
		["Настройки",["controls","Preferences","Камера, руль и коробка"],["bindings","Guide","Клавиатура и геймпад"],["graphics","Display","Качество и частота кадров"],["audio","Audio","Микшер и устройства"],["hud","Interface","Приборы и мини-карта"]]]
	for j in columns.size():
		var x:=735+j*377
		_label(columns[j][0].to_upper(),Rect2(x,276,360,36),18,UI.PRIMARY,720)
		UI.rule(self,Rect2(x,330,346,1),BORDER)
		UI.rule(self,Rect2(x,329,46,3),UI.PRIMARY)
		for i in range(1,columns[j].size()):
			var link:Array=columns[j][i]
			var route:Array=routes.ITEMS.filter(func(r):return r[0]==link[0])[0]
			var action:=UI.button("",routes.go.bind(app,link[0]))
			action.name=link[1]
			action.accessibility_name=route[1]
			UI.row_action(action,"",false,109)
			var y:=341+(i-1)*131
			UI.place(action,self,Rect2(x-10,y,360,109))
			UI.glyph(action,route[4],Rect2(11,21,32,32))
			app._menu_text(action,route[1],Rect2(58,19,300,42),23,UI.TEXT,685)
			app._menu_text(action,link[2],Rect2(58,63,302,35),18,PALE)
			UI.rule(self,Rect2(x,y+118,346,1),BORDER)
	proceed.focus_neighbor_bottom = proceed.get_path_to(get_node("FreeDrive"))
	get_node("FreeDrive").focus_neighbor_top = get_node("FreeDrive").get_path_to(proceed)
	proceed.grab_focus()

func _pilot() -> void:
	var data: Dictionary = app.profile.data
	var progress := Career.xp_progress(data.xp)
	app._car_stripes(self,Vector2(89,183),20)
	_label("ПРОФИЛЬ ПИЛОТА",Rect2(133,176,300,34),18,UI.PRIMARY,700)
	var nick: String = app.accounts.display_name()
	var champion_medal: Dictionary = app.career.champion_medal()
	var name_rect := Rect2(84,217,553,101)
	var available_width := 536.0
	if not champion_medal.is_empty():
		UI.glyph(self,"champion",Rect2(87,254,28,28),Color("e9c47d"))
		name_rect = Rect2(123,217,514,101)
		available_width = 496.0
	var title := _label(nick,name_rect,76,UI.TEXT,805)
	var font_size := 76
	while font_size > 34 and title.get_theme_font("font").get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > available_width:
		font_size -= 2
	if title.get_theme_font("font").get_string_size(nick,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > available_width:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.max_lines_visible = 2
		title.add_theme_constant_override("line_spacing",-2)
	title.add_theme_font_size_override("font_size",font_size)
	title.name = "ActivePilot"
	_label("Уровень %d" % progress.level,Rect2(89,331,214,36),23,UI.TEXT,640)
	_label(UI.pilot_level_hint(progress,data.xp),Rect2(293,331,331,36),19,PALE,500,true)
	UI.rule(self,Rect2(89,382,534,5),Color("dce1ea"))
	var fraction := UI.pilot_level_fraction(progress)
	if fraction>0.0: UI.rule(self,Rect2(89,382,534*fraction,5),UI.PRIMARY)
	var stats := [["Заезды",str(int(data.races))],["Победы",str(int(data.wins))],["Баланс",UI.money(data.credits)]]
	for i in stats.size():
		var x := 88 + i*170
		_label(stats[i][0],Rect2(x,412,142,28),18,PALE,510)
		_label(stats[i][1],Rect2(x,441,218 if i==2 else 142,44),29,UI.TEXT,650)
		if i: UI.rule(self,Rect2(x-24,420,1,58),BORDER)

func _saved_at() -> void:
	if not app.save_readable or not app.accounts.readable:
		saved_line.text = "Ошибка чтения профиля. Проверьте резервную копию"
	elif FileAccess.file_exists(app.profile.path):
		var stamp := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(app.profile.path)+int(Time.get_time_zone_from_system().bias)*60)
		saved_line.text = "Последнее сохранение    %02d.%02d.%d    %02d:%02d" % [stamp.day,stamp.month,stamp.year,stamp.hour,stamp.minute]
	else:
		saved_line.text = "Прогресс сохраняется на этом устройстве"

func _save() -> void:
	if app._save_player():
		_saved_at()
		app.notify("Профиль «%s» сохранён" % app.accounts.display_name())

func _refresh() -> void:
	var updates = app.updates
	var source: String = "Релизы GitHub" if updates.directory.is_empty() else "main  ·  "+str(updates.running)
	if updates.apex_channel:
		source = "MOTERRAIN" if updates.running.is_empty() else "MOTERRAIN  ·  "+str(updates.running)
	if updates.state == "local":
		source = "Локальная сборка"
		update_action.hide()
		version_line.position.x = 1200
		status_line.position.x = 1085
	version_line.text = "Версия %s     /     %s" % [updates.version,source]
	status_line.text = updates.description()
	var color := PALE
	if updates.state in ["ready","available","current","release"]: color = UI.PRIMARY
	if updates.state in ["failed","offline","blocked","busy","invalid","limited","readonly","activation_failed"]: color = Color("9d4c02")
	status_line.add_theme_color_override("font_color",color)
	update_action.text = updates.caption()
	update_action.disabled = updates.state in updates.BUSY
	update_action.tooltip_text = status_line.text
	var active: bool = updates.state in ["ready","available","release"]
	var face := update_action.get_theme_stylebox("normal") as StyleBoxFlat
	face.bg_color = Color("d4dff8") if active else UI.PANEL
	face.border_color = UI.PRIMARY if active else BORDER

func _update() -> void:
	if app.updates.state == "ready":
		_confirm(true)
	else:
		app.updates.request()

func _confirm(restart: bool, discard := false) -> void:
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(660,124)
	content.add_theme_constant_override("separation",24)
	var text := "Сохраним прогресс и настройки пилота «%s»." % app.accounts.display_name()
	if restart: text += " После перезапуска откроется версия %s." % app.updates.target
	if discard: text = "Сохранить профиль не удалось. При выходе последние изменения будут потеряны."
	var message := UI.label(text,23,PALE)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	var row := UI.row(content,18)
	var cancel := UI.button("Отмена",app._close_dialog)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cancel)
	var caption := "Сохранить и перезапустить" if restart else "Сохранить и выйти"
	var accept := UI.button("Выйти без сохранения" if discard else caption,get_tree().quit if discard else _finish.bind(restart),not discard)
	accept.custom_minimum_size = Vector2(396,60)
	accept.name = "ConfirmRestart" if restart else ("DiscardQuit" if discard else "ConfirmQuit")
	row.add_child(accept)
	app.dialog("Запустить обновление?" if restart else "Выйти из игры?",content,Vector2(854,378 if restart else 328))
	cancel.grab_focus()

func _finish(restart: bool) -> void:
	if not app._save_player():
		if not restart: _confirm(false,true)
		return
	if restart and not app.updates.restart_after_exit():
		app.notify("Не удалось перезапустить игру. Откройте её через ярлык MOTERRAIN.")
		return
	get_tree().quit()
