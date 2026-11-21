extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")

const CATEGORIES = [["Управление","controls"],["Графика","graphics"],["Звук","audio"],["Интерфейс","hud"]]

static func build(app,parent: Control,category: String = "controls") -> void:
	UI.place(UI.label("ПАРАМЕТРЫ ИГРЫ",19,UI.GOLD),parent,Rect2(70,122,780,28))
	UI.place(UI.label("Настройки",60),parent,Rect2(68,151,950,78))
	UI.rule(parent,Rect2(70,247,1780,1))
	var title := ""
	for index in CATEGORIES.size():
		var entry: Array = CATEGORIES[index]
		var choice := UI.button(entry[0],_change_category.bind(app,parent,entry[1]))
		var active: bool = entry[1]==category
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.add_theme_stylebox_override("normal",UI.box(Color("292c27") if active else Color.TRANSPARENT))
		choice.add_theme_color_override("font_color",UI.WHITE if active else UI.MUTED)
		UI.place(choice,parent,Rect2(70,278+index*67,318,59))
		if active:
			title = entry[0]
			UI.rule(parent,Rect2(70,278+index*67,3,59),UI.GOLD)
	UI.rule(parent,Rect2(70,622,318,1))
	var transfer := UI.button("Импорт / экспорт сохранения",app._save_transfer)
	transfer.add_theme_font_size_override("font_size",18)
	UI.place(transfer,parent,Rect2(70,641,318,54))
	UI.rule(parent,Rect2(417,276,1,736))
	UI.place(UI.label(title,43),parent,Rect2(461,272,1100,62))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,parent,Rect2(463,361,1387,651))
	var fields := UI.column(scroll,12)
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if category == "audio":
		var split := UI.row(fields,36)
		var mix := UI.column(split,10)
		mix.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mix.set_meta("mixer",true)
		mix.add_child(UI.label("Микшер",25))
		_audio_levels(app,mix)
		var output := UI.column(split,16)
		output.custom_minimum_size.x = 480
		output.set_meta("stacked",true)
		output.add_child(UI.label("Воспроизведение",25))
		_audio_output(app,output)
	else:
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
			_audio_levels(app,column)
			_audio_output(app,column)
		"hud":
			_select(app,column,"Информация в гонке","hud",[["full","Полная"],["compact","Компактная"],["minimal","Минимальная"]])
			_slider(app,column,"Размер интерфейса гонки","hud_scale",0.8,1.3,0.05)
			_toggle(app,column,"Карта трассы","map")
			_toggle(app,column,"Гоночные уведомления","notices")
			_toggle(app,column,"Уменьшить движение интерфейса","reduced_motion")

static func _audio_levels(app,column: VBoxContainer) -> void:
	_slider(app,column,"Общая громкость","master",0,1,0.01)
	for bus in [["engine","Двигатель"],["rivals","Соперники"],["gearbox","Трансмиссия"],["tyres","Шины и дорога"],["impact","Удары"],["ambient","Окружение"],["ui","Интерфейс"]]:
		_slider(app,column,bus[1],bus[0],0,1,0.01)

static func _audio_output(app,column: VBoxContainer) -> void:
	_select(app,column,"Качество звука","audio_quality",[["low","Низкое"],["medium","Среднее"],["high","Высокое"],["auto","Автоматически"]])
	_select(app,column,"Устройство прослушивания","audio_output",[["headphones","Наушники"],["speakers","Колонки"],["mono","Моно"]])
	_select(app,column,"Динамический диапазон","audio_range",[["full","Полный"],["night","Ночной"]])
	_select(app,column,"Звуковой профиль","audio_preset",[["standard","Стандартный"],["competitive","Соревнование"],["cinema","Кино"]])

static func _field(parent: Node,title: String) -> BoxContainer:
	var divider := ColorRect.new()
	divider.color = UI.LINE
	divider.custom_minimum_size.y = 1
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(divider)
	var row: BoxContainer
	if parent.has_meta("stacked"):
		row = UI.column(parent,5)
	else:
		row = UI.row(parent,20)
	var label := UI.label(title,21,UI.WHITE)
	label.custom_minimum_size = Vector2(176 if parent.has_meta("mixer") or parent.has_meta("stacked") else 305,32)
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
	slider.custom_minimum_size = Vector2(280,38)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := UI.label("%d%%" % roundi(slider.value*100),20)
	value.custom_minimum_size.x = 60
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(amount: float):value.text="%d%%" % roundi(amount*100);app.set_setting(key,amount))

static func _toggle(app,parent: Node,title: String,key: String) -> void:
	var row := _field(parent,title)
	var toggle := CheckButton.new()
	toggle.tooltip_text = title
	toggle.accessibility_name = title
	toggle.button_pressed = bool(app.settings.get(key,false))
	toggle.custom_minimum_size.y = 46
	toggle.toggled.connect(func(value: bool):app.set_setting(key,value))
	row.add_child(toggle)
