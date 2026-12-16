extends RefCounted

const FrameBudget = preload("res://scripts/presentation/race_frame_budget.gd")
const UI = preload("res://scripts/presentation/ui.gd")

const CATEGORIES = [
	["Управление", "controls", "Коробка, обзор и сенсорный ввод"],
	["Экран и графика", "graphics", "Полный экран, качество и FPS"],
	["Звук", "audio", "Микшер и воспроизведение"],
	["Интерфейс", "hud", "Что видно во время гонки"],
]

static func build(app,parent: Control,category: String = "controls") -> void:
	UI.place(UI.title("Настройки",57),parent,Rect2(52,119,851,80))
	UI.glyph(parent,"check",Rect2(1429,151,23,23),UI.ACCENT)
	var save_status := UI.label("Изменения сохраняются автоматически",18,UI.MUTED)
	save_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(save_status,parent,Rect2(1461,144,395,42))
	var current: Array
	for index in CATEGORIES.size():
		var entry: Array=CATEGORIES[index]
		var active: bool=category==entry[1]
		if active: current=entry
		var choice:=UI.button(entry[0],_change_category.bind(app,parent,entry[1]))
		choice.name="SettingsTab_"+entry[1]
		choice.alignment=HORIZONTAL_ALIGNMENT_LEFT
		UI.segment(choice,active)
		for state in ["normal","hover","pressed","focus"]:
			choice.get_theme_stylebox(state).content_margin_left=82
		choice.add_theme_font_size_override("font_size",23)
		UI.glyph(choice,entry[1],Rect2(27,30,30,30),UI.ACCENT if active else UI.MUTED)
		UI.place(choice,parent,Rect2(56,240+index*105,404,90))
	UI.rule(parent,Rect2(56,690,404,1))
	var transfer := UI.button("Сохранение и перенос   ↗",app._save_transfer)
	transfer.name = "SettingsSaveTransfer"
	UI.place(transfer,parent,Rect2(56,721,404,63))
	var guide := UI.button("Управление и клавиши",app._controls)
	guide.name="SettingsBindings"
	UI.place(guide,parent,Rect2(56,804,404,63))
	UI.place(UI.label(current[0],36),parent,Rect2(513,235,1276,58))
	UI.place(UI.label(current[2],21,UI.MUTED),parent,Rect2(515,296,1272,40))
	var scroll := ScrollContainer.new()
	scroll.name = "SettingsFields"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.place(scroll,parent,Rect2(512,363,1352,585))
	var fields := UI.row(scroll,22)
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_controls(app,fields,category)
	UI.rule(parent,Rect2(56,978,1808,1))
	var tips := {
		"controls":"Во время гонки клавиша C переключает камеры. Параметры управления можно менять в паузе.",
		"graphics":"F11 переключает полный экран. F9 показывает частоту и время кадра в заезде.",
		"audio":"Проверка звучания позволяет послушать выбранную машину до старта.",
		"hud":"Размер и состав приборов применятся к следующему заезду."
	}
	UI.place(UI.label("Esc   ·   Меню" if app.settings_from_start else "Esc   ·   Главная",18,UI.MUTED),parent,Rect2(58,1000,390,44))
	UI.place(UI.label(tips[category],19,UI.MUTED),parent,Rect2(515,1000,1343,44))

static func _change_category(app,parent: Control,category: String) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
	build(app,parent,category)
	var selected := parent.find_child("SettingsTab_"+category,true,false) as Control
	if selected:
		selected.grab_focus()

static func build_controls(app,parent: Node,width: float = 820) -> void:
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(width,565 if width > 900 else 490)
	parent.add_child(tabs)
	for category in CATEGORIES:
		var scroll := ScrollContainer.new()
		scroll.name = category[0]
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		tabs.add_child(scroll)
		var column := UI.column(scroll,16)
		column.custom_minimum_size.x = width-52
		_category_controls(app,column,category[1])
	parent.add_child(UI.button("Сохранение и перенос",app._save_transfer))

static func _group(parent: Node,title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(UI.PANEL,UI.LINE,14)
	style.content_margin_left = 25
	style.content_margin_right = 25
	style.content_margin_top = 24
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var fields := UI.column(panel,12)
	fields.add_child(UI.label(title,28,UI.WHITE))
	return fields

static func _category_controls(app,column: BoxContainer,category: String) -> void:
	match category:
		"controls":
			var driving := _group(column,"Вождение")
			_select(app,driving,"Коробка передач","transmission",[["auto","Автомат"],["manual","Механика"]])
			_select(app,driving,"Камера","camera",[["chase","Сзади"],["cockpit","Салон"],["hood","Капот"],["tv","ТВ-камера"]])
			var touch := _group(column,"Сенсорный экран")
			_toggle(app,touch,"Показывать сенсорное управление","touch")
			_select(app,touch,"Сенсорный руль","touch_style",[["buttons","Кнопки"],["wheel","Руль"]])
			var links := UI.row(driving,16)
			links.add_child(UI.button("Клавиши салона  →",app._cabin_keys))
			var help := UI.button("Справочник управления  →",app._controls)
			help.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			links.add_child(help)
		"graphics":
			var display := _group(column,"Экран")
			_select(app,display,"Режим экрана (F11)","window_mode",[["window","В окне"],["fullscreen","Полный экран"]])
			if FrameBudget.supports_race_pacing():
				_select(app,display,"Вертикальная синхронизация","sync_mode",[["auto","Авто в гонке"],["on","Всегда включена"],["off","Выключена"]])
			else:
				_toggle(app,display,"Вертикальная синхронизация","vsync")
			var performance := _group(column,"Производительность")
			_select(app,performance,"Качество графики","quality",[["low","Низкое"],["medium","Среднее"],["high","Высокое"],["cinematic","Кинематографическое"]])
			_select(app,performance,"Частота кадров","fps",[[30,"30 FPS"],[60,"60 FPS"],[0,"По частоте монитора"]])
			_toggle(app,performance,"Автоматически снижать нагрузку при падении FPS","adaptive")
		"audio":
			_audio_levels(app,_group(column,"Микшер"))
			_audio_output(app,_group(column,"Воспроизведение"))
		"hud":
			var display := _group(column,"Во время гонки")
			_select(app,display,"Информация в гонке","hud",[["full","Полная"],["compact","Компактная"],["minimal","Минимальная"]])
			_slider(app,display,"Размер интерфейса гонки","hud_scale",0.8,1.3,0.05)
			_toggle(app,display,"Карта трассы","map")
			_toggle(app,display,"Гоночные уведомления","notices")
			var motion := _group(column,"Движение")
			_toggle(app,motion,"Уменьшить движение интерфейса","reduced_motion")

static func _audio_levels(app,column: VBoxContainer) -> void:
	column.add_theme_constant_override("separation",5)
	_slider(app,column,"Общая громкость","master",0,1,0.01)
	for bus in [["engine","Двигатель"],["rivals","Соперники"],["gearbox","Трансмиссия"],["tyres","Шины и дорога"],["impact","Удары"],["ambient","Окружение"],["ui","Интерфейс"]]:
		_slider(app,column,bus[1],bus[0],0,1,0.01)

static func _audio_output(app,column: VBoxContainer) -> void:
	_select(app,column,"Качество звука","audio_quality",[["low","Низкое"],["medium","Среднее"],["high","Высокое"],["auto","Автоматически"]])
	_select(app,column,"Устройство прослушивания","audio_output",[["headphones","Наушники"],["speakers","Колонки"],["mono","Моно"]])
	_select(app,column,"Динамический диапазон","audio_range",[["full","Полный"],["night","Ночной"]])
	_select(app,column,"Звуковой профиль","audio_preset",[["standard","Стандартный"],["competitive","Соревнование"],["cinema","Кино"]])
	var preview := UI.button("Проверить звучание", _audio_bench.bind(app))
	preview.name="OpenAudioBench"
	column.add_child(preview)

static func _audio_bench(app) -> void:
	var bench = load("res://scripts/audio/audio_bench.gd").new()
	app.add_child(bench)
	bench.open(app.catalog.cars,app.settings)


static func _field(parent: Node,title: String) -> BoxContainer:
	var divider := ColorRect.new()
	divider.color = UI.LINE
	divider.custom_minimum_size.y = 1
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(divider)
	var row := UI.row(parent,16)
	var label := UI.label(title,20,UI.WHITE)
	label.custom_minimum_size = Vector2(200,40)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row

static func _select(app,parent: Node,title: String,key: String,values: Array) -> void:
	var row := _field(parent,title)
	var selector := OptionButton.new()
	selector.name = "Setting_"+key
	selector.accessibility_name = title
	selector.custom_minimum_size = Vector2(290,50)
	selector.fit_to_longest_item=false
	selector.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	selector.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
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
	slider.name = "Setting_"+key
	slider.accessibility_name = title
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = float(app.settings.get(key,1.0))
	slider.custom_minimum_size = Vector2(232,47)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := UI.label("%d%%" % roundi(slider.value*100),20,UI.GOLD)
	value.custom_minimum_size.x = 58
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(amount: float):
		value.text = "%d%%" % roundi(amount*100)
		app.set_setting(key,amount))

static func _toggle(app,parent: Node,title: String,key: String) -> void:
	var row := _field(parent,title)
	var toggle := CheckButton.new()
	toggle.name = "Setting_"+key
	toggle.tooltip_text = title
	toggle.accessibility_name = title
	toggle.button_pressed = bool(app.settings.get(key,false))
	toggle.custom_minimum_size = Vector2(135,48)
	toggle.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	_switch_style(toggle,toggle.button_pressed)
	toggle.toggled.connect(func(value: bool):
		_switch_style(toggle,value)
		app.set_setting(key,value)
	)
	row.add_child(toggle)


static func _switch_style(toggle: CheckButton, enabled: bool) -> void:
	toggle.text = "Вкл." if enabled else "Выкл."
	toggle.add_theme_font_size_override("font_size",18)
	for state in ["normal","pressed","hover","hover_pressed"]:
		var panel := UI.box(Color("2a3829") if enabled else UI.TILE,UI.ACCENT if state.begins_with("hover") else UI.LINE,9)
		panel.content_margin_left=12
		panel.content_margin_right=12
		toggle.add_theme_stylebox_override(state,panel)
	toggle.add_theme_color_override("font_pressed_color",UI.ACCENT)
