extends Node

const UI = preload("res://scripts/presentation/ui.gd")
const GarageWorld = preload("res://scripts/presentation/garage_world.gd")
const INK = Color("101c27")
const SURFACE = Color("172836")
const RAISED = Color("21384a")
const SEAM = Color("405263")
const PAPER = Color("f2f2f0")
const MIST = Color("b2c0ce")
const QUARTER_MILE_M = 402.336

class MenuIcon extends Control:
	var kind: String
	var tint: Color

	func _draw() -> void:
		var stroke := 1.55
		match kind:
			"profile", "friends":
				draw_arc(Vector2(13,8),5.4,0,TAU,24,tint,stroke,true)
				draw_polyline(PackedVector2Array([Vector2(2,26),Vector2(3,21),Vector2(7,17),Vector2(19,17),Vector2(23,21),Vector2(24,26),Vector2(2,26)]),tint,stroke,true)
				if kind == "friends":
					draw_arc(Vector2(22,8),5.1,-1.3,1.45,12,tint,stroke,true)
					draw_polyline(PackedVector2Array([Vector2(23,17),Vector2(27,18),Vector2(31,22),Vector2(32,26),Vector2(27,26)]),tint,stroke,true)
			"chevron":
				draw_polyline(PackedVector2Array([Vector2(3,11),Vector2(11,19),Vector2(19,11)]),tint,stroke,true)
			"coins":
				for offset in [Vector2(11,0),Vector2(3,6)]:
					var center: Vector2 = Vector2(8,7)+offset
					for level in 4:
						var points := PackedVector2Array()
						for index in 25:
							var angle := TAU*index/24.0
							if level > 0 and angle > PI:
								break
							points.append(center+Vector2(cos(angle)*9.8,sin(angle)*4.0+level*3.2))
						draw_polyline(points,tint,stroke,true)
					draw_line(center+Vector2(-9.8,0),center+Vector2(-9.8,9.6),tint,stroke,true)
					draw_line(center+Vector2(9.8,0),center+Vector2(9.8,9.6),tint,stroke,true)
			"controls":
				for row in 2:
					var y := 8.0+row*12.0
					var x := 21.0-row*10.0
					draw_line(Vector2(1,y),Vector2(x-3.5,y),tint,stroke,true)
					draw_line(Vector2(x+3.5,y),Vector2(33,y),tint,stroke,true)
					draw_arc(Vector2(x,y),3.5,0,TAU,20,tint,stroke,true)
			"flag":
				draw_line(Vector2(3,29),Vector2(10,3),tint,1.9,true)
				var points := PackedVector2Array()
				for row in 4:
					for column in 5:
						points.append(Vector2(10+column*4.7-row*1.25,3+row*5.0+sin(column*PI/4.0)*2.2))
				for row in 3:
					for column in 4:
						if (row+column)%2 == 0:
							var index := row*5+column
							draw_colored_polygon(PackedVector2Array([points[index],points[index+1],points[index+6],points[index+5]]),tint)
				draw_polyline(PackedVector2Array([points[0],points[4],points[19],points[15],points[0]]),tint,1.15,true)
			"helmet":
				draw_arc(Vector2(16,15),13,PI,TAU,24,tint,stroke,true)
				draw_polyline(PackedVector2Array([Vector2(3,15),Vector2(5,26),Vector2(27,26),Vector2(27,18),Vector2(30,17),Vector2(29,12),Vector2(17,12),Vector2(14,19),Vector2(4,19)]),tint,stroke,true)
			"laurel":
				draw_arc(Vector2(17,12),14,0,PI,26,tint,stroke,true)
				for side in [-1.0,1.0]:
					for index in 5:
						var angle := index*0.29
						var leaf := Vector2(17+side*cos(angle)*14.0,12+sin(angle)*14.0)
						draw_line(leaf,leaf+Vector2(side*3, -5),tint,stroke,true)
				draw_line(Vector2(12,28),Vector2(22,28),tint,stroke,true)
var catalog: Dictionary
var _menu_audio: Node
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
var race_options_open := false
var settings: Dictionary = {}
var toast: Label
var toast_tween: Tween
var popup: Control
var dialog_opener: Control
var race_view: Node3D
var workshop
var settings_path := "user://settings.json"
var practice_history_path := "user://practice-history.json"
var orbit_button := MOUSE_BUTTON_NONE
var catalog_scroll: ScrollContainer
var catalog_rows: VBoxContainer
var garage_entry_event := ""
var garage_entry_car := ""
var funding_route: Dictionary = {}
var career_tab := "season"
var career_calendar_league := ""
var career_detail_league := ""
var workshop_section := "overview"
var workshop_return := "garage"
var practice_return := ""
var briefing_return := "career"
var briefing_opener := ""
var weekend
var online_session
var settings_save_timer: Timer
var garage_angle := "body"
var garage_angles: Dictionary = {}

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
	get_window().focus_exited.connect(func(): orbit_button = MOUSE_BUTTON_NONE)
	_layout()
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
	if settings.window_mode not in ["window","fullscreen"]:
		settings.window_mode = "window"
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
	funding_route = {}
	active_event = {}
	workshop = null
	career_tab = "season"
	career_calendar_league = ""
	career_detail_league = ""
	workshop_section = "overview"
	garage_angle = "body"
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
	options.present_loading = true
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
	garage_angles.clear()
	for child in canvas.get_children():
		canvas.remove_child(child)
		child.queue_free()
	popup = null
	toast = null
	dialog_opener = null
	orbit_button = MOUSE_BUTTON_NONE
	catalog_scroll = null
	catalog_rows = null

func _menu_sound(kind: String) -> void:
	if float(settings.get("master",.75))*float(settings.get("ui",.55))<.001: return
	if not is_instance_valid(_menu_audio):
		_menu_audio=preload("res://scripts/audio/native_audio.gd").new()
		add_child(_menu_audio)
	_menu_audio.apply_settings(settings)
	_menu_audio.ui_event(kind)

func show_screen(next: String) -> void:
	if is_instance_valid(body) and screen!=next: _menu_sound("select")
	if screen == "workshop" and is_instance_valid(workshop):
		workshop._flush_pending()
	var changed := not is_instance_valid(body) or screen != next
	# Only preserve a funding detour along its race setup, workshop and retry.
	if next != screen and not (
		(screen == "career" and next == "briefing") or
		(screen in ["briefing","races","race"] and next in ["workshop","briefing","races"]) or
		(screen == "workshop" and next in ["briefing","races"])
	):
		funding_route = {}
	if next != "garage":
		garage_entry_event = ""
		garage_entry_car = ""
	screen = next
	clear_controls()
	var showroom_visible := screen in ["home","garage","workshop"]
	world.set_stage_active(showroom_visible)
	world.orbit_offset = Vector2.ZERO
	if showroom_visible:
		var display_car := str(catalog.cars[viewed_index].id) if screen == "garage" else selected_car
		var model_changed: bool = world.current_id != display_car or not world.assembly_section.is_empty()
		world.show_car(display_car)
		_apply_paint(display_car)
		if screen == "home":
			_frame_home_camera(display_car)
		elif screen == "garage":
			_frame_garage_camera()
			if changed or model_changed:
				_set_garage_angle(garage_angle)
	world.camera.current = true
	_build_background_shade()
	_build_header()
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(body)
	if showroom_visible:
		_build_showroom_input()
	match screen:
		"garage": _garage()
		"races": _races()
		"career": _career()
		"briefing": _briefing()
		"settings": _settings()
		"workshop": _workshop()
		_: _home()
	if screen == "workshop": _focus_body_button("WorkshopBack")
	if changed and not bool(settings.reduced_motion):
		body.modulate.a = 0.0
		create_tween().tween_property(body,"modulate:a",1.0,0.2)

func _build_background_shade() -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.size = Vector2(1920,1080)
	if screen not in ["home","garage","workshop"]:
		shade.color = INK if screen != "races" else Color("10212f")
		if screen == "races":
			var shader := Shader.new()
			shader.code = """shader_type canvas_item;
				void fragment() {
					float glow = 1.0-smoothstep(0.0,0.83,length((UV-vec2(0.51,0.39))*vec2(1.0,0.91)));
					float depth = smoothstep(0.56,1.0,UV.y);
					COLOR = vec4(mix(vec3(0.041,0.078,0.104),vec3(0.107,0.168,0.214),glow*(1.0-depth*0.60)),1.0);
				}"""
			var material := ShaderMaterial.new()
			material.shader = shader
			shade.material = material
		canvas.add_child(shade)
		return
	var shader := Shader.new()
	if screen == "home":
		shader.code = """
			shader_type canvas_item;
			void fragment() {
				float edge = 0.316 - UV.y * 0.224;
				float rail = pow(1.0 - smoothstep(edge - 0.21, edge, UV.x),0.49);
				float glass = (1.0 - step(edge, UV.x)) * 0.25 * (1.0 - smoothstep(0.18, 0.79, UV.y));
				float rail_base = (1.0 - smoothstep(0.09,0.29,UV.x))*0.65;
				float seam = (1.0-smoothstep(0.0001,0.0009,abs(UV.x-edge))) * (1.0 - smoothstep(0.36,0.66,UV.y));
				float top = (1.0 - smoothstep(0.0,0.21,UV.y)) * 0.35;
				float floor_shade = smoothstep(0.66,1.05,UV.y) * 0.90;
				float alpha = max(max(rail*0.94+glass*(1.0-rail),rail_base),max(top,floor_shade));
				vec3 tone = mix(vec3(0.043,0.085,0.118),vec3(0.24,0.39,0.50),seam*0.50);
				COLOR = vec4(tone,max(alpha,seam*0.44));
			}
		"""
	elif screen == "garage":
		shader.code = """
			shader_type canvas_item;
			void fragment() {
				float sides = max(1.0 - smoothstep(0.15, 0.31, UV.x), smoothstep(0.70, 0.90, UV.x)) * 0.85;
				float top = (1.0 - smoothstep(0.13, 0.34, UV.y)) * 0.77;
				float bottom = smoothstep(0.75, 1.0, UV.y) * 0.78;
				COLOR = vec4(vec3(0.043, 0.085, 0.118), max(max(sides, top), bottom));
			}
		"""
	else:
		shader.code = """
			shader_type canvas_item;
			void fragment() {
				float sides = smoothstep(0.17,0.29,abs(UV.x-0.5));
				float header = 1.0-smoothstep(0.25,0.43,UV.y);
				float floor = smoothstep(0.47,0.71,UV.y);
				float shade = max(max(sides,header),floor);
				COLOR = vec4(vec3(0.041,0.069,0.094),mix(0.15,0.99,shade));
			}
		"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	canvas.add_child(shade)

func _menu_button(caption: String, callback: Callable, primary: bool = false) -> Button:
	var item := UI.button(caption,callback)
	item.add_theme_font_size_override("font_size",20)
	item.add_theme_stylebox_override("normal",UI.box(UI.GOLD if primary else SURFACE,UI.GOLD if primary else SEAM,5))
	item.add_theme_stylebox_override("hover",UI.box(UI.GOLD.lightened(0.12) if primary else RAISED,UI.GOLD,5))
	item.add_theme_stylebox_override("pressed",UI.box(UI.GOLD.darkened(0.12) if primary else RAISED,UI.GOLD,5,2))
	item.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("fdf8ec"),5,3))
	item.add_theme_stylebox_override("disabled",UI.box(INK,SEAM,5))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,INK if primary else PAPER)
	return item

func _active_button(item: Button) -> void:
	item.add_theme_stylebox_override("normal",UI.box(RAISED,UI.GOLD,5))
	item.add_theme_color_override("font_color",UI.GOLD)

func _menu_text(parent: Node, title: String, rect: Rect2, size: int, color: Color = PAPER, weight: int = 500) -> Label:
	var label := UI.label(title,size,color)
	label.add_theme_font_override("font",UI.font(weight))
	label.clip_text = true
	UI.place(label,parent,rect)
	return label

func _picture(parent: Control, path: String, rect: Rect2, cover: bool = false) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(path)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(image,parent,rect)
	return image

func _menu_icon(parent: Control, kind: String, origin: Vector2, tint: Color = PAPER, factor: float = 1.0) -> void:
	var icon := MenuIcon.new()
	icon.kind = kind
	icon.tint = tint
	icon.position = origin
	icon.scale = Vector2.ONE*factor
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)

func _car_stripes(parent: Control, origin: Vector2, height: float, color: Color = UI.GOLD) -> void:
	var tones := [Color("28526d"),Color("7196ac"),color]
	for index in tones.size():
		var stripe := Polygon2D.new()
		stripe.position = origin+Vector2(index*height*0.31,0)
		stripe.polygon = PackedVector2Array([Vector2(height*0.49,0),Vector2(height*0.67,0),Vector2(height*0.18,height),Vector2(0,height)])
		stripe.color = tones[index]
		stripe.antialiased = true
		parent.add_child(stripe)

func _menu_underline(parent: Control, rect: Rect2) -> void:
	var glow := ColorRect.new()
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		void fragment() {
			float center = 1.0 - abs(UV.x*2.0-1.0);
			float line = 1.0-smoothstep(0.0,0.08,abs(UV.y-0.51));
			float halo = 1.0-smoothstep(0.0,0.51,abs(UV.y-0.51));
			COLOR = vec4(mix(vec3(1.0,0.63,0.33),vec3(1.0,0.96,0.80),line), max(line*center,pow(center,4.0)*halo*0.53));
		}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	glow.material = material
	UI.place(glow,parent,rect)

func _build_header() -> void:
	top = Control.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(top)
	UI.rule(top,Rect2(0,0,1920,84),Color(0.039,0.080,0.111,0.93))
	UI.rule(top,Rect2(0,83,1920,1),Color("40505d"))
	var logo := _picture(top,"res://assets/brand/logo.png",Rect2(48,19,207,46))
	var atlas := AtlasTexture.new()
	atlas.atlas = logo.texture
	atlas.region = Rect2(48,190,2080,436)
	logo.texture = atlas
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment(){COLOR=vec4(vec3(0.93,0.91,0.85),texture(TEXTURE,UV).a);}"
	var material := ShaderMaterial.new()
	material.shader = shader
	logo.material = material
	UI.rule(top,Rect2(333,23,1,36),Color("617281"))
	var sections := [["home","Главная"],["races","Гонки"],["garage","Гараж"],["career","Карьера"],["settings","Настройки"]]
	var positions := [373,535,686,851,1022]
	var current_section := "career" if screen == "briefing" else screen
	if screen == "workshop":
		current_section = "career" if workshop_return == "briefing" else workshop_return
	for index in sections.size():
		var id: String = sections[index][0]
		var button := _menu_button(sections[index][1],_open_free_race if id == "races" else show_screen.bind(id))
		for state in ["normal","hover","pressed"]:
			button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		button.add_theme_font_override("font",UI.font(500))
		button.add_theme_font_size_override("font_size",23)
		button.add_theme_color_override("font_color",MIST)
		var x: int = positions[index]
		UI.place(button,top,Rect2(x,10,158,61))
		if current_section == id:
			button.add_theme_color_override("font_color",UI.GOLD.lightened(0.2))
			_menu_underline(top,Rect2(x-27,67,212,31))
			UI.rule(top,Rect2(x+30,80,98,3),Color("fff1cf"))
	_build_pilot_level()
	var pilot := _menu_button("",_accounts)
	pilot.accessibility_name = "Профили пилотов"
	pilot.tooltip_text = accounts.display_name()
	pilot.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	UI.place(pilot,top,Rect2(1417,13,267,56))
	_menu_icon(pilot,"profile",Vector2(13,14))
	var pilot_name := _menu_text(pilot,"Профиль · "+accounts.display_name(),Rect2(60,0,164,56),18,PAPER,520)
	pilot_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pilot_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu_icon(pilot,"chevron",Vector2(222,13))
	UI.rule(top,Rect2(1710,23,1,36),Color("617281"))
	var balance := UI.money(profile.data.credits)
	var balance_width := maxf(UI.font(580).get_string_size(balance,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x,78.0)
	_menu_icon(top,"coins",Vector2(maxf(1723.0,1837.0-balance_width),25),UI.GOLD,0.95)
	wallet = _menu_text(top,balance,Rect2(1759,12,129,57),22,PAPER,580)
	wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wallet.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _build_pilot_level() -> void:
	var xp := float(profile.data.xp)
	var progress := NativeCareer.xp_progress(xp)
	var title := _menu_text(top,"Уровень %d" % int(progress.level),Rect2(1214,12,182,27),22,PAPER,580)
	title.name = "HeaderPilotLevel"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var detail := _menu_text(top,UI.pilot_level_hint(progress,xp),Rect2(1214,47,182,22),17,MIST)
	detail.name = "HeaderPilotNextLevel"
	var bar := ProgressBar.new()
	bar.name = "HeaderPilotXP"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background",UI.rail(Color("465561")))
	bar.add_theme_stylebox_override("fill",UI.rail(UI.GOLD))
	bar.value = UI.pilot_level_fraction(progress)
	UI.place(bar,top,Rect2(1214,40,180,4))

func _open_free_race(for_funding: bool = false) -> void:
	funding_route = {}
	race_options_open = false
	active_event = {}
	laps = int(settings.get("laps",3))
	opponents = int(settings.get("opponents",7))
	difficulty = str(settings.get("difficulty","normal"))
	track_id = str(settings.get("track_id","apex-park"))
	if for_funding:
		# A starting suggestion only: the player can still configure everything.
		laps = 5
		opponents = 5
		difficulty = "normal"
		track_id = career.recommended_custom_track()
	show_screen("races")

func _home() -> void:
	var selected := car()
	_menu_text(body,"A  P  E  X      G  R  A  N  D      P  R  I  X",Rect2(78,162,370,37),15,PAPER,450)
	UI.rule(body,Rect2(79,200,56,3),UI.GOLD.lightened(0.22))
	_menu_text(body,"Главная",Rect2(82,212,548,123),89,PAPER,650).name = "HomeTitle"
	_car_stripes(body,Vector2(78,520),50)
	_menu_text(body,selected.name,Rect2(164,505,420,63),45,PAPER,650)
	_menu_text(body,selected.klass,Rect2(165,563,340,34),23,MIST)

	# Progress is in the header and full statistics are under Career.
	var first_race := int(profile.data.races) == 0 and _first_race_shortcut()
	if not first_race:
		var caption := _menu_text(body,"ЧЕМПИОНАТ",Rect2(77,321,408,25),16,UI.GOLD,620)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var resume := _home_action("Продолжить карьеру",_open_career_next,Rect2(72,350,455,73),true,true)
		resume.name = "HomeResumeCareer"
		_menu_text(resume,"Продолжить карьеру  →",Rect2(46,0,380,73),25,INK,670).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var footer := Polygon2D.new()
	footer.polygon = PackedVector2Array([Vector2(86,937),Vector2(1888,937),Vector2(1888,1031),Vector2(35,1031)])
	footer.vertex_colors = PackedColorArray([Color(0.045,0.092,0.13,0.21),Color(0.045,0.092,0.13,0.33),Color(0.045,0.092,0.13,0.70),Color(0.045,0.092,0.13,0.51)])
	footer.antialiased = true
	body.add_child(footer)
	var outline := Line2D.new()
	outline.points = PackedVector2Array([Vector2(1888,937),Vector2(94,937),Vector2(85,943),Vector2(35,1031),Vector2(1888,1031)])
	outline.width = 1.0
	outline.default_color = Color(0.37,0.49,0.59,0.55)
	outline.antialiased = true
	body.add_child(outline)
	var car_link := _home_action("Открыть гараж",_open_current_garage,Rect2(82,952,305,64))
	_car_stripes(car_link,Vector2(16,17),32,Color("375468"))
	_menu_text(car_link,"МОЯ МАШИНА",Rect2(99,0,204,64),16,PAPER,550).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.rule(body,Rect2(400,966,1,35),Color("637789"))
	var controls := _home_action("Управление",_controls,Rect2(448,952,275,64))
	_menu_icon(controls,"controls",Vector2(13,17))
	_menu_text(controls,"У П Р А В Л Е Н И Е",Rect2(75,0,197,64),16,MIST,450).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var friends := _home_action("С друзьями",_online,Rect2(1117,951,327,65),true)
	_menu_icon(friends,"friends",Vector2(69,18))
	_menu_text(friends,"С Д Р У З Ь Я М И",Rect2(129,0,190,65),17,PAPER,550).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var start := _home_action("Свободный заезд",_open_free_race,Rect2(1454,951,420,65),true)
	start.name = "HomePrepareRace"
	_menu_icon(start,"flag",Vector2(63,18),PAPER)
	_menu_text(start,"СВОБОДНЫЙ ЗАЕЗД",Rect2(122,0,283,65),20,PAPER,650).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _open_career_next() -> void:
	career_tab = "season"
	show_screen("career")

func _first_race_shortcut() -> bool:
	var event: Dictionary = career.event("club-sprint")
	if event.is_empty():
		return false
	var entry_car: String = career.entry_car_for(event,selected_car)
	if not career.event_status(event.id,entry_car).canEnter:
		return false
	var caption := _menu_text(body,"ПЕРВАЯ ГОНКА",Rect2(77,321,408,25),16,UI.GOLD,620)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var start := _home_action("Первый заезд: "+str(event.title),_start_first_race.bind(event,entry_car),Rect2(72,350,488,83),true,true)
	start.name = "HomeFirstRace"
	var title := _menu_text(start,str(event.title)+"  →",Rect2(47,6,410,37),26,INK,670)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stage := track(str(event.trackId))
	var detail := _menu_text(start,"%s · %d круга · %s" % [stage.name,int(event.laps),car(entry_car).name],Rect2(47,44,401,24),17,INK,500)
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return true

func _start_first_race(event: Dictionary,entry_car: String) -> void:
	var flow = load("res://scripts/presentation/career_screen.gd")
	if flow:
		flow._event(self,event,entry_car)


func _home_action(title: String, callback: Callable, rect: Rect2, slanted: bool = false, primary: bool = false) -> Button:
	var action := _menu_button("",callback)
	action.accessibility_name = title
	action.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	if slanted:
		UI.slanted(action,primary)
	UI.place(action,body,rect)
	return action

func _open_current_garage() -> void:
	for index in catalog.cars.size():
		if catalog.cars[index].id == selected_car:
			garage_angle = "body"
			viewed_index = index
			break
	show_screen("garage")

func _frame_home_camera(id: String) -> void:
	var bounds: Dictionary = world.car_manifest.get(id,{}).get("bounds",{})
	var length := float(bounds.get("max",[0,1.5,2.2])[2])-float(bounds.get("min",[0,0,-2.2])[2])
	var roof := float(bounds.get("max",[0,1.5,2.2])[1])
	world.distance = 6.73+(length-4.4)*0.70
	world.height = 1.96
	world.orbit = 0.09
	world.camera_target = Vector3(0,roof*0.56,0)
	world.orbit_offset = Vector2(-0.85,-0.31)
	world._camera_pose()

func _photo_shade(parent: Control, rect: Rect2) -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
		shader_type canvas_item;
		void fragment() {
			float fade = 0.06 + 0.80 * smoothstep(0.15,1.0,UV.y);
			COLOR = vec4(0.041,0.083,0.112,fade);
		}
	"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	UI.place(shade,parent,rect)

func _menu_footer(hint: String) -> void:
	UI.rule(body,Rect2(56,1012,1806,1),SEAM)
	_menu_text(body,hint,Rect2(57,1024,1090,43),16,MIST)

func _garage() -> void:
	var spec: Dictionary = catalog.cars[viewed_index]
	var owned: bool = spec.id in profile.data.ownedCars
	var chosen: bool = spec.id == selected_car
	var gate_event: Dictionary = career.event(garage_entry_event) if garage_entry_car == spec.id else {}
	_menu_text(body,"Гараж",Rect2(54,112,970,86),63,PAPER,730)
	var count := _menu_text(body,"%d / %d машин в коллекции" % [profile.data.ownedCars.size(),catalog.cars.size()],Rect2(1295,112,567,86),22,MIST)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.rule(body,Rect2(56,211,1806,1),SEAM)
	_menu_text(body,"КАТАЛОГ МАШИН",Rect2(56,229,350,30),16,MIST,680)

	catalog_scroll = ScrollContainer.new()
	catalog_scroll.name = "GarageCatalog"
	catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	catalog_scroll.follow_focus = true
	UI.place(catalog_scroll,body,Rect2(56,275,336,687))
	catalog_rows = UI.column(catalog_scroll,7)
	catalog_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in catalog.cars.size():
		var entry: Dictionary = catalog.cars[index]
		var focused: bool = index == viewed_index
		var tile := _menu_button("",_view_car.bind(index))
		tile.name = "Car%d" % index
		tile.accessibility_name = entry.name
		tile.tooltip_text = entry.name
		var tile_fill := Color(0.14,0.24,0.32,0.79) if focused else Color(0.045,0.10,0.15,0.62)
		tile.add_theme_stylebox_override("normal",UI.box(tile_fill,Color(0.29,0.37,0.44,0.59),3))
		tile.custom_minimum_size = Vector2(0,62)
		catalog_rows.add_child(tile)
		_picture(tile,"res://assets/thumbnails/%s.png" % entry.id,Rect2(4,3,110,56),true)
		_menu_text(tile,entry.name,Rect2(124,0,165,62),18,PAPER if focused else MIST,630 if focused else 500).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if entry.id not in profile.data.ownedCars:
			var lock := UI.LockIcon.new()
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.place(lock,tile,Rect2(294,19,20,24))
		elif entry.id == selected_car:
			UI.rule(tile,Rect2(299,27,8,8),UI.GOLD)
		if focused:
			UI.rule(tile,Rect2(0,0,3,62),UI.GOLD)

	_menu_text(body,"САЛОН И КУЗОВ",Rect2(429,229,520,30),16,MIST,680)
	for index in 3:
		var id: String = ["body","side","cockpit"][index]
		var angle := _menu_button(["Общий вид","Профиль","Салон"][index],_set_garage_angle.bind(id))
		angle.add_theme_font_size_override("font_size",17)
		garage_angles[id] = angle
		if id == garage_angle:
			_active_button(angle)
		UI.place(angle,body,Rect2(429+index*149,270,139,50))
	_menu_text(body,"Перетащи мышью, чтобы повернуть  ·  Колесо — масштаб",Rect2(429,941,944,41),17,MIST)

	UI.rule(body,Rect2(1394,228,468,754),Color(0.043,0.091,0.129,0.67))
	UI.rule(body,Rect2(1394,228,1,754),Color(0.32,0.43,0.53,0.51))
	_menu_text(body,"ТЕКУЩАЯ МАШИНА" if chosen else "В КОЛЛЕКЦИИ" if owned else "ДОСТУП К ПОКУПКЕ",Rect2(1423,254,407,28),15,MIST,670)
	_menu_text(body,spec.name,Rect2(1421,300,416,78),50,PAPER,710)
	_menu_text(body,spec.klass,Rect2(1424,379,410,34),23,MIST)
	if not gate_event.is_empty():
		var context := _menu_text(body,"Для этапа: "+str(gate_event.title),Rect2(1424,410,410,29),16,UI.GOLD)
		context.name = "GarageCareerStage"
		context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		context.tooltip_text = str(gate_event.title)
	UI.rule(body,Rect2(1423,440,411,1),SEAM)
	var stats := [
		["Мощность","%d л.с." % roundi(spec.forecast.powerKw/tuning.KW_PER_METRIC_HP)],
		["Масса","%d кг" % roundi(spec.powertrain.mass)],
		["Привод",str(spec.powertrain.drive)],
		["Макс. скорость","%d км/ч" % roundi(spec.forecast.topKmh)]
	]
	for index in stats.size():
		var y := 450+index*68
		_menu_text(body,stats[index][0],Rect2(1424,y,200,55),20,MIST).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var value := _menu_text(body,stats[index][1],Rect2(1627,y,208,55),25,PAPER,680)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.rule(body,Rect2(1423,y+58,411,1),SEAM)

	if owned:
		if gate_event.is_empty():
			var tune := _menu_button("Открыть мастерскую  →",_open_viewed_workshop,chosen)
			tune.name = "GarageWorkshop"
			UI.slanted(tune,chosen)
			UI.place(tune,body,Rect2(1424,879,408,67))
		else:
			_garage_stage_return(gate_event,Rect2(1424,879,408,67),true)
	else:
		var status: Dictionary = career.car_status(spec.id)
		var price: float = float(status.get("price",_catalog_car_price(spec.id)))
		var level_met := int(status.playerLevel) >= int(status.level)
		var licence := "Уровень %d · допуск получен" % int(status.level) if level_met else "Уровень %d · ещё %d XP" % [int(status.level),int(status.missingXp)]
		var gate := _menu_text(body,licence,Rect2(1424,745,414,42),20,PAPER if level_met else UI.GOLD,580)
		gate.name = "GaragePilotRequirement"
		var funds := "Цена "+UI.money(price) if status.missingCredits == 0 else "Не хватает "+UI.money(status.missingCredits)
		if status.missingCredits > 0 and not gate_event.is_empty():
			funds += "  ·  Цена "+UI.money(price)
		var funds_label := _menu_text(body,funds,Rect2(1424,789,414,42),19,MIST)
		funds_label.name = "GarageCreditRequirement"
		if not gate_event.is_empty() and not status.canBuy:
			var CareerScreen = load("res://scripts/presentation/career_screen.gd")
			var funding: Dictionary = CareerScreen.funding_event(self,gate_event)
			var purpose := "Заработать кредиты"
			if status.missingXp > 0:
				purpose = "Заработать кредиты и опыт" if status.missingCredits > 0 else "Заработать опыт"
			var action := _menu_button(purpose,_begin_funding.bind(gate_event.id,spec.id,str(funding.get("id",""))),true)
			action.name = "GarageFundingRace"
			var recommendation: String = "Свободный заезд" if funding.is_empty() else str(funding.title)
			var hint := _menu_text(body,recommendation,Rect2(1424,830,408,32),17,MIST)
			hint.name = "GarageFundingHint"
			hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			action.tooltip_text = recommendation
			UI.place(action,body,Rect2(1424,864,408,56))
			if funding.is_empty():
				_garage_stage_return(gate_event,Rect2(1424,930,408,40))
			else:
				var custom := _menu_button("Свободный заезд",_begin_funding.bind(gate_event.id,spec.id,""))
				custom.name = "GarageCustomFunding"
				custom.tooltip_text = "Свой заезд: выбери трассу, круги и соперников"
				UI.place(custom,body,Rect2(1424,930,202,40))
				_garage_stage_return(gate_event,Rect2(1630,930,202,40))
			action.grab_focus()
		else:
			var buy := _menu_button("Купить за "+UI.money(price),_choose_viewed,true)
			buy.name = "GarageBuyCar"
			UI.slanted(buy,true)
			buy.disabled = not status.canBuy
			if gate_event.is_empty():
				UI.place(buy,body,Rect2(1424,879,408,67))
			else:
				UI.place(buy,body,Rect2(1424,864,408,56))
				_garage_stage_return(gate_event,Rect2(1424,930,408,40))
				buy.grab_focus()
	_menu_footer("Esc  ·  Главная")

func _begin_funding(target_event: String,target_car: String,race_event: String) -> void:
	if race_event.is_empty():
		_open_free_race(true)
	else:
		_garage_focus_stage(race_event)
	funding_route = {"event":target_event,"car":target_car,"race":race_event}

func funding_return_for(event_id: String) -> Dictionary:
	return funding_route if not funding_route.is_empty() and funding_route.race == event_id else {}

func return_to_funding_car(view,event_id: String) -> void:
	var route := funding_return_for(event_id)
	if not route.is_empty():
		for index in catalog.cars.size():
			if catalog.cars[index].id != route.car: continue
			viewed_index = index
			garage_angle = "body"
			garage_entry_event = route.event
			garage_entry_car = route.car
			break
	view.leave("garage")

func _garage_stage_return(event: Dictionary, area: Rect2, primary: bool = false) -> void:
	var back := _menu_button("К нужному этапу" if primary else "Назад к этапу",_garage_focus_stage.bind(event.id),primary)
	back.name = "GarageReturnToStage"
	UI.place(back,body,area)
	if primary: back.grab_focus()

func _garage_focus_stage(id: String) -> void:
	var stage: Dictionary = career.event(id)
	if stage.is_empty(): return
	career_tab = "events"
	career_calendar_league = stage.leagueId
	show_screen("career")
	var button := body.find_child("LeagueStage_"+id,true,false) as Button
	if button and not button.disabled:
		button.grab_focus()

func _set_garage_angle(angle: String) -> void:
	garage_angle = angle
	world.distance = 9.10
	world.height = 2.2
	world.orbit = 0.0
	_frame_garage_camera()
	match angle:
		"side":
			world.orbit = -0.535
			world._camera_pose()
		"cockpit":
			world.view("cockpit")
		_:
			world._camera_pose()
	for id in garage_angles:
		var button: Button = garage_angles[id]
		if not is_instance_valid(button):
			continue
		if id == angle:
			_active_button(button)
		else:
			button.add_theme_stylebox_override("normal",UI.box(SURFACE,SEAM,5))

func _frame_garage_camera() -> void:
	world.orbit_offset = Vector2.ZERO if garage_angle == "cockpit" else Vector2(0.77,0.74)
func _catalog_car_price(id: String) -> float:
	for item in catalog.career.CAR_CATALOG:
		if item.id == id:
			return float(item.get("price",0))
	return 0

func _view_car(index: int) -> void:
	if index!=viewed_index: _menu_sound("click")
	var id: String = catalog.cars[index].id
	var owned: bool = id in profile.data.ownedCars
	if index == viewed_index and (id == selected_car or not owned):
		return
	var scroll_offset := catalog_scroll.scroll_vertical if is_instance_valid(catalog_scroll) else 0
	garage_angle = "body"
	viewed_index = index
	if owned:
		_select_owned_car(id)
	show_screen("garage")
	catalog_scroll.set_deferred("scroll_vertical",scroll_offset)
	var tile := catalog_rows.get_node_or_null("Car%d" % index) as Button
	if tile:
		tile.grab_focus()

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
	_select_owned_car(id)
	show_screen("garage")

func _open_viewed_workshop() -> void:
	var id: String = catalog.cars[viewed_index].id
	if id not in profile.data.ownedCars:
		return
	_select_owned_car(id)
	active_event = {}
	track_id = str(settings.get("track_id","apex-park"))
	laps = int(settings.get("laps",3))
	opponents = int(settings.get("opponents",7))
	difficulty = str(settings.get("difficulty","normal"))
	_open_workshop("garage")

func _select_owned_car(id: String) -> void:
	if id == selected_car:
		return
	selected_car = id
	settings.car = id
	_flush_settings()

func _panel(rect: Rect2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",UI.box(UI.PANEL,UI.LINE,4))
	UI.place(panel,body,rect)
	return UI.column(panel,18)

func _track_outline(parent: Control, entry: Dictionary, rect: Rect2, color: Color = PAPER, width: float = 3.5, show_start: bool = false) -> void:
	var points := PackedVector2Array()
	var xs: Array = entry.px
	var zs: Array = entry.pz
	var first := 0
	var last := xs.size()-1
	if entry.mode == "drag":
		first = roundi(float(entry.dragStartS)/float(entry.ds))
		last = clampi(first+roundi(QUARTER_MILE_M/float(entry.ds)),first,last)
	var stride := maxi(1,(last-first)/240)
	for index in range(first,last,stride):
		points.append(Vector2(xs[index],zs[index]))
	points.append(Vector2(xs[last],zs[last]))
	if entry.mode == "circuit":
		points.append(points[0])
	var bounds := Rect2(points[0],Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var factor := minf(rect.size.x/maxf(bounds.size.x,1),rect.size.y/maxf(bounds.size.y,1))
	var center := rect.get_center()-bounds.get_center()*factor
	for index in points.size():
		points[index] = center+points[index]*factor
	var outline := Line2D.new()
	outline.points = points
	outline.width = width
	outline.antialiased = true
	outline.joint_mode = Line2D.LINE_JOINT_ROUND
	outline.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outline.end_cap_mode = Line2D.LINE_CAP_ROUND
	outline.default_color = color
	parent.add_child(outline)
	if show_start:
		var marker := Panel.new()
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.add_theme_stylebox_override("panel",UI.box(PAPER,INK,8,3))
		UI.place(marker,parent,Rect2(points[0]-Vector2(8,8),Vector2(16,16)))

func _track_mode(entry: Dictionary) -> String:
	return "Драг" if entry.mode == "drag" else "Кольцевая трасса"

func _track_length(entry: Dictionary) -> String:
	return "%d м" % roundi(QUARTER_MILE_M) if entry.mode == "drag" else ("%.2f" % (entry.length/1000.0)).replace(".",",")+" км"

func _race_field(caption: String, y: int, values: Array, labels: Array, selected: String, callback: Callable) -> void:
	_menu_text(body,caption,Rect2(1373,y,449,32),19,MIST,600)
	var selection := ButtonGroup.new()
	var width := floori((453.0-(values.size()-1)*7.0)/values.size())
	for index in values.size():
		var value: String = values[index]
		var item := _menu_button(labels[index],callback.bind(value))
		item.accessibility_name = caption+" "+str(labels[index])
		item.add_theme_font_size_override("font_size",17)
		item.add_theme_stylebox_override("normal",UI.box(INK,SEAM,5))
		item.add_theme_stylebox_override("pressed",UI.box(UI.GOLD,UI.GOLD,5))
		item.add_theme_stylebox_override("hover_pressed",UI.box(UI.GOLD.lightened(0.08),UI.GOLD,5))
		for state in ["normal","hover","pressed","focus"]:
			var style := item.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			style.content_margin_left = 6
			style.content_margin_right = 6
			item.add_theme_stylebox_override(state,style)
		item.add_theme_color_override("font_pressed_color",INK)
		item.toggle_mode = true
		item.button_group = selection
		item.button_pressed = value == selected
		UI.place(item,body,Rect2(1373+index*(width+7),y+39,width,52))

func _fixed_race_field(caption: String, value: String, y: int) -> void:
	_menu_text(body,caption,Rect2(1373,y,449,32),19,MIST,600)
	UI.rule(body,Rect2(1373,y+40,452,51),INK)
	_menu_text(body,value,Rect2(1388,y+40,420,51),18,PAPER,600)

func _races() -> void:
	var venue := track()
	var is_drag := str(venue.mode) == "drag"
	var electric := bool(car().powertrain.get("electric",false))
	_menu_text(body,"Свободный заезд",Rect2(53,112,1190,86),63,PAPER,730)
	UI.rule(body,Rect2(56,211,1806,1),SEAM)
	_menu_text(body,"ТРАССЫ",Rect2(56,229,313,31),16,MIST,680)

	for index in catalog.tracks.size():
		var entry: Dictionary = catalog.tracks[index]
		var current: bool = entry.id == venue.id
		var tile := _menu_button("",_select_track.bind(entry.id))
		tile.name = "Venue%d" % index
		tile.accessibility_name = entry.name
		tile.tooltip_text = entry.description
		var tile_fill := Color(0.14,0.24,0.32,0.79) if current else Color(0.045,0.10,0.15,0.39)
		tile.add_theme_stylebox_override("normal",UI.box(tile_fill,UI.GOLD if current else SEAM,5))
		UI.place(tile,body,Rect2(56,278+index*171,320,151))
		_track_outline(tile,entry,Rect2(22,23,88,70),UI.GOLD if current else MIST,2.5)
		_menu_text(tile,_track_length(entry),Rect2(133,22,164,28),16,MIST,650)
		_menu_text(tile,entry.name,Rect2(132,56,175,36),21,PAPER,680)
		UI.rule(tile,Rect2(22,103,276,1),SEAM)
		_menu_text(tile,_track_mode(entry),Rect2(22,113,276,29),17,MIST)

	var photo := Rect2(406,229,900,492)
	_picture(body,"res://assets/venues/%s.webp" % venue.id,photo,true)
	_photo_shade(body,photo)
	_menu_text(body,_track_mode(venue).to_upper(),Rect2(439,556,804,32),17,PAPER,650)
	_menu_text(body,venue.name,Rect2(436,590,815,98),67,PAPER,710)
	UI.rule(body,Rect2(406,739,900,239),Color(0.045,0.096,0.139,0.5))
	UI.rule(body,Rect2(406,739,900,1),SEAM)
	_menu_text(body,"ДИСТАНЦИЯ",Rect2(435,761,365,30),16,MIST,660)
	_menu_text(body,_track_length(venue),Rect2(432,798,365,70),47,PAPER,680)
	var description_rect := Rect2(436,870,416,30) if is_drag else Rect2(436,881,400,70)
	var description := _menu_text(body,venue.description,description_rect,16 if is_drag else 19,MIST)
	description.clip_text = false
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_drag:
		var rules := _menu_text(body,"Жди зелёного: ранний газ — штраф.",Rect2(436,902,418,28),16,UI.GOLD,650)
		rules.name = "DragSetupRules"
		var shifts := "Передачи переключать не нужно." if electric else "Вверх: Shift / RB   ·   Вниз: Ctrl / LB"
		var controls := _menu_text(body,shifts,Rect2(436,932,418,28),16,MIST)
		controls.name = "DragSetupControls"
	UI.rule(body,Rect2(866,766,1,184),SEAM)
	_track_outline(body,venue,Rect2(907,767,356,146),UI.GOLD,3.5,true)
	_menu_text(body,"●  Точка старта",Rect2(909,924,352,34),15,MIST)

	UI.rule(body,Rect2(1334,229,528,749),Color(0.045,0.096,0.139,0.5))
	UI.rule(body,Rect2(1334,229,1,749),SEAM)
	_menu_text(body,"Настройки заезда" if race_options_open else "К старту",Rect2(1370,250,459,59),37,PAPER,670)
	UI.rule(body,Rect2(1373,317,452,1),SEAM)
	var options := _menu_button("Свернуть настройки  ↑" if race_options_open else "Настроить заезд  ↓",_toggle_race_options)
	options.name = "RaceOptionsToggle"
	UI.place(options,body,Rect2(1373,332,452,54))
	if race_options_open:
		_build_race_options(is_drag,electric)
	else:
		_build_race_summary(is_drag,electric)
	var payout := _menu_text(body,"",Rect2(1373,808,452,28),18,UI.GOLD,620)
	payout.name = "FreeRacePayout"
	payout.mouse_filter = Control.MOUSE_FILTER_PASS
	payout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_refresh_free_race_payout()
	var start := _menu_button("На старт  →",_start_race,true)
	start.name = "FreeRaceStart"
	UI.slanted(start,true)
	UI.place(start,body,Rect2(1373,837,452,68))
	var tune := _menu_button("Мастерская",_open_workshop.bind("races"))
	tune.name = "FreeRaceWorkshop"
	UI.place(tune,body,Rect2(1373,916,222,49))
	var practice := _menu_button("Практика",_start_engineering_practice)
	practice.name = "FreeRacePractice"
	practice.tooltip_text = "Тренировка без кредитов и опыта"
	UI.place(practice,body,Rect2(1603,916,222,49))
	_menu_footer("Esc  ·  Главная")

func _refresh_free_race_payout() -> void:
	if screen != "races" or not is_instance_valid(body): return
	var payout := body.get_node_or_null("FreeRacePayout") as Label
	if payout == null: return
	var venue := track()
	var drag := str(venue.mode) == "drag"
	var quote: Dictionary = career.free_reward_preview({
		"mode":"drag" if drag else "circuit","trackId":venue.id,
		"laps":1 if drag else laps,"opponents":mini(opponents,1) if drag else opponents,
		"difficulty":difficulty,
	})
	payout.text = "За финиш  "+_finish_payout_estimate(quote)
	payout.tooltip_text = "Оценка выплаты за финиш. Зависит от места и чистоты заезда. Отдельные бонусы не включены."
	if quote.solo:
		payout.tooltip_text += "\nОдиночный заезд: выплата ниже, чем в гонке с соперниками."
	if quote.repeat:
		payout.tooltip_text += "\nНедавно гонял на этой трассе: за повторы выплата ниже."

func _finish_payout_estimate(quote: Dictionary) -> String:
	var credits := UI.money(quote.creditsMax)
	if quote.creditsMin != quote.creditsMax:
		credits = UI.money(quote.creditsMin).trim_suffix(" CR")+"–"+credits
	var xp := str(quote.xpMax)
	if quote.xpMin != quote.xpMax:
		xp = str(quote.xpMin)+"–"+xp
	return "≈ %s  ·  %s XP" % [credits,xp]

func _build_race_summary(is_drag: bool,electric: bool) -> void:
	var vehicle := _menu_button("",_open_current_garage)
	vehicle.name = "FreeRaceVehicle"
	vehicle.accessibility_name = "Сменить машину"
	vehicle.tooltip_text = "Сменить машину в гараже"
	UI.place(vehicle,body,Rect2(1373,417,452,82))
	_menu_text(vehicle,"МАШИНА",Rect2(16,8,340,25),15,MIST,600)
	_menu_text(vehicle,str(car().name),Rect2(16,33,348,42),26,PAPER,650)
	_menu_text(vehicle,"Сменить ↗",Rect2(318,21,121,40),18,MIST)
	var rival_count := mini(opponents,1) if is_drag else opponents
	var level_names := {"easy":"Новички","normal":"Средний","hard":"Быстрые","insane":"Эксперты"}
	var format := "Драг · один проезд" if is_drag else "%d %s" % [laps,"круга" if laps in [2,3] else "кругов"]
	var gearbox := "Электрический привод" if electric else ("Механика" if is_drag or transmission == "manual" else "Автомат")
	var labels := ["Формат","Соперники","Коробка"]
	var values := [format,"Без соперников" if rival_count == 0 else "%d · %s" % [rival_count,str(level_names.get(difficulty,"Средний"))],gearbox]
	for index in labels.size():
		var y := 534+index*81
		_menu_text(body,labels[index],Rect2(1374,y,145,48),19,MIST,550).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var value := _menu_text(body,values[index],Rect2(1520,y,304,48),22,PAPER,650)
		value.name = "RaceSummary%d" % index
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.rule(body,Rect2(1373,y+55,452,1),SEAM)

func _build_race_options(is_drag: bool,electric: bool) -> void:
	if is_drag:
		_fixed_race_field("Дистанция","Один проезд",410)
		_race_field("Соперники",512,["0","1"],["0","1"],str(mini(opponents,1)),_set_opponents)
	else:
		_race_field("Круги",410,["2","3","5","8"],["2","3","5","8"],str(laps),_set_laps)
		_race_field("Соперники",512,["0","1","3","5","7"],["0","1","3","5","7"],str(opponents),_set_opponents)
	_race_field("Уровень соперников",614,["easy","normal","hard","insane"],["Новички","Средний","Быстрые","Эксперты"],difficulty,_set_difficulty)
	if electric:
		_fixed_race_field("Коробка","Электрический привод",716)
	elif is_drag:
		_fixed_race_field("Коробка","Механика",716)
	else:
		_race_field("Коробка",716,["auto","manual"],["Автомат","Механика"],transmission,_set_transmission)

func _toggle_race_options() -> void:
	race_options_open = not race_options_open
	var focus := get_viewport().gui_get_focus_owner()
	var restore_focus := is_instance_valid(focus) and body.is_ancestor_of(focus)
	show_screen("races")
	if restore_focus:
		body.get_node("RaceOptionsToggle").grab_focus()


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
	var focused := get_viewport().gui_get_focus_owner()
	var focused_name := focused.name if is_instance_valid(focused) else &""
	track_id = id
	active_event = {}
	settings.track_id = id
	_save_settings()
	show_screen("races")
	if not focused_name.is_empty():
		var tile := body.get_node_or_null(NodePath(focused_name)) as Button
		if tile:
			tile.grab_focus()
func _set_laps(value: String) -> void:
	laps = int(value)
	settings.laps = laps
	active_event = {}
	_save_settings()
	_refresh_free_race_payout()
func _set_opponents(value: String) -> void:
	opponents = int(value)
	settings.opponents = opponents
	active_event = {}
	_save_settings()
	_refresh_free_race_payout()
func _set_difficulty(value: String) -> void:
	difficulty = value
	settings.difficulty = value
	active_event = {}
	_save_settings()
	_refresh_free_race_payout()
func _set_transmission(value: String) -> void:
	transmission = value
	settings.transmission = value
	_save_settings()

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
	if key == "window_mode":
		if value not in ["window","fullscreen"]: return
		settings.window_mode = value
		_apply_display_settings()
		_sync_window_mode_selectors()
		# Save at once, even if the user closes immediately after switching.
		_flush_settings()
		return
	settings[key] = value
	if key=="transmission":
		transmission = str(value)
	apply_preferences()
	_save_settings()

func apply_preferences() -> void:
	_apply_display_settings()
	world.apply_quality(str(settings.quality))
	if is_instance_valid(race_view) and race_view.has_method("apply_settings"):
		race_view.apply_settings()

func _apply_display_settings() -> void:
	Engine.max_fps = int(settings.fps)
	if DisplayServer.get_name()!="headless":
		var current := DisplayServer.window_get_mode()
		if settings.window_mode == "fullscreen":
			if current != DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif current in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.get("vsync",true) else DisplayServer.VSYNC_DISABLED)

func _sync_window_mode_selectors() -> void:
	for surface in [body,race_view]:
		if not is_instance_valid(surface): continue
		for picker: OptionButton in surface.find_children("Setting_window_mode","OptionButton",true,false):
			for index in picker.item_count:
				if picker.get_item_metadata(index) == settings.window_mode:
					picker.select(index)
					break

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
	toast = UI.label(message,22,PAPER)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",UI.box(SURFACE,SEAM,5))
	UI.place(toast,canvas,Rect2(450,994,1020,46))
	if is_instance_valid(toast_tween):
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(3.5)
	toast_tween.tween_property(toast,"modulate:a",0.0,0.25)

func dialog(title: String, content: Control) -> VBoxContainer:
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
	else:
		dialog_opener = get_viewport().gui_get_focus_owner()
	popup = Control.new()
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.place(popup,canvas,Rect2(0,0,1920,1080))
	UI.rule(popup,Rect2(0,0,1920,1080),Color("080b10d9"))
	var panel := PanelContainer.new()
	var style := UI.box(SURFACE,SEAM,7)
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 28
	style.content_margin_bottom = 35
	style.shadow_color = Color("00000080")
	style.shadow_size = 28
	style.shadow_offset = Vector2(0,20)
	panel.add_theme_stylebox_override("panel",style)
	UI.place(panel,popup,Rect2(399,146,1122,788))
	var column := UI.column(panel,23)
	var heading := UI.row(column,20)
	var name_label := UI.label(title,38,PAPER)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_label)
	var close := _menu_button("Закрыть  ×",_close_dialog)
	close.custom_minimum_size = Vector2(142,52)
	heading.add_child(close)
	column.add_child(HSeparator.new())
	if content is ScrollContainer:
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(content)
	else:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(content)
	var content_min := content.get_combined_minimum_size()
	var dialog_width := clampf(maxf(content_min.x,heading.get_combined_minimum_size().x)+84,760,1220)
	var dialog_height := clampf(content_min.y+160,254,788)
	panel.size = Vector2(dialog_width,dialog_height)
	panel.position = ((Vector2(1920,1080)-panel.size)*0.5).floor()
	var last: Control = close
	for child in content.find_children("*","Control",true,false):
		if child.focus_mode == Control.FOCUS_ALL and child.is_visible_in_tree():
			last = child
	close.focus_previous = close.get_path_to(last)
	last.focus_next = last.get_path_to(close)
	close.grab_focus()
	return column

func _close_dialog() -> void:
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
		popup = null
	if is_instance_valid(dialog_opener) and dialog_opener.is_visible_in_tree():
		dialog_opener.grab_focus()
	dialog_opener = null

func _controls() -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",4)
	for binding in [["W / ↑ · RT / R2","Газ"],["S / ↓ · LT / L2","Тормоз и задний ход"],["A / D · левый стик","Руль"],["Пробел · X / □","Ручной тормоз"],["Shift / Ctrl · RB / LB (R1 / L1)","Передача выше / ниже"],["C","Камера"],["R","Вернуть машину"],["Esc","Пауза"],["Перетаскивание мышью","Вращать машину в меню"],["Колесо мыши","Менять масштаб модели"]]:
		var row := UI.row(content,32)
		var key := UI.label(binding[0],21,PAPER)
		key.custom_minimum_size = Vector2(330,45)
		row.add_child(key)
		row.add_child(UI.label(binding[1],21))
		content.add_child(HSeparator.new())
	dialog("Управление",content)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		set_setting("window_mode","window" if settings.window_mode == "fullscreen" else "fullscreen")
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(popup):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_dialog()
			get_viewport().set_input_as_handled()
		return
	# Godot moves focus relative to an existing owner. Seed it on the first
	# navigation event, without marking any control during mouse-only play.
	if screen in ["home","races"] and is_instance_valid(body) and get_viewport().gui_get_focus_owner() == null:
		if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
			var target := "HomePrepareRace" if screen == "home" else "Venue%d" % catalog.tracks.find(track())
			var button := body.get_node_or_null(NodePath(target)) as Button
			if button:
				button.grab_focus()
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton and not event.pressed and event.button_index == orbit_button:
		orbit_button = MOUSE_BUTTON_NONE
	if event is InputEventMouseMotion and orbit_button != MOUSE_BUTTON_NONE:
		var mask := MOUSE_BUTTON_MASK_LEFT if orbit_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		if not (event.button_mask & mask):
			orbit_button = MOUSE_BUTTON_NONE
			return
		world.orbit_camera(event.relative)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and screen != "race":
		if screen == "workshop":
			_leave_workshop()
		elif screen == "briefing":
			_leave_briefing()
		else:
			show_screen("home")
		get_viewport().set_input_as_handled()

func _build_showroom_input() -> void:
	var surface := Control.new()
	surface.name = "ShowroomInput"
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	surface.mouse_default_cursor_shape = Control.CURSOR_DRAG
	surface.gui_input.connect(_showroom_input)
	match screen:
		"home": UI.place(surface,body,Rect2(420,105,1460,817))
		"garage": UI.place(surface,body,Rect2(409,327,971,601))
		"workshop": UI.place(surface,body,Rect2(538,327,859,312))

func _showroom_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or is_instance_valid(popup):
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			if screen == "garage" and garage_angle == "cockpit":
				_set_garage_angle("body")
			orbit_button = event.button_index
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if screen == "garage" and garage_angle == "cockpit":
				_set_garage_angle("body")
			world.zoom(-0.35 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.35)

func _open_workshop(destination: String) -> void:
	workshop_return = destination
	show_screen("workshop")

func _focus_body_button(node_name: String) -> void:
	if node_name.is_empty(): return
	var target := body.find_child(node_name,true,false) as Button
	if target and not target.disabled:
		target.grab_focus()

func _leave_workshop() -> void:
	var destination := workshop_return
	show_screen(destination)
	match destination:
		"briefing": _focus_body_button("BriefingWorkshop")
		"races": _focus_body_button("FreeRaceWorkshop")
		_: _focus_body_button("GarageWorkshop")

func open_event_briefing(event: Dictionary, car_id: String) -> void:
	if funding_return_for(event.id).is_empty(): funding_route = {}
	briefing_return = "home" if screen == "home" else "career"
	var focus := get_viewport().gui_get_focus_owner()
	briefing_opener = str(focus.name) if focus and canvas.is_ancestor_of(focus) else ""
	_select_owned_car(car_id)
	active_event = event
	track_id = str(event.trackId)
	show_screen("briefing")
	_focus_body_button("BriefingStart")

func _leave_briefing() -> void:
	active_event = {}
	show_screen(briefing_return)
	_focus_body_button(briefing_opener)

func _briefing() -> void:
	var Briefing = load("res://scripts/presentation/race_briefing.gd")
	Briefing.build(self)

func _briefing_start() -> void:
	var event := active_event
	if event.is_empty(): return
	var status: Dictionary = career.event_status(event.id,selected_car)
	if not status.unlocked: return
	if not status.canEnter:
		_open_workshop("briefing")
		return
	var rule: Dictionary = catalog.regulations.get(event.regulationId,catalog.regulations.free)
	weekend.configure(event,selected_car,track_id,career.active_setup(selected_car),rule)
	if rule.get("parc",false) and not weekend.can_start(status.inspection).ok:
		start_engineering("qualifying")
	else:
		_start_race()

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
		var ready: Dictionary = weekend.can_start(inspection)
		if not ready.ok:
			if screen != "workshop": _open_workshop("briefing")
			notify(str(ready.reason))
			return
	var RacePresentation = load("res://scripts/presentation/race_view.gd")
	if not RacePresentation:
		return
	_start_session(RacePresentation,"")

func _start_engineering_practice() -> void:
	start_engineering("practice")

func start_engineering(kind: String) -> void:
	if kind == "practice":
		if screen == "workshop":
			practice_return = workshop_return
		elif screen != "race":
			practice_return = ""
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
	if funding_return_for(str(active_event.get("id",""))).is_empty(): funding_route = {}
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
		options.difficulty = career.event_difficulty(active_event,settings.get("difficulty","normal"))
		for key in ["laps","opponents","mode","rewardScale","rivalCar","monocupCar"]:
			if active_event.has(key):
				options[key] = active_event[key]
	if track().get("mode","")=="drag" or options.get("mode","")=="drag":
		options.transmission = "manual"
	if kind.is_empty() and weekend and not weekend.state.grid.is_empty():
		options.qualifying_grid = weekend.state.grid.rows.map(func(row):return row.nid)
	options.present_loading = true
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
