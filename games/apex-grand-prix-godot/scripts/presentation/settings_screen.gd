extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")

static func build(app,parent: Control) -> void:
	UI.place(UI.label("НАСТРОЙКИ",25,UI.MUTED),parent,Rect2(70,150,900,42))
	UI.place(UI.label("Твоя игра. Твои настройки.",54),parent,Rect2(66,203,1500,80))
	var panel := PanelContainer.new()
	UI.place(panel,parent,Rect2(70,325,1210,690))
	build_controls(app,UI.column(panel,16),1100)

static func build_controls(app,parent: Node,width: float = 820) -> void:
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(width,540)
	parent.add_child(tabs)
	for category in [["Управление","controls"],["Графика","graphics"],["Звук","audio"],["Интерфейс","hud"]]:
		var scroll := ScrollContainer.new()
		scroll.name = category[0]
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var column := UI.column(scroll,22)
		column.custom_minimum_size.x = width-38
		match category[1]:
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
	parent.add_child(UI.button("Импорт / экспорт сохранения",app._save_transfer))

static func _field(parent: Node,title: String) -> HBoxContainer:
	var row := UI.row(parent,20)
	var label := UI.label(title,22,UI.MUTED)
	label.custom_minimum_size = Vector2(430,45)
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
