extends RefCounted

const RenderProfile=preload("res://scripts/presentation/render_profile.gd")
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
	UI.glyph(parent,"check",Rect2(1429,151,23,23),UI.PRIMARY)
	var save_status := UI.label("Изменения сохраняются автоматически",18,UI.SECONDARY)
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
		UI.glyph(choice,entry[1],Rect2(27,30,30,30),UI.PRIMARY if active else UI.SECONDARY)
		UI.place(choice,parent,Rect2(56,240+index*105,404,90))
	UI.rule(parent,Rect2(56,690,404,1))
	var transfer := UI.button("Сохранение и перенос   ↗",app._save_transfer)
	transfer.name = "SettingsSaveTransfer"
	UI.place(transfer,parent,Rect2(56,721,404,63))
	var guide := UI.button("Управление и клавиши",app._controls)
	guide.name="SettingsBindings"
	UI.place(guide,parent,Rect2(56,804,404,63))
	UI.place(UI.label(current[0],36),parent,Rect2(513,235,1276,58))
	var description:=RenderProfile.device_label() if category=="graphics" else str(current[2])
	UI.place(UI.label(description,19,UI.SECONDARY),parent,Rect2(515,296,1272,40))
	var scroll := ScrollContainer.new()
	scroll.name = "SettingsFields"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.place(scroll,parent,Rect2(512,363,1352,585))
	var fields := UI.row(scroll,22)
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if category=="graphics":
		_graphics_tabs(app,parent,fields,scroll)
	else:
		_category_controls(app,fields,category)
	UI.rule(parent,Rect2(56,978,1808,1))
	var tips := {
		"controls":"Во время гонки клавиша C переключает камеры. Параметры управления можно менять в паузе.",
		"graphics":"F11   ·   Экран       F9   ·   FPS       Сброс возвращает графические эффекты к выбранному профилю.",
		"audio":"Проверка звучания позволяет послушать выбранную машину до старта.",
		"hud":"Размер и состав приборов применятся к следующему заезду."
	}
	UI.place(UI.label("Esc   ·   Меню" if app.settings_from_start else "Esc   ·   Главная",18,UI.SECONDARY),parent,Rect2(58,1000,390,44))
	UI.place(UI.label(tips[category],19,UI.SECONDARY),parent,Rect2(515,1000,1343,44))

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
	fields.add_child(UI.label(title,28,UI.TEXT))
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
			_graphics_basic(app,column,true)
			_graphics_detail(app,column)
			_graphics_light(app,column)
		"audio":
			_audio_levels(app,_group(column,"Микшер"))
			_audio_output(app,_group(column,"Воспроизведение"))
		"hud":
			var display := _group(column,"Во время гонки")
			_select(app,display,"Информация в гонке","hud",[["full","Полная"],["compact","Компактная"],["minimal","Минимальная"]])
			_slider(app,display,"Размер интерфейса гонки","hud_scale",0.8,1.3,0.05)
			_toggle(app,display,"Мини-карта в гонке и в долине","map")
			_toggle(app,display,"Гоночные уведомления","notices")
			_toggle(app,display,"Уменьшить движение интерфейса","reduced_motion")
			var rig:=_group(column,"Камера")
			_slider(app,rig,"Инерция камеры","camera_inertia",0.,1.,.05)
			_slider(app,rig,"Расширение обзора на скорости","camera_fov",0.,1.,.05)
			_slider(app,rig,"Тряска и удары","camera_shake",0.,1.,.05)
			_slider(app,rig,"Стабилизация горизонта","camera_horizon",0.,1.,.05)

const MODES:=[["auto","По профилю"],["on","Включено"],["off","Выключено"]]
const LEVELS:=[["auto","По профилю"],["low","Низкое"],["medium","Среднее"],["high","Высокое"],["cinematic","Кинематографическое"]]
const APIS:=[["vulkan","Vulkan · Forward+"],["d3d12","DirectX 12 · Forward+"],["opengl3","OpenGL · Compatibility"]]
const PAGES:=[["display","Экран"],["detail","Детализация"],["light","Свет и эффекты"]]

static func _renderer(app,column:VBoxContainer,in_drive:bool)->void:
	var actual:=RenderingServer.get_current_rendering_driver_name()
	if not RenderProfile.launcher() or actual not in RenderProfile.DRIVERS:
		column.add_child(UI.label(RenderProfile.device_label(),17,UI.SECONDARY))
		return
	var api:=_picker(column,"Графический API","renderer",APIS,RenderProfile.selected_driver())
	var state:=UI.label("",17,UI.SECONDARY)
	state.name="RendererState"
	state.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	state.custom_minimum_size=Vector2(200,26)
	column.add_child(state)
	var restart:=UI.button("Перезапустить игру",app.restart_renderer,true)
	restart.name="RendererRestart"
	column.add_child(restart)
	var update:=func():
		var selected:=RenderProfile.selected_driver()
		var pending:=selected!=actual
		restart.visible=pending and not in_drive
		var name:=str(RenderProfile.DRIVERS[selected])
		if pending:
			state.text="Сейчас — %s. После перезапуска — %s."%[RenderProfile.DRIVERS[actual],name]
			restart.text="Перезапустить с "+name
			if RenderProfile.legacy_launcher() and not in_drive:
				state.text="Сейчас — %s. После выхода нажми «Играть» в лаунчере."%RenderProfile.DRIVERS[actual]
				restart.text="Выйти для перехода на "+name
		else:
			state.text="Смена API вступит в силу после перезапуска."
		for i in api.item_count:
			if api.get_item_metadata(i)==selected:api.select(i)
	api.item_selected.connect(func(index:int):
		app.select_renderer(api.get_item_metadata(index))
		update.call())
	update.call()

static func _graphics_basic(app,boxes:BoxContainer,in_drive:bool)->void:
	var screen:=_group(boxes,"Дисплей")
	var adjust:=_group(boxes,"Отрисовка")
	screen.add_theme_constant_override("separation",8)
	adjust.add_theme_constant_override("separation",8)
	_renderer(app,screen,in_drive)
	_select(app,screen,"Режим экрана","window_mode",[["window","В окне"],["fullscreen","Полный экран"]])
	var window_size:=_select(app,screen,"Размер окна","window_size",RenderProfile.window_sizes())
	window_size.disabled=app.settings.window_mode=="fullscreen"
	window_size.tooltip_text="В полном экране используется разрешение монитора. Масштаб 3D изменяет разрешение сцены."
	if FrameBudget.supports_race_pacing():
		_select(app,screen,"Синхронизация","sync_mode",[["auto","Авто в гонке"],["on","Всегда включена"],["off","Выключена"]])
	else:
		_toggle(app,screen,"Вертикальная синхронизация","vsync")
	_select(app,screen,"Лимит FPS","fps",[[30,"30 FPS"],[45,"45 FPS"],[60,"60 FPS"],[75,"75 FPS"],[90,"90 FPS"],[120,"120 FPS"],[144,"144 FPS"],[165,"165 FPS"],[0,"Без ограничения"]])
	if RenderProfile.supports_hdr_output():
		_toggle(app,screen,"Вывод HDR на монитор","hdr_output")
	var profiles:=LEVELS.slice(1)
	var automatic:bool=app.settings.get("quality_auto",false)
	var suggestion:String=app.hardware.recommended
	profiles.push_front(["auto","Авто · "+_grade_name(suggestion)])
	var preset:=_picker(adjust,"Профиль графики","quality",profiles,"auto" if automatic else app.settings.quality)
	preset.item_selected.connect(func(i:int):app.set_setting("quality",preset.get_item_metadata(i)))
	preset.tooltip_text="Авто подбирает качество, масштаб 3D и сглаживание под лимит FPS. Уточнения применяются между заездами. Ручные настройки имеют приоритет."
	var key:="forward_aa" if RenderProfile.forward() else "compatibility_aa"
	var modes:=[["auto","По профилю"],["0","Выключено"],["2","MSAA ×2"],["4","MSAA ×4"],["8","MSAA ×8"]]
	if RenderProfile.forward():
		modes.append(["taa","TAA"])
		for mode:String in RenderProfile.FSR:
			modes.append([mode,"FSR 2.2 · %d%%"%roundi(RenderProfile.render_scale(mode)*100.)])
		if RenderProfile.supports_fsr3():
			for mode:String in RenderProfile.FSR3:
				modes.append([mode,"FSR 3 · %d%%"%roundi(RenderProfile.render_scale(mode)*100.)])
		if app.get_viewport()==app.get_window() and RenderProfile.dlss_provider():
			modes.append_array([["dlaa","DLAA · 100%"],["dlss_q","DLSS · Качество"],["dlss_b","DLSS · Баланс"],["dlss_p","DLSS · Скорость"]])
	var aa:=_select(app,adjust,"Сглаживание",key,modes)
	# A pilot may have selected an optional upscaler on another machine.
	# Show the actual fallback without replacing that saved preference.
	var saved:=str(app.settings.get(key,"auto"))
	if (saved in RenderProfile.FSR3 or saved in RenderProfile.DLSS) and aa.get_item_metadata(aa.selected)!=saved:
		for i in aa.item_count:
			if aa.get_item_metadata(i)=="2":aa.select(i)
	var scale:=_select(app,adjust,"Масштаб 3D","gfx_scale",[["auto","По профилю"],["50","50%"],["67","67%"],["75","75%"],["85","85%"],["100","100% · исходный"],["115","115%"],["125","125%"]])
	_select(app,adjust,"Фильтрация текстур","gfx_aniso",[["auto","×4 · стандарт"],["1","Без анизотропии"],["2","×2"],["8","×8"],["16","×16"]])
	_toggle(app,adjust,"Адаптивное качество","adaptive")
	var status:=UI.label("",17,UI.PRIMARY)
	status.name="RenderResolution"
	adjust.add_child(status)
	var refresh:=func():
		var mode:=RenderProfile.antialiasing(str(app.settings.quality),str(app.settings.get(key,"auto")))
		var ratio:=RenderProfile.render_scale(mode)
		preset.set_item_text(0,"Авто · "+_grade_name(app.hardware.recommended))
		scale.disabled=mode in RenderProfile.FSR or mode in RenderProfile.FSR3 or mode in RenderProfile.DLSS
		var index:=0
		var output:Vector2i=app.hardware.scene_size(app.get_viewport().size)
		var resolution:=Vector2(output)*ratio
		if mode in RenderProfile.DLSS:resolution=Vector2(RenderProfile.dlss_size(mode,output))
		var chosen:=str(roundi(100.*resolution.x/maxi(1,output.x))) if scale.disabled else str(app.settings.get("gfx_scale","auto"))
		var auto_profile:bool=app.settings.get("quality_auto",false)
		var scale_title:="По профилю"
		if scale.disabled:scale_title=chosen+"%"
		elif auto_profile and chosen=="auto":scale_title="Авто · %d%%"%roundi(ratio*100.)
		scale.set_item_text(0,scale_title)
		for i in scale.item_count:
			if scale.get_item_metadata(i)==chosen:index=i
		scale.select(index)
		var sample:Variant={"0":"Без сглаживания","taa":"TAA"}.get(mode,"MSAA ×"+mode)
		if mode in RenderProfile.FSR:sample="FSR 2.2"
		if mode in RenderProfile.FSR3:sample="FSR 3"
		if mode in RenderProfile.DLSS:sample="DLAA" if mode=="dlaa" else "DLSS"
		status.text="%d × %d   ·   %s"%[roundi(resolution.x),roundi(resolution.y),sample]
		if auto_profile:
			status.text+="   ·   Цель %d FPS   ·   "%roundi(app.hardware.target)+("По замерам" if app.hardware.measured else "По ПК")
	for choice in [aa,scale,preset,screen.find_child("Setting_fps",true,false),screen.find_child("Setting_sync_mode",true,false)]:
		if not choice:continue
		choice.item_selected.connect(func(_i:int):refresh.call())
	for key_name in ["vsync","adaptive","hdr_output"]:
		var toggle:=boxes.find_child("Setting_"+key_name,true,false) as CheckButton
		if toggle:toggle.toggled.connect(func(_value:bool):refresh.call())
	var viewport:Viewport=app.get_viewport()
	viewport.size_changed.connect(refresh)
	status.tree_exiting.connect(func():
		if viewport.size_changed.is_connected(refresh):viewport.size_changed.disconnect(refresh))
	refresh.call()

static func _grade_name(key:String)->String:
	return {"low":"Низкое","medium":"Среднее","high":"Высокое","cinematic":"Кино"}.get(key,"Высокое")

static func _graphics_detail(app,boxes:BoxContainer)->void:
	var environment:=_group(boxes,"Окружение")
	var vehicle:=_group(boxes,"Автомобиль")
	_select(app,environment,"Тени от солнца","gfx_shadow-tier",LEVELS)
	_select(app,environment,"Лес и трава","gfx_forest",LEVELS)
	_select(app,environment,"Грунт и вода","gfx_surfaces",LEVELS)
	_select(app,environment,"Солнечные лучи","gfx_air",[["auto","По профилю"],["shafts","Включены"],["off","Выключены"]])
	if RenderProfile.forward():
		_select(app,environment,"Рельеф сухой почвы","gfx_detail",MODES)
	_select(app,vehicle,"Качество зеркал","gfx_mirror-tier",LEVELS)
	_select(app,vehicle,"Приоритет зеркал","gfx_mirrors",[["auto","Равномерно"],["focus","Центральное"]])
	_select(app,vehicle,"Дым и брызги","gfx_particles",LEVELS)
	_select(app,vehicle,"Следы шин","gfx_marks",LEVELS)
	if RenderProfile.forward():
		_select(app,vehicle,"Оптика фар","gfx_lenses",MODES)

static func _graphics_light(app,boxes:BoxContainer)->void:
	var light:=_group(boxes,"Освещение")
	var surface:=_group(boxes,"Отражения и цвет")
	var highlights:=[["auto","По профилю"],["panel","Лак и окружение"],["off","Только окружение"]]
	var occlusion:=[["auto","По профилю"],["local","Контактные тени"],["off","Выключено"]]
	var rd:=RenderProfile.forward()
	if rd:
		highlights.append_array([["engine","SSR"],["hybrid","SSR и панорамы"]])
		occlusion.append(["engine","SSAO"])
	_select(app,light,"Затенение","gfx_contact",occlusion)
	_select(app,light,"Границы каскадов","gfx_blend",[["auto","По профилю"],["on","Смешивать"],["off","Не смешивать"]])
	if rd:
		_select(app,light,"Мягкие тени PCSS","gfx_pcss",MODES)
		_select(app,light,"Непрямой свет SSIL","gfx_ssil",MODES)
		_select(app,light,"Свечение бликов","gfx_glow",MODES)
	_select(app,surface,"Отражения кузова","gfx_reflection",highlights)
	if rd:
		_select(app,surface,"Влажная плёнка","gfx_film",MODES)
		_select(app,surface,"Преломление воды","gfx_water",MODES)
		_select(app,surface,"Сглаживание градиентов","gfx_deband",MODES)
	var hint:=UI.label("SSAO, SSIL и SSR увеличивают нагрузку на видеокарту. Отражения кузова и затенение дороги оценивайте в заезде." if rd else "SSR, SSAO, SSIL и PCSS доступны в режиме Forward+.",17,UI.SECONDARY)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size=Vector2(200,56)
	surface.add_child(hint)

static func _graphics_page(app,area:BoxContainer,key:String)->void:
	for child in area.get_children():
		area.remove_child(child)
		child.queue_free()
	match key:
		"detail":_graphics_detail(app,area)
		"light":_graphics_light(app,area)
		_:_graphics_basic(app,area,false)

static func _graphics_tabs(app,parent:Control,fields:HBoxContainer,scroll:ScrollContainer)->void:
	var tabs:=HBoxContainer.new()
	tabs.add_theme_constant_override("separation",10)
	tabs.name="GraphicsTabs"
	UI.place(tabs,parent,Rect2(1024,252,840,58))
	var pages:Array[Button]=[]
	var activate:=func(key:String):
		for index in pages.size():
			UI.segment(pages[index],key==PAGES[index][0])
		_graphics_page(app,fields,key)
		scroll.scroll_vertical=0
	for entry:Array in PAGES:
		var b:=UI.button(str(entry[1]),activate.bind(entry[0]))
		b.name="GraphicsTab_"+str(entry[0])
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size",19)
		tabs.add_child(b)
		pages.append(b)
	var reset:=UI.button("Сбросить",func():
		app.reset_graphics_options()
		activate.call("display"))
	reset.name="GraphicsReset"
	reset.tooltip_text="Вернуть эффекты, масштаб и сглаживание к выбранному профилю. Экран, API и FPS сохранятся."
	reset.add_theme_font_size_override("font_size",19)
	reset.custom_minimum_size.x=168
	tabs.add_child(reset)
	activate.call("display")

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
	var label := UI.label(title,20,UI.TEXT)
	label.custom_minimum_size = Vector2(200,40)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row

static func _picker(parent: Node,title:String,key:String,values:Array,current:Variant)->OptionButton:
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
		if current == values[index][0]:
			selector.select(index)
	row.add_child(selector)
	return selector

static func _select(app,parent:Node,title:String,key:String,values:Array)->OptionButton:
	var selector:=_picker(parent,title,key,values,app.settings.get(key,values[0][0]))
	selector.item_selected.connect(func(index: int):app.set_setting(key,selector.get_item_metadata(index)))
	return selector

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
	var value := UI.label("%d%%" % roundi(slider.value*100),20,UI.PRIMARY)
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
		var panel := UI.box(Color("eceffd") if enabled else UI.TILE,UI.PRIMARY if state.begins_with("hover") else UI.LINE,9)
		panel.content_margin_left=12
		panel.content_margin_right=12
		toggle.add_theme_stylebox_override(state,panel)
	toggle.add_theme_color_override("font_pressed_color",UI.PRIMARY)
