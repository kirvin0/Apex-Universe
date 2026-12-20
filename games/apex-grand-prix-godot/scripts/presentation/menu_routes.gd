extends RefCounted
## One catalogue for the menu directory and keyboard search. Only navigation
## is exposed here. Purchases, joining and starting still use their own screens.
const UI = preload("res://scripts/presentation/ui.gd")
const ITEMS = [
	["race","Гонка на трассе","Заезды","круги драг сложность практика соперники гонки","races"],
	["season","Карьера","Заезды","чемпионат следующий этап очки","career"],
	["valley","Открытый мир","Заезды","blackstone valley долина карта старт свободная езда","valley"],
	["online","Заезд с друзьями","Заезды","комнаты создать войти по коду онлайн сеть кооп","friends"],
	["garage","Все машины","Автомобиль","гараж машины купить авто коллекция","vehicle"],
	["design","Внешний вид","Автомобиль","ливрея цвет покраска винил полосы","aero"],
	["tune","Тюнинг","Автомобиль","двигатель регулировки подвеска коробка шасси тормоза","workshop"],
	["tyres","Давление в шинах","Тюнинг","колеса покрышки","tyres"],
	["service","Сервис","Автомобиль","износ ремонт замена ресурс масло","service"],
	["parts","Детали","Тюнинг","купить запчасти комплект улучшения","engine"],
	["bench","Стенд","Тюнинг","испытания тест замеры мощность","hud"],
	["saved","Наборы","Тюнинг","сохранить настройки загрузить импорт экспорт","save"],
	["inspection","Допуск","Тюнинг","технический осмотр правила","check"],
	["history","История практики","Тюнинг","результаты телеметрия","hud"],
	["events","Календарь заездов","Карьера","чемпионат события этап гонки","races"],
	["leagues","Лиги и призы","Карьера","повышение рейтинг награда трофей","career"],
	["contracts","Контракты","Карьера","спонсоры задачи задания","check"],
	["venues","Медали трасс","Карьера","мастерство рекорды","champion"],
	["profile","Досье пилота","Карьера","статистика результаты победы опыт","hud"],
	["jobs","Задания долины","Открытый мир","миссии работа сложность","locator"],
	["tour","События долины","Открытый мир","испытания серии дрифт","map"],
	["friends","Друзья","Пилот","приглашения заявки знакомые","friends"],
	["accounts","Профили пилотов","Пилот","облако вход код сменить игрока сохранить","home"],
	["transfer","Перенос сохранения","Пилот","импорт экспорт копия прогресс","save"],
	["controls","Управление","Настройки","автомат механика коробка сенсор руль","controls"],
	["bindings","Справочник управления","Настройки","геймпад кнопки клавиши клавиатура мышь","menu"],
	["cabin","Клавиши салона","Настройки","назначить клавиши кнопки бинды","vehicle"],
	["graphics","Экран и графика","Настройки","разрешение fps сглаживание масштаб vulkan renderer directx dx12 opengl fsr","graphics"],
	["detail","Детализация","Графика","текстуры тени качество окружение видимость дым частицы зеркала брызги трава лес следы фар","graphics"],
	["light","Свет и эффекты","Графика","освещение отражения ssao ssil pcss ssr вода","graphics"],
	["audio","Звук","Настройки","громкость микшер динамики наушники проверка","audio"],
	["hud","Интерфейс и камера","Настройки","hud карта миникарта тряска движение приборы","hud"],
	["intro","С чего начать","Игра","новичок начало первая гонка как играть помощь","races"],
	["start","Меню пилота","Игра","обновления сохранить выход версия","menu"]
]

static func go(app,id:String) -> void:
	if app.screen == "race": return
	if is_instance_valid(app.popup):
		if not app.popup.has_meta("navigation"): return
		app._dismiss_dialog()
	match id:
		"race": app._open_free_race()
		"valley","jobs","tour":
			if app.screen!="valley": app.open_valley()
			if app.screen!="valley": return
			var plan = app.body.get_node("ValleyPlan")
			if id=="tour": plan.events()
			else: plan._tab(id=="jobs")
		"online": app._online()
		"garage","design":
			app._open_current_garage(app.screen=="races")
			if id=="design": app._toggle_design()
		"tyres":
			if app.screen!="workshop":app._quick_workshop()
			if app.screen=="workshop":
				if app.workshop.running:
					app.notify("Сначала останови тест на стенде.")
					return
				app.workshop._locate("chassis","pressureF")
		"tune","service","bench","parts","history","inspection","saved":
			if app.screen!="workshop": app._quick_workshop()
			if app.screen=="workshop":
				app.workshop._select_tab("settings" if id=="tune" else id)
		"season","leagues","events","contracts","venues","profile":
			app.career_tab=id
			app.show_screen("career")
			app._focus_body_button("CareerTab_"+id)
		"accounts": app._accounts()
		"friends": app._friends()
		"transfer": app._save_transfer()
		"bindings": app._controls()
		"cabin": app._cabin_keys()
		"intro": app._getting_started()
		"start": app.show_screen("start")
		"controls","graphics","audio","hud","detail","light":
			app.settings_page="graphics" if id in ["detail","light"] else id
			app.graphics_page=id if id in ["detail","light"] else "display"
			app.show_screen("settings")
			app._focus_body_button("SettingsTab_"+app.settings_page)

static func _normal(value:String) -> String:
	return value.strip_edges().to_lower().replace("ё","е").replace("-","")

static func matches(query:String) -> Array:
	var words:=_normal(query).split(" ",false)
	var exact:=[]
	var rest:=[]
	for route in ITEMS:
		var haystack:=_normal(route[1]+" "+route[2]+" "+route[3])
		if not Array(words).all(func(word):return haystack.contains(word)):continue
		if _normal(route[1]).begins_with(_normal(query)):exact.append(route)
		else:rest.append(route)
	return exact+rest

static func search(app) -> void:
	if is_instance_valid(app.popup) or app.screen=="race" or app.canvas.has_node("ValleyEvents"):return
	if app.screen=="workshop" and is_instance_valid(app.workshop):
		if app.workshop.inspection.visible: return
		if app.workshop.running:
			app.notify("Останови тест на стенде, чтобы перейти в другой раздел.")
			return
	var layout:=VBoxContainer.new()
	layout.custom_minimum_size=Vector2(1030,560)
	layout.add_theme_constant_override("separation",18)
	var field:=LineEdit.new()
	field.name="SearchQuery"
	field.placeholder_text="Найти раздел или действие"
	field.clear_button_enabled=true
	field.custom_minimum_size.y=60
	layout.add_child(field)
	var area:=ScrollContainer.new()
	area.follow_focus=true
	area.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	area.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_child(area)
	var rows:=UI.column(area,3)
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var fill:=func(query:String):
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		area.scroll_vertical=0
		for route in matches(query):
			var item:=UI.button(route[1],go.bind(app,route[0]))
			item.name="Jump_"+route[0]
			item.accessibility_name=route[2]+"   "+route[1]
			UI.row_action(item,route[4],false)
			var hint:=UI.label(route[2]+"    →",18,UI.SECONDARY)
			hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			hint.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			UI.place(hint,item,Rect2(600,0,365,60))
			rows.add_child(item)
		if rows.get_child_count()==0:
			rows.add_child(UI.label("Ничего не найдено. Попробуй другое слово.",22,UI.SECONDARY))
	field.text_changed.connect(fill)
	field.text_submitted.connect(func(_query):
		if rows.get_child(0) is Button: rows.get_child(0).pressed.emit())
	field.gui_input.connect(func(event):
		if event.is_action_pressed("ui_down") and rows.get_child(0) is Button:
			field.accept_event()
			rows.get_child(0).grab_focus())
	fill.call("")
	app.dialog("Поиск по меню",layout,Vector2(1180,812))
	app.popup.set_meta("navigation",true)
	field.grab_focus()
