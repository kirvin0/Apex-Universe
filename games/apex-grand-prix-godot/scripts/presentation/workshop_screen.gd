extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Bench = preload("res://scripts/engineering/native_bench.gd")
const ManualInstruments = preload("res://scripts/presentation/manual_instruments.gd")
const BenchSound = preload("res://scripts/audio/native_audio.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const Finish = preload("res://scripts/presentation/workshop_finish.gd")
const Motion = preload("res://scripts/presentation/assembly_motion.gd")
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const Chart = preload("res://scripts/presentation/workshop_chart.gd")
const FONT = preload("res://assets/fonts/GolosText.ttf")
const SECTIONS = [["engine","Двигатель"],["gearing","Трансмиссия"],["suspension","Подвеска"],["chassis","Шасси"],["brakes","Тормоза"],["vehicle","Машина"]]
# These inspection presets use S1 local metres relative to the named
# assembly. The first eight menu slots retain their fleet-wide meanings.
const COCKPIT_VIEW := 7
const FIRST_DETAIL := 8
const DETAIL_VIEWS := {
	"engine":[
		["Поршни и коленвал","Engine",Vector3(0,.595,1.15),Vector3(1,.24,-.31),1.34,true],
		["Клапаны и распредвалы","Engine",Vector3(0,.751,1.225),Vector3(1,.44,.28),.48,true],
		["Привод ГРМ","Engine",Vector3(0,.629,1.47),Vector3(.255,.17,1),1.17,true],
		["Турбина","Engine",Vector3(-.36,.58,1.039),Vector3(.22,.15,-1),.52,false]],
	"suspension":[
		["Передняя стойка","Suspension",Vector3(.62,.54,1.25),Vector3(.84,.46,1),2.07,false],
		["Задняя подвеска","Suspension",Vector3(.51,.52,-1.25),Vector3(.95,.5,-1),2.07,false]],
	"chassis":[
		["Полуоси и ШРУСы","Driveline",Vector3(.29,.384,-1.23),Vector3(.11,.88,1),1.43,false],
		["Дифференциал","Driveline",Vector3(0,.35,-1.25),Vector3(-.39,.94,1),.87,false]],
	"gearing":[
		["Шестерни","Gearbox",Vector3(.05,.44,.265),Vector3(-.78,.78,-.34),1.28,false],
		["Сцепление","Gearbox",Vector3(0,.44,.648),Vector3(-.3,.32,1),1.08,false]],
	"brakes":[
		["Передний суппорт","wheel_fl",Vector3(.036,.024,-.143),Vector3(.92,.54,-.48),.58,false],
		["Диск и ступица","wheel_fl",Vector3(.034,0,0),Vector3(.96,.43,.23),1.09,false]]
}
const GLASS_LINE = Color("dce1ea")
const INK = Color("0b1017")
const PANEL = UI.PANEL
const FIELD = Color("f0f2f7")
const BLUE = Color("087775")
const ACCENT = UI.PRIMARY
const GREEN = Color("057353")
const PLOT_RECT = Rect2(554,710,404,221)
const MODEL_CENTER = Vector2(960,590)
const MODEL_SIZE = Vector2(755,430)
const DEFAULT_MODE = {"engine":"pull","gearing":"gearing","suspension":"suspension","chassis":"chassis","brakes":"brakes","vehicle":"vehicle"}
const BENCH_STATUS = {
	"braking":"Торможение", "cooling":"Охлаждение", "accelerating":"Разгон потока",
	"holding":"Постоянная скорость", "coasting":"Снижение скорости", "ready":"Подготовка"
}
const BENCH_VIEWS = {
	"pull": {
		"hint":"Узнай пиковую мощность и тягу по мере роста оборотов.",
		"plots":[["Мощность","л.с.",["powerHp","Двигатель"],["wheelPowerHp","Колёса"]],["Крутящий момент","Н·м",["torqueNm","Двигатель"]]],
		"readings":[["powerHp","На двигателе","л.с."],["wheelPowerHp","На колёсах","л.с."],["torqueNm","Крутящий момент","Н·м"],["rpm","Обороты","об/мин"]]
	},
	"endurance": {
		"hint":"Длительная нагрузка показывает, когда нагрев снижает мощность.",
		"plots":[["Охлаждение","°C",["coolant","Жидкость"],["oil","Масло"]],["Доступная мощность","%",["powerFactor","Двигатель",100.0]]],
		"readings":[["coolant","Антифриз","°C"],["oil","Масло","°C"],["powerFactor","Доступная мощность","%",100.0],["rpm","Обороты","об/мин"]]
	},
	"gearing": {
		"hint":"Посмотри, как меняются передача и нагрев в серии разгонов.",
		"plots":[["Передача","",["gear","Ступень",1.0,true]],["Нагрев трансмиссии","°C",["gearbox","Коробка"],["clutch","Сцепление"]]],
		"readings":[["gear","Передача",""],["rpm","Обороты","об/мин"],["gearbox","Коробка","°C"],["clutch","Сцепление","°C"]]
	},
	"suspension": {
		"hint":"Ролики имитируют неровности. Сравни оси по нагреву и расчётному контакту шин.",
		"plots":[["Нагрев амортизаторов","°C",["damperF","Передние"],["damperR","Задние"]],["Контакт шин","%",["contactF","Передние",100.0],["contactR","Задние",100.0]]],
		"readings":[["damperF","Стойки спереди","°C"],["damperR","Стойки сзади","°C"],["contactF","Контакт спереди","%",100.0],["contactR","Контакт сзади","%",100.0]]
	},
	"chassis": {
		"hint":"С ростом скорости потока меняется расчётный прижим каждой оси.",
		"plots":[["Прижимная сила","Н",["downforceFrontN","Передняя ось"],["downforceRearN","Задняя ось"]],["Скорость потока","км/ч",["speedKmh","Поток"]]],
		"readings":[["downforceN","Общий прижим","Н"],["speedKmh","Скорость потока","км/ч"],["downforceFrontN","Прижим спереди","Н"],["downforceRearN","Прижим сзади","Н"]]
	},
	"brakes": {
		"hint":"Серия торможений показывает нагрев и расчётное усилие на каждой оси.",
		"plots":[["Температура тормозов","°C",["brakes","Диски"]],["Тормозное усилие","Н",["brakeForceFrontN","Передняя ось"],["brakeForceRearN","Задняя ось"]]],
		"readings":[["brakes","Тормозные диски","°C"],["speedKmh","Скорость роликов","км/ч"],["brakeForceFrontN","Усилие спереди","Н"],["brakeForceRearN","Усилие сзади","Н"]]
	},
	"vehicle": {
		"hint":"Разгон на роликах показывает скорость и мощность, которая доходит до колёс.",
		"plots":[["Мощность","л.с.",["powerHp","Двигатель"],["wheelPowerHp","Колёса"]],["Скорость","км/ч",["speedKmh","Ролики"]]],
		"readings":[["speedKmh","Скорость роликов","км/ч"],["gear","Передача",""],["powerHp","На двигателе","л.с."],["wheelPowerHp","На колёсах","л.с."]]
	}
}
const SIMPLE = ["ecu","tc","coolingDuct","fanDuty","finalDrive","shiftRpm","powerLock","coastLock","rideF","rideR","springF","springR","camberF","camberR","pressureF","pressureR","wing","brakeBias","brakeForce"]
var manual := false
const ServicePanel = preload("res://scripts/presentation/workshop_service.gd")
const Wear = preload("res://scripts/engineering/part_wear.gd")
var service_panel: ServicePanel
var station_button: Button
var wear_preview: Label
var tune_hint: Label
var manual_panel: ManualInstruments
var manual_back: Panel
var manual_button: Button
var automatic_button: Button
var automatic_panel: Control
var manual_shortcut: Button
var bench_air: SpinBox
var air_label: Label
var bench_reset: Button
var bench_sound: BenchSound
var held_keys := {}
var held_mouse := Vector2.ZERO
var triggers := Vector2.ZERO
var parts := preload("res://scripts/presentation/workshop_parts.gd").new()
var bench_layer: Control
var settings_layer: Control
var summary_layer: Control
var summary_readings: Array[Label] = []
var summary_deltas: Array[Label] = []
var section_glyphs: Dictionary = {}
var pane_caption: Label
var expand_charts: Button
var expand_model: Button
var inspection: Control
var inspection_status: Label
var inspection_play: Button
var inspection_readings: Label
var hidden_for_inspection: Array[Control] = []
var done_button: Button
var app
var spec: Dictionary
var setup: Dictionary
var section := "engine"
const Detail = preload("res://scripts/presentation/workshop_detail.gd")
var detail_kit := Detail.new()
var tab := "settings"
var expert := false
var heat := false
var exploded := false
var running := false:
	set(value):
		running = value
		if app and is_instance_valid(app._menu_audio): app._menu_audio.set_audition(value)
var working_view := false
var pose_dirty := true
var bench
var motion
var charts: Array[Control] = []
var expanded_charts: Array[Control] = []
var expanded_play: Button
var expanded_status: Label
var reading_titles: Array[Label] = []
var reading_values: Array[Label] = []
var mode_hint: Label
var bench_view: Dictionary
var plotted_samples := 0
var status: Label
var forecast_values: Array[Label] = []
var display_buttons: Array[Button] = []
var guide_button:Button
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
var fonts: Dictionary = {}

func build(owner_app) -> void:
	app = owner_app
	size = Vector2(1920,1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _workshop_theme()
	spec = app.car()
	setup = app.career.active_setup(app.selected_car)
	factory = Tuning.forecast(spec,Tuning.factory_setup(spec))
	var stored = app.get("workshop_section")
	if stored is String and DEFAULT_MODE.has(stored):
		section = stored
	motion = Motion.new()
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.wait_time = 0.25
	add_child(debounce)
	debounce.timeout.connect(_flush_pending)
	_build_navigation()
	_build_settings_panel()
	_build_model_controls()
	_build_bench_panel()
	_build_summary()
	if Wear.supports(spec.id):
		service_panel = ServicePanel.new()
		service_panel.build(self)
	add_child(parts)
	parts.build(self)
	_build_footer()
	_select_section(section)
	_update_forecast()
	get_viewport().size_changed.connect(_refit_model)
	get_window().focus_exited.connect(_focus_lost)
	Input.joy_connection_changed.connect(_pad_changed)

func _font(weight: int) -> Font:
	if not fonts.has(weight):
		var variation := FontVariation.new()
		variation.base_font = FONT
		var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
		variation.variation_opentype = {wght:float(weight)}
		fonts[weight] = variation
	return fonts[weight]

func _label(caption: String, font_size: int, color: Color = UI.TEXT, weight: int = 450) -> Label:
	var label := UI.label(caption,font_size,color)
	label.add_theme_font_override("font",_font(weight))
	return label

func _workshop_theme() -> Theme:
	var local := UI.theme()
	local.default_font = _font(450)
	local.default_font_size = 17
	for kind in ["OptionButton","LineEdit"]:
		local.set_stylebox("normal",kind,UI.box(FIELD,GLASS_LINE,9))
		local.set_stylebox("hover",kind,UI.box(Color("dce1ea"),BLUE,5))
		local.set_stylebox("focus",kind,UI.box(Color.TRANSPARENT,ACCENT,5,2))
	for state in ["normal","hover","read_only"]:
		var entry := local.get_stylebox(state,"LineEdit").duplicate() as StyleBoxFlat
		entry.content_margin_left = 10
		entry.content_margin_right = 7
		local.set_stylebox(state,"LineEdit",entry)
	local.set_stylebox("background","ProgressBar",UI.rail(Color("dce1ea")))
	local.set_stylebox("fill","ProgressBar",UI.rail(ACCENT))
	local.set_stylebox("slider","HSlider",UI.rail(Color("c8cdd8")))
	local.set_stylebox("grabber_area","HSlider",UI.rail(ACCENT))
	local.set_stylebox("grabber_area_highlight","HSlider",UI.rail(ACCENT.lightened(0.18)))
	return local

func _surface(rect: Rect2, color: Color = PANEL) -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(color,GLASS_LINE,10))
	UI.place(panel,bench_layer,rect)

func _build_navigation() -> void:
	UI.place(_label("ТЮНИНГ",16,ACCENT,700),self,Rect2(57,102,360,22))
	var car_title := UI.title(spec.name,43)
	car_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.place(car_title,self,Rect2(51,124,430,60))
	var tabs := [["settings","Настройка",175],["parts","Детали",142],["bench","Стенд",129]]
	if Wear.supports(spec.id): tabs.append(["service","Сервис",143])
	tabs.append_array([["inspection","Допуск",151],["saved","Наборы",150],["history","История",170]])
	var x := 474
	for entry in tabs:
		var action := _action_button(entry[1],_select_tab.bind(entry[0]))
		action.name = "WorkshopTab_"+entry[0]
		action.add_theme_font_size_override("font_size",20)
		tab_buttons[entry[0]] = action
		UI.place(action,self,Rect2(x,108,entry[2],61))
		x+=int(entry[2])+9
	var back := _action_button("←   Назад     Esc",app._leave_workshop)
	back.name = "WorkshopBack"
	back.tooltip_text = "Вернуться туда, откуда открыта мастерская"
	UI.place(back,self,Rect2(1642,114,224,50))
	section_strip = UI.plate(self,Rect2(54,186,1812,67),UI.PANEL,Color.TRANSPARENT,8)
	for index in SECTIONS.size():
		var item: Array = SECTIONS[index]
		var button := _action_button("      "+str(item[1]),_select_section.bind(item[0]))
		button.name = "WorkshopSection_"+str(item[0])
		button.accessibility_name = item[1]
		button.add_theme_font_size_override("font_size",21)
		var text_width := _font(550).get_string_size(item[1],HORIZONTAL_ALIGNMENT_LEFT,-1,21).x
		section_glyphs[item[0]]=UI.glyph(button,item[0],Rect2(112-text_width*.5,15,28,28))
		section_buttons[item[0]] = button
		UI.place(button,self,Rect2(59+index*301,191,296,57))

func _layer() -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(layer,self,Rect2(0,0,1920,1080))
	return layer

const Pages = preload("res://scripts/presentation/workshop_pages.gd")
const TASKS := ["Мощность и охлаждение","Передачи и дифференциал","Клиренс и амортизаторы","Шины и аэродинамика","Усилие и баланс","Все параметры"]
var settings_frame: Panel
var section_strip: Panel
var rail: Control
var book: Control
var summary_change: Button
var rail_notes: Dictionary = {}
var bench_shortcut: Button
var list_track := false

func _build_settings_panel() -> void:
	settings_layer=_layer()
	settings_frame=UI.plate(settings_layer,Rect2(54,277,486,661),UI.SHEET,Color.TRANSPARENT)
	pane_caption=_label("Параметры",28,UI.TEXT,675)
	UI.place(pane_caption,settings_layer,Rect2(78,297,423,43))
	station_button=app.FuelStation.shortcut(app,settings_layer,Rect2(280,293,222,48))
	station_button.hide()
	pane = Control.new()
	UI.place(pane,settings_layer,Rect2(78,355,442,558))
	wear_preview = _label("",16,BLUE,550)
	wear_preview.name = "WearPrediction"
	wear_preview.visible = false
	wear_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.place(wear_preview,settings_layer,Rect2(78,861,433,59))

func _build_summary() -> void:
	summary_layer=_layer()
	rail=_layer()
	UI.plate(rail,Rect2(54,202,313,567),PANEL,Color.TRANSPARENT)
	UI.place(_label("УЗЛЫ МАШИНЫ",16,UI.SECONDARY,700),rail,Rect2(78,225,250,27))
	# Keep the six buttons alive when moving between adjustments and the test rig.
	move_child(rail,0)
	for i in SECTIONS.size():
		var id: String=SECTIONS[i][0]
		var note:=_label(TASKS[i],16,UI.SECONDARY)
		rail_notes[id]=note
		UI.place(note,section_buttons[id],Rect2(58,41,227,29))
	var background:=UI.plate(summary_layer,Rect2(54,795,1116,143),PANEL,Color.TRANSPARENT)
	background.name="Forecast"
	for i in 3:
		var x:=80+i*202
		if i>0:UI.rule(summary_layer,Rect2(x-18,816,1,100))
		UI.place(_label(["Мощность","Масса","Макс. скорость"][i],17,UI.SECONDARY),summary_layer,Rect2(x,813,180,28))
		var reading:=_label("",26,UI.TEXT,690)
		var delta:=_label("",18,ACCENT,620)
		UI.place(reading,summary_layer,Rect2(x,846,175,40))
		UI.place(delta,summary_layer,Rect2(x,890,188,30))
		summary_readings.append(reading)
		summary_deltas.append(delta)
	UI.rule(summary_layer,Rect2(663,816,1,100))
	tune_hint=_label("",17,UI.SECONDARY)
	tune_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.place(tune_hint,summary_layer,Rect2(690,808,455,56))
	manual_shortcut=_action_button("Ручной стенд   →",_open_program.bind(true),true)
	manual_shortcut.name="ManualShortcut"
	UI.place(manual_shortcut,summary_layer,Rect2(687,868,219,50))
	bench_shortcut=_action_button("Автотест",_open_program.bind(false))
	bench_shortcut.name="BenchShortcut"
	UI.place(bench_shortcut,summary_layer,Rect2(918,868,225,50))
	summary_change=_action_button("Сравнить с заводской",Pages.factory.bind(self))
	summary_change.name="CompareStock"
	UI.place(summary_change,summary_layer,Rect2(906,709,246,52))
	book=_layer()
	book.name="SetupBook"
	book.hide()

func _layout_task() -> void:
	var tuning:=tab=="settings"
	var document:=tab in ["saved","inspection","history"]
	var surface: Control=app.body.get_node("ShowroomInput")
	rail.visible=tuning
	book.visible=document
	section_strip.visible=not tuning and not document
	if app.canvas.has_node("MenuBackdrop"):
		var mat=app.canvas.get_node("MenuBackdrop").material
		if mat:mat.set_shader_parameter("stage",4 if tuning else 2)
	settings_layer.visible=tab not in ["parts","saved","inspection","history"]
	summary_layer.visible=tuning
	settings_frame.position=Vector2(1192,202) if tuning else Vector2(54,277)
	settings_frame.size=Vector2(674,736) if tuning else Vector2(486,661)
	pane_caption.position=Vector2(1220,229) if tuning else Vector2(78,297)
	pane_caption.text="Регулировки" if tuning else "Ресурс" if tab=="service" else "Настройки узла"
	pane.position=Vector2(1220,285) if tuning else Vector2(78,355)
	pane.size=Vector2(618,629) if tuning else Vector2(442,500 if tab=="bench" else 558)
	section_title.visible=not document
	camera_menu.visible=not document
	section_title.position=Vector2(399,211) if tuning else Vector2(573,290)
	camera_menu.position=Vector2(887,206) if tuning else Vector2(1091,287)
	expand_model.position=Vector2(691,206) if tuning else Vector2(893,287)
	surface.visible=not document
	if tuning:
		surface.position=Vector2(376,262)
		surface.size=Vector2(810,434)
	for j in display_buttons.size():
		display_buttons[j].visible=not document
		if tuning:display_buttons[j].position=Vector2(390+j*168,709)
	for i in SECTIONS.size():
		var k: String=SECTIONS[i][0]
		var button: Button=section_buttons[k]
		button.visible=not document
		button.position=Vector2(64,268+i*81) if tuning else Vector2(59+i*301,191)
		button.size=Vector2(293,77) if tuning else Vector2(296,57)
		rail_notes[k].visible=tuning
		var text_width:=_font(550).get_string_size(SECTIONS[i][1],HORIZONTAL_ALIGNMENT_LEFT,-1,21).x
		section_glyphs[k].position=Vector2(15,21) if tuning else Vector2(112-text_width*.5,15)
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT if tuning else HORIZONTAL_ALIGNMENT_CENTER
		button.text=SECTIONS[i][1] if tuning else "      "+str(SECTIONS[i][1])
		_mark_panel_tab(button,k==section)

func _build_model_controls() -> void:
	section_title = _label("",29,UI.TEXT,620)
	UI.place(section_title,self,Rect2(573,290,318,48))
	var views := [["front","Спереди"],["rear","Сзади"],["side","Сбоку"],["top","Сверху"],["axle_f","Передняя ось"],["axle_r","Задняя ось"],["cockpit","Салон"]]
	camera_menu = OptionButton.new()
	camera_menu.accessibility_name = "Ракурс 3D-модели"
	camera_menu.add_item("Общий вид")
	for item in views:
		camera_menu.add_item(item[1])
	camera_menu.item_selected.connect(func(index):
		if index == 0:
			_show_model()
			return
		if index >= FIRST_DETAIL:
			_focus_detail(index)
			return
		_leave_detail()
		var angle: String = views[index-1][0]
		if angle in ["axle_f","axle_r"]:
			_focus_axle(angle == "axle_f")
			return
		app.world.camera_target = Vector3(0,0.5,0)
		app.world.view(angle)
		if angle != "cockpit":
			_frame_model(app.world.current_model)
	)
	UI.place(camera_menu,self,Rect2(1091,287,274,51))
	expand_model = _action_button("На весь экран",_toggle_inspection)
	expand_model.name = "ExpandBenchModel"
	expand_model.tooltip_text = "Осмотреть узел крупно во время испытания"
	UI.place(expand_model,self,Rect2(893,287,184,51))
	inspection = _layer()
	inspection.hide()
	move_child(inspection,0)
	var header := Panel.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_stylebox_override("panel",UI.box(UI.PANEL,Color.TRANSPARENT,14))
	UI.place(header,inspection,Rect2(42,24,1836,80))
	var bar := Panel.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel",UI.box(PANEL,GLASS_LINE,14))
	UI.place(bar,inspection,Rect2(42,960,1836,84))
	inspection_play = _action_button("Запустить тест",_toggle_bench,true)
	UI.place(inspection_play,inspection,Rect2(1632,976,226,52))
	inspection_status = _label("",19,ACCENT,600)
	inspection_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(inspection_status,inspection,Rect2(974,979,289,45))
	manual_back = UI.plate(inspection,Rect2(1394,292,472,458),PANEL,GLASS_LINE)
	var guide := _label("Поворот мышью    /    Масштаб колёсиком",18,UI.SECONDARY)
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(guide,inspection,Rect2(633,43,654,41))
	inspection_readings = _label("",18,UI.TEXT,550)
	inspection_readings.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inspection_readings.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.place(inspection_readings,inspection,Rect2(1267,963,348,78))
	var captions := ["В разрезе","Разборка","Нагрев"]
	var actions := [_toggle_working_view,_toggle_explosion,_toggle_heat]
	var tips := ["Показать, как устроен узел","Раздвинуть детали для осмотра","Подсветить нагретые детали"]
	for index in captions.size():
		var button := _action_button(captions[index],actions[index])
		button.toggle_mode = true
		button.tooltip_text = tips[index]
		display_buttons.append(button)
		UI.place(button,self,Rect2(572+index*171,865,161,52))
	var enlarge := _action_button("Развернуть графики",_open_chart_view)
	expand_charts=enlarge
	enlarge.name = "ExpandBenchCharts"
	UI.place(enlarge,self,Rect2(1157,649,224,41))
	for index in 2:
		var chart := Chart.new()
		chart.follow_samples = true
		charts.append(chart)
		UI.place(chart,self,Rect2(PLOT_RECT.position+Vector2(index*420,0),PLOT_RECT.size))

func _action_button(caption: String, callback: Callable, primary: bool = false) -> Button:
	var button := UI.button(caption,callback,primary)
	button.custom_minimum_size.y = 0
	button.add_theme_font_size_override("font_size",18)
	button.add_theme_font_override("font",_font(550))
	button.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,ACCENT,5,2))
	if not primary:
		button.add_theme_stylebox_override("normal",UI.box(FIELD,GLASS_LINE,9))
		button.add_theme_stylebox_override("hover",UI.box(Color("dce1ea"),BLUE,9))
		button.add_theme_stylebox_override("pressed",UI.box(Color("d4dff8"),ACCENT,9))
	return button

func _build_bench_panel() -> void:
	bench_layer = _layer()
	_surface(Rect2(1394,277,472,661))
	UI.place(_label("Стенд",27,UI.TEXT,675),bench_layer,Rect2(1418,291,141,40))
	status = _label("",16,UI.SECONDARY,550)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(status,bench_layer,Rect2(1558,295,283,34))
	manual_button = _action_button("Вручную",_open_program.bind(true))
	manual_button.name="ManualDrive"
	automatic_button = _action_button("Автотест",_open_program.bind(false))
	automatic_button.name="AutomaticDrive"
	UI.place(manual_button,bench_layer,Rect2(1418,338,206,43))
	UI.place(automatic_button,bench_layer,Rect2(1636,338,206,43))
	automatic_panel = Control.new()
	automatic_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(automatic_panel,bench_layer,Rect2(0,0,1920,1080))
	manual_panel = ManualInstruments.new()
	manual_panel.name="ManualInstruments"
	UI.place(manual_panel,self,Rect2(1418,390,424,408))
	manual_panel.build(self)
	mode_selector = OptionButton.new()
	mode_selector.accessibility_name = "Программа испытаний"
	for index in Bench.MODES.size():
		var definition: Dictionary = Bench.MODES[index]
		mode_selector.add_item(definition.name,index)
	mode_selector.item_selected.connect(func(index):
		_flush_pending()
		var program: Dictionary = Bench.MODES[index]
		if section!=program.section: _select_section(program.section)
		mode_selector.select(index)
		bench_mode = program.id
		_reset_bench()
	)
	UI.place(mode_selector,automatic_panel,Rect2(1418,396,424,44))
	mode_hint = _label("",16,UI.SECONDARY)
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.place(mode_hint,automatic_panel,Rect2(1418,448,424,51))
	play_button = _action_button("Запустить тест",_toggle_bench,true)
	play_button.name="StandPlay"
	UI.place(play_button,bench_layer,Rect2(1418,507,275,50))
	bench_reset = _action_button("Сбросить",func():
		_flush_pending()
		_reset_bench()
	)
	bench_reset.name="StandReset"
	bench_reset.tooltip_text = "Очистить графики и остудить узел до начальной температуры"
	UI.place(bench_reset,bench_layer,Rect2(1706,507,136,50))
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.max_value = 1
	UI.place(progress,automatic_panel,Rect2(1418,568,424,5))
	air_label=_label("Температура воздуха",17,UI.SECONDARY)
	UI.place(air_label,bench_layer,Rect2(1418,585,280,37))
	bench_air = SpinBox.new()
	bench_air.min_value = 15
	bench_air.max_value = 40
	bench_air.value = ambient
	bench_air.suffix = "°C"
	bench_air.accessibility_name = "Температура воздуха на стенде"
	bench_air.tooltip_text = "При изменении температуры испытание начнётся заново"
	bench_air.value_changed.connect(func(value):
		_flush_pending()
		ambient = value
		_reset_bench()
	)
	UI.place(bench_air,bench_layer,Rect2(1718,582,124,39))
	for index in 4:
		var x := 1418 + (index % 2)*218
		var y := 637 + floori(index / 2.0)*71
		UI.plate(automatic_panel,Rect2(x,y,206,64),FIELD,Color.TRANSPARENT,7)
		var title := _label("",15,UI.SECONDARY)
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var reading := _label("—",23,UI.TEXT,610)
		reading_titles.append(title)
		reading_values.append(reading)
		UI.place(title,automatic_panel,Rect2(x+10,y+6,186,21))
		UI.place(reading,automatic_panel,Rect2(x+10,y+26,186,33))
	UI.rule(automatic_panel,Rect2(1418,785,424,1),GLASS_LINE)
	UI.place(_label("Прогноз относительно заводской версии",16,UI.SECONDARY),automatic_panel,Rect2(1418,793,424,27))
	var captions := ["Мощность","Масса","Макс. скорость"]
	for index in captions.size():
		var y := 822 + index*32
		UI.place(_label(captions[index],17,UI.TEXT),automatic_panel,Rect2(1418,y,178,31))
		var reading := _label("",19,UI.TEXT,570)
		reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.place(reading,automatic_panel,Rect2(1616,y,128,31))
		forecast_values.append(reading)
		var comparison := _label("",17,ACCENT,550)
		comparison.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.place(comparison,automatic_panel,Rect2(1757,y,85,31))
		preview_labels.append(comparison)

func _open_program(by_hand: bool) -> void:
	if tab!="bench": _select_tab("bench")
	if by_hand==manual: return
	_flush_pending()
	manual=by_hand
	if manual and not heat: _toggle_heat()
	if section=="gearing" and camera_menu.selected==0:
		_orient_gearbox()
		_refit_model()
	bench_mode=DEFAULT_MODE[section]
	for index in Bench.MODES.size():
		if Bench.MODES[index].id==bench_mode: mode_selector.select(index)
	var refresh := not running
	_reset_bench()
	if refresh: _render_panel()

func _layout_bench() -> void:
	var supported: bool = DEFAULT_MODE[section] in Bench.MANUAL_PROGRAMS
	manual_shortcut.visible=supported
	bench_shortcut.position.x=918 if supported else 687
	bench_shortcut.size.x=225 if supported else 456
	manual_button.disabled=not supported
	manual_button.tooltip_text="" if supported else "Для этого узла доступна автоматическая программа"
	UI.segment(manual_button,manual)
	UI.segment(automatic_button,not manual)
	if not supported: manual_button.add_theme_color_override("font_disabled_color",Color("485260"))
	manual_panel.visible=manual and tab=="bench"
	manual_back.visible=manual
	manual_panel.position.y = 315 if inspection.visible else 390
	automatic_panel.visible=not manual
	play_button.position.y=862 if manual else 507
	bench_reset.position.y=play_button.position.y
	bench_air.position.y=804 if manual else 582
	air_label.position.y=bench_air.position.y+3
	if manual: manual_panel.configure(bench)

func _build_footer() -> void:
	UI.rule(self,Rect2(54,959,1812,1),GLASS_LINE)
	UI.glyph(self,"check",Rect2(58,997,22,22),ACCENT)
	UI.place(_label("Автосохранение",18,UI.SECONDARY),self,Rect2(92,994,212,37))
	guide_button=_action_button("Найти настройку",_find_parameter)
	guide_button.name="FindParameter"
	guide_button.tooltip_text="Перейти к параметру машины по его названию"
	UI.place(guide_button,self,Rect2(853,981,293,54))

	UI.place(_action_button("Сохранить набор",_save_dialog),self,Rect2(303,981,224,54))
	undo_button = _action_button("Отмена",_undo)
	undo_button.accessibility_name = "Отменить изменение"
	undo_button.tooltip_text = "Отменить изменение · Ctrl+Z / ⌘Z"
	UI.place(undo_button,self,Rect2(539,981,141,54))
	redo_button = _action_button("Повтор",_redo)
	redo_button.accessibility_name = "Повторить изменение"
	redo_button.tooltip_text = "Повторить изменение · Ctrl+Y / ⇧⌘Z"
	UI.place(redo_button,self,Rect2(690,981,141,54))
	var practice:=_action_button("Практика",_start_session.bind("practice"))
	practice.name="TrackPractice"
	practice.tooltip_text="Практика · "+str(app.track().name)
	UI.place(practice,self,Rect2(1195,983,208,48))
	var destination: String = {"garage":"в гараж","home":"на главную","settings":"в настройки","career":"в карьеру","valley":"к карте"}.get(app.workshop_return,"к заезду")
	var done := _action_button("Готово   ·   "+destination,app._leave_workshop,true)
	done.name = "WorkshopDone"
	done_button = done
	UI.place(done,self,Rect2(1420,975,446,64))

func _mark_panel_tab(button: Button, active: bool) -> void:
	var main := button in tab_buttons.values()
	if main:
		UI.tab(button,active,20)
		return
	var fill := Color("e6ecff") if active else Color.TRANSPARENT
	var background := UI.box(fill,Color.TRANSPARENT,7,0)
	var hover := background.duplicate() as StyleBoxFlat
	hover.bg_color = Color("dce1ea")
	button.add_theme_stylebox_override("normal",background)
	button.add_theme_stylebox_override("hover",hover)
	button.add_theme_stylebox_override("pressed",hover)
	button.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("485260"),7,1))
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,ACCENT if active else UI.SECONDARY if key=="font_color" else UI.TEXT)
	if tab=="settings":
		for state in ["normal","hover","pressed","focus"]:
			var skin:=button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			skin.content_margin_left=58
			skin.content_margin_bottom=26
			if active and state=="normal":skin.bg_color=Color("cad8f3")
			button.add_theme_stylebox_override(state,skin)
	var icon = section_glyphs[section_buttons.find_key(button)]
	icon.ink=ACCENT if active else UI.SECONDARY
	icon.queue_redraw()

# Keep the live assembly, camera selector and the test clock. The only
# change is the inspection viewport and the surrounding controls.
func _toggle_inspection() -> void:
	if tab not in ["bench","settings"]: return
	var surface := app.body.get_node("ShowroomInput") as Control
	var backdrop := app.canvas.get_node("MenuBackdrop") as Control
	if not inspection.visible:
		_flush_pending()
		for child in get_children() + [app.top,backdrop]:
			if child is Control and child.visible and child not in [expand_model,section_title,camera_menu,manual_panel] and not (child is Button and child in display_buttons):
				hidden_for_inspection.append(child)
				child.hide()
		inspection.show()
		manual_panel.position.y = 315
		expand_model.text = "Свернуть    Esc"
		expand_model.position = Vector2(1674,38)
		section_title.position = Vector2(61,38)
		section_title.size.x = 552
		_assembly_title(section)
		camera_menu.position = Vector2(62,976)
		camera_menu.size.x = 344
		for i in display_buttons.size():
			display_buttons[i].position = Vector2(425+i*176,976)
			display_buttons[i].size.y = 52
		surface.position = Vector2(0,90)
		surface.size = Vector2(1384 if manual else 1920,864)
		_update_readings(bench.frame())
		inspection_play.visible = tab=="bench"
		if inspection_play.visible: inspection_play.grab_focus()
		else: expand_model.grab_focus()
	else:
		inspection.hide()
		manual_panel.position.y = 390
		for child in hidden_for_inspection: child.show()
		hidden_for_inspection.clear()
		section_title.position = Vector2(573,290)
		section_title.size.x = 318
		_assembly_title(section)
		expand_model.text = "На весь экран"
		expand_model.position = Vector2(893,287)
		camera_menu.position = Vector2(1091,287)
		camera_menu.size.x = 274
		_arrange_stage()
		expand_model.grab_focus()
	_refit_model()

func _arrange_stage() -> void:
	var charts_open := tab=="bench"
	var browsing := tab=="parts"
	bench_layer.visible=charts_open
	manual_panel.visible=charts_open and manual
	summary_layer.visible=not charts_open and not browsing and tab!="service"
	if service_panel:
		service_panel.visible=tab=="service"
		station_button.visible=service_panel.visible
		wear_preview.visible=charts_open
		pane.size.y=500 if charts_open else 558
	settings_layer.visible=not browsing
	parts.visible=browsing
	UI.slanted(done_button,true)
	expand_charts.visible=charts_open
	expand_model.visible=charts_open or tab=="settings"
	for chart in charts: chart.visible=charts_open
	for i in display_buttons.size():
		display_buttons[i].position=Vector2(572+i*171,647 if charts_open else 865)
		display_buttons[i].size.y=44 if charts_open else 52
	var input: Control=app.body.get_node("ShowroomInput")
	input.position=Vector2(546,340)
	input.size=Vector2(828,300 if charts_open else 508)
	pane_caption.text={"service":"Ресурс","saved":"Мои наборы","history":"История практики","inspection":"Техосмотр"}.get(tab,"Настройки узла")
	if guide_button:guide_button.disabled=running or inspection.visible
	_layout_task()
	for key in tab_buttons: _mark_panel_tab(tab_buttons[key],key==tab)

func _assembly_title(id: String) -> void:
	for item in SECTIONS:
		if item[0]==id: section_title.text=(str(spec.name)+"    /    " if inspection.visible else "")+str(item[1])

func _select_section(id: String) -> void:
	_flush_pending()
	section = id
	manual = manual and DEFAULT_MODE[id] in Bench.MANUAL_PROGRAMS
	for key in section_buttons:
		_mark_panel_tab(section_buttons[key],key == section)
	_arrange_stage()
	app.set("workshop_section",id)
	if panel_scroll:
		panel_scroll.scroll_vertical = 0
	bench_mode = DEFAULT_MODE[id]
	for index in Bench.MODES.size():
		if Bench.MODES[index].id == bench_mode:
			mode_selector.select(index)
			break
	if tab!="parts":
		_show_model()
		if section=="brakes" and camera_menu.item_count>=FIRST_DETAIL+2:
			camera_menu.select(FIRST_DETAIL+1)
			_focus_detail(FIRST_DETAIL+1)
	_reset_bench()
	_render_panel()

func _show_model(part_section: String = "", components: Dictionary = {}, packages: Dictionary = {}, sample := "") -> void:
	if part_section.is_empty() and tab=="parts" and not parts.entries.is_empty():
		parts._refresh()
		return
	var model_section := section if part_section.is_empty() else part_section
	camera_menu.select(0)
	for index in [5,6]:
		camera_menu.set_item_disabled(index,model_section not in ["suspension","chassis","brakes"])
	camera_menu.set_item_disabled(COCKPIT_VIEW,model_section != "vehicle")
	while camera_menu.item_count > FIRST_DETAIL:
		camera_menu.remove_item(camera_menu.item_count-1)
	if tab != "parts":
		for view in Detail.details(app.selected_car,model_section,DETAIL_VIEWS):
			camera_menu.add_item(view[0])
	_assembly_title(model_section)
	pose_dirty = true
	app.world.working = false
	var levels: Dictionary = components if not components.is_empty() else setup.components
	var preview := levels.duplicate()
	preview.merge(setup.installed if packages.is_empty() else packages,true)
	var prepared := detail_kit.build(app.selected_car,model_section,preview,sample)
	app.world.show_assembly(app.selected_car,model_section,prepared)
	var overview_zoom := {"engine":1.23,"gearing":2.1,"brakes":2.8,"suspension":5.5,"chassis":5.5,"vehicle":5.9}
	app.world.zoom(float(overview_zoom[model_section]))
	if is_instance_valid(app.world.current_model):
		var model: Node3D = app.world.current_model
		if not prepared: Motion.install_components(model,app.selected_car,model_section,levels)
		if model_section=="vehicle" and not prepared: app._apply_paint(app.selected_car)
		Finish.apply(model,model_section,app.paint_color(app.selected_car))
		var bounds := Geometry.bounds(model)
		model.position.y -= maxf(0.0,bounds.position.y)
		# The studio floor shades individual parts. Four contact patches only fit a whole car.
		motion.configure(model,spec,setup)
		if manual and model_section=="gearing" and tab!="parts": _orient_gearbox()
		# The parts view frames the visible geometry after applying its selection.
		if part_section.is_empty(): _frame_model(model)

func _orient_gearbox() -> void:
	# Look across the shafts, from the side opposite the valve body. The
	# S1 and Veloce use different local axes from the other transmissions.
	var angle := Vector2(0,1.65)
	if manual:
		match spec.id:
			"aurora": angle=Vector2(-.52,3.15)
			"veloce": angle=Vector2(2.75,2.60)
			"volt": angle=Vector2(2.84,2.76)
			_: angle=Vector2(2.52,4.0)
	app.world.orbit=angle.x
	app.world.height=angle.y

func _model_center() -> Vector2:
	if inspection.visible: return Vector2(720 if manual else 960,522)
	if tab=="settings":return Vector2(776,483)
	return Vector2(966,489) if tab=="bench" else MODEL_CENTER

func _leave_detail() -> void:
	var world = app.world
	if not world.detail_orbit: return
	world.detail_orbit = false
	world.height = 1.65
	world.distance = 2.8
	world.orbit = 0.0
	world.orbit_offset = Vector2.ZERO
	motion.core_only = false
	pose_dirty = true

func _focus_detail(index: int) -> void:
	var world = app.world
	var views: Array = Detail.details(app.selected_car,world.assembly_section,DETAIL_VIEWS)
	if index < FIRST_DETAIL or index-FIRST_DETAIL >= views.size(): return
	var preset: Array = views[index-FIRST_DETAIL]
	motion.core_only = bool(preset[5])
	if motion.core_only or world.assembly_section in ["engine","gearing"]:
		# A close-up of an external attachment must restore its housing even
		# when the previous preset isolated the crank and valve train.
		working_view = not (preset.size()>6 and bool(preset[6]))
		display_buttons[0].set_pressed_no_signal(working_view)
		if exploded: _toggle_explosion()
	pose_dirty = true
	_aim_detail(preset)

func _aim_detail(preset: Array) -> void:
	var world = app.world
	var mount := world.current_model.find_child(preset[1],true,false) as Node3D
	if not mount: return
	world.detail_orbit = true
	world.camera_target = world.to_local(mount.to_global(preset[2]))
	var direction: Vector3 = preset[3]
	world.orbit = atan2(direction.x,direction.z) - atan2(.69,-.73)
	world.distance = float(preset[4]) * (.75 if inspection.visible else 1.97 if tab=="bench" else 1.24)
	world.height = world.distance * direction.y / Vector2(direction.x,direction.z).length()
	world.orbit_offset = Vector2.ZERO
	world._camera_pose()
	_center_model_on_screen(world.to_global(world.camera_target),_model_center())

func _focus_axle(front: bool) -> void:
	var world = app.world
	var axle_z := float(spec.phys.get("wb",2.5)) * (0.5 if front else -0.5)
	world.camera_target = Vector3(0,0.48,axle_z)
	world.distance = 3.05 if inspection.visible else 5.15
	world.height = 1.75
	world.orbit = 0.41 + (PI if front else 0.0)
	world.orbit_offset = Vector2.ZERO
	world._camera_pose()
	_center_model_on_screen(world.to_global(world.camera_target),_model_center()-Vector2(0,60))

func _refit_model() -> void:
	if not is_instance_valid(camera_menu) or not is_instance_valid(app.world.current_model):
		return
	if camera_menu.selected == COCKPIT_VIEW:
		return
	if camera_menu.selected >= FIRST_DETAIL:
		_focus_detail(camera_menu.selected)
		return
	if camera_menu.selected in [5,6]:
		_focus_axle(camera_menu.selected == 5)
	else:
		_frame_model(app.world.current_model)

func _frame_model(model: Node3D) -> void:
	if not is_instance_valid(model):
		return
	var camera: Camera3D = app.world.camera
	app.world.orbit_offset = Vector2.ZERO
	app.world._camera_pose()
	var bounds := _projected_model_bounds(model,camera)
	if not bounds.has_area():
		return
	var target: Vector2 = (Vector2(1690,760) if inspection.visible else Vector2(728,385) if tab=="settings" else Vector2(768,267) if tab=="bench" else MODEL_SIZE) * app.canvas.scale
	if inspection.visible and manual: target=Vector2(1270,725)*app.canvas.scale
	for attempt in 3:
		var ratio := maxf(bounds.size.x / target.x,bounds.size.y / target.y)
		if absf(ratio-1.0)<.025: break
		var current: float=app.world.distance
		app.world.zoom(current*(ratio-1.0)*.82)
		if is_equal_approx(current,app.world.distance): break
		bounds = _projected_model_bounds(model,camera)
	var depth := maxf(0.1,-camera.to_local(model.global_position).z)
	_center_model_on_screen(camera.project_position(bounds.get_center(),depth),_model_center())
	var ring_radius := 1.04 if app.world.assembly_section == "engine" else 1.1
	app.world.stage_floor.set_shader_parameter("display_radius",ring_radius * app.world.distance / 4.7)

func _center_model_on_screen(point: Vector3, center: Vector2 = MODEL_CENTER) -> void:
	var camera: Camera3D = app.world.camera
	var reference_center: Vector2 = app.canvas.position + center * app.canvas.scale
	var depth := maxf(0.1,-camera.to_local(point).z)
	var correction := point - camera.project_position(reference_center,depth)
	app.world.orbit_offset = Vector2(correction.dot(camera.global_basis.x),correction.dot(camera.global_basis.y))
	app.world._camera_pose()

func _projected_model_bounds(model: Node3D, camera: Camera3D) -> Rect2:
	var edges := Rect2()
	var first := true
	for instance in model.find_children("*","MeshInstance3D",true,false):
		if not instance.is_visible_in_tree() or instance.mesh == null:
			continue
		var box: AABB = instance.get_aabb()
		for corner in 8:
			var point: Vector3 = instance.global_transform * box.get_endpoint(corner)
			if camera.is_position_behind(point):
				continue
			var projected := camera.unproject_position(point)
			edges = Rect2(projected,Vector2.ZERO) if first else edges.expand(projected)
			first = false
	return edges

func _select_tab(id: String) -> void:
	if tab==id: return
	if inspection.visible: _toggle_inspection()
	_flush_pending()
	if running: _toggle_bench()
	var preview := tab=="parts"
	tab = id
	_arrange_stage()
	if panel_scroll: panel_scroll.scroll_vertical = 0
	if preview:
		working_view=false
		display_buttons[0].set_pressed_no_signal(false)
		_show_model()
	elif tab!="parts":
		_refit_model()
	_render_panel()
	UI.reveal(book if book.visible else panel_scroll,app.settings.reduced_motion)
	tab_buttons[id].grab_focus()

func _toggle_expert() -> void:
	_flush_pending()
	expert = not expert
	_render_panel()

func _render_panel() -> void:
	for node in book.get_children():
		book.remove_child(node)
		node.queue_free()
	if book.visible:
		Pages.render(self,book)
		_update_actions()
		return
	if tab=="parts":
		parts.open_section()
		_update_actions()
		return
	var scroll_position := panel_scroll.scroll_vertical if is_instance_valid(panel_scroll) else 0
	for child in pane.get_children():
		pane.remove_child(child)
		child.queue_free()
	panel_scroll = ScrollContainer.new()
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_scroll.follow_focus = true
	UI.place(panel_scroll,pane,Rect2(Vector2.ZERO,pane.size))
	var column := UI.column(panel_scroll,10 if tab in ["settings","bench"] else 14)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match tab:
		"service": service_panel.populate(column)
		_: _parameters(column)
	panel_scroll.set_deferred("scroll_vertical",scroll_position)
	_update_actions()

func _find_parameter(query:String="")->void:
	if running or inspection.visible:return
	var form:=VBoxContainer.new()
	form.add_theme_constant_override("separation",17)
	var find:=LineEdit.new()
	find.name="ParameterSearch"
	find.custom_minimum_size=Vector2(978,57)
	find.placeholder_text="Название параметра или узла"
	find.clear_button_enabled=true
	form.add_child(find)
	var scroll:=ScrollContainer.new()
	scroll.follow_focus=true
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y=466
	form.add_child(scroll)
	var list:=UI.column(scroll,3)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var filter_items:=func(text:String):
		var shown:=0
		for row:Button in list.get_children():
			row.visible=str(row.get_meta("query")).contains(text.strip_edges().to_lower().replace("ё","е"))
			if row.visible:shown+=1
		form.get_node("Empty").visible=shown==0
		scroll.scroll_vertical=0
	for param:Dictionary in spec.schema:
		var id:String={"diff":"gearing","tyres":"chassis","aero":"chassis"}.get(param.section,param.section)
		if not section_buttons.has(id):id="vehicle"
		var title:String=param.label
		if param.key=="ecu" and service_panel:title="Мощность мотора"
		var category:String=section_buttons[id].accessibility_name
		var option:=UI.button(title,_locate.bind(id,param.key))
		option.name="Find_"+str(param.key)
		option.set_meta("query",(title+" "+category+" "+param.label+" "+param.key).to_lower().replace("ё","е"))
		option.tooltip_text=param.help
		UI.row_action(option,id,false,56)
		option.add_theme_font_size_override("font_size",19)
		option.clip_text=true
		option.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		for state in ["normal","hover","pressed","focus"]:
			option.get_theme_stylebox(state).content_margin_right=278
		list.add_child(option)
		var unit:=UI.label(category+"    →",18,UI.SECONDARY)
		unit.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		UI.place(unit,option,Rect2(680,16,230,31))
	var empty:=UI.label("Параметр не найден. Попробуй другое название.",20,UI.SECONDARY)
	empty.name="Empty"
	form.add_child(empty)
	find.text_changed.connect(filter_items)
	find.text_submitted.connect(func(_value):
		for row in list.get_children():
			if row.visible:
				row.pressed.emit()
				return)
	find.text=query
	filter_items.call(query)
	app.dialog("Настройки машины",form,Vector2(1120,797))
	find.grab_focus()
	find.select_all()

func _locate(id:String,key:String)->void:
	app._dismiss_dialog()
	expert=expert or key not in SIMPLE
	if tab!="settings":_select_tab("settings")
	_select_section(id)
	var control:=pane.find_child("Adjust_"+key,true,false) as HSlider
	if control:
		control.grab_focus()
		panel_scroll.ensure_control_visible.call_deferred(control)

func _parameters(column: VBoxContainer) -> void:
	var heading := UI.row(column,8)
	var presets:=_action_button("Подобрать под задачу   →" if tab=="settings" else "Готовые настройки",Pages.choose.bind(self),tab=="settings")
	presets.name="ChooseGoal"
	presets.disabled=_locked() or running
	presets.custom_minimum_size.y=50
	presets.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.add_child(presets)
	var mode_button := _action_button("Только основные" if expert else "Все параметры",_toggle_expert)
	mode_button.name="ToggleExpert"
	mode_button.add_theme_font_size_override("font_size",16)
	mode_button.custom_minimum_size.x = 119
	for state in ["normal","hover","pressed"]:
		var face := mode_button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		face.content_margin_left = 10
		face.content_margin_right = 10
		mode_button.add_theme_stylebox_override(state,face)
	heading.add_child(mode_button)
	if _locked():
		_paragraph(column,"Закрытый парк: доступны тормозной баланс, усилие, давление шин и помощь при пробуксовке.",ACCENT)
	var last_axle := ""
	for parameter in spec.schema:
		var group: String = parameter.section
		var show: bool = section == "vehicle" or group == section or section == "gearing" and group == "diff" or section == "chassis" and group in ["tyres","aero"]
		if not show or not expert and parameter.key not in SIMPLE:
			continue
		var caption: String = parameter.label
		if parameter.key=="ecu" and service_panel:
			parameter=parameter.duplicate()
			parameter.max=Tuning.max_ecu(spec.id)
			caption="Мощность мотора"
			parameter.help="Предел этой машины — %d %%. Форсировка повышает износ и нагрев. Проверь охлаждение на стенде." % roundi(parameter.max*100) if parameter.max>1.0 else "Уменьши мощность, чтобы снизить нагрев и расход энергии."
		if parameter.key == "shiftRpm":
			caption = "Обороты переключения"
		if section == "suspension":
			var axle := caption.get_slice(":",0)
			if axle != last_axle:
				column.add_child(_label(axle,16,BLUE,570))
				last_axle = axle
			caption = caption.get_slice(":",1).strip_edges()
			caption = caption.left(1).to_upper() + caption.substr(1)
		if parameter.key in ["pressureF","pressureR"]:
			parameter = parameter.duplicate()
			parameter.help = "Задаёт давление относительно атмосферы при стартовой температуре шины 65 °C. В заезде давление меняется с температурой внутри каждой шины. Показания видны на внешней камере в практике из раздела «Шасси»."
		_parameter_row(column,parameter,caption)
	if section in ["chassis","vehicle"]:
		column.add_child(_label("Состав шин",18))
		var compounds := OptionButton.new()
		for title in ["Дорожные","Спортивные","Мягкие слики","Жёсткие слики"]:
			compounds.add_item(title)
		compounds.selected = Tuning.COMPOUNDS.find(setup.compound)
		compounds.disabled = _locked() or running
		compounds.item_selected.connect(func(index):
			_flush_pending()
			var next := setup.duplicate(true)
			next.compound = Tuning.COMPOUNDS[index]
			_commit(next)
			_render_panel()
		)
		column.add_child(compounds)
	if manual and tab=="bench":
		manual_panel.add_guidance(self,column)

func _parameter_row(column: VBoxContainer, parameter: Dictionary, caption: String) -> void:
	column.add_child(HSeparator.new())
	var row := UI.row(column,12)
	var block := UI.column(row,6)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := UI.row(block,6)
	var name_label := _label(caption,18,UI.TEXT,550)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_label)
	var help := _action_button("?",_parameter_help.bind(parameter))
	help.tooltip_text = parameter.help
	help.accessibility_name = "Что меняет параметр: " + str(parameter.label)
	help.custom_minimum_size = Vector2(33,32)
	help.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	help.add_theme_font_size_override("font_size",14)
	var help_box := UI.box(Color.TRANSPARENT,GLASS_LINE,8)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		help_box.set_content_margin(side,0)
	help.add_theme_stylebox_override("normal",help_box)
	help.add_theme_stylebox_override("hover",help_box)
	heading.add_child(help)
	if running and not bench.live_limits(parameter.key).is_empty():
		help.modulate = ACCENT
		help.tooltip_text = "Можно менять во время теста. " + parameter.help
	var slider := HSlider.new()
	slider.name="Adjust_"+str(parameter.key)
	slider.custom_minimum_size.y=26
	slider.min_value = parameter.min
	slider.max_value = parameter.max
	slider.step = parameter.step
	slider.value = setup.values[parameter.key]
	slider.scrollable = false
	slider.tooltip_text = parameter.help
	slider.custom_minimum_size.y = 30
	slider.editable = (not _locked() or parameter.key in Tuning.PARC_ALLOWED) and (not running or not bench.live_limits(parameter.key).is_empty())
	slider.accessibility_name = str(parameter.label)
	block.add_child(slider)
	var value_field := SpinBox.new()
	var scale_factor := 100.0 if parameter.key=="ecu" and service_panel!=null else 1.0
	value_field.min_value = slider.min_value*scale_factor
	value_field.max_value = roundf(slider.max_value*scale_factor) if scale_factor>1 else slider.max_value
	value_field.step = slider.step*scale_factor
	value_field.value = slider.value*scale_factor
	value_field.editable = slider.editable
	value_field.suffix = "%" if scale_factor>1 else parameter.unit
	value_field.accessibility_name = str(parameter.label) + " · точное значение"
	value_field.custom_minimum_size.x = 168 if parameter.unit.length() > 4 else 124
	value_field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_field.get_line_edit().add_theme_font_size_override("font_size",17)
	slider.value_changed.connect(func(value):
		value_field.set_value_no_signal(value*scale_factor)
		_queue_value(parameter.key,value)
	)
	value_field.value_changed.connect(func(value): slider.value = value/scale_factor)
	slider.drag_ended.connect(func(_changed): _flush_pending())
	row.add_child(value_field)
	if tab=="settings":
		var reset:=_action_button("",func():
			slider.value=parameter.value
			_flush_pending()
			slider.grab_focus())
		reset.name="Stock_"+str(parameter.key)
		reset.accessibility_name="Вернуть заводское значение · "+caption
		reset.tooltip_text=reset.accessibility_name+" · "+Pages.formatted(parameter,parameter.value)
		reset.custom_minimum_size=Vector2(45,45)
		reset.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(reset)
		UI.glyph(reset,"refresh",Rect2(11,11,23,23),UI.SECONDARY)
		var changed:=func(v):
			reset.disabled=not slider.editable or is_equal_approx(v,parameter.value)
			reset.modulate.a=.4 if reset.disabled else 1.
		slider.value_changed.connect(changed)
		changed.call(slider.value)
		var explanation:=UI.explanation(column,str(parameter.help).get_slice(". ",0).trim_suffix(".")+".",17)
		explanation.max_lines_visible=2
		explanation.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		explanation.tooltip_text=str(parameter.help)
		explanation.mouse_filter=Control.MOUSE_FILTER_PASS

func _parameter_help(parameter: Dictionary) -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	_paragraph(content,str(parameter.help),UI.TEXT)
	if parameter.key in ["pressureF","pressureR"]:
		_paragraph(content,"Это давление на старте при 65 °C. В заезде оно растёт по мере прогрева шины изнутри. Показания каждого колеса доступны в практике.")
	_paragraph(content,"Заводское значение  100 %" if parameter.key=="ecu" and service_panel else "Заводское значение  "+_value(parameter.value,parameter.unit))
	var reset := UI.button("Вернуть заводское значение",func():
		_queue_value(parameter.key,parameter.value)
		_flush_pending()
		app._close_dialog()
		_render_panel()
	)
	reset.disabled = (_locked() and parameter.key not in Tuning.PARC_ALLOWED) or (running and bench.live_limits(parameter.key).is_empty())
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
	_accept_committed(previous,remember)
	return true

func _accept_committed(previous: Dictionary, remember: bool) -> void:
	setup = app.career.active_setup(app.selected_car)
	if remember and JSON.stringify(previous) != JSON.stringify(setup):
		undo_stack.append(previous)
		if undo_stack.size()>40: undo_stack.pop_front()
		redo_stack.clear()
	if is_instance_valid(app.wallet): app.wallet.text=UI.money(app.profile.data.credits)
	_update_forecast()
	if not running: _reset_bench()
	if section=="vehicle": motion.set_wing(setup.values)
	var ratios_changed := false
	if service_panel and section=="gearing":
		for n in range(1,spec.get("hardware",{}).get("ratios",[]).size()+1):
			var key := "gear%d"%n
			if previous.values.get(key)!=setup.values.get(key): ratios_changed = true
	if tab!="parts" and (previous.components!=setup.components or previous.installed!=setup.installed or ratios_changed): _show_model()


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
	if tab=="parts": parts.refresh_installed()
	else: _render_panel()

func _redo() -> void:
	_flush_pending()
	if redo_stack.is_empty() or running: return
	var next: Dictionary = redo_stack.pop_back()
	var current := setup.duplicate(true)
	if _commit(next,false): undo_stack.append(current)
	else: redo_stack.append(next)
	if tab=="parts": parts.refresh_installed()
	else: _render_panel()


func _save_dialog() -> void:
	_flush_pending()
	_name_dialog(-1)

func _load_saved(index: int) -> void:
	if _commit(app.career.saved_setups(app.selected_car)[index].setup):
		app.notify("Набор применён")
		_render_panel()

func _rename_dialog(index: int) -> void:
	_name_dialog(index)

func _name_dialog(index: int) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",16)
	var field := LineEdit.new()
	field.placeholder_text = "Название набора" if index>=0 else str(spec.name)+" · "+str(app.track().name)
	field.max_length = 60
	field.custom_minimum_size.y = 56
	if index>=0: field.text = app.career.saved_setups(app.selected_car)[index].name
	column.add_child(field)
	var save := _action_button("Сохранить",func():
		if index>=0 and field.text.strip_edges().is_empty():
			app.notify("Введи название набора")
			return
		var okay: bool = app.profile.transact(func():
			if index>=0: return app.career.rename_setup(app.selected_car,index,field.text)
			var title := field.text.strip_edges()
			if title.is_empty():title = str(spec.name)+" · "+str(app.track().name)
			return app.career.save_setup(app.selected_car,title,app.track_id)>=0
		)
		if okay:
			app._close_dialog()
			if tab=="saved": _render_panel()
			app.notify("Набор сохранён")
		else:
			app.notify("Можно сохранить до 30 наборов для машины" if app.career.saved_setups(app.selected_car).size()>=30 else "Не удалось сохранить набор")
	,true)
	save.name = "SaveSetup"
	save.custom_minimum_size.y = 52
	field.text_submitted.connect(func(_value):save.pressed.emit())
	column.add_child(save)
	app.dialog("Название набора" if index>=0 else "Сохранить набор",column)
	field.grab_focus()
	field.select_all()

func _duplicate_saved(index: int) -> void:
	if app.profile.transact(func():return app.career.duplicate_setup(app.selected_car,index)):
		_render_panel()
		app.notify("Копия добавлена в конец списка")
	else:
		app.notify("Не удалось создать копию. Лимит для машины — 30 наборов.")

func _delete_saved(index: int) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",20)
	var title := _label(app.career.saved_setups(app.selected_car)[index].name,22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = 580
	column.add_child(title)
	var row := UI.row(column,12)
	var cancel := _action_button("Отмена",app._close_dialog)
	var remove := _action_button("Удалить набор",func():
		if app.profile.transact(func():return app.career.delete_setup(app.selected_car,index)):
			app._close_dialog()
			_render_panel()
		else: app.notify("Не удалось удалить набор")
	)
	remove.name = "DeleteSetup"
	for action in [cancel,remove]:
		action.custom_minimum_size = Vector2(280,54)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action)
	app.dialog("Удалить набор?",column)
	cancel.grab_focus()

func _export_dialog() -> void:
	_flush_pending()
	var column := VBoxContainer.new()
	var text := TextEdit.new()
	text.custom_minimum_size=Vector2(900,410)
	text.text=Tuning.encode_setup(spec.name+" · "+app.track_id,app.track_id,setup)
	column.add_child(text)
	column.add_child(_action_button("Скопировать",func():DisplayServer.clipboard_set(text.text); app.notify("Настройка скопирована"),true))
	app.dialog("Экспорт настройки",column)

func _import_dialog() -> void:
	var column := VBoxContainer.new()
	var text := TextEdit.new()
	text.custom_minimum_size=Vector2(900,410)
	text.placeholder_text="Вставь настройку MOTERRAIN"
	column.add_child(text)
	column.add_child(_action_button("Проверить и применить",func():
		var decoded:=Tuning.decode_setup(text.text,spec,app.profile.data.upgrades[app.selected_car])
		if not decoded.ok: app.notify(decoded.error)
		elif _commit(decoded.setup):
			app._close_dialog()
			_render_panel()
			app.notify("Настройка применена")
	,true))
	app.dialog("Импорт настройки",column)

func _trace_dialog(record: Dictionary, records: Array) -> void:
	var column := VBoxContainer.new()
	var focus := Telemetry.focus(spec,record.setup,section)
	var key: String = "gearbox" if focus == "gearing" else "damperF" if focus == "suspension" else "brakes" if focus == "chassis" else "motor" if spec.id == "volt" else "coolant"
	var factory_trace := Telemetry.replay_factory(spec,record)
	var comparison := Telemetry.comparison_window(record,Telemetry.select_previous(record,records))
	var chart := Chart.new()
	chart.custom_minimum_size = Vector2(900,260)
	var series := [{"key":key,"label":"Заезд","color":ACCENT}]
	var samples: Array = record.samples.duplicate(true)
	if factory_trace.available:
		series.append({"key":"factory","label":"Заводская настройка","color":BLUE})
		for index in samples.size():
			samples[index].factory = factory_trace.samples[index].get(key)
	column.add_child(chart)
	chart.configure("Температура","°C",series,float(record.get("time",0)))
	chart.set_samples(samples)
	if not factory_trace.available:
		_paragraph(column,factory_trace.reason)
	if comparison.available:
		_paragraph(column,"Предыдущий совместимый заезд: %.1f с общего времени. %s" % [comparison.duration,comparison.get("warning","")])
	else:
		_paragraph(column,comparison.reason)
	var sample: Dictionary = samples[-1] if not samples.is_empty() else {}
	for metric in Telemetry.metrics(spec,sample,focus):
		_paragraph(column,"%s: %s %s" % [metric.label,"—" if metric.value == null else "%.1f" % metric.value,metric.unit])
	if not samples.is_empty():
		_tyre_history(column,samples)
	app.dialog("Телеметрия · "+record.track,column)

func _tyre_history(column: VBoxContainer, samples: Array) -> void:
	var has_wheels: bool = samples.any(func(point): return point.has("tempFL"))
	var suffixes: Array = Telemetry.WHEEL_SUFFIXES if has_wheels else ["F","R"]
	var positions := ["Переднее левое","Переднее правое","Заднее левое","Заднее правое"] if has_wheels else ["Передняя ось","Задняя ось"]
	var channels := ["temp","core","pressure","wear"] if has_wheels else ["temp","pressure","wear"]
	var headers := ["Протектор, °C","Внутри, °C","Давление, psi","Износ, %"] if has_wheels else ["Температура, °C","Давление¹, psi","Износ, %"]
	var heading := _label("Шины",21,ACCENT)
	column.add_child(heading)
	var scrub := HSlider.new()
	scrub.accessibility_name = "Момент измерения шин"
	scrub.max_value = samples.size()-1
	scrub.step = 1
	scrub.value = scrub.max_value
	scrub.editable = samples.size()>1
	column.add_child(scrub)
	var table := GridContainer.new()
	table.columns = channels.size()+1
	table.add_theme_constant_override("h_separation",24)
	column.add_child(table)
	table.add_child(_label("Колесо" if has_wheels else "Ось",16,UI.SECONDARY))
	for title in headers: table.add_child(_label(title,16,UI.SECONDARY))
	var cells: Array[Label] = []
	for position_name in positions:
		table.add_child(_label(position_name,17))
		for channel in channels:
			var cell := _label("—",17)
			table.add_child(cell)
			cells.append(cell)
	var show_sample := func(index: float):
		var point: Dictionary = samples[int(index)]
		heading.text = "Шины  ·  %.1f с" % point.t
		var cell_index := 0
		for suffix in suffixes:
			for key in channels:
				var value = point.get(key+suffix)
				cells[cell_index].text = "%.1f" % (value * (100.0 if key=="wear" else 1.0)) if Telemetry._finite(value) else "—"
				cell_index += 1
	scrub.value_changed.connect(show_sample)
	show_sample.call(scrub.value)
	if not has_wheels:
		_paragraph(column,"¹ В этой записи давление рассчитывалось по средней температуре оси.")

func _update_forecast() -> void:
	if service_panel:
		var boost: float = setup.values.ecu-1
		var hot: bool = setup.values.coolingDuct<55 or setup.values.fanDuty<55
		tune_hint.text = "Форсировка +%.0f %%   ·   "%(boost*100)+("Риск перегрева" if hot else "Выше износ") if boost>.001 else "Слабое охлаждение   ·   Риск перегрева" if hot else "Выше 100 % мотор изнашивается быстрее"
		if spec.id=="volt" and not hot: tune_hint.text="Нагрев моторов и инвертора снижает тягу"
		tune_hint.add_theme_color_override("font_color",ServicePanel.WARN if hot or boost>.001 else UI.SECONDARY)
	var forecast:=Tuning.forecast(Tuning.tuned_car(spec,setup.installed),setup)
	var keys := ["powerKw","mass","topKmh"]
	var units := ["л.с.","кг","км/ч"]
	for index in keys.size():
		var key: String = keys[index]
		var conversion := Tuning.KW_PER_METRIC_HP if key == "powerKw" else 1.0
		var value := roundi(forecast[key]/conversion)
		var change := value-roundi(factory[key]/conversion)
		forecast_values[index].text = "%d %s" % [value,units[index]]
		summary_readings[index].text=forecast_values[index].text
		summary_deltas[index].text="%+d %s" % [change,units[index]] if change else "Как с завода"
		summary_deltas[index].add_theme_font_size_override("font_size",22 if change else 16)
		var improved := change<0 if key=="mass" else change>0
		summary_deltas[index].add_theme_color_override("font_color",UI.SECONDARY if not change else ACCENT if improved else Color("9d4c02"))
		preview_labels[index].text = "%+d" % change if change else "—"
		preview_labels[index].tooltip_text = "Разница с заводской настройкой"
		preview_labels[index].add_theme_color_override("font_color",UI.PRIMARY if change else UI.SECONDARY)
	_update_actions()

func _update_actions() -> void:
	if guide_button:guide_button.disabled=running or inspection.visible
	undo_button.disabled = undo_stack.is_empty() or running
	redo_button.disabled = redo_stack.is_empty() or running

func _reset_bench() -> void:
	_release_inputs()
	if is_instance_valid(bench_sound): bench_sound.stop_all()
	var was_running := running
	pose_dirty = true
	running = false
	working_view = motion.core_only
	bench = Bench.new(spec,setup,{"mode":bench_mode,"ambient":ambient,"manual":manual,"service":app.profile.data.get("service",{})})
	_layout_bench()
	display_buttons[0].set_pressed_no_signal(working_view)
	play_button.text = "Запустить" if manual else "Запустить тест"
	_configure_charts()
	_update_readings(bench.frame())
	if app and app.world:
		app.world.working = false
	if was_running and is_instance_valid(pane):
		_render_panel()

func _configure_charts() -> void:
	bench_view = BENCH_VIEWS[bench_mode].duplicate(true)
	if spec.id == "aurora" and bench_mode == "suspension":
		bench_view.hint = "Ход каждого колеса в миллиметрах. Плюс означает сжатие, минус — отбой."
		bench_view.readings = [["fl","Спереди слева","мм",1000.0],["fr","Спереди справа","мм",1000.0],
			["rl","Сзади слева","мм",1000.0],["rr","Сзади справа","мм",1000.0]]
	if spec.id == "volt":
		if bench_mode == "endurance":
			bench_view.plots[0] = ["Нагрев электропривода","°C",["motor","Мотор"],["inverter","Инвертор"]]
			bench_view.readings[0] = ["motor","Электромотор","°C"]
			bench_view.readings[1] = ["inverter","Инвертор","°C"]
		elif bench_mode == "gearing":
			bench_view.plots[1] = ["Нагрев редуктора","°C",["gearbox","Редуктор"]]
			if manual:
				bench_view.plots[0]=["Мощность привода","кВт",["wheelPowerKw","Тяга"],["regenKw","Возврат"]]
			bench_view.readings[2] = ["gearbox","Редуктор","°C"]
			bench_view.readings[3] = ["wheelPowerHp","На колёсах","л.с."]
	if manual and bench_mode=="pull":
		bench_view.plots = [["Мощность","л.с.",["powerHp","На валу"]],BENCH_VIEWS.endurance.plots[0]]
		if bench.model.electric:
			bench_view.plots[1]=["Температура","°C",["motor","Мотор"],["inverter","Инвертор"]]
	mode_hint.text = bench_view.hint
	for index in charts.size():
		_set_chart_series(charts[index],index)
	for index in reading_titles.size():
		reading_titles[index].text = bench_view.readings[index][1]
		reading_titles[index].tooltip_text = bench_view.readings[index][1]
	plotted_samples = 0

func _set_chart_series(chart: Control, index: int) -> void:
	var definition: Array = bench_view.plots[index]
	var series: Array = []
	for field_index in range(2,definition.size()):
		var field: Array = definition[field_index]
		series.append({
			"key":field[0], "label":field[1], "color":ACCENT if field_index == 2 else BLUE,
			"scale":field[2] if field.size() > 2 else 1.0,
			"step":field[3] if field.size() > 3 else false
		})
	chart.rolling = manual
	chart.configure(definition[0],definition[1],series,20 if manual else bench.duration)

func _open_chart_view() -> void:
	var plots := VBoxContainer.new()
	plots.add_theme_constant_override("separation",14)
	expanded_charts.clear()
	var actions := UI.row(plots,16)
	expanded_status = _label(status.text,20,UI.SECONDARY)
	expanded_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(expanded_status)
	expanded_play = _action_button(play_button.text,_toggle_bench,true)
	expanded_play.custom_minimum_size = Vector2(220,44)
	actions.add_child(expanded_play)
	for index in charts.size():
		var plot := Chart.new()
		plot.follow_samples = true
		plot.custom_minimum_size = Vector2(1040,245)
		plots.add_child(plot)
		_set_chart_series(plot,index)
		if bench.elapsed > 0:
			plot.set_samples(bench.samples)
		expanded_charts.append(plot)
	plots.tree_exiting.connect(func():
		if not expanded_charts.is_empty() and expanded_charts[0].get_parent() == plots:
			expanded_charts.clear()
			expanded_play = null
			expanded_status = null
	)
	app.dialog("Ручной стенд  ·  "+section_title.text if manual else mode_selector.get_item_text(mode_selector.selected),plots)

func _toggle_bench() -> void:
	if tab!="bench": _select_tab("bench")
	pose_dirty = true
	_flush_pending()
	if bench.frame().finished:
		bench.reset()
		plotted_samples = 0
	running = not running
	if running:
		working_view = true
		if manual: _start_sound()
	else:
		_release_inputs()
		if is_instance_valid(bench_sound): bench_sound.set_paused(true)
	display_buttons[0].set_pressed_no_signal(working_view)
	play_button.text = "Пауза" if running else "Продолжить"
	if is_instance_valid(expanded_play):
		expanded_play.text = play_button.text
	_update_readings(bench.frame())
	_render_panel()

func _toggle_explosion() -> void:
	pose_dirty = true
	exploded = not exploded
	app.world.exploded = exploded
	display_buttons[1].set_pressed_no_signal(exploded)

func _toggle_working_view() -> void:
	pose_dirty = true
	working_view = not working_view
	if motion.core_only and not working_view:
		camera_menu.select(0)
		_show_model()
	display_buttons[0].set_pressed_no_signal(working_view)

func _toggle_heat() -> void:
	pose_dirty = true
	heat = not heat
	display_buttons[2].set_pressed_no_signal(heat)

func _start_session(kind: String) -> void:
	_flush_pending()
	if app.has_method("start_engineering"): app.start_engineering(kind)
	elif kind == "practice": app._start_engineering_practice()
	else: app.notify("Сначала выбери соревнование для квалификации")

func _start_sound() -> void:
	if app.settings.get("master",1.0)<=0: return
	if not is_instance_valid(bench_sound):
		bench_sound = BenchSound.new()
		add_child(bench_sound)
	if not bench_sound.race_active:
		var mix: Dictionary = app.settings.duplicate()
		mix.camera="hood"
		mix.ambientVolume=0
		mix.rivalVolume=0
		if bench_mode=="brakes": mix.engineVolume=0
		bench_sound.configure(spec,mix)
	bench_sound.set_paused(false)

func _sound_frame(frame: Dictionary, delta: float) -> void:
	if not is_instance_valid(bench_sound): return
	var signal_frame := frame.duplicate()
	signal_frame.merge({"actualRpm":frame.rpm,"powertrain":bench.model,"audio_room":true,
		"freeRev":bench_mode=="pull","shift_flash":frame.shiftLeft,"power_cut":0.0 if frame.shifting else 1.0,
		"dt":delta,"setup":setup,"slip":0.0},true)
	bench_sound.update_bench(signal_frame,spec)

func _release_inputs() -> void:
	held_keys.clear()
	held_mouse = Vector2.ZERO
	triggers = Vector2.ZERO
	if bench and bench.manual: bench.set_pedals(0,0)

func _pad_changed(_device: int, connected: bool) -> void:
	if not connected: triggers=Vector2.ZERO

func _focus_lost() -> void:
	_release_inputs()
	if manual and running: _toggle_bench()

func _hold_pedal(index: int, pressed: bool) -> void:
	held_mouse[index] = float(pressed)
	if pressed and manual and not running: _toggle_bench()

func _shift(direction: int) -> void:
	if not manual or bench.model.electric or section not in ["gearing","vehicle"]: return
	if not running: _toggle_bench()
	bench.shift(direction)
	pose_dirty=true

func _input(event: InputEvent) -> void:
	if tab!="bench" or bench==null or app.screen!="workshop": return
	var editing := get_viewport().gui_get_focus_owner() is LineEdit
	var blocked := editing or (is_instance_valid(app.popup) and expanded_charts.is_empty())
	if event is InputEventKey:
		var key: Key=event.physical_keycode if event.physical_keycode!=KEY_NONE else event.keycode
		if not event.pressed:
			held_keys.erase(key)
			return
		if blocked or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed: return
		if key==KEY_W and not manual and not running and bench.elapsed==0 and not inspection.visible and not is_instance_valid(app.popup) and DEFAULT_MODE[section] in Bench.MANUAL_PROGRAMS:
			_open_program(true)
		if not manual: return
		match key:
			KEY_W,KEY_S:
				held_keys[key]=true
				if not running: _toggle_bench()
			KEY_Q,KEY_E:
				_shift(1 if key==KEY_E else -1)
			_: return
	elif event is InputEventJoypadMotion and manual and event.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		var index := 0 if event.axis==JOY_AXIS_TRIGGER_RIGHT else 1
		triggers[index]=0 if blocked else clampf((event.axis_value-.08)/.92,0,1)
		if triggers[index]>0 and not running: _toggle_bench()
	elif event is InputEventJoypadButton and manual and not blocked and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		_shift(1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1)
	else: return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if bench == null or status == null or (not running and not pose_dirty):
		return
	if tab=="parts" and parts.isolated:
		parts._apply_focus()
		return
	if manual and running:
		var gas := float(held_keys.has(KEY_W))
		var brake := float(held_keys.has(KEY_S))
		bench.set_pedals(maxf(gas,maxf(held_mouse.x,triggers.x)),maxf(brake,maxf(held_mouse.y,triggers.y)))
	var frame: Dictionary = bench.step(minf(.25,delta) if manual else delta) if running else bench.frame()
	if running and manual: _sound_frame(frame,delta)
	if running and frame.finished:
		running = false
		play_button.text = "Повторить"
		_render_panel()
	app.world.working = false
	if tab=="service" and section=="gearing" and service_panel.active.begins_with("gear") and service_panel.active!="gearOil":
		frame.gear = int(service_panel.active.trim_prefix("gear"))
		frame.manual = true
		frame.shifting = false
	motion.apply(delta,frame,running,exploded,heat,bool(app.settings.get("reduced_motion",false)),working_view,false)
	instrument_elapsed += delta
	if running and not pose_dirty and instrument_elapsed < (0.033 if manual else 0.10):
		return
	instrument_elapsed = 0.0
	if bench.sample_number != plotted_samples:
		plotted_samples = bench.sample_number
		for chart in charts:
			chart.set_samples(bench.samples if frame.elapsed > 0 else [])
		for chart in expanded_charts:
			if is_instance_valid(chart):
				chart.set_samples(bench.samples if frame.elapsed > 0 else [])
	_update_readings(frame)
	pose_dirty = false

func _update_readings(frame: Dictionary) -> void:
	if bench.service:
		var item: String = bench.service.hardest
		var spent: float = bench.service.delta(item)*100
		wear_preview.text = "Прогноз износа   ·   Ресурс не тратится\n"
		wear_preview.text += "%s   −%.2f %%"%[bench.service.items[item][0],spent] if spent>.005 else "Дай нагрузку, чтобы увидеть расход"
		wear_preview.add_theme_color_override("font_color",ServicePanel.WARN if spent>5 else BLUE)
	var stage: String = BENCH_STATUS.get(frame.get("stage",""),"Под нагрузкой")
	var caption := stage if running else "Завершён" if frame.finished else "Пауза" if frame.elapsed > 0 else "Готов"
	status.text = "%s · %.0f / %.0f с" % [caption,frame.elapsed,frame.duration]
	if manual:
		status.text = "%s    %02d:%02d" % ["В работе" if running else "Пауза" if frame.elapsed>0 else "Готов",floori(frame.elapsed/60.0),int(frame.elapsed)%60]
		manual_panel.update_frame(frame,running)
	status.add_theme_color_override("font_color",GREEN if frame.finished else ACCENT if running else UI.SECONDARY)
	if is_instance_valid(expanded_status):
		expanded_status.text = status.text
		expanded_play.text = play_button.text
	status.tooltip_text = "Часть настроек изменена во время проверки" if frame.liveAdjusted else ""
	progress.value = float(frame.elapsed) / maxf(1.0,float(frame.duration))
	var heating: Dictionary = spec.get("engineering",{}).get("thermal",{})
	for index in reading_values.size():
		var entry: Array = bench_view.readings[index]
		var key: String = entry[0]
		var raw = frame.get("wheel_travel",{}).get(key) if entry[2] == "мм" else frame.get(key,frame.thermal.get(key))
		var reading := reading_values[index]
		var valid := (raw is float or raw is int) and is_finite(raw)
		if valid:
			var value: float = raw * (entry[3] if entry.size() > 3 else 1.0)
			var format := "%.1f" if entry[2] in ["°C","л.с.","%"] else "%.0f"
			if entry[2] == "мм":
				format = "+%.1f" if value >= .05 else "%.1f"
				if absf(value) < .05: value = 0.0
			reading.text = (format % value) + (" " + entry[2] if not entry[2].is_empty() else "")
		else:
			reading.text = "—"
		var temperature_color := UI.TEXT
		if valid and entry[2] == "°C":
			if raw >= heating.get("hot",{}).get(key,INF):
				temperature_color = Color("b42820")
			elif raw >= heating.get("warm",{}).get(key,INF):
				temperature_color = ACCENT
		reading.add_theme_color_override("font_color",temperature_color)
	if inspection.visible:
		inspection_status.text = status.text
		inspection_play.text = play_button.text
		if manual:
			inspection_readings.text = "%s   %.0f %%     /     %s   %.0f %%" % ["Разгон" if bench_mode=="brakes" else "Газ",frame.pedalGas*100,"Нагрузка" if bench_mode=="pull" else "Тормоз",frame.pedalBrake*100]
		elif frame.has("wheel_travel"):
			inspection_readings.text = "Перед   %s   /   %s\nЗад   %s   /   %s" % [reading_values[0].text,reading_values[1].text,reading_values[2].text,reading_values[3].text]
		elif bench_mode == "pull":
			inspection_readings.text = "%.0f об/мин     ·     %.1f л.с." % [frame.rpm,frame.powerHp]
		else:
			inspection_readings.text = "%s   %s\n%s   %s" % [reading_titles[0].text,reading_values[0].text,reading_titles[1].text,reading_values[1].text]

func _exit_tree() -> void:
	if running: running = false
	_release_inputs()
	if app and is_instance_valid(app.world): app.world.working=false

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.ctrl_pressed or event.meta_pressed) and not is_instance_valid(app.popup):
		if event.keycode==KEY_Z:
			_redo() if event.shift_pressed else _undo()
			get_viewport().set_input_as_handled()
		elif event.keycode==KEY_Y:
			_redo()
			get_viewport().set_input_as_handled()

static func _value(value: float, unit: String) -> String:
	return ("%.2f" % value if absf(value)<10 else "%.1f" % value)+(" "+unit if not unit.is_empty() else "")

func _paragraph(parent: Node, text: String, color: Color=UI.SECONDARY) -> void:
	var label:=_label(text,16,color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x=380
	parent.add_child(label)
