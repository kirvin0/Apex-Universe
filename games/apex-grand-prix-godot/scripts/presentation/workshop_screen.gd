extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Bench = preload("res://scripts/engineering/native_bench.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const Motion = preload("res://scripts/presentation/assembly_motion.gd")
const SECTIONS = [["engine","Двигатель"],["gearing","Трансмиссия"],["suspension","Подвеска"],["chassis","Шасси"],["brakes","Тормоза"],["vehicle","Машина"]]
const SIMPLE = ["ecu","tc","coolingDuct","fanDuty","finalDrive","shiftRpm","powerLock","coastLock","rideF","rideR","springF","springR","camberF","camberR","pressureF","pressureR","wing","brakeBias","brakeForce"]
var app
var spec: Dictionary
var setup: Dictionary
var section := "engine"
var tab := "settings"
var expert := false
var heat := false
var exploded := false
var running := false
var working_view := false
var pose_dirty := true
var bench
var motion
var plot
var metrics: Label
var status: Label
var forecast_values: Array[Label] = []
var display_buttons: Array[Button] = []
var pane: Control
var undo_stack: Array = []
var redo_stack: Array = []
var pending: Dictionary = {}
var debounce: Timer
var bench_mode := "pull"
var play_button: Button
var mode_selector: OptionButton
var camera_menu: OptionButton
var section_buttons: Dictionary = {}
var tab_buttons: Dictionary = {}
var ambient := 25.0
var section_title: Label
var preview_labels: Array[Label] = []
var progress: ProgressBar
var undo_button: Button
var redo_button: Button
var factory: Dictionary
var panel_scroll: ScrollContainer
var instrument_elapsed := 0.0

class CurvePlot extends Control:
	var samples: Array = []
	func _draw() -> void:
		var area := Rect2(50,12,maxf(10,size.x-65),maxf(10,size.y-42))
		for i in range(5):
			var y := area.position.y+area.size.y*i/4.0
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(0.5,0.55,0.6,0.16),1)
		if samples.size()<2:
			draw_string(UI.font(),Vector2(area.position.x,area.get_center().y+6),"Запусти тест, чтобы увидеть замеры",HORIZONTAL_ALIGNMENT_CENTER,area.size.x,18,UI.MUTED)
			return
		var max_t := maxf(1,float(samples[-1].get("t",1)))
		var max_power := 1.0
		for sample in samples: max_power = maxf(max_power,float(sample.get("powerKw",0)))
		var points := PackedVector2Array()
		var wheels := PackedVector2Array()
		for sample in samples:
			var x := area.position.x+float(sample.get("t",0))/max_t*area.size.x
			points.append(Vector2(x,area.end.y-float(sample.get("powerKw",0))/max_power*area.size.y))
			wheels.append(Vector2(x,area.end.y-float(sample.get("wheelPowerKw",0))/max_power*area.size.y))
		draw_polyline(points,UI.GOLD,2,true)
		draw_polyline(wheels,UI.MUTED,1.5,true)
		var font := ThemeDB.fallback_font
		draw_string(font,Vector2(2,22),"%d" % roundi(max_power),HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.MUTED)
		draw_string(font,Vector2(5,area.end.y),"0",HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.MUTED)
		draw_string(font,Vector2(area.position.x,area.end.y+23),"0 с",HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.MUTED)
		draw_string(font,Vector2(area.end.x-55,area.end.y+23),"%.1f с" % max_t,HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.MUTED)

class ThermalPlot extends Control:
	var current: Array=[]
	var factory: Array=[]
	var key := "coolant"
	func _draw() -> void:
		if current.size()<2:return
		var maximum:=40.0
		for points in [current,factory]:
			for point in points: maximum=maxf(maximum,float(point.get(key,25)))
		var end:=maxf(1,float(current[-1].t))
		for index in range(5): draw_line(Vector2(45,15+index*(size.y-45)/4),Vector2(size.x-15,15+index*(size.y-45)/4),Color(0.5,0.55,0.6,0.2))
		for index in 2:
			var line:=PackedVector2Array()
			for point in current if index==0 else factory:
				if point.get(key) is float or point.get(key) is int: line.append(Vector2(45+float(point.t)/end*(size.x-60),size.y-30-float(point[key])/maximum*(size.y-45)))
			if line.size()>1:draw_polyline(line,UI.GOLD if index==0 else UI.MUTED,2,true)

func build(owner_app) -> void:
	app = owner_app
	size = Vector2(1920,1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	spec = app.car()
	setup = app.career.active_setup(app.selected_car)
	factory = Tuning.forecast(spec,Tuning.factory_setup(spec))
	var stored = app.get("workshop_section")
	if stored is String and stored in ["engine","gearing","suspension","chassis","brakes","vehicle"]:
		section = stored
	motion = Motion.new()
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.wait_time = 0.25
	add_child(debounce)
	debounce.timeout.connect(_flush_pending)
	UI.place(UI.label("Гараж  /  Тюнинг",20,UI.MUTED),self,Rect2(66,103,720,33))
	UI.place(UI.label(spec.name,55),self,Rect2(63,136,840,73))
	var venue := UI.label(app.track().name,24,UI.MUTED)
	venue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(venue,self,Rect2(1339,148,515,52))
	for index in SECTIONS.size():
		var item: Array = SECTIONS[index]
		var button := UI.button(item[1],_select_section.bind(item[0]))
		_mark_tab(button,item[0] == section)
		section_buttons[item[0]] = button
		UI.place(button,self,Rect2(65+index*300,225,288,52))
	_surface(Rect2(65,296,530,638))
	var tabs := [["settings","Регулировки"],["parts","Детали"],["saved","Наборы"],["inspection","Допуск"],["history","История"]]
	for index in tabs.size():
		var item: Array = tabs[index]
		var button := UI.button(item[1],_select_tab.bind(item[0]))
		tab_buttons[item[0]] = button
		button.add_theme_font_size_override("font_size",19)
		if index < 3:
			UI.place(button,self,Rect2(83+index*167,313,158,46))
		else:
			UI.place(button,self,Rect2(83+(index-3)*253,873,246,43))
	UI.rule(self,Rect2(83,368,494,1))
	pane = Control.new()
	UI.place(pane,self,Rect2(83,382,494,474))

	section_title = UI.label("",32)
	UI.place(section_title,self,Rect2(624,309,706,52))
	var views := [["front","Спереди"],["rear","Сзади"],["side","Сбоку"],["top","Сверху"],["cockpit","Салон"]]
	camera_menu = OptionButton.new()
	camera_menu.add_item("Обзор модели")
	for item in views:
		camera_menu.add_item(item[1])
	camera_menu.item_selected.connect(func(index):
		if index == views.size() and section != "vehicle":
			camera_menu.select(0)
			app.notify("Салон доступен во вкладке «Машина»")
		elif index > 0:
			app.world.view(views[index-1][0])
		else:
			_show_model()
	)
	UI.place(camera_menu,self,Rect2(1150,310,214,46))
	for index in 3:
		var caption: String = ["Механизм","Разборка","Нагрев"][index]
		var action: Callable = [_toggle_working_view,_toggle_explosion,_toggle_heat][index]
		var button := UI.button(caption,action)
		button.add_theme_font_size_override("font_size",18)
		UI.place(button,self,Rect2(624+index*164,674,154,42))
		display_buttons.append(button)

	_surface(Rect2(624,732,740,202))
	UI.place(UI.label("Мощность · кВт",20),self,Rect2(646,745,296,34))
	UI.rule(self,Rect2(1062,761,22,2),UI.GOLD)
	UI.place(UI.label("Двигатель",16,UI.MUTED),self,Rect2(1091,745,102,34))
	UI.rule(self,Rect2(1204,761,22,2),UI.MUTED)
	UI.place(UI.label("Колёса",16,UI.MUTED),self,Rect2(1233,745,96,34))
	plot = CurvePlot.new()
	plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(plot,self,Rect2(641,786,703,140))
	_build_bench_panel()

	UI.rule(self,Rect2(65,954,1790,1))
	undo_button = UI.button("↶",_undo)
	undo_button.tooltip_text = "Отменить изменение · Ctrl+Z"
	UI.place(undo_button,self,Rect2(65,978,60,54))
	redo_button = UI.button("↷",_redo)
	redo_button.tooltip_text = "Повторить изменение · Ctrl+Y"
	UI.place(redo_button,self,Rect2(135,978,60,54))
	UI.place(UI.button("Сохранить набор",_save_dialog),self,Rect2(208,978,240,54))
	UI.place(UI.button("← Гараж",app.show_screen.bind("garage")),self,Rect2(461,978,134,54))
	UI.place(UI.label("НА ТРАССУ",17,UI.MUTED),self,Rect2(1096,978,138,54))
	UI.place(UI.button("Практика",_start_session.bind("practice"),true),self,Rect2(1234,978,186,54))
	UI.place(UI.button("Квалификация",_start_session.bind("qualifying")),self,Rect2(1432,978,223,54))
	UI.place(UI.button("Гонка",app._start_race),self,Rect2(1667,978,187,54))
	_select_section(section)
	_update_forecast()

func _surface(rect: Rect2) -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(Color("1b2128f7"),UI.LINE,5))
	UI.place(panel,self,rect)

func _build_bench_panel() -> void:
	_surface(Rect2(1393,296,461,638))
	UI.rule(self,Rect2(1393,296,461,2),UI.GOLD)
	UI.place(UI.label("Испытательный стенд",29),self,Rect2(1416,316,413,44))
	mode_selector = OptionButton.new()
	mode_selector.accessibility_name = "Программа испытаний"
	for definition in Bench.MODES:
		mode_selector.add_item(definition.name)
	mode_selector.item_selected.connect(func(index):
		_flush_pending()
		bench_mode = Bench.MODES[index].id
		_reset_bench()
	)
	UI.place(mode_selector,self,Rect2(1416,370,415,48))
	play_button = UI.button("Запустить тест",_toggle_bench,true)
	UI.place(play_button,self,Rect2(1416,430,278,50))
	var reset := UI.button("Сбросить",func():
		_flush_pending()
		_reset_bench()
	)
	reset.tooltip_text = "Очистить график и вернуть узлы к температуре воздуха"
	UI.place(reset,self,Rect2(1704,430,127,50))
	UI.place(UI.label("Воздух на стенде",18,UI.MUTED),self,Rect2(1416,495,253,38))
	var air := SpinBox.new()
	air.min_value = 15
	air.max_value = 40
	air.value = ambient
	air.suffix = "°C"
	air.accessibility_name = "Температура воздуха на стенде"
	air.value_changed.connect(func(value):
		_flush_pending()
		ambient = value
		_reset_bench()
	)
	UI.place(air,self,Rect2(1694,494,137,39))
	status = UI.label("",17,UI.MUTED)
	UI.place(status,self,Rect2(1416,546,415,31))
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.max_value = 1
	UI.place(progress,self,Rect2(1416,583,415,6))
	metrics = UI.label("",19)
	UI.place(metrics,self,Rect2(1416,602,415,146))
	UI.rule(self,Rect2(1416,775,415,1))
	UI.place(UI.label("Прогноз от настройки",22),self,Rect2(1416,781,415,38))
	var captions := ["Мощность","Масса","Макс. скорость"]
	for index in 3:
		var x := 1416+index*140
		var reading := UI.label("",29)
		UI.place(reading,self,Rect2(x,823,140,38))
		forecast_values.append(reading)
		UI.place(UI.label(captions[index],16,UI.MUTED),self,Rect2(x,861,140,23))
		var comparison := UI.label("",16,UI.GOLD)
		UI.place(comparison,self,Rect2(x,891,140,23))
		preview_labels.append(comparison)


func _mark_tab(button: Button,active: bool) -> void:
	button.add_theme_color_override("font_color",UI.GOLD if active else UI.WHITE)
	if active:
		button.add_theme_stylebox_override("normal",UI.selected_box())
	else:
		button.add_theme_stylebox_override("normal",UI.box(Color("232a33f4"),Color("333c47"),3))

func _select_section(id: String) -> void:
	_flush_pending()
	section = id
	camera_menu.select(0)
	camera_menu.set_item_disabled(camera_menu.item_count-1,section != "vehicle")
	for key in section_buttons: _mark_tab(section_buttons[key],key==section)
	for item in SECTIONS:
		if item[0] == id:
			section_title.text = item[1]
	app.set("workshop_section",id)
	if panel_scroll: panel_scroll.scroll_vertical = 0
	bench_mode = "gearing" if id in ["gearing","brakes"] else "suspension" if id in ["suspension","chassis"] else "vehicle" if id == "vehicle" else "pull"
	for index in Bench.MODES.size():
		if Bench.MODES[index].id==bench_mode: mode_selector.selected=index
	_show_model()
	_reset_bench()
	_render_panel()

func _show_model() -> void:
	pose_dirty=true
	app.world.working = false
	app.world.show_assembly(app.selected_car,section)
	var fit: Dictionary = {"engine":1.7,"gearing":1.9,"brakes":3.0,"suspension":4.9,"chassis":4.9,"vehicle":5.8}
	app.world.zoom(float(fit.get(section,1.7)))
	if is_instance_valid(app.world.current_model):
		Motion.install_components(app.world.current_model,app.selected_car,section,setup.components)
		motion.configure(app.world.current_model,spec)

func _select_tab(id: String) -> void:
	_flush_pending()
	tab = id
	if panel_scroll: panel_scroll.scroll_vertical = 0
	_render_panel()

func _toggle_expert() -> void:
	expert = not expert
	_render_panel()

func _render_panel() -> void:
	for key in tab_buttons: _mark_tab(tab_buttons[key],key==tab)
	var scroll_position := panel_scroll.scroll_vertical if is_instance_valid(panel_scroll) else 0
	for child in pane.get_children():
		pane.remove_child(child)
		child.queue_free()
	panel_scroll = ScrollContainer.new()
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_scroll.follow_focus = true
	UI.place(panel_scroll,pane,Rect2(Vector2.ZERO,pane.size))
	var column := UI.column(panel_scroll,7)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match tab:
		"parts": _parts(column)
		"saved": _saved(column)
		"inspection": _inspection(column)
		"history": _history(column)
		_: _parameters(column)
	panel_scroll.set_deferred("scroll_vertical",scroll_position)
	_update_actions()

func _parameters(column: VBoxContainer) -> void:
	var heading_row := UI.row(column,6)
	var parameter_title := UI.label("Параметры узла",25)
	parameter_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_row.add_child(parameter_title)
	var mode_button := UI.button("Основные" if expert else "Расширенные",_toggle_expert)
	mode_button.add_theme_font_size_override("font_size",17)
	heading_row.add_child(mode_button)
	var presets := OptionButton.new()
	var ids := ["balanced","speed","acceleration","grip","stable","drift","track"]
	presets.add_item("Применить готовую настройку…")
	presets.set_item_disabled(0,true)
	for title in ["Сбалансированная","Максимальная скорость","Разгон","Сцепление","Устойчивость","Дрифт","Для этой трассы"]: presets.add_item(title)
	presets.select(0)
	presets.item_selected.connect(func(index):
		_flush_pending()
		_commit(Tuning.preset(spec,setup,ids[index-1],app.track_id))
		_render_panel()
	)
	presets.disabled = _locked() or running
	presets.custom_minimum_size.y = 47
	column.add_child(presets)
	if _locked(): _paragraph(column,"Закрытый парк: доступны тормозной баланс, усилие, давление шин и помощь при пробуксовке.",UI.GOLD)
	for parameter in spec.schema:
		var group: String = parameter.section
		var show: bool = section == "vehicle" or group == section or section == "gearing" and group == "diff" or section == "chassis" and group in ["tyres","aero"]
		if not show or not expert and parameter.key not in SIMPLE: continue
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation",4)
		column.add_child(block)
		var heading := HBoxContainer.new()
		block.add_child(heading)
		var caption := UI.label(parameter.label,20)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		heading.add_child(caption)
		if parameter.key in Bench.LIVE_VALUES:
			heading.add_child(UI.label("Под нагрузкой",14,UI.GOLD if running else UI.MUTED))
		var help := Button.new()
		help.text = "?"
		help.tooltip_text = parameter.help
		help.accessibility_name = "Что меняет параметр: "+str(parameter.label)
		help.custom_minimum_size = Vector2(35,31)
		help.add_theme_font_size_override("font_size",16)
		help.pressed.connect(_parameter_help.bind(parameter))
		heading.add_child(help)
		var fields := UI.row(block,13)
		var slider := HSlider.new()
		slider.min_value = parameter.min
		slider.max_value = parameter.max
		slider.step = parameter.step
		slider.value = setup.values[parameter.key]
		slider.scrollable = false
		slider.tooltip_text = parameter.help
		slider.custom_minimum_size.y = 34
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.editable = (not _locked() or parameter.key in Tuning.PARC_ALLOWED) and (not running or parameter.key in Bench.LIVE_VALUES)
		slider.accessibility_name = str(parameter.label)
		var value_field := SpinBox.new()
		value_field.min_value = slider.min_value
		value_field.max_value = slider.max_value
		value_field.step = slider.step
		value_field.value = slider.value
		value_field.editable = slider.editable
		value_field.suffix = parameter.unit
		value_field.accessibility_name = str(parameter.label) + " · точное значение"
		value_field.custom_minimum_size.x = 148
		slider.value_changed.connect(func(value):
			value_field.set_value_no_signal(value)
			_queue_value(parameter.key,value)
		)
		value_field.value_changed.connect(func(value): slider.value = value)
		slider.drag_ended.connect(func(_changed): _flush_pending())
		fields.add_child(slider)
		fields.add_child(value_field)
		var line := HSeparator.new()
		block.add_child(line)
	if section in ["chassis","vehicle"]:
		column.add_child(UI.label("Состав шин",18))
		var compounds := OptionButton.new()
		for title in ["Дорожные","Спортивные","Мягкие слики","Жёсткие слики"]: compounds.add_item(title)
		compounds.selected = Tuning.COMPOUNDS.find(setup.compound)
		compounds.disabled = _locked() or running
		compounds.item_selected.connect(func(index): var next=setup.duplicate(true); next.compound=Tuning.COMPOUNDS[index]; _commit(next); _render_panel())
		column.add_child(compounds)

func _parameter_help(parameter: Dictionary) -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	_paragraph(content,str(parameter.help),UI.WHITE)
	_paragraph(content,"Заводское значение  "+_value(parameter.value,parameter.unit))
	var reset := UI.button("Вернуть заводское значение",func():
		_queue_value(parameter.key,parameter.value)
		_flush_pending()
		app._close_dialog()
		_render_panel()
	)
	reset.disabled = (_locked() and parameter.key not in Tuning.PARC_ALLOWED) or (running and parameter.key not in Bench.LIVE_VALUES)
	content.add_child(reset)
	app.dialog(str(parameter.label),content)

func _queue_value(key: String, value: float) -> void:
	pending[key] = value
	debounce.start()

func _flush_pending() -> void:
	if pending.is_empty(): return
	debounce.stop()
	var changes := pending.duplicate()
	pending.clear()
	var next := setup.duplicate(true)
	next.values.merge(changes,true)
	if running:
		if not bench.set_live_values(changes,{"acceptSetup":func(candidate):return _commit(candidate)}): _render_panel()
	elif not _commit(next): _render_panel()

func _commit(next: Dictionary, remember: bool = true) -> bool:
	var checked := Tuning.validate_setup(spec,next,app.profile.data.upgrades[app.selected_car])
	if not checked.errors.is_empty():
		app.notify(". ".join(checked.errors))
		return false
	var weekend = app.get("weekend")
	if weekend is Object and weekend.has_method("can_edit") and not weekend.can_edit(checked.setup):
		app.notify("Настройка зафиксирована после квалификации")
		return false
	if _locked() and Tuning.parc_signature(app.selected_car,app.track_id,setup) != Tuning.parc_signature(app.selected_car,app.track_id,checked.setup):
		app.notify("Настройка зафиксирована после квалификации")
		return false
	var previous := setup.duplicate(true)
	var okay: bool
	if app.has_method("accept_workshop_setup"):
		okay = app.accept_workshop_setup(checked.setup)
	else:
		okay = app.profile.transact(func():return app.career.update_setup(app.selected_car,checked.setup))
	if not okay:
		app.notify("Не удалось сохранить настройки")
		return false
	setup = app.career.active_setup(app.selected_car)
	if remember and JSON.stringify(previous) != JSON.stringify(setup):
		undo_stack.append(previous)
		if undo_stack.size()>40: undo_stack.pop_front()
		redo_stack.clear()
	if is_instance_valid(app.wallet): app.wallet.text=UI.money(app.profile.data.credits)
	_update_forecast()
	if not running: _reset_bench()
	return true

func _locked() -> bool:
	var weekend = app.get("weekend")
	if weekend == null: return false
	if weekend is Dictionary: return bool(weekend.get("locked",false))
	var state = weekend.get("state")
	if state is Dictionary: return not state.get("lock",{}).is_empty()
	if weekend.has_method("is_locked"): return bool(weekend.is_locked())
	var value = weekend.get("locked")
	return bool(value) if value != null else false

func _undo() -> void:
	_flush_pending()
	if undo_stack.is_empty() or running: return
	var previous: Dictionary = undo_stack.pop_back()
	var current := setup.duplicate(true)
	if _commit(previous,false): redo_stack.append(current)
	else: undo_stack.append(previous)
	_render_panel()

func _redo() -> void:
	_flush_pending()
	if redo_stack.is_empty() or running: return
	var next: Dictionary = redo_stack.pop_back()
	var current := setup.duplicate(true)
	if _commit(next,false): undo_stack.append(current)
	else: redo_stack.append(next)
	_render_panel()

func _parts(column: VBoxContainer) -> void:
	var shown := false
	for category in app.catalog.component_categories:
		if section != "vehicle" and category.section != section and not (section == "brakes" and category.id == "brakeCooling"): continue
		shown = true
		column.add_child(UI.label(category.name,23,UI.GOLD))
		for option in spec.components.get(category.id,[]):
			var quote: Dictionary = app.career.component_status(app.selected_car,category.id,option.tier)
			var line := HBoxContainer.new()
			column.add_child(line)
			var details := UI.column(line,4)
			details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var text := UI.label(option.get("name", "Уровень %d" % option.tier),19)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			details.add_child(text)
			var description := UI.label(str(option.get("description","")),16,UI.MUTED)
			description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			details.add_child(description)
			var installed: bool = setup.components[category.id] == option.tier
			var owned: bool = quote.get("owned",false) or option.tier == 0
			var button := UI.button("Установлено" if installed else "Установить" if owned else UI.money(option.price),_install_component.bind(category.id,option.tier) if owned else _buy_component.bind(category.id,option.tier))
			button.add_theme_font_size_override("font_size",16)
			button.custom_minimum_size=Vector2(168,42)
			button.disabled = installed or _locked() or running or not owned and not quote.get("canBuy",false)
			line.add_child(button)
			column.add_child(HSeparator.new())
	var labels := {"engine":"Двигатель","tyres":"Шины","brakes":"Тормоза","aero":"Аэродинамика"}
	var packages: Array = Tuning.PARTS if section == "vehicle" else {"engine":["engine"],"chassis":["tyres","aero"],"brakes":["brakes"]}.get(section,[])
	if not packages.is_empty():
		column.add_child(UI.label("Пакеты улучшений",23,UI.GOLD))
		shown = true
	for part in packages:
		var quote: Dictionary = app.career.upgrade_status(app.selected_car,part)
		column.add_child(UI.label("%s · куплен %d / 3" % [labels[part],quote.level],18))
		var row := HBoxContainer.new()
		column.add_child(row)
		for tier in range(int(quote.level)+1):
			var button := UI.button("%d" % tier,_install_package.bind(part,tier))
			button.custom_minimum_size=Vector2(51,42)
			button.disabled = setup.installed[part] == tier or _locked() or running
			row.add_child(button)
		if not quote.maxed:
			var button := UI.button("Купить · "+UI.money(quote.cost),_buy_package.bind(part))
			button.add_theme_font_size_override("font_size",16)
			button.custom_minimum_size.y=42
			button.disabled = not quote.canBuy or _locked() or running
			row.add_child(button)
	if shown:
		_paragraph(column,"Купленные компоненты можно устанавливать и снимать бесплатно.")
	else:
		_paragraph(column,"В этом узле доступны регулировки. Все улучшения машины собраны во вкладке «Машина».")

func _install_component(category: String, tier: int) -> void:
	var next := setup.duplicate(true)
	next.components[category]=tier
	if _commit(next): _show_model()
	_render_panel()

func _install_package(part: String, tier: int) -> void:
	var next := setup.duplicate(true)
	next.installed[part]=tier
	_commit(next)
	_render_panel()

func _buy_component(category: String, tier: int) -> void:
	if _locked() or running: return
	if app.profile.transact(func():return app.career.purchase_component(app.selected_car,category,tier)):
		app.wallet.text=UI.money(app.profile.data.credits)
		app.notify("Компонент куплен. Его можно установить бесплатно.")
	else: app.notify("Покупка недоступна: проверь баланс и предыдущий уровень")
	_render_panel()

func _buy_package(part: String) -> void:
	if _locked() or running: return
	if app.profile.transact(func():return app.career.purchase_upgrade(app.selected_car,part)):
		app.wallet.text=UI.money(app.profile.data.credits)
		app.notify("Пакет куплен. Выбери уровень для установки.")
	else: app.notify("Покупка недоступна")
	_render_panel()

func _saved(column: VBoxContainer) -> void:
	var actions := HBoxContainer.new()
	column.add_child(actions)
	actions.add_child(UI.button("Импорт",_import_dialog))
	actions.add_child(UI.button("Экспорт",_export_dialog))
	var entries: Array = app.career.saved_setups(app.selected_car)
	if entries.is_empty(): _paragraph(column,"Сохрани настройку с названием, чтобы сравнить её после заезда.")
	for index in entries.size():
		var entry: Dictionary = entries[index]
		column.add_child(UI.label(entry.name,21,UI.GOLD))
		column.add_child(UI.label(app.track(str(entry.get("trackId",""))).name,17,UI.MUTED))
		var row := HBoxContainer.new()
		column.add_child(row)
		for pair in [["Загрузить",_load_saved.bind(index)],["Имя",_rename_dialog.bind(index)],["Копия",_duplicate_saved.bind(index)],["Удалить",_delete_saved.bind(index)]]:
			var button := UI.button(pair[0],pair[1])
			button.add_theme_font_size_override("font_size",15)
			button.custom_minimum_size=Vector2(106,40)
			button.disabled = pair[0]=="Загрузить" and running
			row.add_child(button)

func _save_dialog() -> void:
	_flush_pending()
	var column := VBoxContainer.new()
	var name_field := LineEdit.new()
	name_field.placeholder_text="Название настройки"
	name_field.max_length=60
	column.add_child(name_field)
	column.add_child(UI.button("Сохранить",func():
		var okay: bool=app.profile.transact(func():return app.career.save_setup(app.selected_car,name_field.text,app.track_id)>=0)
		app.notify("Набор сохранён" if okay else "Не удалось сохранить набор")
		if okay: app.show_screen("workshop")
	,true))
	app.dialog("Сохранить настройку",column)

func _load_saved(index: int) -> void:
	_commit(app.career.saved_setups(app.selected_car)[index].setup)
	_render_panel()

func _rename_dialog(index: int) -> void:
	var column := VBoxContainer.new()
	var field := LineEdit.new()
	field.text=app.career.saved_setups(app.selected_car)[index].name
	field.max_length=60
	column.add_child(field)
	column.add_child(UI.button("Сохранить имя",func():
		if app.profile.transact(func():return app.career.rename_setup(app.selected_car,index,field.text)): app.show_screen("workshop")
	))
	app.dialog("Название набора",column)

func _duplicate_saved(index: int) -> void:
	if app.profile.transact(func():return app.career.duplicate_setup(app.selected_car,index)): _render_panel()

func _delete_saved(index: int) -> void:
	if app.profile.transact(func():return app.career.delete_setup(app.selected_car,index)): _render_panel()

func _export_dialog() -> void:
	_flush_pending()
	var column := VBoxContainer.new()
	var text := TextEdit.new()
	text.custom_minimum_size=Vector2(900,410)
	text.text=Tuning.encode_setup(spec.name+" · "+app.track_id,app.track_id,setup)
	column.add_child(text)
	column.add_child(UI.button("Скопировать",func():DisplayServer.clipboard_set(text.text); app.notify("Настройка скопирована"),true))
	app.dialog("Экспорт настройки",column)

func _import_dialog() -> void:
	var column := VBoxContainer.new()
	var text := TextEdit.new()
	text.custom_minimum_size=Vector2(900,410)
	text.placeholder_text="Вставь настройку APEX"
	column.add_child(text)
	column.add_child(UI.button("Проверить и применить",func():
		var decoded:=Tuning.decode_setup(text.text,spec,app.profile.data.upgrades[app.selected_car])
		if not decoded.ok: app.notify(decoded.error)
		elif _commit(decoded.setup): app.show_screen("workshop")
	,true))
	app.dialog("Импорт настройки",column)

func _inspection(column: VBoxContainer) -> void:
	var report: Dictionary=app.career.inspect_entry(app.selected_car,str(app.active_event.get("id","")),setup)
	column.add_child(UI.label("Допуск получен" if report.ok else "Нужны изменения",25,UI.GOLD))
	_paragraph(column,report.rule.name)
	for check in report.checks:
		column.add_child(UI.label(("✓ " if check.ok else "— ")+check.name,19,UI.WHITE if check.ok else UI.GOLD))
		_paragraph(column,check.detail)

func _history(column: VBoxContainer) -> void:
	var path=app.get("practice_history_path")
	var records:=Telemetry.load_history(path if path is String else "user://practice-history.json")
	var filtered:=records.filter(func(record):return record.car==app.selected_car)
	if filtered.is_empty():
		_paragraph(column,"После практики здесь появятся реальные измерения машины и сравнение с заводской комплектацией.")
	for index in range(filtered.size()-1,-1,-1):
		var record: Dictionary=filtered[index]
		column.add_child(UI.label("%s · %.0f с" % [app.track(str(record.track)).name,float(record.get("time",0))],21,UI.GOLD))
		_paragraph(column,"Максимальная скорость %.1f км/ч · круг %s" % [float(record.get("top",0)),UI.format_time(float(record.get("bestLap",0)))])
		column.add_child(UI.button("Измерения и сравнение",_trace_dialog.bind(record,records)))

func _trace_dialog(record: Dictionary, records: Array) -> void:
	var column:=VBoxContainer.new()
	var focus:=Telemetry.focus(spec,record.setup,section)
	var key: String="gearbox" if focus=="gearing" else "damperF" if focus=="suspension" else "brakes" if focus=="chassis" else "motor" if spec.id=="volt" else "coolant"
	var factory:=Telemetry.replay_factory(spec,record)
	var comparison:=Telemetry.comparison_window(record,Telemetry.select_previous(record,records))
	var chart:=ThermalPlot.new()
	chart.custom_minimum_size=Vector2(900,260)
	chart.current=record.samples
	chart.factory=factory.samples if factory.available else []
	chart.key=key
	column.add_child(chart)
	_paragraph(column,"Температура, °C · золотая линия: записанный заезд · серая: заводская комплектация при той же нагрузке")
	if not factory.available:_paragraph(column,factory.reason)
	if comparison.available:
		_paragraph(column,"Предыдущий совместимый заезд: %.1f с общего времени. %s" % [comparison.duration,comparison.get("warning","")])
	else:_paragraph(column,comparison.reason)
	var sample: Dictionary=record.samples[-1] if not record.samples.is_empty() else {}
	for metric in Telemetry.metrics(spec,sample,focus):
		_paragraph(column,"%s: %s %s" % [metric.label,"—" if metric.value==null else "%.1f" % metric.value,metric.unit])
	app.dialog("Телеметрия · "+record.track,column)

func _update_forecast() -> void:
	var forecast:=Tuning.forecast(Tuning.tuned_car(spec,setup.installed),setup)
	var keys := ["powerKw","mass","topKmh"]
	var units := ["кВт","кг","км/ч"]
	for index in keys.size():
		var key: String = keys[index]
		var value := roundi(forecast[key])
		var change := value-roundi(factory[key])
		forecast_values[index].text = "%d %s" % [value,units[index]]
		preview_labels[index].text = "%+d к заводу" % change if change else "Завод"
		preview_labels[index].add_theme_color_override("font_color",UI.GOLD if change else UI.MUTED)
	_update_actions()

func _update_actions() -> void:
	undo_button.disabled = undo_stack.is_empty() or running
	redo_button.disabled = redo_stack.is_empty() or running

func _reset_bench() -> void:
	var was_running := running
	pose_dirty=true
	running=false
	working_view=false
	bench=Bench.new(spec,setup,{"mode":bench_mode,"ambient":ambient})
	_mark_tab(display_buttons[0],working_view)
	if play_button: play_button.text="Запустить тест"
	if plot: plot.samples=bench.samples; plot.queue_redraw()
	if app and app.world: app.world.working=false
	if was_running and is_instance_valid(pane):
		_render_panel()

func _toggle_bench() -> void:
	pose_dirty=true
	_flush_pending()
	if bench.frame().finished: bench.reset()
	running=not running
	if running: working_view=true
	_mark_tab(display_buttons[0],working_view)
	play_button.text="Пауза" if running else "Продолжить"
	_render_panel()

func _toggle_explosion() -> void:
	pose_dirty=true
	exploded=not exploded
	app.world.exploded=exploded
	_mark_tab(display_buttons[1],exploded)

func _toggle_working_view() -> void:
	pose_dirty=true
	working_view=not working_view
	_mark_tab(display_buttons[0],working_view)

func _toggle_heat() -> void:
	pose_dirty=true
	heat=not heat
	_mark_tab(display_buttons[2],heat)

func _start_session(kind: String) -> void:
	_flush_pending()
	if app.has_method("start_engineering"): app.start_engineering(kind)
	elif kind == "practice": app._start_engineering_practice()
	else: app.notify("Сначала выбери соревнование для квалификации")

func _process(delta: float) -> void:
	if bench == null or not is_instance_valid(metrics): return
	if not running and not pose_dirty:return
	var frame: Dictionary=bench.step(delta) if running else bench.frame()
	if running and frame.finished:
		running=false
		play_button.text="Повторить"
		_render_panel()
	# This helper owns mechanism poses; GarageWorld's generic name-based loop
	# remains disabled to avoid rotating both a shaft and every child gear.
	app.world.working=false
	motion.apply(delta,frame,running,exploded,heat,bool(app.settings.get("reduced_motion",false)),working_view)
	instrument_elapsed += delta
	if running and not pose_dirty and instrument_elapsed < 0.08: return
	instrument_elapsed = 0.0
	plot.samples=bench.samples
	plot.queue_redraw()
	var sample: Dictionary=frame.thermal.duplicate(true)
	sample.merge(frame,true)
	sample.actualRpm=frame.rpm
	var focus := "chassis" if section in ["brakes","chassis"] else "engine" if section == "vehicle" else section
	var lines: Array=["%.0f об/мин · %.1f кВт · %.0f Н·м" % [frame.rpm,frame.powerKw,frame.torqueNm]]
	for metric in Telemetry.metrics(spec,sample,focus):
		if metric.key=="actualRpm":continue
		var label: String = str(metric.label).replace("Охлаждающая жидкость","Температура ОЖ")
		lines.append("%s  %s %s" % [label,"—" if metric.value==null else "%.1f" % metric.value,metric.unit])
	metrics.text="\n".join(lines)
	var bench_status := "Под нагрузкой" if running else "Завершён" if frame.finished else "Пауза" if frame.elapsed > 0 else "Готов"
	status.text="%s  ·  %.1f / %.0f с" % [bench_status,frame.elapsed,frame.duration]
	status.tooltip_text = "Часть настроек изменена во время проверки" if frame.liveAdjusted else ""
	progress.value = float(frame.elapsed) / maxf(1.0,float(frame.duration))
	pose_dirty=false

func _exit_tree() -> void:
	if app and is_instance_valid(app.world): app.world.working=false

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.ctrl_pressed:
		if event.keycode==KEY_Z:
			_redo() if event.shift_pressed else _undo()
			get_viewport().set_input_as_handled()
		elif event.keycode==KEY_Y:
			_redo()
			get_viewport().set_input_as_handled()

static func _value(value: float, unit: String) -> String:
	return ("%.2f" % value if absf(value)<10 else "%.1f" % value)+(" "+unit if not unit.is_empty() else "")

static func _paragraph(parent: Node, text: String, color: Color=UI.MUTED) -> void:
	var label:=UI.label(text,16,color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x=380
	parent.add_child(label)
