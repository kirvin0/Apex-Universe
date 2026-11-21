extends Node

const UI = preload("res://scripts/presentation/ui.gd")
const GarageWorld = preload("res://scripts/presentation/garage_world.gd")
var catalog: Dictionary
var profile
var accounts = preload("res://scripts/domain/native_accounts.gd").new()
var career
var tuning
var world: Node3D
var layer: CanvasLayer
var canvas: Control
var body: Control
var top: Control
var wallet: Label
var screen := "home"
var selected_car := "aurora"
var viewed_index := 0
var track_id := "apex-park"
var laps := 3
var opponents := 7
var difficulty := "normal"
var transmission := "auto"
var active_event: Dictionary = {}
var settings: Dictionary = {}
var toast: Label
var toast_tween: Tween
var popup: Control
var race_view: Node3D
var workshop
var settings_path := "user://settings.json"
var practice_history_path := "user://practice-history.json"
var dragging := false
var career_tab := "leagues"
var workshop_section := "overview"
var weekend
var online_session
var settings_save_timer: Timer

func _ready() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	tuning = load("res://scripts/domain/native_tuning.gd")
	accounts.load_index()
	var account_error := not _load_player()
	if account_error:
		accounts.state.active = ""
		_load_player()
	if ResourceLoader.exists("res://scripts/engineering/native_weekend.gd"):
		weekend = load("res://scripts/engineering/native_weekend.gd").new()
	_apply_display_settings()
	settings_save_timer = Timer.new()
	settings_save_timer.one_shot = true
	settings_save_timer.wait_time = 0.25
	settings_save_timer.timeout.connect(_flush_settings)
	add_child(settings_save_timer)
	world = GarageWorld.new()
	add_child(world)
	world.apply_quality(str(settings.quality))
	layer = CanvasLayer.new()
	add_child(layer)
	canvas = Control.new()
	canvas.name = "NativeInterface"
	canvas.theme = UI.theme()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(canvas)
	get_viewport().size_changed.connect(_layout)
	_layout()
	world.show_car(selected_car)
	if "--garage" in OS.get_cmdline_user_args():
		screen = "garage"
	show_screen(screen)

	if account_error or not accounts.readable:
		notify("Не удалось открыть профиль. Загружена гостевая карьера.")

func _load_player() -> bool:
	var directory: String = accounts.directory_for(accounts.state.active)
	var profile_candidate = load("res://scripts/domain/native_profile.gd").new(catalog)
	profile_candidate.path = directory.path_join("profile.json")
	if not profile_candidate.load_from(profile_candidate.path) and not accounts.state.active.is_empty(): return false
	profile = profile_candidate
	settings_path = directory.path_join("settings.json")
	practice_history_path = directory.path_join("practice-history.json")
	career = load("res://scripts/domain/native_career.gd").new(catalog,profile.data)
	settings = {"car":"aurora","quality":"high","fps":60,"camera":"chase","hud":"full","hud_scale":1.0,"master":0.75,"engine":0.8,"rivals":0.8,"gearbox":0.7,"tyres":0.6,"impact":0.8,"ambient":0.5,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false,"touch_style":"buttons","adaptive":true,"map":true,"notices":true,"window_mode":"window","vsync":true,"audio_quality":"auto","audio_output":"speakers","audio_range":"full","audio_preset":"standard"}
	if FileAccess.file_exists(settings_path):
		var stored = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
		if stored is Dictionary:
			settings.merge(stored,true)
	selected_car = str(settings.car)
	if selected_car not in profile.data.ownedCars:
		selected_car = "aurora"
	viewed_index = 0
	for index in catalog.cars.size():
		if catalog.cars[index].id == selected_car:
			viewed_index = index
	transmission = str(settings.transmission)
	track_id = str(settings.get("track_id","apex-park"))
	laps = int(settings.get("laps",3))
	opponents = int(settings.get("opponents",7))
	difficulty = str(settings.get("difficulty","normal"))
	return true

func _accounts() -> void:
	preload("res://scripts/presentation/accounts_screen.gd").build(self)

func _before_player_change() -> void:
	if settings_save_timer.time_left > 0:
		settings_save_timer.stop()
		_flush_settings()

func _after_player_change() -> void:
	if online_session: online_session.leave()
	online_session = null
	if weekend: weekend.cancel()
	active_event = {}
	workshop = null
	career_tab = "leagues"
	workshop_section = "overview"
	_apply_display_settings()
	world.apply_quality(str(settings.quality))
	show_screen("home")

func _layout() -> void:
	if not is_instance_valid(canvas):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var factor := minf(viewport_size.x/1920.0,viewport_size.y/1080.0)
	canvas.size = Vector2(1920,1080)
	canvas.scale = Vector2.ONE * factor
	canvas.position = (viewport_size-Vector2(1920,1080)*factor)*0.5

func _process(delta: float) -> void:
	if online_session and screen!="race":
		online_session.step(delta,{})
		if online_session.ready and online_session.race.state in ["countdown","racing"]:
			start_online_race(online_session)

func start_online_race(session) -> void:
	if screen=="race":
		return
	clear_controls()
	screen = "race"
	world.set_stage_active(false)
	race_view = load("res://scripts/presentation/race_view.gd").new()
	add_child(race_view)
	var options: Dictionary = session.race.settings.duplicate(true)
	options.network_session = session
	options.camera = settings.camera
	options.session_kind = ""
	options.event = {}
	race_view.start(self,session.selected_car(),session.selected_track(),options)

func car(id: String = "") -> Dictionary:
	var search := selected_car if id.is_empty() else id
	for spec in catalog.cars:
		if spec.id == search:
			return spec
	return catalog.cars[0]

func track(id: String = "") -> Dictionary:
	for item in catalog.tracks:
		if item.id == (track_id if id.is_empty() else id):
			return item
	return catalog.tracks[0]

func clear_controls() -> void:
	for child in canvas.get_children():
		canvas.remove_child(child)
		child.queue_free()
	popup = null
	toast = null

func show_screen(next: String) -> void:
	screen = next
	clear_controls()
	var showroom_visible := screen not in ["career","races","settings"]
	world.set_stage_active(showroom_visible)
	if showroom_visible:
		var display_car := str(catalog.cars[viewed_index].id) if screen == "garage" else selected_car
		world.show_car(display_car)
		_apply_paint(display_car)
	world.camera.current = true
	_build_background_shade()
	_build_header()
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(body)
	match screen:
		"garage": _garage()
		"races": _races()
		"career": _career()
		"settings": _settings()
		"workshop": _workshop()
		_: _home()
	if not bool(settings.reduced_motion):
		body.modulate.a = 0.0
		create_tween().tween_property(body,"modulate:a",1.0,0.2)

func _build_background_shade() -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.size = Vector2(1920,1080)
	if screen in ["career","races","settings"]:
		shade.color = Color("131613")
		canvas.add_child(shade)
		return
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment(){float left=1.0-smoothstep(0.12,0.64,UV.x);float top=1.0-smoothstep(0.0,0.16,UV.y);float bottom=smoothstep(0.69,1.0,UV.y);COLOR=vec4(vec3(0.045,0.052,0.046),max(max(left*0.97,top*0.72),bottom*0.81));}"
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	canvas.add_child(shade)

func _build_header() -> void:
	top = Control.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(top)
	var header := ColorRect.new()
	header.color = Color("121513f5")
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(header,top,Rect2(0,0,1920,90))
	var line := ColorRect.new()
	line.color = Color(0.35,0.4,0.47,0.25)
	UI.place(line,top,Rect2(0,89,1920,1))
	var logo := TextureRect.new()
	logo.texture = load("res://assets/brand/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo_shader := Shader.new()
	logo_shader.code = "shader_type canvas_item; void fragment(){vec4 tex=texture(TEXTURE,UV);COLOR=vec4(vec3(0.96),tex.a);}"
	var logo_material := ShaderMaterial.new()
	logo_material.shader = logo_shader
	logo.material = logo_material
	UI.place(logo,top,Rect2(38,7,268,76))
	var names := [["home","Главная"],["races","Гонки"],["garage","Гараж"],["career","Карьера"],["settings","Настройки"]]
	for index in names.size():
		var id: String = names[index][0]
		var button := UI.button(names[index][1],show_screen.bind(id))
		button.add_theme_font_size_override("font_size",22)
		button.add_theme_stylebox_override("normal",UI.box(Color.TRANSPARENT,Color.TRANSPARENT))
		if screen == id or (id == "garage" and screen == "workshop"):
			button.add_theme_color_override("font_color",UI.GOLD)
			UI.rule(top,Rect2(378+index*165,86,130,3),UI.GOLD)
		UI.place(button,top,Rect2(360+index*165,13,165,62))
	var pilot := UI.button("Профиль · " + accounts.display_name(),_accounts)
	pilot.tooltip_text = "Профили пилотов"
	pilot.clip_text = true
	UI.place(pilot,top,Rect2(1355,19,264,52))
	wallet = UI.label(UI.money(profile.data.credits),23,UI.GOLD)
	wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(wallet,top,Rect2(1639,17,211,56))

func _home() -> void:
	UI.place(UI.label("APEX",108),body,Rect2(64,180,620,141))
	UI.place(UI.label("GRAND PRIX",78),body,Rect2(68,310,660,102))
	UI.rule(body,Rect2(73,449,68,4),UI.GOLD)
	UI.place(UI.label(car().name,42),body,Rect2(70,487,660,65))
	UI.place(UI.label(car().klass,24,UI.MUTED),body,Rect2(73,554,640,37))
	UI.place(UI.button("Подготовить заезд",show_screen.bind("races"),true),body,Rect2(72,646,390,72))
	UI.place(UI.button("С друзьями",_online),body,Rect2(72,731,390,60))
	UI.rule(body,Rect2(72,887,1778,1))
	var progress := [["Уровень пилота",career.level(profile.data.xp)],["Заезды",profile.data.races],["Победы",profile.data.wins]]
	for index in progress.size():
		var x: float = 72+index*240
		UI.place(UI.label(progress[index][0],19,UI.MUTED),body,Rect2(x,919,220,35))
		UI.place(UI.label(str(int(progress[index][1])),34),body,Rect2(x,957,220,53))
	UI.place(UI.button("Управление",_controls),body,Rect2(1600,925,250,60))

func _garage() -> void:
	var spec: Dictionary = catalog.cars[viewed_index]
	UI.place(UI.label("КОЛЛЕКЦИЯ МАШИН",21,UI.GOLD),body,Rect2(72,180,510,38))
	UI.place(UI.label(spec.name,78),body,Rect2(66,226,1080,112))
	UI.place(UI.label(spec.klass,36,UI.MUTED),body,Rect2(73,343,750,60))
	var model: Dictionary = spec.powertrain
	var stats := [["Мощность","%d кВт" % roundi(spec.forecast.get("powerKw",spec.forecast.get("power",163)))],["Привод",str(model.drive)],["Масса","%d кг" % roundi(model.mass)]]
	UI.rule(body,Rect2(72,453,640,1))
	for index in stats.size():
		var x: float = 72+index*215
		UI.place(UI.label(stats[index][0],20,UI.MUTED),body,Rect2(x,477,210,32))
		UI.place(UI.label(stats[index][1],31),body,Rect2(x,519,215,52))
	var owned: bool = spec.id in profile.data.ownedCars
	var chosen: bool = spec.id == selected_car
	var action := "Выбрана" if chosen else "Выбрать машину" if owned else "Купить машину"
	var choose := UI.button(action,_choose_viewed,true)
	choose.disabled = chosen
	UI.place(choose,body,Rect2(72,672,335,65))
	var tune_button := UI.button("Тюнинг",_open_viewed_workshop)
	tune_button.disabled = not owned
	UI.place(tune_button,body,Rect2(423,672,216,65))
	if not owned:
		var status: Dictionary = career.car_status(spec.id)
		var price: float = float(status.get("price",_catalog_car_price(spec.id)))
		UI.place(UI.label(UI.money(price),27,UI.GOLD),body,Rect2(82,592,500,45))
	UI.place(UI.label("%02d / %02d" % [viewed_index+1,catalog.cars.size()],29),body,Rect2(64,802,400,50))
	var strip := ColorRect.new()
	strip.color = Color("141714f4")
	UI.place(strip,body,Rect2(0,864,1920,216))
	var strip_line := ColorRect.new()
	strip_line.color = UI.LINE
	UI.place(strip_line,body,Rect2(0,864,1920,1))
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,body,Rect2(64,889,1810,174))
	var cards := UI.row(scroll,18)
	for index in catalog.cars.size():
		var entry: Dictionary = catalog.cars[index]
		var card := Button.new()
		card.custom_minimum_size = Vector2(340,155)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.accessibility_name = entry.name
		card.add_theme_stylebox_override("normal",UI.selected_box() if index==viewed_index else UI.box(UI.PANEL,UI.LINE,4))
		card.add_theme_stylebox_override("hover",UI.box(Color("323731"),UI.GOLD,4))
		cards.add_child(card)
		var image := TextureRect.new()
		var image_path := "res://assets/thumbnails/%s.png" % entry.id
		image.texture = load(image_path if ResourceLoader.exists(image_path) else "res://assets/thumbnails/%s.webp" % entry.id)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(image,card,Rect2(8,0,324,112))
		UI.place(UI.label(entry.name,18),card,Rect2(16,112,305,34))
		if entry.id not in profile.data.ownedCars:
			var lock := UI.LockIcon.new()
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.place(lock,card,Rect2(304,12,22,24))
		card.pressed.connect(_view_car.bind(index))
	if viewed_index > 4:
		scroll.set_deferred("scroll_horizontal",(viewed_index-3)*358)

func _catalog_car_price(id: String) -> float:
	for item in catalog.career.CAR_CATALOG:
		if item.id == id:
			return float(item.get("price",0))
	return 0

func _view_car(index: int) -> void:
	viewed_index = index
	show_screen("garage")

func _choose_viewed() -> void:
	var id: String = catalog.cars[viewed_index].id
	if id not in profile.data.ownedCars:
		var result = profile.transact(func():return career.purchase_car(id))
		if result is Dictionary and not result.get("ok",false):
			notify(str(result.get("reason",result.get("message","Машина пока недоступна"))))
			return
		if result is bool and not result:
			notify("Проверь уровень пилота и баланс")
			return
	selected_car = id
	settings.car = id
	_save_settings()
	show_screen("garage")

func _open_viewed_workshop() -> void:
	selected_car = str(catalog.cars[viewed_index].id)
	settings.car = selected_car
	_save_settings()
	show_screen("workshop")

func _panel(rect: Rect2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",UI.box(UI.PANEL,UI.LINE,4))
	UI.place(panel,body,rect)
	return UI.column(panel,18)

func _races() -> void:
	UI.place(UI.label("СВОБОДНЫЙ ЗАЕЗД",20,UI.GOLD),body,Rect2(70,120,900,40))
	UI.place(UI.label("Выбор трассы",62),body,Rect2(66,160,1500,85))
	var tracks := UI.row(body,20)
	tracks.position = Vector2(70,272)
	for entry in catalog.tracks:
		var selected: bool = entry.id == track_id
		var card := UI.button("",_select_track.bind(entry.id))
		card.custom_minimum_size = Vector2(430,277)
		card.tooltip_text = entry.name
		card.accessibility_name = entry.name
		card.add_theme_stylebox_override("normal",UI.selected_box() if selected else UI.box(UI.PANEL,UI.LINE,4))
		tracks.add_child(card)
		var image := TextureRect.new()
		image.texture = load("res://assets/venues/%s.webp" % entry.id)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(image,card,Rect2(9,9,412,165))
		UI.place(UI.label(entry.name,28,UI.GOLD if selected else UI.WHITE),card,Rect2(18,183,390,42))
		UI.place(UI.label("%.2f км · %s" % [entry.length/1000.0,entry.get("short",entry.name)],18,UI.MUTED),card,Rect2(20,226,390,35))
	var conditions := _panel(Rect2(70,610,1115,328))
	_options(conditions,"Кругов",["2","3","5","8"],str(laps),_set_laps)
	_options(conditions,"Соперников",["0","1","3","5","7"],str(opponents),_set_opponents)
	_options(conditions,"Сложность",["easy","normal","hard","insane"],difficulty,_set_difficulty,["Новичок","Средняя","Быстрые","Эксперты"])
	_options(conditions,"Коробка",["auto","manual"],transmission,_set_transmission,["Автомат","Механика"])
	var summary := _panel(Rect2(1210,610,640,328))
	summary.add_child(UI.label(car().name,35))
	summary.add_child(UI.label("%s · %d кругов · %d соперников" % [track().name,laps,opponents],22,UI.MUTED))
	summary.add_child(UI.button("На старт",_start_race,true))
	summary.add_child(UI.button("Инженерная практика",_start_engineering_practice))

func _options(parent: Node, caption: String, values: Array, selected: String, callback: Callable, labels: Array = []) -> void:
	var row := UI.row(parent,12)
	var title := UI.label(caption,20,UI.MUTED)
	title.custom_minimum_size.x = 170
	row.add_child(title)
	for index in values.size():
		var value: String = str(values[index])
		var button := UI.button(str(labels[index]) if labels.size()>index else value,callback.bind(value))
		button.custom_minimum_size = Vector2(120,48)
		button.add_theme_font_size_override("font_size",18)
		if value == selected:
			button.add_theme_stylebox_override("normal",UI.selected_box())
		row.add_child(button)

func _select_track(id: String) -> void:
	track_id = id
	active_event = {}
	settings.track_id = id
	_save_settings()
	show_screen("races")
func _set_laps(value: String) -> void:
	laps = int(value)
	settings.laps = laps
	active_event = {}
	_save_settings()
	show_screen("races")
func _set_opponents(value: String) -> void:
	opponents = int(value)
	settings.opponents = opponents
	active_event = {}
	_save_settings()
	show_screen("races")
func _set_difficulty(value: String) -> void:
	difficulty = value
	settings.difficulty = value
	active_event = {}
	_save_settings()
	show_screen("races")
func _set_transmission(value: String) -> void:
	transmission = value
	settings.transmission = value
	_save_settings()
	show_screen("races")

func _career() -> void:
	var CareerScreen = load("res://scripts/presentation/career_screen.gd")
	if CareerScreen:
		CareerScreen.build(self,body)

func _settings() -> void:
	load("res://scripts/presentation/settings_screen.gd").build(self,body)

func _legacy_settings_layout() -> void:
	UI.place(UI.label("НАСТРОЙКИ",25,UI.MUTED),body,Rect2(70,150,900,42))
	UI.place(UI.label("Твоя игра. Твои настройки.",54),body,Rect2(66,203,1500,80))
	var panel := _panel(Rect2(70,340,1120,605))
	_options(panel,"Графика",["low","medium","high","cinematic"],settings.quality,_set_quality,["Низкая","Средняя","Высокая","Кино"])
	_options(panel,"Частота кадров",["30","60","120"],str(settings.fps),_set_fps)
	_options(panel,"Камера",["chase","hood","cockpit","tv"],settings.camera,_set_camera,["Сзади","Капот","Салон","ТВ"])
	for bus in [["master","Общая громкость"],["engine","Двигатель"],["tyres","Шины"],["ui","Интерфейс"]]:
		var row := UI.row(panel,20)
		var label := UI.label(bus[1],22,UI.MUTED)
		label.custom_minimum_size.x = 300
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 1
		slider.step = 0.01
		slider.value = settings.get(bus[0],0.75)
		slider.custom_minimum_size = Vector2(680,38)
		row.add_child(slider)
		slider.value_changed.connect(_set_volume.bind(bus[0]))
	var motion := CheckButton.new()
	motion.text = "Уменьшить движение интерфейса"
	motion.button_pressed = bool(settings.reduced_motion)
	motion.toggled.connect(func(value: bool):settings.reduced_motion=value;_save_settings())
	panel.add_child(motion)
	panel.add_child(UI.button("Управление",_controls))
	panel.add_child(UI.button("Импорт / экспорт сохранения",_save_transfer))

func _set_quality(value: String) -> void:
	settings.quality = value
	_save_settings()
	show_screen("settings")
func _set_fps(value: String) -> void:
	settings.fps = int(value)
	Engine.max_fps = int(value)
	_save_settings()
	show_screen("settings")
func _set_camera(value: String) -> void:
	settings.camera = value
	_save_settings()
	show_screen("settings")
func _set_volume(value: float, bus: String) -> void:
	settings[bus] = value
	_save_settings()
func _save_settings() -> void:
	if settings_save_timer:
		settings_save_timer.start()

func _flush_settings() -> void:
	var file := FileAccess.open(settings_path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(settings))

func set_setting(key: String,value) -> void:
	settings[key] = value
	if key=="transmission":
		transmission = str(value)
	_apply_display_settings()
	world.apply_quality(str(settings.quality))
	if is_instance_valid(race_view) and race_view.has_method("apply_settings"):
		race_view.apply_settings()
	_save_settings()

func _apply_display_settings() -> void:
	Engine.max_fps = int(settings.fps)
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.get("window_mode","window")=="fullscreen" else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.get("vsync",true) else DisplayServer.VSYNC_DISABLED)

const PAINTS = [null,0xd8202f,0xeab300,0x14b8a6,0x2f7ce8,0x8b5cf6,0xf1efe8,0x15171c,0x22c55e,0xff6b35]

func paint_color(id: String) -> Color:
	var index := clampi(int(settings.get("paints",{}).get(id,0)),0,PAINTS.size()-1)
	return Color.hex((int(PAINTS[index]) if index>0 else int(car(id).get("color",0x67A8E8)))*256+255)

func _apply_paint(id: String) -> void:
	world.paint(paint_color(id))

func set_paint(index: int) -> void:
	if not settings.get("paints") is Dictionary:
		settings.paints = {}
	settings.paints[selected_car] = clampi(index,0,PAINTS.size()-1)
	_apply_paint(selected_car)
	_save_settings()

func notify(message: String) -> void:
	if is_instance_valid(toast):
		toast.queue_free()
	toast = UI.label(message,22,UI.GOLD)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",UI.box(UI.PANEL,UI.LINE,8))
	UI.place(toast,canvas,Rect2(450,1030,1020,44))
	if is_instance_valid(toast_tween):
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(3.5)
	toast_tween.tween_property(toast,"modulate:a",0.0,0.25)

func dialog(title: String, content: Control) -> VBoxContainer:
	if is_instance_valid(popup):
		popup.queue_free()
	popup = Control.new()
	canvas.add_child(popup)
	popup.size = Vector2(1920,1080)
	var dim := ColorRect.new()
	dim.color = Color("0c0e0ce5")
	UI.place(dim,popup,Rect2(0,0,1920,1080))
	var panel := PanelContainer.new()
	UI.place(panel,popup,Rect2(480,200,960,660))
	var column := UI.column(panel,20)
	column.add_child(UI.label(title,38))
	column.add_child(content)
	column.add_child(UI.button("Закрыть",func():popup.queue_free();popup=null))
	return column

func _controls() -> void:
	var text := UI.label("W / ↑ — газ\nS / ↓ — тормоз и задний ход\nA / D — руль\nПробел — ручной тормоз\nShift / Ctrl — передачи\nC — камера · R — вернуть машину\nEsc — пауза\n\nВ гараже: перетаскивание мышью — обзор, колесо — масштаб.",26,UI.MUTED)
	dialog("Управление",text)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			dragging = event.pressed
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			world.zoom(-0.35)
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom(0.35)
	if event is InputEventMouseMotion and dragging and screen in ["home","garage","workshop"]:
		world.orbit_camera(event.relative)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if is_instance_valid(popup):
			popup.queue_free()
			popup = null
		elif screen != "race":
			show_screen("home")

func _start_race() -> void:
	if not active_event.is_empty():
		var status: Dictionary = career.event_status(active_event.id,selected_car)
		if not status.unlocked:
			notify("Событие ещё закрыто: проверь уровень и предыдущие этапы")
			return
		track_id = str(active_event.trackId)
	var free_rule: Dictionary = catalog.regulations.get(active_event.get("regulationId","free"),catalog.regulations.free)
	weekend.configure(active_event,selected_car,track_id,career.active_setup(selected_car),free_rule)
	if not active_event.is_empty():
		var inspection: Dictionary = career.inspect_entry(selected_car,active_event.id)
		var rule: Dictionary = catalog.regulations.get(active_event.get("regulationId","free"),catalog.regulations.free)
		weekend.configure(active_event,selected_car,track_id,career.active_setup(selected_car),rule)
		var ready: Dictionary = weekend.can_start(inspection)
		if not ready.ok:
			show_screen("workshop")
			notify(str(ready.reason))
			return
	var RacePresentation = load("res://scripts/presentation/race_view.gd")
	if not RacePresentation:
		return
	_start_session(RacePresentation,"")

func _start_engineering_practice() -> void:
	start_engineering("practice")

func start_engineering(kind: String) -> void:
	if not active_event.is_empty():
		track_id = str(active_event.trackId)
	var rule: Dictionary = catalog.regulations.get(active_event.get("regulationId","free"),catalog.regulations.free)
	weekend.configure(active_event,selected_car,track_id,career.active_setup(selected_car),rule)
	if kind=="qualifying":
		var inspection: Dictionary = career.inspect_entry(selected_car,str(active_event.get("id","")))
		if not inspection.ok or not weekend.begin_qualification():
			notify("Проверь техническую инспекцию перед квалификацией")
			return
	var RacePresentation = load("res://scripts/presentation/race_view.gd")
	if RacePresentation:
		_start_session(RacePresentation,kind)

func _start_session(script,kind: String) -> void:
	clear_controls()
	screen = "race"
	world.set_stage_active(false)
	if is_instance_valid(race_view):
		race_view.queue_free()
	race_view = script.new()
	add_child(race_view)
	var options := {"laps":laps,"opponents":opponents,"difficulty":difficulty,"transmission":transmission,"session_kind":kind,"event":active_event,"camera":settings.camera}
	options.playerLast = bool(settings.get("playerLast",true))
	if not active_event.is_empty():
		for key in ["laps","opponents","difficulty","mode","rewardScale","rivalCar","monocupCar"]:
			if active_event.has(key):
				options[key] = active_event[key]
	if track().get("mode","")=="drag" or options.get("mode","")=="drag":
		options.transmission = "manual"
	if kind.is_empty() and weekend and not weekend.state.grid.is_empty():
		options.qualifying_grid = weekend.state.grid.rows.map(func(row):return row.nid)
	race_view.start(self,car(),track(),options)

func accept_workshop_setup(setup: Dictionary) -> bool:
	var rule: Dictionary = catalog.regulations.get(active_event.get("regulationId","free"),catalog.regulations.free)
	if weekend.state.carId.is_empty():
		weekend.configure(active_event,selected_car,track_id,career.active_setup(selected_car),rule)
	if not weekend.can_edit(setup):
		return false
	var accepted: bool = profile.transact(func():return career.update_setup(selected_car,setup))
	if accepted:
		weekend.setup_changed(setup)
	return accepted

func _workshop() -> void:
	var rule: Dictionary = catalog.regulations.get(active_event.get("regulationId","free"),catalog.regulations.free)
	weekend.configure(active_event,selected_car,track_id,career.active_setup(selected_car),rule)
	var WorkshopScreen = load("res://scripts/presentation/workshop_screen.gd")
	if WorkshopScreen:
		workshop = WorkshopScreen.new()
		body.add_child(workshop)
		workshop.build(self)

func _online() -> void:
	var Lobby = load("res://scripts/presentation/lobby_screen.gd")
	if Lobby:
		Lobby.build(self)

func _save_transfer() -> void:
	if is_instance_valid(race_view):
		notify("Импорт и экспорт доступны после выхода из заезда")
		return
	var Transfer = load("res://scripts/presentation/save_transfer.gd")
	if Transfer:
		Transfer.build(self)
