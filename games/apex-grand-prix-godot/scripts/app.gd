extends Node

const FuelStation = preload("res://scripts/presentation/fuel_station.gd")
const Feedback=preload("res://scripts/presentation/dual_sense.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const DrivingNotices = preload("res://scripts/presentation/driving_notices.gd")
const GarageWorld = preload("res://scripts/presentation/garage_world.gd")
const RenderProfile=preload("res://scripts/presentation/render_profile.gd")
var hardware=preload("res://scripts/presentation/hardware_profile.gd").new()
const FrameBudget = preload("res://scripts/presentation/race_frame_budget.gd")
const INK = Color("ffffff")
const SURFACE = UI.PANEL
const RAISED = UI.HOVER
const SEAM = UI.LINE
const PAPER = Color("101115")
const MIST = Color("485260")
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
const MenuAudio = preload("res://scripts/audio/menu_audio.gd")
var _menu_audio: MenuAudio
const Radio = preload("res://scripts/audio/car_radio.gd")
var radio: Radio
var profile
var traccia
var pilot_cloud := preload("res://scripts/domain/pilot_cloud.gd").new()
var social := preload("res://scripts/domain/pilot_social.gd").new()
var accounts = preload("res://scripts/domain/native_accounts.gd").new()
var career
var tuning
var world: Node3D
var layer: CanvasLayer
var canvas: Control
var body: Control
var top: Control
var _section_mark:=Rect2()
var wallet: Label
var screen := "home"
var updates := preload("res://scripts/domain/native_updates.gd").new()
var settings_origin := "home"
var settings_workshop_tab := "settings"
var save_readable := true
var selected_car := "aurora"
var viewed_index := 0
var track_id := "apex-park"
var laps := 3
var opponents := 7
var difficulty := "normal"
var transmission := "auto"
var active_event: Dictionary = {}
var race_options_open := false
const CabinKeyEditor = preload("res://scripts/presentation/cabin_key_editor.gd")
var cabin_keys_editor: CabinKeyEditor
var settings: Dictionary = {}
var toast: Label
var toast_tween: Tween
var _overlay_notice: DrivingNotices
var popup: Control
var dialog_opener: Control
var race_view: Node3D
var valley_nav
var valley_return:="home"
var workshop
var settings_path := "user://settings.json"
var practice_history_path := "user://practice-history.json"
var orbit_button := MOUSE_BUTTON_NONE
var catalog_scroll: ScrollContainer
var catalog_rows: HBoxContainer
var garage_entry_event := ""
var garage_entry_car := ""
var funding_route: Dictionary = {}
const Routes = preload("res://scripts/presentation/menu_routes.gd")
var settings_page := "controls"
var graphics_page := "display"
var calendar_available:=false
var calendar_filter := 0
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
var garage_design := false
var garage_owned_only := false
var garage_sort := 0
var garage_reference := -1
var style_original := {}
var garage_from_races := false
var garage_cabin: Node
var garage_angle := "body"
var garage_angles: Dictionary = {}

var menu_pad=preload("res://scripts/presentation/menu_pad.gd").new()
const Playtime = preload("res://scripts/domain/native_playtime.gd")
var playtime: Playtime

func _ready() -> void:
	if not RenderProfile.validate_start():
		# These three Nodes have no parent until profile loading succeeds.
		# A rejected driver must never start them, even for one frame.
		set_process(false)
		pilot_cloud.free()
		social.free()
		updates.free()
		get_tree().quit(78)
		return
	get_tree().auto_accept_quit=false
	menu_pad.bind()
	Input.joy_connection_changed.connect(_controller_changed)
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
	# Choose the final Metal sample count before the garage registers
	# meshes. Cinematic otherwise starts preparing the default 2x variants.
	if FrameBudget.uses_metal():
		RenderProfile.surface(get_viewport(),str(settings.quality),str(settings.get("forward_aa","auto")))
	world = GarageWorld.new()
	add_child(world)
	world.apply_quality(str(settings.quality),str(settings.get("forward_aa","auto")))
	layer = CanvasLayer.new()
	add_child(layer)
	_menu_audio = MenuAudio.new()
	add_child(_menu_audio)
	radio = Radio.new()
	add_child(radio)
	radio.tuned.connect(radio_notice)
	radio.preference_changed.connect(_save_settings)
	radio.preview_changed.connect(_menu_audio.set_audition)
	radio.enter(false,settings)
	canvas = Control.new()
	canvas.name = "NativeInterface"
	canvas.theme = UI.theme()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(canvas)
	preload("res://scripts/presentation/menu_motion.gd").new().attach(self)
	get_viewport().size_changed.connect(_layout)
	get_window().focus_exited.connect(func(): orbit_button = MOUSE_BUTTON_NONE)
	_layout()
	add_child(pilot_cloud)
	pilot_cloud.setup(self)
	traccia=preload("res://traccia/entitlement.gd").new()
	add_child(traccia)
	traccia.setup(self)
	traccia.changed.connect(_owner_changed)
	add_child(social)
	social.setup(self)
	add_child(updates)
	updates.changed.connect(_update_notice)
	if "--garage" in OS.get_cmdline_user_args():
		screen = "garage"
	elif "--menu" in OS.get_cmdline_user_args():
		screen = "start"
	# Normal launches open the driving hub. Esc still exposes the pilot and update menu.
	if screen in ["start","home"] and updates.state=="idle" and OS.has_feature("template"):
		updates.request()
	show_screen(screen)

	if OS.has_feature("moterrain_windows") and OS.has_feature("template") and not OS.has_feature("moterrain_local") and DisplayServer.get_name() != "headless":
		playtime = Playtime.new()
		get_window().focus_exited.connect(playtime.stop)
		playtime.poll(self, Time.get_ticks_msec())

	if account_error or not accounts.readable:
		notify("Не удалось открыть профиль. Загружена гостевая карьера.")

func _load_player() -> bool:
	var directory: String = accounts.directory_for(accounts.state.active)
	var profile_candidate = load("res://scripts/domain/native_profile.gd").new(catalog)
	profile_candidate.path = directory.path_join("profile.json")
	var loaded: bool = profile_candidate.load_from(profile_candidate.path)
	if not loaded and not accounts.state.active.is_empty(): return false
	save_readable = loaded or not (FileAccess.file_exists(profile_candidate.path) or FileAccess.file_exists(profile_candidate.path+".bak"))
	profile = profile_candidate
	valley_nav=null
	settings_path = directory.path_join("settings.json")
	practice_history_path = directory.path_join("practice-history.json")
	career = load("res://scripts/domain/native_career.gd").new(catalog,profile.data)
	settings = {"car":"aurora","quality":"high","fps":60,"camera":"chase","hud":"full","hud_scale":1.0,"camera_inertia":1.0,"camera_shake":1.0,"camera_fov":1.0,"camera_horizon":1.0,"master":0.75,"engine":0.8,"rivals":0.8,"gearbox":0.7,"tyres":0.6,"impact":0.8,"ambient":0.5,"music":MenuAudio.DEFAULT_MUSIC,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false,"touch_style":"buttons","adaptive":true,"map":true,"notices":true,"window_mode":"window","vsync":true,"audio_quality":"auto","audio_output":"speakers","audio_range":"full","audio_preset":"standard"}
	if OS.has_feature(RenderProfile.LOCAL):
		# Only the standalone entry point supplies this first-run preference.
		# Stored display choices below always win on the next launch.
		settings.window_mode=RenderProfile.option("initial","window")
		settings.adaptive=false
		settings.sync_mode="auto"
	# Pre-existing presets are a player choice. A new machine/profile starts
	# on auto, but subviewport fixtures must keep their explicit test preset.
	settings.quality_auto=get_viewport()==get_window() and DisplayServer.get_name()!="headless"
	if FileAccess.file_exists(settings_path):
		var stored = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
		if stored is Dictionary:
			if stored.has("quality") and not stored.has("quality_auto"):settings.quality_auto=false
			settings.merge(stored,true)
	if settings.get("map_corner") not in preload("res://scripts/presentation/minimap_camera.gd").CORNERS:
		settings.map_corner="auto"
	for key in ["map_zoom","map_rotate"]:
		if not settings.get(key) is bool:settings[key]=true
	Radio.normalize(settings)
	var luminance = settings.get("menu_brightness",.95)
	settings.menu_brightness=clampf(float(luminance),.6,1.) if (luminance is float or luminance is int) and is_finite(luminance) else .95
	if not settings.quality_auto is bool:settings.quality_auto=false
	if not settings.get("vsync",true): settings.sync_mode = "off"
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

func _update_notice() -> void:
	if screen == "home" and is_instance_valid(body):
		var link := body.get_node_or_null("HomeMenu") as Button
		if link: link.text = "Обновление готово" if updates.state == "ready" else "Меню    Esc"
	if screen in ["race","start"] or is_instance_valid(popup): return
	if updates.state == "ready": notify("Обновление готово. Откройте меню MOTERRAIN для перезапуска.")
	if updates.state in ["failed","blocked"]: notify(updates.description())

func _save_player() -> bool:
	if not save_readable or not accounts.readable:
		notify("Не удалось прочитать старое сохранение. Файлы оставлены без изменений.")
		return false
	var result := preload("res://scripts/presentation/save_transfer.gd").transact_files([
		{"path":profile.path,"payload":JSON.stringify(profile.data)},
		{"path":settings_path,"payload":JSON.stringify(settings)}])
	if not result.ok:
		notify("Не удалось сохранить профиль. Проверьте доступ и свободное место.")
		return false
	settings_save_timer.stop()
	return true

func _accounts() -> void:
	preload("res://scripts/presentation/accounts_screen.gd").build(self)

func _before_player_change() -> bool:
	# A damaged guest slot must not prevent switching to a healthy pilot.
	if not save_readable:
		settings_save_timer.stop()
		return true
	return _save_player()

func _owner_changed():
	if online_session and online_session.link and online_session.config.get("car_id")=="traccia" and not traccia.available():
		online_session.leave()
		if screen=="race" and is_instance_valid(race_view):race_view.queue_free()
		show_screen("home")
		notify("Доступ к Traccia не подтверждён. Проверь облачный профиль.")

func _after_player_change() -> void:
	if online_session: online_session.leave()
	social.switch_pilot()
	traccia.switch_pilot()
	online_session = null
	if weekend: weekend.cancel()
	funding_route = {}
	active_event = {}
	workshop = null
	settings_page = "controls"
	graphics_page = "display"
	calendar_available = false
	calendar_filter = 0
	career_tab = "season"
	career_calendar_league = ""
	career_detail_league = ""
	workshop_section = "overview"
	garage_angle = "body"
	garage_reference = -1
	garage_sort = 0
	style_original.clear()
	_apply_display_settings()
	world.apply_quality(str(settings.quality),str(settings.get("forward_aa","auto")))
	show_screen("start" if screen=="start" else "home")

func _layout() -> void:
	if not is_instance_valid(canvas):
		return
	if screen!="race" and get_viewport()==get_window() and is_instance_valid(world):
		_refresh_display_profile()
	var viewport_size := get_viewport().get_visible_rect().size
	var factor := minf(viewport_size.x/1920.0,viewport_size.y/1080.0)
	canvas.size = Vector2(1920,1080)
	canvas.scale = Vector2.ONE * factor
	canvas.position = (viewport_size-Vector2(1920,1080)*factor)*0.5
	if factor<=0.0:return
	var shade:=canvas.get_node_or_null("MenuBackdrop") as ColorRect
	var filter:=canvas.get_node_or_null("MenuBrightness") as ColorRect
	if filter:_cover_viewport(filter)
	if shade and (not shade.material or screen not in ["home","garage","workshop","start"]):
		_cover_viewport(shade)
	if is_instance_valid(popup):
		var dim:=popup.get_node_or_null("DialogShade") as ColorRect
		if dim:_cover_viewport(dim)
	# Only adjust the orbit used by the studio. The in-car and gameplay
	# cameras have their own lens settings.
	if screen in ["home","garage","workshop","start"] and is_instance_valid(world) and is_instance_valid(world.camera) and not world.glass_from_cabin:
		world._camera_pose()

func _cover_viewport(rect:Control) -> void:
	if canvas.scale.x<=0.0:return
	var bleed:Vector2=(canvas.position/canvas.scale.x).ceil()
	rect.position=-bleed
	rect.size=canvas.size+bleed*2.0

func _controller_changed(id:int,connected:bool) -> void:
	menu_pad.lost(id,connected)
	if not connected and is_instance_valid(race_view) and race_view.active_pad==id:
		race_view.active_pad=-1
		race_view._cancel_radio_input()
		race_view.reset_hold=-1.
		race_view.orbit.cancel()

func _process(delta: float) -> void:
	if is_instance_valid(_overlay_notice):
		var active:=driving_feed()
		var line:=_overlay_notice.info
		if active and line.visible and not active.info.visible:
			toast=active.post(line.text,line.life)
		if active or not line.visible:
			_overlay_notice.hide()
			_overlay_notice.queue_free()
			_overlay_notice=null
	if playtime: playtime.poll(self, Time.get_ticks_msec())
	if screen=="race" and settings.get("quality_auto",false) and is_instance_valid(race_view) and race_view.sim and race_view.sim.state=="racing" and not is_instance_valid(race_view.pause_panel) and get_window().has_focus():
		hardware.drive(get_viewport(),race_view.frame_budget.level>0)
	elif screen=="race":hardware.stop()
	menu_pad.tick(self,delta)
	if is_instance_valid(popup) and popup.has_meta("room_exit") and (not online_session or not online_session.last_participant()):
		_resolve_room_exit(false)
	if online_session and (screen!="race" or online_session.valley):
		online_session.step(delta,{})
		if online_session.valley and screen!="race" and online_session.net and online_session.net.launched:
			_enter_convoy()
			return
		if online_session.ready and online_session.race.state in ["countdown","racing"]:
			start_online_race(online_session)

func _enter_convoy():
	var id:String=online_session.config.car_id
	var allowed:bool=traccia.available() if id=="traccia" else id in profile.data.ownedCars
	if not save_readable or not accounts.readable or not allowed:
		online_session.leave()
		notify("Выбери машину из своего гаража.")
		return
	if is_instance_valid(popup):_close_dialog()
	if weekend:weekend.cancel()
	funding_route={}
	active_event={}
	if not valley_nav:valley_nav=preload("res://scripts/roam/navigator.gd").new()
	valley_nav.select(online_session.net.location)
	if id!="traccia":_select_owned_car(id)
	viewed_index=catalog.cars.find(car())
	valley_return="home"
	screen="valley"
	enter_valley()

func start_online_race(session) -> void:
	if screen=="race":
		return
	clear_controls()
	screen = "race"
	_set_stage(false, true, session)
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
	_overlay_notice = null
	dialog_opener = null
	orbit_button = MOUSE_BUTTON_NONE
	catalog_scroll = null
	catalog_rows = null

func _menu_sound(kind: String) -> void:
	if is_instance_valid(_menu_audio): _menu_audio.sound(kind)

# On Metal a hidden garage still leaves the full Retina MSAA viewport
# running. Only flat menu screens can skip the main 3D pass. A race needs
# it too, even though its garage is always hidden.
func _set_stage(showroom: bool, driving: bool, session=null) -> void:
	radio.enter(driving,settings,session.link if session else null)
	_menu_audio.enter("race" if driving else screen,settings)
	world.set_stage_active(showroom)
	if FrameBudget.uses_metal():
		get_viewport().disable_3d = not (showroom or driving)

func show_screen(next: String) -> void:
	if screen=="race" and next!="race":
		var last:String=settings.quality
		var generation:=RenderProfile.generation
		_calibrate_display()
		if hardware.settle(settings):hardware.apply_options(settings)
		if settings.quality!=last or generation!=RenderProfile.generation:
			# The departing race restores its viewport on tree exit. Apply the
			# newly learned preset after that restoration, before the next draw.
			get_tree().process_frame.connect(_apply_learned_profile,CONNECT_ONE_SHOT)
			_save_settings()
	if screen == "workshop" and is_instance_valid(workshop):
		workshop._flush_pending()
	var changed := not is_instance_valid(body) or screen != next
	# Only preserve a funding detour along its race setup, workshop and retry.
	if next=="settings" and next!=screen:
		settings_origin=screen if screen in ["start","home","races","career","garage","valley","briefing"] else "home"
		if screen=="workshop" and is_instance_valid(workshop) and workshop_return!="settings":
			settings_origin="workshop"
			settings_workshop_tab=workshop.tab
	var settings_detour:=next=="settings" or (screen=="settings" and next==settings_origin)
	var from_settings:=screen=="settings" and next=="workshop" and settings_origin=="workshop"
	if next != screen and not settings_detour and not (
		(garage_from_races and next in ["garage","workshop","races"]) or
		(screen == "career" and next == "briefing") or
		(screen in ["briefing","races","race"] and next in ["workshop","briefing","races"]) or
		(screen == "workshop" and next in ["briefing","races"])
	):
		funding_route = {}
	if next != "garage" and not (next=="settings" and settings_origin=="garage"):
		garage_design = false
		style_original.clear()
		garage_owned_only = false
		garage_entry_event = ""
		garage_entry_car = ""
	if next not in ["garage","workshop"] and not (next=="settings" and settings_origin in ["garage","workshop"]):
		garage_from_races = false
	if next not in ["valley","workshop"] and not (next=="settings" and settings_origin in ["valley","workshop"]):valley_nav=null
	screen = next
	clear_controls()
	var showroom_visible := screen in ["start","home","garage","workshop"]
	_set_stage(showroom_visible, false)
	world.orbit_offset = Vector2.ZERO
	if showroom_visible:
		var display_car := str(catalog.cars[viewed_index].id) if screen == "garage" else selected_car
		var model_changed: bool = world.current_id != display_car or not world.assembly_section.is_empty()
		world.show_car(display_car)
		_apply_paint(display_car)
		if screen == "start":
			preload("res://scripts/presentation/start_menu.gd").frame_car(world,display_car)
		elif screen == "home":
			_frame_home_camera(display_car)
		elif screen == "garage":
			_frame_garage_camera()
			if changed or model_changed:
				_set_garage_angle(garage_angle)
	if not world.camera.current:RenderProfile.cut(get_viewport())
	world.camera.current = true
	_build_background_shade()
	if screen != "start": _build_header()
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(body)
	if showroom_visible:
		_build_showroom_input()
	match screen:
		"start":
			var start := preload("res://scripts/presentation/start_menu.gd").new()
			body.add_child(start)
			start.build(self)
		"valley": _plan_valley()
		"garage": _garage()
		"races": _races()
		"career": _career()
		"briefing": _briefing()
		"settings": _settings()
		"workshop": _workshop()
		_: _home()
	_menu_exposure()
	if from_settings and settings_workshop_tab!="settings":
		workshop._select_tab(settings_workshop_tab)
	elif screen=="workshop":
		_focus_body_button("WorkshopBack")
	if changed:UI.reveal(body,settings.reduced_motion,Vector2(0,10))

func _menu_exposure() -> void:
	if screen=="race":return
	var veil:=canvas.get_node_or_null("MenuBrightness") as ColorRect
	if not veil:
		veil=ColorRect.new()
		veil.name="MenuBrightness"
		veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
		veil.z_index=4000
		canvas.add_child(veil)
		_cover_viewport(veil)
	var amount:=float(settings.get("menu_brightness",.95))
	veil.color=Color(.075,.054,.03,1.-amount)
	veil.visible=amount<1.

func _build_background_shade() -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/presentation/menu_backdrop.gdshader")
	var stages := ["home","garage","workshop"]
	shade.name = "MenuBackdrop"
	material.set_shader_parameter("stage",stages.find(screen))
	material.set_shader_parameter("paper",UI.CANVAS)
	shade.visible = not (screen == "garage" and garage_angle == "cockpit")
	shade.material = material
	UI.place(shade,canvas,Rect2(0,0,1920,1080))
	if screen not in stages:_cover_viewport(shade)

func _menu_button(caption: String, callback: Callable, primary: bool = false) -> Button:
	var item := UI.button(caption,callback)
	if primary: item.set_meta("menu_cue","accept")
	item.add_theme_font_size_override("font_size",20)
	item.add_theme_stylebox_override("normal",UI.raised(UI.PRIMARY if primary else UI.SHEET,UI.PRIMARY if primary else SEAM,10))
	item.add_theme_stylebox_override("hover",UI.box(UI.PRIMARY.lightened(0.12) if primary else RAISED,UI.PRIMARY,10))
	item.add_theme_stylebox_override("pressed",UI.box(UI.PRIMARY.darkened(0.12) if primary else RAISED,UI.PRIMARY,10,2))
	item.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,Color("9ab7ff") if primary else UI.PRIMARY,10,2))
	item.add_theme_stylebox_override("disabled",UI.box(UI.TILE,SEAM,10))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,INK if primary else PAPER)
	return item

func _active_button(item: Button) -> void:
	item.add_theme_stylebox_override("normal",UI.box(RAISED,UI.PRIMARY,10))
	item.add_theme_color_override("font_color",UI.PRIMARY)

func _menu_text(parent: Node, title: String, rect: Rect2, size: int, color: Color = PAPER, weight: int = 500) -> Label:
	var label := UI.label(title,size,color)
	label.add_theme_font_override("font",UI.display_font() if size>=48 else UI.font(weight))
	label.clip_text = true
	UI.place(label,parent,rect)
	return label

func _picture(parent: Control, path: String, rect: Rect2, cover: bool = false) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(path)
	if path == "res://assets/brand/logo.png": image.self_modulate = PAPER
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(image,parent,rect)
	return image

func _venue_picture(parent: Control, venue: String, rect: Rect2) -> void:
	var image := TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(image,self,venue)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(image,parent,rect)

func _menu_icon(parent: Control, kind: String, origin: Vector2, tint: Color = PAPER, factor: float = 1.0) -> void:
	var icon := MenuIcon.new()
	icon.kind = kind
	icon.tint = tint
	icon.position = origin
	icon.scale = Vector2.ONE*factor
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)

func _car_stripes(parent: Control, origin: Vector2, height: float, color: Color = UI.PRIMARY) -> void:
	var tones := [Color("b8c5ff"),Color("6985ff"),color]
	for index in tones.size():
		var stripe := Polygon2D.new()
		stripe.position = origin+Vector2(index*height*0.31,0)
		stripe.polygon = PackedVector2Array([Vector2(height*0.49,0),Vector2(height*0.67,0),Vector2(height*0.18,height),Vector2(0,height)])
		stripe.color = tones[index]
		stripe.antialiased = true
		parent.add_child(stripe)

func _build_header() -> void:
	top = Control.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(top)
	if screen != "home":
		UI.rule(top,Rect2(0,0,1920,84),SURFACE)
		UI.rule(top,Rect2(0,83,1920,1),SEAM)
	var menu := UI.button("",show_screen.bind("start"))
	menu.name = "Menu_start"
	menu.accessibility_name = "Общее меню"
	menu.tooltip_text = "Меню, профили, обновления и выход"
	menu.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	menu.add_theme_stylebox_override("hover",UI.box(RAISED,RAISED,8))
	menu.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,UI.PRIMARY,8,2))
	if screen=="home":
		UI.place(menu,top,Rect2(36,9,270,66))
		_picture(menu,"res://assets/brand/logo.png",Rect2(8,3,254,60))
		var prefs := _flat_link("",show_screen.bind("settings"))
		prefs.name = "Menu_settings"
		prefs.accessibility_name = "Настройки"
		prefs.tooltip_text = "Настройки"
		UI.glyph(prefs,"settings",Rect2(13,13,34,34),PAPER)
		UI.place(prefs,top,Rect2(1106,12,60,60))
	else:
		UI.place(menu,top,Rect2(22,12,215,60))
		UI.glyph(menu,"menu",Rect2(9,17,26,26),MIST)
		_picture(menu,"res://assets/brand/logo.png",Rect2(48,11,155,37))
		UI.rule(top,Rect2(253,27,1,30),SEAM)
	var sections: Array=[]
	if screen!="home":
		sections = [["home","Главная",132],["races","Гонки",110],["valley","Мир",94],["garage","Гараж",116],["workshop","Тюнинг",127],["career","Карьера",139],["settings","",53],["online","",53],["search","",53]]
	var x := 266
	for entry in sections:
		var id: String = entry[0]
		var current := screen == id or screen == "briefing" and id == "career"
		var button := _menu_button(entry[1],_open_menu_section.bind(id))
		button.name = "Menu_"+id
		var hints:={"valley":"Открытый мир","settings":"Настройки","online":"С друзьями","search":"Поиск по меню   Ctrl + K"}
		if id in hints:
			button.tooltip_text=hints[id]
			button.accessibility_name=hints[id]
		var text_color := UI.PRIMARY if current else PAPER
		for state in ["normal","hover","pressed","focus"]:
			var face := UI.box(Color("eceffd") if current else Color.TRANSPARENT if state == "normal" else RAISED,Color.TRANSPARENT,10,0)
			face.content_margin_left = 42 if entry[1] else 4
			face.content_margin_right = 6
			if state=="focus":
				face.draw_center=false
				face.set_border_width_all(2)
				face.border_color=UI.TEXT
			button.add_theme_stylebox_override(state,face)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_override("font",UI.font(680 if current else 530))
		button.add_theme_font_size_override("font_size",19)
		button.add_theme_color_override("font_color",text_color)
		UI.glyph(button,"friends" if id=="online" else id,Rect2(10 if entry[1] else 14,15,24,24),text_color)
		UI.place(button,top,Rect2(x,15,entry[2],54))
		if current:
			var next_mark:=Rect2(x+10,80,entry[2]-20,3)
			var mark:=ColorRect.new()
			mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
			mark.color=UI.PRIMARY
			UI.place(mark,top,next_mark)
			if _section_mark.has_area() and _section_mark!=next_mark and not settings.reduced_motion:
				var slide:=mark.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
				slide.tween_property(mark,"position",next_mark.position,.25).from(_section_mark.position)
				slide.tween_property(mark,"size",next_mark.size,.25).from(_section_mark.size)
			_section_mark=next_mark
		x += int(entry[2])+4
	if screen=="home":_section_mark=Rect2()
	UI.rule(top,Rect2(1199,23,1,38),SEAM)
	_build_pilot_level()
	var pilot := _menu_button("",_accounts)
	pilot.accessibility_name = "Профили пилотов"
	var champion_medal: Dictionary = career.champion_medal()
	pilot.tooltip_text = accounts.display_name() if champion_medal.is_empty() else str(champion_medal.tooltip)+" · "+accounts.display_name()
	pilot.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	UI.place(pilot,top,Rect2(1417,13,230,56))
	if champion_medal.is_empty():
		_menu_icon(pilot,"profile",Vector2(13,14))
	else:
		UI.glyph(pilot,"champion",Rect2(12,14,26,26),Color("e9c47d"))
	var pilot_name := _menu_text(pilot,accounts.display_name(),Rect2(58,0,134,56),20,PAPER,520)
	pilot_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pilot_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu_icon(pilot,"chevron",Vector2(192,13))
	UI.rule(top,Rect2(1660,23,1,36),Color("c8cdd8"))
	var balance := UI.money(profile.data.credits)
	_menu_icon(top,"coins",Vector2(1681,25),UI.PRIMARY,1.0)
	wallet = _menu_text(top,balance,Rect2(1714,12,156,57),22,PAPER,650)
	wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wallet.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _build_pilot_level() -> void:
	var xp := float(profile.data.xp)
	var progress := NativeCareer.xp_progress(xp)
	var title := _menu_text(top,"Уровень %d" % int(progress.level),Rect2(1220,12,182,27),22,PAPER,580)
	title.name = "HeaderPilotLevel"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var detail := _menu_text(top,UI.pilot_level_hint(progress,xp),Rect2(1220,47,182,22),17,MIST)
	detail.name = "HeaderPilotNextLevel"
	var bar := ProgressBar.new()
	bar.name = "HeaderPilotXP"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background",UI.rail(Color("dce1ea")))
	bar.add_theme_stylebox_override("fill",UI.rail(UI.PRIMARY))
	bar.value = UI.pilot_level_fraction(progress)
	UI.place(bar,top,Rect2(1220,40,180,4))

func open_valley() -> void:
	if not save_readable or not accounts.readable:
		notify("Проверь сохранение профиля перед выездом.")
		return
	if selected_car not in profile.data.ownedCars:return
	valley_return="start" if screen=="start" else "home"
	active_event={}
	funding_route={}
	show_screen("valley")

func _plan_valley() -> void:
	if not valley_nav:valley_nav=preload("res://scripts/roam/navigator.gd").new()
	var menu:=preload("res://scripts/roam/planner.gd").new()
	body.add_child(menu)
	menu.build(self,valley_nav)

func enter_valley() -> void:
	if screen!="valley" or not valley_nav or not save_readable or not accounts.readable:return
	if selected_car not in profile.data.ownedCars or is_instance_valid(popup):return
	var session=load("res://scripts/roam/free_drive_view.gd")
	if not session or not session.can_instantiate():
		notify("Не удалось открыть долину")
		return
	clear_controls()
	screen="race"
	_set_stage(false, true, online_session if online_session and online_session.valley else null)
	race_view=session.new()
	add_child(race_view)
	var trip_car=car()
	if online_session and online_session.valley and online_session.net and online_session.config.get("car_id")=="traccia" and traccia.available():
		trip_car=preload("res://traccia/spec.gd").build()
	race_view.start(self,trip_car,{"id":"blackstone-valley","name":"Blackstone Valley","mode":"roam"},
		{"transmission":settings.transmission,"camera":settings.camera,"adaptive":settings.adaptive,"difficulty":settings.get("difficulty","normal"),"mode":"roam"})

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

func _current_forecast(spec: Dictionary) -> Dictionary:
	if spec.id not in profile.data.ownedCars:
		return spec.forecast
	var setup: Dictionary = career.active_setup(spec.id)
	return tuning.forecast(tuning.tuned_car(spec,setup.installed),setup)

func _flat_link(label_text: String, action: Callable, symbol: String = "") -> Button:
	var button := _menu_button(label_text,action)
	for key in ["normal","hover","pressed","focus"]:
		var face := UI.box(Color.TRANSPARENT if key in ["normal","focus"] else RAISED,UI.PRIMARY if key=="focus" else Color.TRANSPARENT,8,2)
		face.content_margin_left = 53 if symbol else 12
		face.content_margin_right = 12
		button.add_theme_stylebox_override(key,face)
	if symbol:
		UI.glyph(button,symbol,Rect2(14,15,28,28),PAPER)
	button.add_theme_font_override("font",UI.font(625))
	return button

func _home() -> void:
	var menu := _flat_link("Обновление" if updates.state=="ready" else "Все разделы",show_screen.bind("start"),"menu")
	menu.name = "HomeMenu"
	menu.tooltip_text="Все разделы, сохранение и выход   Esc"
	var look := _flat_link("",Routes.search.bind(self))
	look.name="HomeFind"
	look.accessibility_name="Поиск по меню"
	look.tooltip_text="Поиск по меню   Ctrl + K"
	UI.glyph(look,"search",Rect2(12,13,31,31),PAPER)
	UI.place(look,body,Rect2(1027,13,56,58))
	UI.place(menu,body,Rect2(775,13,245,58))
	menu.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var controls := _flat_link("Управление",_controls,"controls")
	controls.name = "HomeControls"
	UI.place(controls,body,Rect2(539,13,207,58))
	var friends := _flat_link("Друзья",_friends,"friends")
	friends.name = "HomeFriends"
	UI.place(friends,body,Rect2(337,13,187,58))
	var refresh_friends := func():
		friends.text = "Друзья" if social.count()==0 else "Друзья  +%d"%social.count()
	refresh_friends.call()
	social.changed.connect(refresh_friends)
	friends.tree_exiting.connect(func():
		if is_instance_valid(social) and social.changed.is_connected(refresh_friends):
			social.changed.disconnect(refresh_friends),CONNECT_ONE_SHOT)

	var selected := car()
	var estimate := _current_forecast(selected)
	var first_trip:=int(profile.data.races)==0
	var home := _menu_text(body,"ТВОЯ МАШИНА" if first_trip else "В ГАРАЖЕ    %02d / %02d"%[profile.data.ownedCars.size(),catalog.cars.size()],Rect2(55,112,360,40),17,UI.PRIMARY,660)
	home.name = "HomeTitle"
	var title := _menu_text(body,selected.name,Rect2(238,108,1444,151),116,PAPER,860)
	title.name = "StudioCarName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var owned := _studio_cars()
	if owned.size()>1:
		for side in [-1,1]:
			var index := posmod(owned.find(selected_car)+side,owned.size())
			var id := str(owned[index])
			var arrow := _flat_link("",_studio_select.bind(id,side))
			arrow.name = "PreviousCar" if side<0 else "NextCar"
			arrow.accessibility_name = ("Предыдущая машина  " if side<0 else "Следующая машина  ")+str(car(id).name)
			arrow.tooltip_text = str(car(id).name)
			UI.place(arrow,body,Rect2(170 if side<0 else 1630,375,120,128))
			UI.glyph(arrow,"chevron_left" if side<0 else "chevron_right",Rect2(17,21,86,86),PAPER)
	var stats := "%d л.с.     /     %s     /     %d кг     /     %d км/ч" % [
		roundi(estimate.powerKw/tuning.KW_PER_METRIC_HP),selected.powertrain.drive,roundi(estimate.mass),roundi(estimate.topKmh)]
	var specs := _menu_text(body,stats,Rect2(284,689,1352,57),27,PAPER,560)
	specs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	specs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var count := 0
	if profile.data.get("service",{}).has(selected_car):
		var state := preload("res://scripts/engineering/part_wear.gd").new(selected_car,career.active_setup(selected_car),profile.data.service)
		count = state.due().size()
	var tools := [
		["HomeGarage","Все машины","vehicle",_open_current_garage,274],
		["HomeWorkshop","Тюнинг","workshop",_quick_workshop,223],
		["DueService" if count else "HomeService","Сервис  ·  %d"%count if count else "Сервис","service",_open_service,237]]
	var x := 349
	for entry in tools:
		var action := _flat_link(entry[1],entry[3],entry[2])
		action.name = entry[0]
		action.add_theme_font_size_override("font_size",25)
		if action.name=="DueService":
			action.add_theme_color_override("font_color",Color("a14b04"))
			action.tooltip_text = "Деталей к замене  ·  %d"%count
		UI.place(action,body,Rect2(x,758,entry[4],58))
		x += int(entry[4])+24
		UI.rule(body,Rect2(x,769,1,36),SEAM)
		x += 24
	var fuel := FuelStation.shortcut(self,body,Rect2(x,758,344,58))
	fuel.add_theme_font_size_override("font_size",23)
	for key in ["normal","hover","pressed","focus"]:
		fuel.add_theme_stylebox_override(key,body.get_node("HomeGarage").get_theme_stylebox(key))
	UI.glyph(fuel,"power" if selected.powertrain.get("electric",false) else "tank",Rect2(14,15,28,28),PAPER)
	_drive_row(body)
	if first_trip and body.has_node("HomeFirstRace"):
		var intro:=_flat_link("С чего начать?",_getting_started,"races")
		intro.name="FirstDrive"
		intro.tooltip_text="Выбрать первую поездку и узнать управление"
		UI.place(intro,body,Rect2(1586,101,279,58))

# This is an optional shortcut, never a gate. Starting an event still goes
# through the usual briefing and eligibility checks.
func _getting_started() -> void:
	var choices:=VBoxContainer.new()
	choices.custom_minimum_size.x=1012
	choices.add_theme_constant_override("separation",6)
	var event:Dictionary=career.event("club-sprint")
	var entry:String=career.entry_car_for(event,selected_car) if not event.is_empty() else ""
	var first:=not entry.is_empty() and int(profile.data.races)==0 and bool(career.event_status(event.id,entry).canEnter)
	var options:=[
		["Career","career","Первый заезд" if first else "Продолжить карьеру","Клубный спринт на "+str(car(entry).name)+". Перед стартом увидишь трассу и награду." if first else "Выбери этап, заработай кредиты и открой следующую лигу.",_start_first_race.bind(event,entry) if first else _open_career_next],
		["Practice","races","Потренироваться","Выбери трассу и нажми «Практика без наград». Время круга можно улучшать без соперников.",_open_free_race],
		["Valley","valley","Исследовать долину","Выбери место старта. На карте можно найти задания и проложить маршрут.",open_valley],
		["Online","friends","Поехать с друзьями","Создай комнату на трассе или в долине. В чужую комнату можно войти по коду.",_online],
		["Guide","controls","Разобраться с управлением","Клавиатура, мышь, геймпад и кнопки в салоне.",_controls]]
	for option in options:
		var action:=UI.button("",_intro_choice.bind(option[4]))
		action.name="Intro"+option[0]
		action.accessibility_name=option[2]
		UI.row_action(action,option[1],false,102)
		choices.add_child(action)
		_menu_text(action,option[2],Rect2(70,13,878,36),24,PAPER,655)
		_menu_text(action,option[3],Rect2(71,53,891,41),18,MIST)
		UI.glyph(action,"chevron_right",Rect2(971,38,26,26),UI.PRIMARY)
	dialog("С чего начать",choices,Vector2(1122,735))
	choices.get_child(0).grab_focus()

func _intro_choice(action:Callable) -> void:
	_dismiss_dialog()
	action.call()

func _studio_cars() -> Array[String]:
	var ids: Array[String] = []
	for model in catalog.cars:
		if model.id in profile.data.ownedCars:
			ids.append(model.id)
	return ids

func _studio_select(id: String, side: int) -> void:
	if screen!="home" or id not in _studio_cars(): return
	var target := "PreviousCar" if side<0 else "NextCar"
	var follow: bool = body.get_node(NodePath(target)).has_focus()
	_select_owned_car(id)
	show_screen("home")
	UI.reveal(body.get_node("StudioCarName"),settings.reduced_motion,Vector2(26*side,0))
	if follow: _focus_body_button(target)

# Shared by the pilot menu and the garage landing page. Only the career
# shortcut changes for a new driver who can enter the introductory race.
func _drive_row(parent: Control) -> void:
	UI.rule(parent,Rect2(56,868,1808,1),SEAM)
	_mode_link(parent,0,"HomePrepareRace","races","Гонка на трассе","Круги, драг и практика",_open_free_race)
	if parent==body:
		if int(profile.data.races)!=0 or not _first_race_shortcut():
			var next := career.next_season_event(selected_car) as Dictionary
			_career_ticket(next.get("event",{}),selected_car,false)
	else:
		_mode_link(parent,1,"Career","career","Карьера","Лиги, этапы и награды",_open_career_next)
	_mode_link(parent,2,"HomeValley" if parent==body else "FreeDrive","valley","Открытый мир","Blackstone Valley",open_valley)
	_mode_link(parent,3,"HomeOnline","friends","С друзьями","Создать комнату или войти",_online)

func _mode_link(parent: Control,index: int,id: String,icon: String,caption: String,detail: String,method: Callable) -> Button:
	var action := _flat_link("",method)
	action.name = id
	action.accessibility_name = caption
	var primary := index==0 and parent==body
	var tint := UI.ON_PRIMARY if primary else PAPER
	if primary: UI.slanted(action,true)
	UI.place(action,parent,Rect2(47+index*462,913,444,117))
	UI.glyph(action,icon,Rect2(36,30,57,57),tint)
	_menu_text(action,caption,Rect2(116,17,316,49),32,tint,735).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sub := _menu_text(action,detail,Rect2(117,67,305,34),19,UI.ON_PRIMARY if primary else MIST,490)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return action

func _career_ticket(event: Dictionary, entry_car: String, first: bool) -> void:
	var detail := "Первый заезд  ·  "+str(car(entry_car).name) if first else str(event.get("title","Лиги и события"))
	var action := _mode_link(body,1,"HomeFirstRace" if first else "HomeResumeCareer","career","Карьера",detail,
		_start_first_race.bind(event,entry_car) if first else _open_career_next)
	action.accessibility_name = "Первый заезд: "+str(event.get("title","")) if first else "Продолжить карьеру"
	action.tooltip_text = str(event.get("title","Лиги и события")) if first else "Продолжить карьеру"

func _open_service() -> void:
	workshop_section="vehicle"
	_quick_workshop()
	workshop._select_tab("service")

func _quick_workshop() -> void:
	if screen == "workshop": return
	if screen in ["races","briefing"]:
		_open_workshop(screen)
		return
	if screen == "garage" and catalog.cars[viewed_index].id in profile.data.ownedCars:
		_open_viewed_workshop()
		return
	active_event = {}
	garage_angle = "body"
	viewed_index = catalog.cars.find(car())
	_open_workshop(screen)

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
	_career_ticket(event,entry_car,true)
	return true

func _start_first_race(event: Dictionary,entry_car: String) -> void:
	var flow = load("res://scripts/presentation/career_screen.gd")
	if flow:
		flow._event(self,event,entry_car)



func _open_menu_section(id: String) -> void:
	if id==screen:return
	if id=="search":
		Routes.search(self)
		return
	if id=="online":
		_online()
		return
	if id=="valley":
		open_valley()
		return
	if id == "workshop":
		_quick_workshop()
		return
	if id=="settings":
		if screen=="workshop" and is_instance_valid(workshop) and workshop.running:
			notify("Заверши тест на стенде перед переходом в настройки.")
			return
		show_screen(id)
		return
	if garage_from_races:
		funding_route = {}
	garage_from_races = false
	if id == "garage":
		garage_entry_event = ""
		garage_entry_car = ""
		_open_current_garage()
	elif id == "races":
		_open_free_race()
	else:
		show_screen(id)

func _return_to_race_setup() -> void:
	show_screen("races")
	_focus_body_button("FreeRaceVehicle")

func _open_current_garage(from_races: bool = false) -> void:
	garage_from_races = from_races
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
	world.distance = clampf(length*1.56,6.20,8.85)
	world.height = 1.54
	world.orbit = -.59
	world.camera_target = Vector3(0,roof*.49,0)
	world.orbit_offset = Vector2(0,-world.distance*.047)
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
	var back:=_menu_button(hint,_back_from_menu)
	back.name="MenuBack"
	UI.row_action(back,"chevron_left",false,43)
	back.add_theme_font_size_override("font_size",17)
	UI.place(back,body,Rect2(40,1023,354,43))

func _toggle_design() -> void:
	garage_design = not garage_design
	style_original.clear()
	show_screen("garage")
	if garage_design:_set_garage_angle("side")

func _garage() -> void:
	var spec: Dictionary = catalog.cars[viewed_index]
	var owned: bool = spec.id in profile.data.ownedCars
	var chosen: bool = spec.id == selected_car
	var gate_event: Dictionary = career.event(garage_entry_event) if garage_entry_car == spec.id else {}
	if garage_angle == "cockpit":
		body.get_node("ShowroomInput").hide()
		var back := _menu_button("‹   К коллекции",_set_garage_angle.bind("body"))
		back.name = "CockpitReturn"
		UI.place(back,body,Rect2(55,110,220,53))
		_menu_text(body,spec.name+"   /   Салон",Rect2(298,114,530,48),23,UI.WHITE,650).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		garage_cabin = preload("res://scripts/presentation/garage_cabin.gd").new()
		body.add_child(garage_cabin)
		garage_cabin.setup(self,spec)
		back.grab_focus()
		return
	_menu_text(body,"ТВОЯ МАШИНА" if chosen else "ОСМОТР",Rect2(56,112,290,32),18,UI.PRIMARY,620)
	_menu_text(body,spec.name,Rect2(52,142,790,92),66,PAPER,730)
	var class_name_ru:=str({"Supercar":"Суперкар","Hypercar":"Гиперкар","Rally":"Ралли","Electric":"Электромобиль","Touring":"Туринг","Muscle":"Маслкар","Sport":"Спорткар"}.get(spec.klass,spec.klass))
	_menu_text(body,class_name_ru+"     /     "+str(spec.powertrain.drive),Rect2(57,233,657,38),23,MIST)
	for index in 3:
		var id: String = ["body","side","cockpit"][index]
		var angle := _menu_button(["Кузов","Вид сбоку","Салон"][index],_set_garage_angle.bind(id))
		angle.name="Angle_"+id
		angle.add_theme_font_size_override("font_size",18)
		garage_angles[id] = angle
		UI.tab(angle,id==garage_angle,19)
		UI.place(angle,body,Rect2(835+index*151,143,140,51))
	var inspect := _flat_link("Сравнить",_compare_garage,"vehicle")
	inspect.name="GarageCompare"
	UI.place(inspect,body,Rect2(49,686,202,58))
	if chosen and owned and not garage_design:
		var repair:=_flat_link("Сервис",_open_service,"service")
		repair.name="GarageService"
		var count:=0
		if profile.data.get("service",{}).has(selected_car):
			var wear:=preload("res://scripts/engineering/part_wear.gd").new(selected_car,career.active_setup(selected_car),profile.data.service)
			count=wear.due().size()
		if count:repair.text+="  ·  %d"%count
		UI.place(repair,body,Rect2(615,686,218,58))
		var tank:=FuelStation.shortcut(self,body,Rect2(835,686,228,58))
		tank.add_theme_font_size_override("font_size",18)
		tank.add_theme_stylebox_override("normal",UI.box(Color.TRANSPARENT))
		UI.rule(body,Rect2(827,702,1,29))
		_menu_text(body,"Поворот мышью    /    Зум колёсиком",Rect2(279,702,334,30),16,MIST)
	else:
		_menu_text(body,"Поворот мышью    /    Зум колёсиком",Rect2(285,700,479,30),18,MIST)

	if not owned: garage_design = false
	if garage_design:
		preload("res://scripts/presentation/livery_panel.gd").new().build(self,spec)
		_garage_filmstrip()
		_menu_footer("Esc  ·  К характеристикам")
		return
	if owned:
		var design := _flat_link("Внешний вид   →",_toggle_design)
		design.name = "GarageDesign"
		UI.place(design,body,Rect2(1082,686,258,58))
	UI.plate(body,Rect2(1377,114,485,632),UI.SHEET,Color.TRANSPARENT,18)
	var projected := _current_forecast(spec)
	var primary_label:="ВЫБРАНА ДЛЯ ЗАЕЗДА" if chosen else "В КОЛЛЕКЦИИ" if owned else "ПОКУПКА МАШИНЫ"
	_menu_text(body,primary_label,Rect2(1406,141,429,30),16,UI.PRIMARY,680)
	var headline:=str("Твоя настройка" if chosen else "Характеристики") if owned else UI.money(_catalog_car_price(spec.id))
	_menu_text(body,headline,Rect2(1404,174,427,55),35,PAPER,720)
	if gate_event.is_empty():
		var power_mass:=roundi(projected.powerKw/tuning.KW_PER_METRIC_HP*1000./projected.mass)
		var relation:="%d л.с. на тонну   ·   %s"%[power_mass,spec.powertrain.drive] if chosen else "В сравнении с "+str(car().name)
		_menu_text(body,relation,Rect2(1406,229,430,33),18,MIST)
	if not gate_event.is_empty():
		var context := _menu_text(body,"Для этапа: "+str(gate_event.title),Rect2(1406,239,430,31),17,UI.PRIMARY)
		context.name = "GarageCareerStage"
		context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		context.tooltip_text = str(gate_event.title)
	var baseline:=_current_forecast(car()) if not chosen else projected
	var entries:=[
		["Мощность",projected.powerKw/tuning.KW_PER_METRIC_HP,baseline.powerKw/tuning.KW_PER_METRIC_HP,"л.с.",1000.],
		["Масса",projected.mass,baseline.mass,"кг",2000.],
		["Макс. скорость",projected.topKmh,baseline.topKmh,"км/ч",350.]]
	for i in entries.size():
		var line: Array=entries[i]
		var y:=272+i*67
		_menu_text(body,line[0],Rect2(1406,y+7,168,34),18,MIST,520)
		var diff:=roundi(line[1])-roundi(line[2])
		if diff!=0:
			var change:=_menu_text(body,"%+d"%diff,Rect2(1570,y+7,85,32),18,Color("006345") if (diff<0)==(i==1) else Color("8d4917"),670)
			change.name="CarDelta%d"%[0,1,3][i]
			change.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var reading:=_menu_text(body,"%d %s"%[roundi(line[1]),line[3]],Rect2(1664,y,171,39),25,PAPER,690)
		reading.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		UI.rule(body,Rect2(1406,y+44,428,4),UI.TILE)
		var limit:=maxf(line[4],maxf(line[1],line[2]))
		UI.rule(body,Rect2(1406,y+44,428.*line[1]/limit,4),UI.PRIMARY)
		if diff!=0:UI.rule(body,Rect2(1406+428.*line[2]/limit,y+40,3,12),UI.TEXT)
	if owned:
		if chosen:
			_garage_paints(spec)
			var tune_info:=str(career.saved_setups(spec.id).size())
			_menu_text(body,"Сохранённые наборы    ·    "+tune_info,Rect2(1406,566,427,29),17,MIST)
		if not chosen and gate_event.is_empty():
			var pick:=_menu_button("Выбрать машину",_choose_viewed,true)
			pick.name="GaragePick"
			UI.place(pick,body,Rect2(1406,504,428,60))
		if gate_event.is_empty():
			var tune := _menu_button("Перейти к тюнингу   →",_open_viewed_workshop,chosen and not garage_from_races)
			tune.name = "GarageWorkshop"
			UI.slanted(tune,chosen and not garage_from_races)
			UI.place(tune,body,Rect2(1406,603,428,55) if garage_from_races else Rect2(1406,644,428,67))
		else:
			_garage_stage_return(gate_event,Rect2(1406,644,428,67),true)
	else:
		var status: Dictionary = career.car_status(spec.id)
		var price: float = float(status.get("price",_catalog_car_price(spec.id)))
		var level_met := int(status.playerLevel) >= int(status.level)
		var licence := "Уровень %d · допуск получен" % int(status.level) if level_met else "Уровень %d · ещё %d XP" % [int(status.level),int(status.missingXp)]
		var gate := _menu_text(body,licence,Rect2(1406,482,428,36),20,PAPER if level_met else UI.PRIMARY,580)
		gate.name = "GaragePilotRequirement"
		var funds := "Цена "+UI.money(price) if status.missingCredits == 0 else "Не хватает "+UI.money(status.missingCredits)
		if status.missingCredits > 0 and not gate_event.is_empty():
			funds += "  ·  Цена "+UI.money(price)
		var funds_label := _menu_text(body,funds,Rect2(1406,522,428,39),18,MIST)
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
			var hint := _menu_text(body,recommendation,Rect2(1406,568,428,30),17,MIST)
			hint.name = "GarageFundingHint"
			hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			action.tooltip_text = recommendation
			UI.place(action,body,Rect2(1406,607,428,58))
			if funding.is_empty():
				_garage_stage_return(gate_event,Rect2(1406,679,428,45))
			else:
				var custom := _menu_button("Свободный заезд",_begin_funding.bind(gate_event.id,spec.id,""))
				custom.name = "GarageCustomFunding"
				custom.tooltip_text = "Свой заезд: выбери трассу, круги и соперников"
				UI.place(custom,body,Rect2(1406,679,207,45))
				_garage_stage_return(gate_event,Rect2(1617,679,217,45))
			action.grab_focus()
		else:
			var buy := _menu_button("Купить за "+UI.money(price),_choose_viewed,true)
			buy.name = "GarageBuyCar"
			UI.slanted(buy,true)
			buy.disabled = not status.canBuy
			if not status.canBuy and gate_event.is_empty() and not garage_from_races:
				var earn:=_menu_button("Сделать целью в карьере   →" if profile.data.programs.targetCarId!=spec.id else "К заездам карьеры   →",_earn_for_car.bind(spec.id),true)
				earn.name="GarageEarn"
				UI.place(earn,body,Rect2(1406,568,428,55))
			if gate_event.is_empty():
				UI.place(buy,body,Rect2(1406,603,428,55) if garage_from_races else Rect2(1406,644,428,67))
			else:
				UI.place(buy,body,Rect2(1406,607,428,58))
				_garage_stage_return(gate_event,Rect2(1406,679,428,45))
				buy.grab_focus()
	if garage_from_races:
		var resume := _menu_button("Вернуться к заезду",_return_to_race_setup,true)
		resume.name = "GarageReturnToRace"
		UI.slanted(resume,true)
		UI.place(resume,body,Rect2(1406,675,428,53))
	_garage_filmstrip()
	_menu_footer("Esc  ·  Вернуться к заезду" if garage_from_races else "Esc  ·  Главная")

func _garage_paints(spec: Dictionary, parent: Control = body, x: int = 1406, y: int = 480) -> void:
	var names := ["Заводской","Кармин","Янтарь","Бирюзовый","Синий","Фиолетовый","Жемчуг","Графит","Зелёный","Оранжевый"]
	var selected := clampi(int(settings.get("paints",{}).get(spec.id,0)),0,PAINTS.size()-1)
	_menu_text(parent,"Цвет кузова",Rect2(x,y,250,32),20,PAPER,620)
	var label := _menu_text(parent,names[selected],Rect2(x+208,y+1,216,30),18,MIST)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var row := ButtonGroup.new()
	for i in PAINTS.size():
		var swatch := Button.new()
		swatch.name="Paint%d"%i
		swatch.tooltip_text=names[i]
		swatch.accessibility_name="Цвет кузова · "+str(names[i])
		swatch.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		swatch.toggle_mode=true
		swatch.button_group=row
		swatch.button_pressed=i==selected
		var color := Color.hex(int(spec.color if i==0 else PAINTS[i])*256+255)
		for state in ["normal","hover","pressed","hover_pressed","focus"]:
			var selected_state: bool = state in ["pressed","hover_pressed"]
			var face := UI.box(color,UI.SHEET if selected_state else SEAM if state=="normal" else UI.TEXT,18,3 if selected_state else 1)
			if selected_state or state=="focus":
				face.shadow_color=UI.PRIMARY
				face.shadow_size=3
				face.shadow_offset=Vector2.ZERO
			if state=="focus": face.draw_center=false
			face.set_content_margin_all(0)
			swatch.add_theme_stylebox_override(state,face)
		swatch.pressed.connect(func():
			set_paint(i,spec.id)
			label.text=names[i]
		)
		UI.place(swatch,parent,Rect2(x+43*i,y+39,36,36))

func _filter_garage(owned: bool) -> void:
	garage_owned_only=owned
	if owned and catalog.cars[viewed_index].id not in profile.data.ownedCars:
		viewed_index=catalog.cars.find(car())
	show_screen("garage")
	_focus_body_button("GarageOwned" if owned else "GarageAll")

func _earn_for_car(id:String) -> void:
	if not profile.transact(func():return career.set_target_car(id)):
		notify("Не удалось сохранить цель")
		return
	career_tab="season"
	show_screen("career")

func _compare_garage() -> void:
	if garage_reference<0 or garage_reference==viewed_index:
		garage_reference=catalog.cars.find(car())
		if garage_reference==viewed_index:garage_reference=(viewed_index+1)%catalog.cars.size()
	preload("res://scripts/presentation/garage_compare.gd").open(self)

func _garage_filmstrip() -> void:
	UI.rule(body,Rect2(0,766,1920,314),UI.PANEL)
	UI.rule(body,Rect2(55,766,1808,1),SEAM)
	_menu_text(body,"Коллекция",Rect2(56,777,220,47),31,PAPER,650)
	var count := _menu_text(body,"%d из %d в гараже" % [profile.data.ownedCars.size(),catalog.cars.size()],Rect2(280,786,395,36),19,MIST)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sorter:=OptionButton.new()
	sorter.name="GarageSort"
	sorter.accessibility_name="Порядок машин"
	for order in ["По умолчанию","Сначала доступные","По цене","По мощности","По скорости"]:
		sorter.add_item(order)
	sorter.select(garage_sort)
	sorter.item_selected.connect(func(i):
		garage_sort=i
		show_screen("garage")
		_focus_body_button("GarageSort"))
	UI.place(sorter,body,Rect2(1072,777,277,46))
	for i in 2:
		var filter := _menu_button("Все машины" if i==0 else "В гараже",_filter_garage.bind(i==1))
		filter.name = "GarageOwned" if i else "GarageAll"
		filter.add_theme_font_size_override("font_size",18)
		UI.tab(filter,garage_owned_only==(i==1),18)
		UI.place(filter,body,Rect2(1382+i*166,777,157,46))
	for direction: int in [-1,1]:
		var step := _menu_button("‹" if direction < 0 else "›",_scroll_garage.bind(direction))
		step.name = "PreviousCars" if direction < 0 else "NextCars"
		step.accessibility_name = "Предыдущие машины" if direction < 0 else "Следующие машины"
		step.tooltip_text = step.accessibility_name
		UI.place(step,body,Rect2(1740 if direction < 0 else 1806,777,56,46))
	catalog_scroll = ScrollContainer.new()
	catalog_scroll.name = "GarageCatalog"
	catalog_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	catalog_scroll.follow_focus = true
	UI.place(catalog_scroll,body,Rect2(56,836,1806,165))
	catalog_rows = UI.row(catalog_scroll,12)
	var indices:=range(catalog.cars.size())
	if garage_sort!=0:
		var scores:=[]
		for spec in catalog.cars:
			var owned:bool=spec.id in profile.data.ownedCars
			match garage_sort:
				1:scores.append(0 if owned else 1 if career.car_status(spec.id).get("canBuy",false) else 2)
				2:scores.append(_catalog_car_price(spec.id))
				3:scores.append(-_current_forecast(spec).powerKw)
				4:scores.append(-_current_forecast(spec).topKmh)
		indices.sort_custom(func(i,j):return i<j if scores[i]==scores[j] else scores[i]<scores[j])
	for index in indices:
		var entry: Dictionary = catalog.cars[index]
		if garage_owned_only and entry.id not in profile.data.ownedCars: continue
		var focused: bool = index == viewed_index
		var tile := _menu_button("",_view_car.bind(index))
		tile.name = "Car%d" % index
		tile.tooltip_text = entry.name
		tile.set_meta("car_thumbnail",true)
		tile.accessibility_name = entry.name
		tile.custom_minimum_size = Vector2(169,157)
		tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tile.add_theme_stylebox_override("normal",UI.box(Color("eceffd") if focused else SURFACE,UI.PRIMARY if focused else SEAM,10,2 if focused else 1))
		catalog_rows.add_child(tile)
		_picture(tile,"res://assets/thumbnails/%s.png" % entry.id,Rect2(3,3,163,90),false)
		_menu_text(tile,entry.name,Rect2(10,94,134,30),14 if str(entry.name).length()>13 else 16,PAPER,630).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if entry.id not in profile.data.ownedCars:
			var lock := UI.LockIcon.new()
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.place(lock,tile,Rect2(143,99,17,21))
		elif entry.id == selected_car:
			UI.glyph(tile,"check",Rect2(140,99,22,22),UI.PRIMARY)
		var sub:="Выбрана" if entry.id==selected_car else "В гараже"
		var tone:=UI.PRIMARY if entry.id==selected_car else MIST
		if entry.id not in profile.data.ownedCars:
			var status:Dictionary=career.car_status(entry.id)
			sub=UI.money(status.price)
			if status.missingXp>0:sub+="  ·  Ур. %d"%status.level
			elif status.canBuy:tone=Color("046347")
		_menu_text(tile,sub,Rect2(10,124,152,27),15,tone,540)
		tile.accessibility_name+=" · "+sub
		if focused:
			catalog_scroll.ensure_control_visible.call_deferred(tile)

	var bar := catalog_scroll.get_h_scroll_bar()
	bar.value_changed.connect(func(_value: float): _sync_garage_arrows())
	bar.changed.connect(_sync_garage_arrows)
	_sync_garage_arrows.call_deferred()

func _sync_garage_arrows() -> void:
	if screen != "garage" or not is_instance_valid(catalog_scroll):
		return
	var bar := catalog_scroll.get_h_scroll_bar()
	var previous := body.get_node_or_null("PreviousCars") as Button
	var following := body.get_node_or_null("NextCars") as Button
	if previous and following:
		previous.visible = bar.max_value > bar.page+1
		following.visible = previous.visible
		previous.disabled = bar.value <= bar.min_value
		following.disabled = bar.value+bar.page >= bar.max_value-1

func _scroll_garage(direction: int) -> void:
	if is_instance_valid(catalog_scroll):
		var tile := catalog_rows.get_child(0) as Button
		var stride := tile.size.x+catalog_rows.get_theme_constant("separation")
		var visible_cards := maxi(1,floori(catalog_scroll.size.x/stride)-1)
		catalog_scroll.scroll_horizontal += roundi(direction*stride*visible_cards)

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
	calendar_available=false
	calendar_filter=0
	career_tab = "events"
	career_calendar_league = stage.leagueId
	show_screen("career")
	var button := body.find_child("LeagueStage_"+id,true,false) as Button
	if button and not button.disabled:
		button.grab_focus()

func _set_garage_angle(angle: String) -> void:
	if angle!=garage_angle:RenderProfile.cut(get_viewport())
	var switch_layout := angle != garage_angle and (angle == "cockpit" or garage_angle == "cockpit")
	garage_angle = angle
	world.distance = 8.15
	world.height = 2.2
	world.orbit = 0.0
	_frame_garage_camera()
	match angle:
		"side":
			world.orbit = -0.535
			world._camera_pose()
		"cockpit":
			world.view("cockpit")
			world.camera.fov = 70.0
			world.camera.look_at(world.camera.position+Vector3(0,-0.27,1))
		_:
			world._camera_pose()
	for id in garage_angles:
		var button: Button = garage_angles[id]
		if not is_instance_valid(button):
			continue
		UI.tab(button,id==angle,19)
	if switch_layout and screen == "garage" and is_instance_valid(body) and body.is_inside_tree():
		show_screen("garage")
		if angle != "cockpit" and garage_angles.has("cockpit"):
			garage_angles.cockpit.grab_focus()

func _frame_garage_camera() -> void:
	world.camera_target = GarageWorld.CAR_FOCUS + Vector3(-.25,0,-.52)
	world.orbit_offset = Vector2.ZERO if garage_angle == "cockpit" else Vector2(.77,-.23)

func _catalog_car_price(id: String) -> float:
	for item in catalog.career.CAR_CATALOG:
		if item.id == id:
			return float(item.get("price",0))
	return 0

func _view_car(index: int) -> void:
	var id: String = catalog.cars[index].id
	var owned: bool = id in profile.data.ownedCars
	if index == viewed_index and (id == selected_car or not owned):
		return
	var scroll_offset := catalog_scroll.scroll_horizontal if is_instance_valid(catalog_scroll) else 0
	garage_angle = "body"
	viewed_index = index
	if owned:
		_select_owned_car(id)
	show_screen("garage")
	var tile := catalog_rows.get_node_or_null("Car%d" % index) as Button
	if tile:
		tile.grab_focus()
		_restore_garage_scroll.call_deferred(catalog_scroll,tile,scroll_offset)

func _restore_garage_scroll(scroller: ScrollContainer, tile: Button, offset: int) -> void:
	if not is_instance_valid(scroller) or not is_instance_valid(tile) or scroller != catalog_scroll:
		return
	scroller.scroll_horizontal = offset
	scroller.ensure_control_visible(tile)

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
	if not garage_from_races:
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
		item.add_theme_stylebox_override("normal",UI.box(UI.SHEET,SEAM,10))
		item.add_theme_stylebox_override("pressed",UI.box(UI.PRIMARY,UI.PRIMARY,10))
		item.add_theme_stylebox_override("hover_pressed",UI.box(UI.PRIMARY.lightened(0.08),UI.PRIMARY,10))
		for state in ["normal","hover","pressed","focus"]:
			var style := item.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			style.content_margin_left = 6
			style.content_margin_right = 6
			item.add_theme_stylebox_override(state,style)
		item.add_theme_color_override("font_pressed_color",INK)
		item.add_theme_color_override("font_hover_pressed_color",INK)
		item.toggle_mode = true
		item.button_group = selection
		item.button_pressed = value == selected
		UI.place(item,body,Rect2(1373+index*(width+7),y+39,width,52))

func _fixed_race_field(caption: String, value: String, y: int) -> void:
	_menu_text(body,caption,Rect2(1373,y,449,32),19,MIST,600)
	UI.plate(body,Rect2(1373,y+40,452,51),UI.SHEET,SEAM,10)
	_menu_text(body,value,Rect2(1388,y+40,420,51),18,PAPER,600)

func _races() -> void:
	var venue := track()
	var is_drag := str(venue.mode) == "drag"
	var electric := bool(car().powertrain.get("electric",false))
	_menu_text(body,"ГОНКИ",Rect2(56,112,400,32),17,UI.PRIMARY,660)
	_menu_text(body,"Свободный заезд",Rect2(53,141,1080,77),55,PAPER,740)
	var mode:=_track_mode(venue)
	UI.rule(body,Rect2(56,246,389,2),PAPER)
	_menu_text(body,"Трассы",Rect2(55,262,246,50),28,PAPER,670)
	_menu_text(body,"%02d  /  %02d"%[catalog.tracks.find(venue)+1,catalog.tracks.size()],Rect2(317,268,129,42),19,MIST).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var row_height:=minf(149.,600.0/catalog.tracks.size())
	for index in catalog.tracks.size():
		var entry:Dictionary=catalog.tracks[index]
		var current:bool=entry.id==venue.id
		var tile:=_menu_button("",_select_track.bind(entry.id))
		tile.name="Venue%d"%index
		tile.accessibility_name=entry.name
		tile.tooltip_text=entry.description
		UI.row_action(tile,"",current,105)
		UI.place(tile,body,Rect2(47,329+index*row_height,407,row_height-11))
		if current:UI.rule(tile,Rect2(0,8,4,row_height-27),UI.PRIMARY)
		_track_outline(tile,entry,Rect2(20,30,95,67),UI.PRIMARY if current else MIST,3.0)
		var heading:=_menu_text(tile,entry.name,Rect2(137,26,261,40),23,UI.PRIMARY if current else PAPER,670)
		heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		_menu_text(tile,_track_mode(entry)+"   /   "+_track_length(entry),Rect2(138,75,266,43),17,MIST)
	var photo:=Rect2(493,246,803,446)
	_venue_picture(body,venue.id,photo)
	_photo_shade(body,photo)
	_menu_text(body,mode.to_upper()+"    /    "+_track_length(venue),Rect2(526,511,727,34),18,UI.WHITE,630)
	var track_title:=_menu_text(body,venue.name,Rect2(520,549,755,76),53,UI.WHITE,740)
	track_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_menu_text(body,str(venue.description).trim_suffix(" · "+_track_length(venue)),Rect2(527,627,713,50),21,UI.WHITE)
	UI.plate(body,Rect2(1072,266,202,143),Color(UI.PANEL,.96),Color.TRANSPARENT,9)
	_track_outline(body,venue,Rect2(1096,285,156,73),UI.PRIMARY,3.6,true)
	_menu_text(body,"●  Старт",Rect2(1094,369,161,28),16,MIST)
	var vehicle:=_menu_button("",_open_current_garage.bind(true))
	vehicle.name="FreeRaceVehicle"
	vehicle.accessibility_name="Сменить машину"
	UI.place(vehicle,body,Rect2(493,718,803,128))
	_picture(vehicle,"res://assets/thumbnails/%s.png"%selected_car,Rect2(10,9,203,110))
	_menu_text(vehicle,"МАШИНА",Rect2(246,21,294,31),16,MIST,680)
	_menu_text(vehicle,str(car().name),Rect2(244,52,385,57),32,PAPER,690)
	_menu_text(vehicle,"Сменить  →",Rect2(625,49,163,45),21,UI.PRIMARY,615)
	var tune:=_menu_button("Тюнинг",_open_workshop.bind("races"))
	tune.name="FreeRaceWorkshop"
	UI.place(tune,body,Rect2(493,864,390,62))
	FuelStation.shortcut(self,body,Rect2(899,864,397,62))
	if is_drag:
		var rules := _menu_text(body,"Жди зелёного: ранний газ — штраф.",Rect2(57,944,563,36),19,UI.PRIMARY,600)
		rules.name = "DragSetupRules"
		var shifts := "Одна передача вперёд. Для заднего хода выберите N, затем R." if electric else "Вверх: Shift / RB   ·   Вниз: Ctrl / LB"
		var controls := _menu_text(body,shifts,Rect2(642,944,656,36),19,MIST)
		controls.name = "DragSetupControls"
		controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	UI.plate(body,Rect2(1334,246,528,741),UI.PANEL,Color.TRANSPARENT,11)
	_menu_text(body,"Параметры" if race_options_open else "Условия гонки",Rect2(1371,263,459,57),32,PAPER,670)
	var options := _menu_button("Свернуть настройки  ↑" if race_options_open else "Настроить заезд  ↓",_toggle_race_options)
	options.name = "RaceOptionsToggle"
	UI.place(options,body,Rect2(1373,332,452,54))
	if race_options_open:
		_build_race_options(is_drag,electric)
	else:
		_build_race_summary(is_drag,electric)
	var payout := _menu_text(body,"",Rect2(1373,808,452,28),18,UI.PRIMARY,620)
	payout.name = "FreeRacePayout"
	payout.mouse_filter = Control.MOUSE_FILTER_PASS
	payout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_refresh_free_race_payout()
	var start := _menu_button("На старт  →",_start_race,true)
	start.name = "FreeRaceStart"
	UI.slanted(start,true)
	UI.place(start,body,Rect2(1373,837,452,68))
	var practice:=_menu_button("Практика без наград",_start_engineering_practice)
	practice.name="FreeRacePractice"
	practice.tooltip_text="Тренировка без кредитов и опыта"
	UI.place(practice,body,Rect2(1373,919,452,49))
	var group:=_menu_button("С друзьями   →",_online)
	group.name="RaceWithFriends"
	UI.place(group,body,Rect2(1561,143,300,59))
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
	var rival_count := mini(opponents,1) if is_drag else opponents
	var level_names := {"easy":"новички","normal":"средний уровень","hard":"быстрые","insane":"эксперты"}
	var format := "Драг · один проезд" if is_drag else "%d %s" % [laps,"круга" if laps in [2,3] else "кругов"]
	var gearbox := "Электрический привод" if electric else ("Механика" if is_drag or transmission == "manual" else "Автомат")
	# Direct edits in the compact view and the full button grid both go
	# through the same setters. Only the selected row changes focus.
	var choices:=[
		["Круги",["2","3","5","8"],["2 круга","3 круга","5 кругов","8 кругов"],str(laps),_set_laps,is_drag],
		["Соперники",["0","1"] if is_drag else ["0","1","3","5","7"],["Без соперников","1"] if is_drag else ["Без соперников","1","3","5","7"],str(rival_count),_set_opponents,false],
		["Уровень",["easy","normal","hard","insane"],["Новички","Средний","Быстрые","Эксперты"],difficulty,_set_difficulty,false],
		["Коробка",["auto","manual"],["Автомат","Механика"],transmission,_set_transmission,electric or is_drag]]
	var values:=[format,"Без соперников" if rival_count==0 else str(rival_count),str(level_names.get(difficulty,"Средний")).capitalize(),gearbox]
	for index in choices.size():
		var row:Array=choices[index]
		var y:=411+index*94
		_menu_text(body,"Формат" if index==0 and is_drag else row[0],Rect2(1373,y,148,62),19,MIST,550).vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var value:=_menu_text(body,values[index],Rect2(1510,y,310,62),19,PAPER,610)
		value.name="RaceSummary%d"%index
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if row[5]:continue
		var edit:=OptionButton.new()
		edit.name="QuickRace%d"%index
		edit.accessibility_name=row[0]
		edit.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		edit.fit_to_longest_item=false
		edit.add_theme_font_size_override("font_size",19)
		for j in row[1].size():
			edit.add_item(row[2][j])
			if row[1][j]==row[3]:edit.select(j)
		edit.item_selected.connect(_quick_race_value.bind(row,value))
		value.hide()
		UI.place(edit,body,Rect2(1526,y,300,62))
		if index==2:edit.disabled=rival_count==0

func _quick_race_value(index:int,row:Array,summary:Label)->void:
	row[4].call(row[1][index])
	summary.text=row[2][index]
	var level:=body.get_node_or_null("QuickRace2") as OptionButton
	if level:level.disabled=opponents==0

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
	var title := UI.label(caption,20,UI.SECONDARY)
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
	load("res://scripts/presentation/settings_screen.gd").build(self,body,settings_page)

func _legacy_settings_layout() -> void:
	UI.place(UI.label("НАСТРОЙКИ",25,UI.SECONDARY),body,Rect2(70,150,900,42))
	UI.place(UI.label("Твоя игра. Твои настройки.",54),body,Rect2(66,203,1500,80))
	var panel := _panel(Rect2(70,340,1120,605))
	_options(panel,"Графика",["low","medium","high","cinematic"],settings.quality,_set_quality,["Низкая","Средняя","Высокая","Кино"])
	_options(panel,"Частота кадров",["30","60","120"],str(settings.fps),_set_fps)
	_options(panel,"Камера",["chase","hood","cockpit","tv"],settings.camera,_set_camera,["Сзади","Капот","Салон","ТВ"])
	for bus in [["master","Общая громкость"],["engine","Двигатель"],["tyres","Шины"],["ui","Интерфейс"]]:
		var row := UI.row(panel,20)
		var label := UI.label(bus[1],22,UI.SECONDARY)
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
	settings.quality_auto=false
	settings.quality = value
	_save_settings()
	show_screen("settings")
func _set_fps(value: String) -> void:
	settings.fps = int(value)
	FrameBudget.apply_frame_limit(int(value))
	_save_settings()
	show_screen("settings")
func _set_camera(value: String) -> void:
	settings.camera = value
	_save_settings()
	show_screen("settings")
func _set_volume(value: float, bus: String) -> void:
	settings[bus] = value
	if bus in ["master","radio"]: radio.apply_settings()
	_menu_audio.apply_settings(settings)
	_save_settings()
func _save_settings() -> void:
	if settings_save_timer:
		settings_save_timer.start()

func _flush_settings() -> bool:
	if not preload("res://scripts/presentation/save_transfer.gd")._write_atomic(settings_path,JSON.stringify(settings)):
		notify("Не удалось сохранить настройки.")
		return false
	return true

func select_renderer(api:String)->bool:
	if not RenderProfile.launcher() or api not in RenderProfile.DRIVERS:return false
	var payload:=RenderProfile.driver_config(api) if RenderProfile.retail() else api
	if not preload("res://scripts/presentation/save_transfer.gd")._write_atomic(RenderProfile.preference_path(),payload):
		notify("Не удалось сохранить графический API.")
		return false
	return true

func restart_renderer()->void:
	if screen!="settings" or is_instance_valid(race_view) or not RenderProfile.launcher():return
	if RenderProfile.selected_driver()==RenderingServer.get_current_rendering_driver_name():return
	request_room_exit(_restart_graphics)

func _restart_graphics()->void:
	if not _flush_settings():return
	if RenderProfile.retail():
		if updates.state=="ready":
			# The updater must own activation. Never start the old executable
			# against a pending OS replacement.
			if not updates.restart_after_exit():
				notify("Заверши обновление в лаунчере. Выбор графики уже сохранён.")
				return
		elif updates.state in ["downloading","building","verifying","scanning"]:
			notify("Сначала дождись завершения обновления. Выбор графики сохранён.")
			return
		elif RenderProfile.option("launcher")=="transfer":
			if not updates.request_renderer_restart():
				notify("Настройки сохранены. Для смены графики запусти игру заново.")
				return
			if online_session:online_session.leave()
			get_tree().quit(RenderProfile.RESTART)
			return
		elif not RenderProfile.legacy_launcher():
			OS.set_restart_on_exit(true)
		if online_session:online_session.leave()
		get_tree().quit()
		return
	if online_session:online_session.leave()
	get_tree().quit(RenderProfile.RESTART)

func reset_graphics_options()->void:
	for item in RenderProfile.CHOICES:settings.erase("gfx_"+item)
	settings.erase("forward_aa")
	settings.erase("compatibility_aa")
	apply_preferences()
	_flush_settings()

func set_setting(key: String,value) -> void:
	if key in ["map","map_zoom","map_rotate","map_corner"]:
		# A live navigation preference must not reset the player's camera,
		# rebuild the world or switch driving aids when leaving pause.
		if key=="map_corner" and value not in preload("res://scripts/presentation/minimap_camera.gd").CORNERS:return
		settings[key]=value
		if is_instance_valid(race_view) and race_view.has_method("_update_camera_hud"):
			race_view._update_camera_hud()
		_save_settings()
		return
	if key=="menu_brightness":
		settings.menu_brightness=clampf(float(value),.6,1.)
		_menu_exposure()
		_save_settings()
		return
	if key=="quality":
		if value not in RenderProfile.TIERS:return
		settings.quality_auto=value=="auto"
		if value=="auto":value=hardware.recommended
		else:hardware.cancel()
	if key=="window_size":
		if value!="auto" and value not in RenderProfile.WINDOW_SIZES:return
		settings.window_size=value
		apply_preferences()
		_flush_settings()
		return
	if key == "window_mode":
		if value not in ["window","fullscreen"]: return
		settings.window_mode = value
		apply_preferences()
		_sync_window_mode_selectors()
		# Save at once, even if the user closes immediately after switching.
		_flush_settings()
		return
	if key=="radio_station":
		radio.select(int(value))
		return
	settings[key] = value
	if key in ["master","radio","audio_output"]:
		radio.apply_settings()
		if key=="radio":
			_save_settings()
			return
	if key in ["music","master","ui","audio_preset","audio_output"]:
		_menu_audio.apply_settings(settings)
		if key=="music" or not is_instance_valid(race_view):
			_save_settings()
			return
	if key in ["camera_inertia","camera_shake","camera_horizon","camera_fov"]:
		_flush_settings()
		return
	if key == "sync_mode":
		settings.vsync = value != "off"
	elif key == "vsync":
		settings.sync_mode = "on" if value else "off"
	if key=="transmission":
		transmission = str(value)
	apply_preferences()
	if key.begins_with("gfx_") or key in ["forward_aa","compatibility_aa","quality","hdr_output","fps","sync_mode","adaptive"]:
		_flush_settings()
	else:
		_save_settings()

func apply_preferences() -> void:
	_apply_display_settings()
	world.apply_quality(str(settings.quality),str(settings.get("forward_aa","auto")))
	if is_instance_valid(race_view) and race_view.has_method("apply_settings"):
		if race_view.has_method("refresh_viewport_baseline"):race_view.refresh_viewport_baseline()
		race_view.apply_settings()

var _applied_window_size:="auto"

func _resize_window()->void:
	if get_viewport()!=get_window() or DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_WINDOWED:return
	var choice:=str(settings.get("window_size","auto"))
	if _applied_window_size==choice:return
	_applied_window_size=choice
	var aim:=RenderProfile.window_pixels(choice)
	var desk:=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var available:=desk.size-Vector2i(24,64)
	if available.x<=0 or available.y<=0:return
	var ratio:=minf(1.,minf(float(available.x)/aim.x,float(available.y)/aim.y))
	var size:=Vector2i(Vector2(aim)*ratio)
	var pos:=DisplayServer.window_get_position()
	DisplayServer.window_set_size(size)
	if desk.has_point(pos):
		DisplayServer.window_set_position(desk.position+(desk.size-size)/2)

func _apply_display_settings() -> void:
	if DisplayServer.get_name()!="headless":
		var current := DisplayServer.window_get_mode()
		RenderProfile.display(bool(settings.get("hdr_output",false)))
		if settings.window_mode == "fullscreen":
			_applied_window_size="auto"
			if current != DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif current in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if settings.window_mode=="window":_resize_window()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.get("vsync",true) else DisplayServer.VSYNC_DISABLED)
	FrameBudget.apply_frame_limit(int(settings.fps))
	_calibrate_display()

var _calibrated_size:=Vector2i.ZERO

func _apply_learned_profile()->void:
	if screen!="race" and is_instance_valid(world):
		world.apply_quality(str(settings.quality),str(settings.get("forward_aa","auto")))

func _refresh_display_profile()->void:
	if DisplayServer.get_name()=="headless" or _calibrated_size==DisplayServer.window_get_size():return
	var last:String=settings.quality
	var generation:=RenderProfile.generation
	_calibrate_display()
	if settings.quality!=last or generation!=RenderProfile.generation:
		world.apply_quality(str(settings.quality),str(settings.get("forward_aa","auto")))

func _calibrate_display()->void:
	if is_inside_tree() and get_viewport()==get_window() and DisplayServer.get_name()!="headless":
		var size:=DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()) if settings.window_mode=="fullscreen" else DisplayServer.window_get_size()
		_calibrated_size=size
		hardware.configure(settings,size)
	hardware.apply_options(settings)

func _sync_window_mode_selectors() -> void:
	for surface in [body,race_view]:
		if not is_instance_valid(surface): continue
		for size_picker: OptionButton in surface.find_children("Setting_window_size","OptionButton",true,false):
			size_picker.disabled=settings.window_mode=="fullscreen"
		for picker: OptionButton in surface.find_children("Setting_window_mode","OptionButton",true,false):
			for index in picker.item_count:
				if picker.get_item_metadata(index) == settings.window_mode:
					picker.select(index)
					break

const PAINTS = [null,0xd8202f,0xeab300,0x14b8a6,0x2f7ce8,0x8b5cf6,0xf1efe8,0x15171c,0x22c55e,0xff6b35]

func paint_index(id:String)->int:
	return clampi(int(settings.get("paints",{}).get(id,0)),0,PAINTS.size()-1)

func paint_color(id: String, swatch: int = -1) -> Color:
	var index := paint_index(id) if swatch<0 else clampi(swatch,0,PAINTS.size()-1)
	return Color.hex((int(PAINTS[index]) if index>0 else int(car(id).get("color",0x67A8E8)))*256+255)

const Livery = preload("res://scripts/presentation/livery.gd")

func style_index(id: String) -> int:
	return Livery.read(settings,id)

func _apply_paint(id: String) -> void:
	var swatch := paint_index(id)
	world.paint(paint_color(id,swatch),swatch)
	Livery.apply(world.showroom_paints,car(id),style_index(id),world.film_state)

func set_paint(index: int, id: String = selected_car) -> void:
	if not settings.get("paints") is Dictionary:
		settings.paints = {}
	settings.paints[id] = clampi(index,0,PAINTS.size()-1)
	if online_session and online_session.net and not online_session.valley and online_session.config.get("car_id")==id:
		online_session.update_paint(paint_index(id),style_index(id))
	_apply_paint(id)
	_save_settings()

func driving_feed() -> DrivingNotices:
	if screen!="race" or not is_instance_valid(race_view) or is_instance_valid(popup):return null
	if is_instance_valid(race_view.pause_panel) or race_view.results_shown:return null
	var feed:DrivingNotices=race_view.driving_notices
	return feed if is_instance_valid(feed) and feed.is_visible_in_tree() else null

func notify(message: String) -> void:
	message=message.strip_edges()
	if message.is_empty():return
	if screen=="race":
		var feed:=driving_feed()
		if not feed:
			# Loading, pause, map and dialogs can all finish before a reply arrives.
			# The short-lived line follows the driver back to the live HUD.
			if not is_instance_valid(_overlay_notice):
				_overlay_notice=DrivingNotices.new()
				canvas.add_child(_overlay_notice)
				_overlay_notice.z_index=8
				_overlay_notice.arrange(settings,972.,true)
			feed=_overlay_notice
		toast=feed.post(message)
		return
	if is_instance_valid(toast) and toast.get_parent()==canvas:
		toast.queue_free()
	var bench_note:=screen=="workshop" and not is_instance_valid(popup)
	var points:=19 if bench_note else 21
	var width:=clampf(UI.font(500).get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x+68,270.,1100.)
	toast = UI.label(message,points,PAPER)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var note:=UI.raised(UI.SHEET,Color("98a9d8"),18)
	note.shadow_size=10
	note.shadow_color=Color("111e3d25")
	toast.add_theme_stylebox_override("normal",note)
	UI.place(toast,canvas,Rect2((1920.-width)*.5,0,width,49))
	# Word wrapping at zero width can cache one line per letter on insertion.
	# Fit again at the actual width before vertically centring the text.
	toast.size.y=maxf(toast.get_minimum_size().y,49.)
	toast.position.y=(955. if bench_note else 1040.)-toast.size.y
	UI.reveal(toast,settings.reduced_motion,Vector2(0,8))
	if is_instance_valid(toast_tween):
		toast_tween.kill()
	toast_tween = toast.create_tween()
	toast_tween.tween_interval(3.5)
	if not settings.reduced_motion:toast_tween.tween_property(toast,"modulate:a",0.0,0.25)
	toast_tween.tween_callback(toast.queue_free)

func dialog(title: String, content: Control, panel_size := Vector2.ZERO) -> VBoxContainer:
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
	else:
		dialog_opener = get_viewport().gui_get_focus_owner()
	popup = Control.new()
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.place(popup,canvas,Rect2(0,0,1920,1080))
	var dim:=ColorRect.new()
	dim.name="DialogShade"
	dim.color=Color("191c2d82")
	dim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	popup.add_child(dim)
	_cover_viewport(dim)
	var panel := PanelContainer.new()
	var style := UI.box(UI.PANEL,Color("ffffff99"),20)
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 28
	style.content_margin_bottom = 35
	style.shadow_color = Color("00051920")
	style.shadow_size = 28
	style.shadow_offset = Vector2(0,20)
	panel.add_theme_stylebox_override("panel",style)
	UI.place(panel,popup,Rect2(399,146,1122,788))
	UI.reveal(popup,settings.reduced_motion)
	var column := UI.column(panel,23)
	var heading := UI.row(column,20)
	var name_label := UI.title(title,38)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_label)
	var close := _menu_button("Закрыть  ×",_close_dialog)
	close.name="CloseDialog"
	close.tooltip_text="Назад   Esc"
	UI.row_action(close,"",false,52)
	close.custom_minimum_size = Vector2(142,52)
	heading.add_child(close)
	var line:=ColorRect.new()
	line.color=SEAM
	line.custom_minimum_size.y=1
	column.add_child(line)
	if content is ScrollContainer:
		content.follow_focus = true
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(content)
	else:
		var scroll := ScrollContainer.new()
		scroll.follow_focus = true
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(content)
	var content_min := content.get_combined_minimum_size()
	var dialog_width := clampf(maxf(content_min.x,heading.get_combined_minimum_size().x)+106,760,1220)
	var dialog_height := clampf(content_min.y+196,270,788)
	panel.size = panel_size if panel_size != Vector2.ZERO else Vector2(dialog_width,dialog_height)
	panel.position = ((Vector2(1920,1080)-panel.size)*0.5).floor()
	var last: Control = close
	for child in content.find_children("*","Control",true,false):
		if child.focus_mode == Control.FOCUS_ALL and child.is_visible_in_tree():
			last = child
	close.focus_previous = close.get_path_to(last)
	last.focus_next = last.get_path_to(close)
	close.grab_focus()
	return column

func request_room_exit(proceed:Callable) -> void:
	if is_instance_valid(popup) and popup.has_meta("room_exit"):return
	if not online_session or not online_session.last_participant():
		proceed.call()
		return
	# Keep the lobby and its focus alive underneath the question. Cancelling
	# must not reopen a socket or lose the current invitation.
	var saved:={"dialog":popup,"opener":dialog_opener,"focus":get_viewport().gui_get_focus_owner(),"proceed":proceed}
	if is_instance_valid(popup):popup.hide()
	popup=null
	var content:=VBoxContainer.new()
	content.add_theme_constant_override("separation",24)
	var message:=UI.label("Ты последний участник. Если выйдешь, комната удалится и её код перестанет работать.",23,MIST)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size=Vector2(650,86)
	content.add_child(message)
	var actions:=UI.row(content,18)
	var stay:=UI.button("Остаться",_resolve_room_exit.bind(false),true)
	var leave:=UI.button("Выйти и удалить комнату",_resolve_room_exit.bind(true))
	stay.name="RoomExitCancel"
	leave.name="RoomExitConfirm"
	stay.custom_minimum_size=Vector2(257,59)
	leave.custom_minimum_size=Vector2(408,59)
	actions.add_child(stay)
	actions.add_child(leave)
	dialog("Выйти из комнаты?",content,Vector2(858,366))
	popup.name="LastParticipantWarning"
	popup.set_meta("room_exit",saved)
	stay.grab_focus()

func _resolve_room_exit(confirmed:bool) -> void:
	if not is_instance_valid(popup) or not popup.has_meta("room_exit"):return
	var saved:Dictionary=popup.get_meta("room_exit")
	popup.hide()
	popup.queue_free()
	popup=saved.dialog if is_instance_valid(saved.dialog) else null
	dialog_opener=saved.opener if is_instance_valid(saved.opener) else null
	if popup:popup.show()
	if is_instance_valid(saved.focus) and saved.focus.is_visible_in_tree():saved.focus.grab_focus()
	if confirmed and saved.proceed.is_valid():saved.proceed.call()

func _exit_tree() -> void:
	if playtime: playtime.stop()

func _notification(what:int) -> void:
	if what!=NOTIFICATION_WM_CLOSE_REQUEST or not is_inside_tree():return
	# Free drive must save the service history before quitting.
	if is_instance_valid(race_view) and race_view.has_method("_quit_drive") and race_view._owns_close:return
	request_room_exit(_quit_online)

func _quit_online() -> void:
	if online_session:online_session.leave()
	get_tree().quit()

func _dismiss_room_lobby() -> void:
	online_session.leave()
	_dismiss_dialog()

func _close_dialog() -> void:
	if is_instance_valid(popup) and popup.has_meta("friends_parent"):
		var from_pilot := popup.has_meta("pilot_parent")
		_friends()
		if from_pilot:popup.set_meta("pilot_parent",true)
		return
	if is_instance_valid(popup) and popup.has_meta("pilot_parent"):
		_accounts()
		return
	if is_instance_valid(popup) and popup.has_meta("from_controls"):
		_controls(int(popup.get_meta("from_controls")))
		return
	if is_instance_valid(popup) and popup.has_meta("friends_lobby"):
		_online()
		return
	if is_instance_valid(popup) and popup.has_meta("room_exit"):
		_resolve_room_exit(false)
		return
	if is_instance_valid(popup) and popup.has_meta("lobby_controller") and online_session:
		if not online_session.valley or not online_session.net or not online_session.net.launched:
			request_room_exit(_dismiss_room_lobby)
			return
	_dismiss_dialog()

func _dismiss_dialog() -> void:
	if is_instance_valid(popup):
		popup.hide()
		popup.queue_free()
		popup = null
	if is_instance_valid(dialog_opener) and dialog_opener.is_visible_in_tree():
		dialog_opener.grab_focus()
	dialog_opener = null

func _cabin_keys() -> void:
	cabin_keys_editor = CabinKeyEditor.new()
	cabin_keys_editor.build(self)
	dialog("Клавиши салона",cabin_keys_editor,Vector2(1180,890))

func radio_notice(manual := false, pad := false) -> void:
	if screen!="race" or not is_instance_valid(race_view) or is_instance_valid(popup): return
	if not manual and (not settings.get("notices",true) or settings.radio<=0.): return
	if is_instance_valid(race_view.loading_card) or is_instance_valid(race_view.pause_panel) or race_view.results_shown: return
	if is_instance_valid(race_view.hud):
		var dial = race_view.hud.get_node_or_null("RadioDial")
		if dial==null:
			dial = preload("res://scripts/presentation/radio_dial.gd").new()
			dial.name = "RadioDial"
			race_view.hud.add_child(dial)
		dial.cockpit = race_view.camera_mode=="cockpit"
		dial.present(radio,pad)

func _controls(page_index:int=0) -> void:
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 953
	content.name="ControlsGuide"
	content.add_theme_constant_override("separation",4)
	const Keys = preload("res://scripts/presentation/cabin_bindings.gd")
	var keys := Keys.bindings(settings)
	var sections := [
		["За рулём", [["Газ","W / ↑","RT / R2"],["Только тормоз","S / ↓","LT / L2"],["Руль","A / D","Левый стик"],["Ручник · до 3 км/ч фиксируется","Пробел","X / □"],["Передачи · R ↔ N ↔ 1","Ctrl / Shift","LB / RB · L1 / R1"],["Нейтраль","N","Крестовина ↓"],["Задний ход · износ на ходу","N → Ctrl → W","↓ → LB → RT"],["Зажигание",preload("res://scripts/presentation/cabin_bindings.gd").legend(preload("res://scripts/presentation/cabin_bindings.gd").bindings(settings).ignition_switch),"Левый стик · L3"]]],
		["Камера и заезд", [["Сменить камеру","C","Y / △"],["Осмотреться снаружи","ЛКМ или ПКМ + мышь","Правый стик"],["Осмотреться в салоне","ПКМ + мышь","Правый стик"],["Вернуть камеру","Начать движение","Нажать R3"],["Взгляд назад снаружи","Обзор вокруг машины","Удерживать крестовину ↑"],["Вернуть авто в долине","R","Удерживать B / ○"],["Пауза","Esc","Start / Options"],["Карта долины","M","Back / сенсорная панель"]]],
		["Меню и карта", [["Поиск по меню","Ctrl + K","Back / Share"],["Выбор","Стрелки","Крестовина / левый стик"],["Подтвердить / назад","Enter / Esc","A / B  ·  × / ○"],["С друзьями","Главная и карта старта","Y / △"],["Сменить место старта","Стрелки на карте","LB / RB · L1 / R1"],["Метка / убрать","ЛКМ / ПКМ","R3 / X · □"],["Перемещать курсор","Мышь","Правый стик"]]],
		["Радио", [
			["Станция / выключение",Keys.legend(keys.radio_station),"R3 + ← / →"],
			["Следующий трек · соло",Keys.legend(keys.radio_next),"R3 + ↑"],
			["Громкость радио","Настройки → Звук","Настройки → Звук"],
			["Прослушать до выезда","Звук → Слушать","Звук → Слушать"],
			["Изменить клавиши","Кнопки салона",""]
		]],
		["В гараже", [["Вращать модель","Перетаскивание мышью","Правый стик"],["Масштаб машины или карты","Колесо мыши","RT / LT · R2 / L2"],["Отменить настройку","⌘Z / Ctrl+Z",""],["Повторить настройку","⇧⌘Z / Ctrl+Y",""],["Показать FPS","F9",""],["Полный экран","F11",""]]],
	]
	var bindings:=preload("res://scripts/presentation/cabin_bindings.gd").bindings(settings)
	var legend:=func(role:String)->String:return preload("res://scripts/presentation/cabin_bindings.gd").legend(bindings[role])
	sections.append(["В машине",[
		["Фары",legend.call("lights_switch"),"Крестовина ←"],
		["Дворники · 3 режима",legend.call("wipers_switch"),"Крестовина →"],
		["Сигнал",legend.call("horn_switch"),"A / ×"],
		["События и услуги в долине","Enter","A / × у точки"],
		["Аварийка на трассе",legend.call("hazard_switch"),"Back / сенсорная панель"],
		["Тяга и пробуксовка","—","R2 · DualSense по USB"],
		["Тормозное усилие и ABS","—","L2 · DualSense по USB"]
	]])
	var groups:=UI.row(content,6)
	var pages:=Control.new()
	pages.custom_minimum_size=Vector2(1030,494)
	content.add_child(pages)
	var select_page:=func(index:int):
		for n in groups.get_child_count():
			UI.tab(groups.get_child(n),n==index,19)
			pages.get_child(n).visible=n==index
	for i in sections.size():
		var section:Array=sections[i]
		var link:=UI.button(section[0],select_page.bind(i))
		link.name="GuideTab%d"%i
		link.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		groups.add_child(link)
		var page:=Control.new()
		UI.place(page,pages,Rect2(0,0,1030,494))
		for k in 3:
			_menu_text(page,["ДЕЙСТВИЕ","КЛАВИАТУРА И МЫШЬ","ГЕЙМПАД"][k],Rect2(12+k*345,29,318,34),16,UI.PRIMARY,680)
		for j in section[1].size():
			var y:int=70+j*51
			UI.rule(page,Rect2(12,y,998,1),SEAM)
			for k in 3:
				var entry:String=section[1][j][k]
				var text:=_menu_text(page,"—" if entry.is_empty() else entry,Rect2(12+k*345,y+2,341,45),19,MIST if entry.is_empty() else PAPER,640 if k==0 else 510)
				text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	select_page.call(page_index)
	var cabin:=_menu_button("Настроить кнопки салона   →",func():
		var selected:int=page_index
		for i in pages.get_child_count():
			if pages.get_child(i).visible:selected=i
		_cabin_keys()
		popup.set_meta("from_controls",selected))
	cabin.name="GuideCabin"
	var actions:=UI.row(content,12)
	cabin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(cabin)
	if OS.get_name()=="Windows":
		var title:=func():return "Курки DualSense   ·   "+Feedback.LEVELS[Feedback.level(settings)]
		var strength:=_menu_button(title.call(),func():
			settings.trigger_strength=(Feedback.level(settings)+1)%Feedback.LEVELS.size()
			_save_settings()
			actions.get_node("TriggerStrength").text=title.call())
		strength.name="TriggerStrength"
		strength.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		actions.add_child(strength)
	dialog("Управление",content,Vector2(1178,819))
	groups.get_child(page_index).grab_focus()

func _input(event: InputEvent) -> void:
	if playtime: playtime.input(event)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_K and (event.is_command_or_control_pressed() or event.ctrl_pressed) and screen!="race" and not is_instance_valid(popup):
		_menu_sound("open")
		Routes.search(self)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_menu_audio) and (screen!="race" or is_instance_valid(popup) or
			(is_instance_valid(race_view) and (is_instance_valid(race_view.pause_panel) or race_view.results_shown))):
		_menu_audio.navigation(event)
	if menu_pad.handle(self,event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and is_instance_valid(popup) and is_instance_valid(cabin_keys_editor) and cabin_keys_editor.accept(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		set_setting("window_mode","window" if settings.window_mode == "fullscreen" else "fullscreen")
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(popup):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_menu_sound("back")
			_close_dialog()
			get_viewport().set_input_as_handled()
		return
	# Godot moves focus relative to an existing owner. Seed it on the first
	# navigation event, without marking any control during mouse-only play.
	if event is InputEventKey and event.pressed and screen!="race" and is_instance_valid(body) and get_viewport().gui_get_focus_owner()==null:
		if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
			var first:Control=menu_pad._seed(self,canvas.get_node("ValleyEvents") if canvas.has_node("ValleyEvents") else body)
			if first:
				first.grab_focus()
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
		_menu_sound("back")
		_back_from_menu()
		get_viewport().set_input_as_handled()

func _back_from_menu() -> void:
	if screen=="valley" and canvas.has_node("ValleyEvents"):
		canvas.get_node("ValleyEvents").close()
		return
	if screen == "start":
		show_screen("home")
	elif screen == "settings":
		show_screen(settings_origin)
	elif screen == "home":
		show_screen("start")
	elif screen=="valley":
		show_screen(valley_return)
	elif screen == "garage" and garage_angle == "cockpit":
		_set_garage_angle("body")
	elif screen == "garage" and garage_design:
		_toggle_design()
	elif screen == "garage" and garage_from_races:
		_return_to_race_setup()
	elif screen == "workshop":
		if is_instance_valid(workshop) and workshop.inspection.visible:
			workshop._toggle_inspection()
		else:
			_leave_workshop()
	elif screen == "briefing":
		_leave_briefing()
	else:
		show_screen("home")

func _build_showroom_input() -> void:
	var surface := Control.new()
	surface.name = "ShowroomInput"
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	surface.mouse_default_cursor_shape = Control.CURSOR_DRAG
	surface.gui_input.connect(_showroom_input)
	match screen:
		"start": UI.place(surface,body,Rect2(692,162,1228,696))
		"home": UI.place(surface,body,Rect2(96,248,1728,410))
		"garage": UI.place(surface,body,Rect2(52,221,1280,539))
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
		"home": _focus_body_button("HomeWorkshop")
		"start": _focus_body_button("Workshop")
		"settings","career": top.get_node("Menu_workshop").grab_focus()
		"briefing": _focus_body_button("BriefingWorkshop")
		"races": _focus_body_button("FreeRaceWorkshop")
		"valley": _focus_body_button("ValleyTune")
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

func _start_race(fuel_checked := false) -> void:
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
	if not fuel_checked and not FuelStation.check_start(self,"",_start_race.bind(true)): return
	_start_session(RacePresentation,"")

func _start_engineering_practice() -> void:
	start_engineering("practice")

func start_engineering(kind: String, fuel_checked := false) -> void:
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
		if not inspection.ok:
			notify("Проверь техническую инспекцию перед квалификацией")
			return
	if not fuel_checked and not FuelStation.check_start(self,kind,start_engineering.bind(kind,true)): return
	if kind=="qualifying":
		if not weekend.begin_qualification():
			notify("Проверь техническую инспекцию перед квалификацией")
			return
	var RacePresentation = load("res://scripts/presentation/race_view.gd")
	if RacePresentation:
		_start_session(RacePresentation,kind)

func _start_session(script,kind: String) -> void:
	if funding_return_for(str(active_event.get("id",""))).is_empty(): funding_route = {}
	clear_controls()
	screen = "race"
	_set_stage(false, true)
	if is_instance_valid(race_view):
		race_view.queue_free()
	race_view = script.new()
	add_child(race_view)
	var options := {"laps":laps,"opponents":opponents,"difficulty":difficulty,"transmission":transmission,"session_kind":kind,"event":active_event,"camera":settings.camera,"player_name":accounts.display_name()}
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

func _friends(tab: String = "") -> void:
	preload("res://scripts/presentation/friends_screen.gd").open(self,tab)

func _join_friend(invite: Dictionary, pilot: String) -> void:
	if pilot!=accounts.state.active or screen=="race" or (online_session and not online_session.role.is_empty()):
		notify("Заверши текущий заезд перед подключением.")
		return
	var room: String = invite.get("room","")
	if room.length()!=8 or not is_instance_valid(popup) or not popup.has_meta("friends_screen"): return
	_online()
	var controller = popup.get_meta("lobby_controller")
	controller.join_invite(room,invite.get("track",""))

func _online() -> void:
	var Lobby = load("res://scripts/presentation/lobby_screen.gd")
	if Lobby:
		Lobby.build(self)
		if not online_session.leader_changed.is_connected(_show_leader):online_session.leader_changed.connect(_show_leader)

func _show_leader(is_leader:bool) -> void:
	notify("Теперь ты ведущий комнаты" if is_leader else "В комнате новый ведущий")

func _save_transfer() -> void:
	if is_instance_valid(race_view):
		notify("Импорт и экспорт доступны после выхода из заезда")
		return
	var Transfer = load("res://scripts/presentation/save_transfer.gd")
	if Transfer:
		Transfer.build(self)
