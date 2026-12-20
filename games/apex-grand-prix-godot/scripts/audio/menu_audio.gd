extends Node
## One transport per app, independent of the showroom, race DSP and rebuilt controls.
## The Ogg streams loop in the audio mixer. Frames only drive level transitions.

const DIR := "res://assets/audio/menu/"
const TRACKS := ["offset","relay","vector"]
const KEYS := ["press","page","back","accept","engage","release","step","focus","pick","open","latch","launch"]
const MULTIPLE_TAKES := ["press","page","pick","step","focus","latch"]
const DEFAULT_MUSIC := .32
const FADE_IN := 1.16
const FADE_OUT := .60
const Model = preload("res://scripts/audio/native_audio_model.gd")

var music: Array[AudioStreamPlayer] = []
var keys: Dictionary = {}
var takes: Dictionary = {}
var _last_take: Dictionary = {}
var voices: Array[AudioStreamPlayer] = []
var position := [0.,0.,0.]
var level := [0.,0.,0.]
var theme := -1
var music_gain := 0.
var key_gain := 0.
var focused := true
var audition := false
var _bus: StringName
var _last_nav := -1
var _next_tick := 0
var _next_voice := 0
var _next_click := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	# Fold the music and stereo contacts to mono when requested. Never change the game's Master bus.
	_bus = "MenuAudio_"+str(get_instance_id())
	AudioServer.add_bus()
	var index := AudioServer.bus_count-1
	AudioServer.set_bus_name(index,_bus)
	var width := AudioEffectStereoEnhance.new()
	width.pan_pullout = 0.
	width.time_pullout_ms = 0.
	width.surround = 0.
	AudioServer.add_bus_effect(index,width)
	AudioServer.set_bus_effect_enabled(index,0,false)
	for title in TRACKS:
		var player := AudioStreamPlayer.new()
		player.bus = _bus
		player.stream = load(DIR+title+".ogg")
		player.volume_db = -80
		add_child(player)
		music.append(player)
	for key in KEYS:
		keys[key] = load(DIR+key+".wav")
		if key in MULTIPLE_TAKES:
			takes[key] = [keys[key],load(DIR+key+"-2.wav"),load(DIR+key+"-3.wav")]
	for i in 4:
		var player := AudioStreamPlayer.new()
		player.bus = _bus
		add_child(player)
		voices.append(player)
	get_tree().node_added.connect(_watch)
	get_viewport().gui_focus_changed.connect(_focus_control)
	set_process(false)

func _exit_tree() -> void:
	set_process(false)
	for p in music: p.stop()
	_stop_keys()
	var index := AudioServer.get_bus_index(_bus)
	if index>0: AudioServer.remove_bus(index)

func enter(screen: String, settings: Dictionary) -> void:
	match screen:
		"race": theme = -1
		"settings": theme = maxi(0,theme)
		"workshop","garage": theme = 1
		"valley","races","career","briefing": theme = 2
		_: theme = 0
	apply_settings(settings)

func apply_settings(settings: Dictionary) -> void:
	var mix := Model.normalize_settings(settings)
	var volume = settings.get("music",DEFAULT_MUSIC)
	if not (volume is float or volume is int) or not is_finite(float(volume)):
		volume = DEFAULT_MUSIC
	music_gain = mix.master*clampf(float(volume),0.,1.)*.74
	key_gain = mix.master*Model.mix_level(mix,"uiVolume")*.72
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(_bus),0,mix.audioOutput=="mono")
	if key_gain<=0.: _stop_keys()
	for i in music.size(): _volume(i)
	set_process(true)

func set_audition(active: bool) -> void:
	if audition==active: return
	audition = active
	set_process(true)

func _volume(i: int) -> void:
	music[i].volume_linear = music_gain*smoothstep(0.,1.,level[i])

func _process(delta: float) -> void:
	if get_parent().is_queued_for_deletion(): return
	var fading := false
	for i in music.size():
		var p := music[i]
		var active := focused and not audition and music_gain>0. and i==theme
		var goal := 1. if active else 0.
		if active and not p.playing: p.play(position[i])
		# The three grooves have different tempos. Fade the old rhythm out
		# faster so the two kick drums never compete at full level.
		var duration := FADE_IN if active else FADE_OUT
		if not focused or music_gain<=0.: duration = .14
		level[i] = move_toward(level[i],goal,delta/duration)
		_volume(i)
		if level[i]!=goal: fading = true
		elif not active and p.playing:
			position[i] = fposmod(p.get_playback_position(),p.stream.get_length())
			p.stop()
	# No game-thread work in a settled menu or while driving.
	set_process(fading)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = what==NOTIFICATION_APPLICATION_FOCUS_IN
		if not focused: _stop_keys()
		set_process(true)

func _stop_keys() -> void:
	for p in voices: p.stop()

func sound(kind: String) -> void:
	if not focused or key_gain<=0. or not keys.has(kind): return
	var now := Time.get_ticks_msec()
	var tick := kind in ["focus","step"]
	if tick:
		if now<_next_tick: return
		_next_tick = now+82
	else:
		if now<_next_click: return
		_next_click = now+28
		_next_tick = now+100
	var voice := voices[_next_voice]
	_next_voice = (_next_voice+1)%voices.size()
	# Repeated actions use different physical contacts. Always keep the
	# initial sound predictable and never play the same take twice in a row.
	if takes.has(kind):
		var take := 0
		if _last_take.has(kind): take = (int(_last_take[kind])+_rng.randi_range(1,2))%3
		_last_take[kind] = take
		voice.stream = takes[kind][take]
	else:
		voice.stream = keys[kind]
	voice.volume_linear = key_gain*_rng.randf_range(.94,1.)
	voice.pitch_scale = _rng.randf_range(.987,1.013)
	voice.play()

# Listen only to descendants of this app, including newly built popups and pause
# controls. A rebuild, mouse hover or programmatic slider refresh stays silent.
func _watch(node: Node) -> void:
	if not node is Control or not get_parent().is_ancestor_of(node): return
	if node is BaseButton:
		if node.button_down.is_connected(_down): return
		node.button_down.connect(_down.bind(node))
		if node is OptionButton: node.item_selected.connect(_picked)
	elif node is LineEdit:
		if not node.text_submitted.is_connected(_submit): node.text_submitted.connect(_submit)
	elif node is Slider:
		if not node.value_changed.is_connected(_step): node.value_changed.connect(_step.bind(node))
	elif node is TabBar:
		if not node.tab_changed.is_connected(_tab): node.tab_changed.connect(_tab.bind(node))
	elif node is ItemList:
		if not node.item_selected.is_connected(_picked): node.item_selected.connect(_picked)

func _submit(_text: String) -> void:
	sound("accept")

func _picked(_index: int) -> void:
	sound("pick")

func _tab(_index: int, tabs: TabBar) -> void:
	if tabs.has_focus() or tabs.get_global_rect().has_point(tabs.get_global_mouse_position()):
		sound("page")

func _step(_value: float, slider: Slider) -> void:
	if slider.editable and slider.is_visible_in_tree() and slider.has_focus():
		sound("step")

func _down(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree(): return
	var id := String(button.name)
	if button is OptionButton:
		sound("open")
	elif button is CheckButton or button is CheckBox or button.toggle_mode:
		sound("release" if button.button_pressed else "engage")
	elif id in ["FreeRaceStart","FreeRacePractice","BriefingStart","ValleyGo","StandPlay"]:
		sound("launch")
	elif id.ends_with("Back") or id.ends_with("Cancel") or id.begins_with("GarageReturn") or id in ["CockpitReturn","CloseDialog"]:
		sound("back")
	elif (id.begins_with("Paint") or id.begins_with("Venue") or id.begins_with("Angle_")
			or (id.begins_with("Car") and id.trim_prefix("Car").is_valid_int())
			or id in ["NextCar","PreviousCar","GaragePick"]):
		sound("pick")
	elif id.contains("Tab_") or id.begins_with("Menu_") or id.begins_with("Jump_") or id.begins_with("WorkshopSection_"):
		sound("page")
	elif id in ["HomeFind","HomeControls","HomeFriends","Friends","Players","QuitGame","RaceOptionsToggle","FuelStop"]:
		sound("open")
	elif id in ["SavePlayer","SaveSetup","WorkshopDone","GarageBuyCar"]:
		sound("accept")
	else:
		sound(button.get_meta("menu_cue","press"))

func navigation(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion): return
	for action in ["ui_left","ui_right","ui_up","ui_down","ui_focus_next","ui_focus_prev"]:
		if event.is_action_pressed(action,true):
			_last_nav = Engine.get_process_frames()
			return

func _focus_control(control: Control) -> void:
	if _last_nav==Engine.get_process_frames() and is_instance_valid(control) and get_parent().is_ancestor_of(control):
		sound("focus")
