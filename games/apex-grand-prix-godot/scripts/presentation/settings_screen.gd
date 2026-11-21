extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")

const CATEGORIES = [["Управление","controls"],["Графика","graphics"],["Звук","audio"],["Интерфейс","hud"]]

static func build(app,parent: Control,category: String = "controls") -> void:
	UI.place(UI.label("ПАРАМЕТРЫ ИГРЫ",20,UI.GOLD),parent,Rect2(70,120,900,36))
	UI.place(UI.label("Настройки",62),parent,Rect2(67,162,1100,86))
	for index in CATEGORIES.size():
		var entry: Array = CATEGORIES[index]
		var choice := UI.button(entry[0],_change_category.bind(app,parent,entry[1]))
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if entry[1]==category:
			choice.add_theme_stylebox_override("normal",UI.selected_box())
			choice.add_theme_color_override("font_color",UI.GOLD)
		UI.place(choice,parent,Rect2(70,286+index*76,383,62))
	UI.place(UI.button("Импорт / экспорт сохранения",app._save_transfer),parent,Rect2(70,714,383,62))
	var panel := PanelContainer.new()
	UI.place(panel,parent,Rect2(490,285,1358,720))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var fields := UI.column(scroll,22)
	fields.custom_minimum_size.x = 1250
	var title: String = ""
	for entry in CATEGORIES:
		if entry[1]==category: title = entry[0]
	fields.add_child(UI.label(title,35))
	_category_controls(app,fields,category)

static func _change_category(app,parent: Control,category: String) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
	build(app,parent,category)

static func build_controls(app,parent: Node,width: float = 820) -> void:
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(width,565 if width>900 else 490)
	parent.add_child(tabs)
	for category in CATEGORIES:
		var scroll := ScrollContainer.new()
		scroll.name = category[0]
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var column := UI.column(scroll,22)
		column.custom_minimum_size.x = width-54
		_category_controls(app,column,category[1])
	parent.add_child(UI.button("Импорт / экспорт сохранения",app._save_transfer))

static func _category_controls(app,column: VBoxContainer,category: String) -> void:
	match category:
		"controls":
			_select(app,column,"Коробка передач","transmission",[["auto","Автомат"],["manual","Механика"]])
			_select(app,column,"Камера","camera",[["chase","Сзади"],["cockpit","Салон"],["hood","Капот"],["tv","ТВ-камера"]])
			_toggle(app,column,"Показывать сенсорное управление","touch")
			_select(app,column,"Сенсорный руль","touch_style",[["buttons","Кнопки"],["wheel","Руль"]])
			column.add_child(UI.button("Справочник управления",app._controls))
		"graphics":
			_select(app,column,"Качество графики","quality",[["low","Низкое"],["medium","Среднее"],["high","Высокое"],["cinematic","Кинематографическое"]])
			_select(app,column,"Частота кадров","fps",[[30,"30 FPS"],[60,"60 FPS"],[0,"По частоте монитора"]])
			_toggle(app,column,"Автоматически снижать нагрузку при падении FPS","adaptive")
			_select(app,column,"Режим окна","window_mode",[["window","Оконный"],["fullscreen","Полный экран"]])
			_toggle(app,column,"Вертикальная синхронизация","vsync")
		"audio":
			_slider(app,column,"Общая громкость","master",0,1,0.01)
			for bus in [["engine","Двигатель"],["rivals","Соперники"],["gearbox","Трансмиссия"],["tyres","Шины и дорога"],["impact","Удары"],["ambient","Окружение"],["ui","Интерфейс"]]:
				_slider(app,column,bus[1],bus[0],0,1,0.01)
			_select(app,column,"Качество звука","audio_quality",[["low","Низкое"],["medium","Среднее"],["high","Высокое"],["auto","Автоматически"]])
			_select(app,column,"Устройство прослушивания","audio_output",[["headphones","Наушники"],["speakers","Колонки"],["mono","Моно"]])
			_select(app,column,"Динамический диапазон","audio_range",[["full","Полный"],["night","Ночной"]])
			_select(app,column,"Звуковой профиль","audio_preset",[["standard","Стандартный"],["competitive","Соревнование"],["cinema","Кино"]])
		"hud":
			_select(app,column,"Информация в гонке","hud",[["full","Полная"],["compact","Компактная"],["minimal","Минимальная"]])
			_slider(app,column,"Размер интерфейса гонки","hud_scale",0.8,1.3,0.05)
			_toggle(app,column,"Карта трассы","map")
			_toggle(app,column,"Гоночные уведомления","notices")
			_toggle(app,column,"Уменьшить движение интерфейса","reduced_motion")

static func _field(parent: Node,title: String) -> HBoxContainer:
	var row := UI.row(parent,20)
	var label := UI.label(title,22,UI.MUTED)
	label.custom_minimum_size = Vector2(430,45)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row

static func _select(app,parent: Node,title: String,key: String,values: Array) -> void:
	var row := _field(parent,title)
	var selector := OptionButton.new()
	selector.custom_minimum_size = Vector2(340,48)
	for index in values.size():
		selector.add_item(values[index][1])
		selector.set_item_metadata(index,values[index][0])
		if app.settings.get(key,values[0][0]) == values[index][0]:
			selector.select(index)
	row.add_child(selector)
	selector.item_selected.connect(func(index: int):app.set_setting(key,selector.get_item_metadata(index)))

static func _slider(app,parent: Node,title: String,key: String,minimum: float,maximum: float,step: float) -> void:
	var row := _field(parent,title)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = float(app.settings.get(key,1.0))
	slider.custom_minimum_size = Vector2(290,38)
	row.add_child(slider)
	var value := UI.label("%d%%" % roundi(slider.value*100),20)
	row.add_child(value)
	slider.value_changed.connect(func(amount: float):value.text="%d%%" % roundi(amount*100);app.set_setting(key,amount))

static func _toggle(app,parent: Node,title: String,key: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = title
	toggle.button_pressed = bool(app.settings.get(key,false))
	toggle.custom_minimum_size.y = 46
	toggle.toggled.connect(func(value: bool):app.set_setting(key,value))
	parent.add_child(toggle)
