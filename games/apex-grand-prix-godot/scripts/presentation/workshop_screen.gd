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
var mode_button: Button
var mode_selector: OptionButton
var section_buttons: Dictionary = {}
var tab_buttons: Dictionary = {}
var ambient := 25.0

class CurvePlot extends Control:
	var samples: Array = []
	func _draw() -> void:
		var area := Rect2(50,12,maxf(10,size.x-65),maxf(10,size.y-42))
		for i in range(5):
			var y := area.position.y+area.size.y*i/4.0
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(0.5,0.55,0.6,0.16),1)
		if samples.size()<2: return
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
	var stored = app.get("workshop_section")
	if stored is String and stored in ["engine","gearing","suspension","chassis","brakes","vehicle"]: section = stored
	motion = Motion.new()
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.wait_time = 0.25
	add_child(debounce)
	debounce.timeout.connect(_flush_pending)
	UI.place(UI.label("ИНЖЕНЕРНАЯ МАСТЕРСКАЯ",18,UI.GOLD),self,Rect2(70,117,760,28))
	UI.place(UI.label(spec.name,48),self,Rect2(68,145,880,62))
	mode_button = UI.button("Подробно" if not expert else "Просто",_toggle_expert)
	UI.place(mode_button,self,Rect2(1667,140,183,51))
	UI.rule(self,Rect2(70,214,1780,1))
	for index in SECTIONS.size():
		var item: Array = SECTIONS[index]
		var button := UI.button(item[1],_select_section.bind(item[0]))
		button.custom_minimum_size.y = 44
		_mark_tab(button,item[0] == section)
		section_buttons[item[0]]=button
		UI.place(button,self,Rect2(70+index*215,224,207,45))
	var left := Panel.new()
	left.add_theme_stylebox_override("panel",UI.box(UI.PANEL,UI.LINE,2))
	UI.place(left,self,Rect2(70,290,590,636))
	for index in 5:
		var labels := ["Настройки","Детали","Наборы","Допуск","Данные"]
		var ids := ["settings","parts","saved","inspection","history"]
		var button := UI.button(labels[index],_select_tab.bind(ids[index]))
		tab_buttons[ids[index]]=button
		button.add_theme_font_size_override("font_size",16)
		button.custom_minimum_size.y = 44
		UI.place(button,self,Rect2(81+index*114,300,110,44))
	UI.rule(self,Rect2(88,354,554,1))
	pane = Control.new()
	UI.place(pane,self,Rect2(88,370,554,540))
	var inspector := Panel.new()
	inspector.add_theme_stylebox_override("panel",UI.box(Color("191c19f2"),UI.LINE,2))
	UI.place(inspector,self,Rect2(1465,290,385,636))
	UI.place(UI.label("Прогноз настройки",26),self,Rect2(1486,309,344,37))
	for index in 3:
		var captions := ["Мощность","Масса","Макс. скорость"]
		UI.rule(self,Rect2(1487,363+index*55,339,1))
		UI.place(UI.label(captions[index],17,UI.MUTED),self,Rect2(1487,365+index*55,170,51))
		var reading := UI.label("",24)
		reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.place(reading,self,Rect2(1657,365+index*55,169,51))
		forecast_values.append(reading)
	UI.rule(self,Rect2(1487,540,339,1))
	UI.place(UI.label("Данные стенда",26),self,Rect2(1487,553,339,38))
	metrics = UI.label("",18)
	UI.place(metrics,self,Rect2(1487,604,339,148))
	UI.rule(self,Rect2(1487,765,339,1))
	UI.place(UI.label("Температура воздуха",17,UI.MUTED),self,Rect2(1487,783,195,39))
	var air := SpinBox.new()
	air.min_value=15
	air.max_value=40
	air.value=ambient
	air.suffix="°C"
	air.tooltip_text="Температура воздуха на стенде"
	air.value_changed.connect(func(value):ambient=value; _reset_bench())
	UI.place(air,self,Rect2(1684,783,142,39))
	var reset_button:=UI.button("Сброс стенда",_reset_bench)
	reset_button.custom_minimum_size.y=42
	reset_button.add_theme_font_size_override("font_size",17)
	UI.place(reset_button,self,Rect2(1487,850,339,46))
	UI.place(UI.label(app.track().name,22),self,Rect2(686,294,660,39))
	var views := [["front","Спереди"],["rear","Сзади"],["side","Сбоку"],["top","Сверху"],["cockpit","Салон"]]
	for index in views.size():
		var button := UI.button(views[index][1],app.world.view.bind(views[index][0]))
		button.add_theme_font_size_override("font_size",16)
		button.custom_minimum_size.y = 40
		UI.place(button,self,Rect2(686+index*153,655,146,40))
	for index in 3:
		var captions := ["Механизм","Разборка","Нагрев"]
		var actions := [_toggle_working_view,_toggle_explosion,_toggle_heat]
		var button:=UI.button(captions[index],actions[index])
		button.add_theme_font_size_override("font_size",16)
		button.custom_minimum_size.y = 40
		UI.place(button,self,Rect2(686+index*153,704,146,40))
		display_buttons.append(button)
	var lower := Panel.new()
	lower.add_theme_stylebox_override("panel",UI.box(UI.PANEL,UI.LINE,2))
	UI.place(lower,self,Rect2(686,763,754,163))
	UI.place(UI.label("Мощность на стенде · кВт",19),self,Rect2(706,770,425,30))
	status = UI.label("",16,UI.MUTED)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(status,self,Rect2(1063,770,356,30))
	plot = CurvePlot.new()
	plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(plot,self,Rect2(695,802,730,119))
	UI.rule(self,Rect2(70,946,1780,1))
	var undo_button := UI.button("↶",_undo)
	undo_button.tooltip_text = "Отменить изменение"
	UI.place(undo_button,self,Rect2(70,964,65,54))
	var redo_button := UI.button("↷",_redo)
	redo_button.tooltip_text = "Повторить изменение"
	UI.place(redo_button,self,Rect2(142,964,65,54))
	UI.place(UI.button("Сохранить набор",_save_dialog),self,Rect2(217,964,264,54))
	UI.place(UI.button("Гараж",app.show_screen.bind("garage")),self,Rect2(491,964,169,54))
	mode_selector = OptionButton.new()
	for definition in Bench.MODES: mode_selector.add_item(definition.name)
	mode_selector.selected = 0
	mode_selector.item_selected.connect(func(index): bench_mode=Bench.MODES[index].id; _reset_bench())
	UI.place(mode_selector,self,Rect2(686,964,335,54))
	play_button = UI.button("Запустить",_toggle_bench)
	UI.place(play_button,self,Rect2(1031,964,186,54))
	UI.place(UI.button("Практика",_start_session.bind("practice")),self,Rect2(1241,964,180,54))
	UI.place(UI.button("Квалификация",_start_session.bind("qualifying")),self,Rect2(1431,964,236,54))
	UI.place(UI.button("Гонка",app._start_race,true),self,Rect2(1677,964,173,54))
	_show_model()
	_reset_bench()
	_render_panel()
	_update_forecast()

func _mark_tab(button: Button,active: bool) -> void:
	button.add_theme_color_override("font_color",UI.GOLD if active else UI.WHITE)
	if active:
		button.add_theme_stylebox_override("normal",UI.selected_box())
	else:
		button.add_theme_stylebox_override("normal",UI.box(Color("20231ff2"),Color.TRANSPARENT,2))

func _select_section(id: String) -> void:
	_flush_pending()
	section = id
	for key in section_buttons: _mark_tab(section_buttons[key],key==section)
	app.set("workshop_section",id)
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
	app.world.zoom(3.0 if section == "vehicle" else 1.7)
	if is_instance_valid(app.world.current_model):
		Motion.install_components(app.world.current_model,app.selected_car,section,setup.components)
		motion.configure(app.world.current_model,spec)

func _select_tab(id: String) -> void:
	_flush_pending()
	tab = id
	_render_panel()

func _toggle_expert() -> void:
	expert = not expert
	mode_button.text="Просто" if expert else "Подробно"
	_render_panel()

func _render_panel() -> void:
	for key in tab_buttons: _mark_tab(tab_buttons[key],key==tab)
	for child in pane.get_children():
		pane.remove_child(child)
		child.queue_free()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,pane,Rect2(0,0,554,540))
	var column := UI.column(scroll,16)
	column.custom_minimum_size.x = 532
	match tab:
		"parts": _parts(column)
		"saved": _saved(column)
		"inspection": _inspection(column)
		"history": _history(column)
		_: _parameters(column)

func _parameters(column: VBoxContainer) -> void:
	var presets := OptionButton.new()
	var ids := ["balanced","speed","acceleration","grip","stable","drift","track"]
	for title in ["Сбалансированная","Максимальная скорость","Разгон","Сцепление","Устойчивость","Дрифт","Для этой трассы"]: presets.add_item(title)
	presets.item_selected.connect(func(index): _commit(Tuning.preset(spec,setup,ids[index],app.track_id)); _render_panel())
	presets.disabled = _locked() or running
	presets.custom_minimum_size.y = 47
	column.add_child(presets)
	if _locked(): _paragraph(column,"Закрытый парк: доступны тормозной баланс, усилие, давление шин и помощь при пробуксовке.",UI.GOLD)
	for parameter in spec.schema:
		var group: String = parameter.section
		var show: bool = section == "vehicle" or group == section or section == "gearing" and group == "diff" or section == "chassis" and group in ["tyres","aero"]
		if not show or not expert and parameter.key not in SIMPLE: continue
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation",5)
		column.add_child(block)
		var heading := HBoxContainer.new()
		block.add_child(heading)
		var caption := UI.label(parameter.label,19)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.add_child(caption)
		var value_label := UI.label(_value(setup.values[parameter.key],parameter.unit),19,UI.GOLD)
		heading.add_child(value_label)
		var slider := HSlider.new()
		slider.min_value = parameter.min
		slider.max_value = parameter.max
		slider.step = parameter.step
		slider.value = setup.values[parameter.key]
		slider.tooltip_text = parameter.help
		slider.custom_minimum_size.y = 30
		slider.editable = (not _locked() or parameter.key in Tuning.PARC_ALLOWED) and (not running or parameter.key in Bench.LIVE_VALUES)
		slider.value_changed.connect(func(value): value_label.text=_value(value,parameter.unit); _queue_value(parameter.key,value))
		slider.drag_ended.connect(func(_changed): _flush_pending())
		block.add_child(slider)
	if section in ["chassis","vehicle"]:
		column.add_child(UI.label("Состав шин",18))
		var compounds := OptionButton.new()
		for title in ["Дорожные","Спортивные","Мягкие слики","Жёсткие слики"]: compounds.add_item(title)
		compounds.selected = Tuning.COMPOUNDS.find(setup.compound)
		compounds.disabled = _locked() or running
		compounds.item_selected.connect(func(index): var next=setup.duplicate(true); next.compound=Tuning.COMPOUNDS[index]; _commit(next); _render_panel())
		column.add_child(compounds)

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
	if undo_stack.is_empty() or running: return
	var previous: Dictionary = undo_stack.pop_back()
	var current := setup.duplicate(true)
	if _commit(previous,false): redo_stack.append(current)
	else: undo_stack.append(previous)
	_render_panel()

func _redo() -> void:
	if redo_stack.is_empty() or running: return
	var next: Dictionary = redo_stack.pop_back()
	var current := setup.duplicate(true)
	if _commit(next,false): undo_stack.append(current)
	else: redo_stack.append(next)
	_render_panel()

func _parts(column: VBoxContainer) -> void:
	for category in app.catalog.component_categories:
		if section != "vehicle" and category.section != section and not (section == "brakes" and category.id == "brakeCooling"): continue
		column.add_child(UI.label(category.name,23,UI.GOLD))
		for option in spec.components.get(category.id,[]):
			var quote: Dictionary = app.career.component_status(app.selected_car,category.id,option.tier)
			var line := HBoxContainer.new()
			column.add_child(line)
			var text := UI.label(option.get("name", "Уровень %d" % option.tier),17)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text.clip_text = true
			text.tooltip_text = str(option.get("description",""))
			line.add_child(text)
			var installed: bool = setup.components[category.id] == option.tier
			var owned: bool = quote.get("owned",false) or option.tier == 0
			var button := UI.button("Установлено" if installed else "Установить" if owned else UI.money(option.price),_install_component.bind(category.id,option.tier) if owned else _buy_component.bind(category.id,option.tier))
			button.add_theme_font_size_override("font_size",16)
			button.custom_minimum_size=Vector2(168,42)
			button.disabled = installed or _locked() or running or not owned and not quote.get("canBuy",false)
			line.add_child(button)
	column.add_child(UI.label("Пакеты улучшений",23,UI.GOLD))
	var labels := {"engine":"Двигатель","tyres":"Шины","brakes":"Тормоза","aero":"Аэродинамика"}
	for part in Tuning.PARTS:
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
	_paragraph(column,"Купленные компоненты можно устанавливать и снимать бесплатно.")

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
		column.add_child(UI.label(entry.get("trackId",""),15,UI.MUTED))
		var row := HBoxContainer.new()
		column.add_child(row)
		for pair in [["Загрузить",_load_saved.bind(index)],["Имя",_rename_dialog.bind(index)],["Копия",_duplicate_saved.bind(index)],["Удалить",_delete_saved.bind(index)]]:
			var button := UI.button(pair[0],pair[1])
			button.add_theme_font_size_override("font_size",15)
			button.custom_minimum_size=Vector2(118,40)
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
		column.add_child(UI.label("%s · %.0f с" % [record.track,float(record.get("time",0))],21,UI.GOLD))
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
	forecast_values[0].text = "%.0f кВт" % forecast.powerKw
	forecast_values[1].text = "%.0f кг" % forecast.mass
	forecast_values[2].text = "%.0f км/ч" % forecast.topKmh

func _reset_bench() -> void:
	pose_dirty=true
	running=false
	working_view=false
	bench=Bench.new(spec,setup,{"mode":bench_mode,"ambient":ambient})
	_mark_tab(display_buttons[0],working_view)
	if play_button: play_button.text="Запустить"
	if plot: plot.samples=bench.samples; plot.queue_redraw()
	if app and app.world: app.world.working=false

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
	plot.samples=bench.samples
	plot.queue_redraw()
	var sample: Dictionary=frame.thermal.duplicate(true)
	sample.merge(frame,true)
	sample.actualRpm=frame.rpm
	var focus := "chassis" if section in ["brakes","chassis"] else "engine" if section == "vehicle" else section
	var lines: Array=["%.0f об/мин · %.1f кВт · %.0f Н·м" % [frame.rpm,frame.powerKw,frame.torqueNm]]
	for metric in Telemetry.metrics(spec,sample,focus):
		if metric.key=="actualRpm":continue
		lines.append("%s: %s %s" % [metric.label,"—" if metric.value==null else "%.1f" % metric.value,metric.unit])
	metrics.text="\n".join(lines)
	status.text="%.1f / %.0f с%s" % [frame.elapsed,frame.duration," · настройки изменены во время проверки" if frame.liveAdjusted else ""]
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
	label.custom_minimum_size.x=500
	parent.add_child(label)
