extends Node
## One local receiver per application. Only the current file is decoded.
## Each station remembers its track and its playhead when tuning away.
signal changed
signal preference_changed
signal preview_changed(enabled: bool)

const DIR := "res://assets/audio/radio/"
const STATIONS := ["Выключено", "Blue Mile · джаз", "Tape Deck · lo-fi", "Redline · электроника"]
const TRACKS := [
	["Table for Two", "Paloma", "Amber Booth", "The Long Way", "Tail Lights"],
	["Rain Check", "VHS Summer", "Underpass", "Polaroid", "Platform 6"],
	["Cold Start", "Countersteer", "Sector Purple", "Overtake", "Daybreak Run"]
]
const DEFAULT_STATION := 2
const DEFAULT_VOLUME := .25

var player := AudioStreamPlayer.new()
var driving := false
var preview := false
var testing := false
var focused := true
var settings: Dictionary
var station := 0
var _gain := 0.
var _fade := 0.
var _current := ""
var _pending := ""
var _bus: StringName
var _resume := {}
var _failed := ""

static func normalize(prefs: Dictionary) -> void:
	var selected = prefs.get("radio_station")
	if not (selected is float or selected is int) or selected not in [0,1,2,3]:
		selected = DEFAULT_STATION
	prefs.radio_station = int(selected)
	var volume = prefs.get("radio")
	if not (volume is float or volume is int) or not is_finite(volume):
		volume = DEFAULT_VOLUME
	prefs.radio = clampf(volume,0.,1.)
	var saved = prefs.get("radio_tracks")
	var slots := [0,0,0]
	if saved is Array and saved.size()==slots.size():
		for i in slots.size():
			var index = saved[i]
			if (index is float or index is int) and index in [0,1,2,3,4]:
				slots[i] = int(index)
	prefs.radio_tracks = slots

static func path(channel: int, index: int) -> String:
	return DIR + "%02d.ogg" % ((channel-1)*5+index+1)

func _ready() -> void:
	_bus = "CarRadio_"+str(get_instance_id())
	AudioServer.add_bus()
	var index := AudioServer.bus_count-1
	AudioServer.set_bus_name(index,_bus)
	var mono := AudioEffectStereoEnhance.new()
	mono.pan_pullout = 0.
	mono.time_pullout_ms = 0.
	mono.surround = 0.
	AudioServer.add_bus_effect(index,mono)
	AudioServer.set_bus_effect_enabled(index,0,false)
	player.bus = _bus
	add_child(player)
	player.finished.connect(_finished)
	set_process(false)

func _exit_tree() -> void:
	# A fast quit may beat the first mixer frame. Release the loader ticket
	# even when there will be no further polls to collect its result.
	if _pending!="":
		ResourceLoader.load_threaded_get(_pending)
		_pending = ""
	player.stop()
	player.stream = null
	var index := AudioServer.get_bus_index(_bus)
	if index>0: AudioServer.remove_bus(index)

func enter(in_car: bool, prefs: Dictionary) -> void:
	if not is_same(settings,prefs):
		_stop()
		_resume.clear()
		normalize(prefs)
		settings = prefs
	driving = in_car
	set_preview(false)
	apply_settings()

func apply_settings() -> void:
	station = settings.radio_station
	_gain = float(settings.master)*settings.radio*.84
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(_bus),0,settings.get("audio_output")=="mono")
	if station==0 or _gain<=0.: set_preview(false)
	_failed = ""
	set_process(true)
	changed.emit()

func title() -> String:
	if station==0: return "Радио выключено"
	return TRACKS[station-1][settings.radio_tracks[station-1]]

func set_preview(active: bool) -> void:
	active = active and not driving and station>0 and _gain>0. and not testing
	if active==preview: return
	preview = active
	preview_changed.emit(active)
	changed.emit()
	set_process(true)

func set_testing(active: bool) -> void:
	testing = active
	if active: set_preview(false)
	set_process(true)

func select(channel: int) -> void:
	if channel<0 or channel>=STATIONS.size(): return
	settings.radio_station = channel
	apply_settings()
	preference_changed.emit()

func next_station() -> void:
	select((station+1)%STATIONS.size())

func next_track() -> void:
	if station==0: return
	var slot := station-1
	_resume.erase(path(station,settings.radio_tracks[slot]))
	settings.radio_tracks[slot] = (settings.radio_tracks[slot]+1)%TRACKS[slot].size()
	_failed = ""
	changed.emit()
	preference_changed.emit()
	set_process(true)

func _finished() -> void:
	# A natural end can arrive during a fade to a different station.
	var advance := station>0 and _current==path(station,settings.radio_tracks[station-1])
	_stop()
	if advance: next_track()

func _stop() -> void:
	player.stop()
	player.stream = null
	_current = ""
	_fade = 0.

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_IN]:
		focused = what==NOTIFICATION_APPLICATION_FOCUS_IN
		set_process(true)

func _process(delta: float) -> void:
	var target := ""
	if (driving or preview) and not testing and focused and station>0 and _gain>0.:
		target = path(station,settings.radio_tracks[station-1])
	# Always collect a superseded request, even on mute. Never play stale results.
	if _pending!="":
		var status := ResourceLoader.load_threaded_get_status(_pending)
		if status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var stream := ResourceLoader.load_threaded_get(_pending) as AudioStreamOggVorbis
			if _pending==target:
				if stream:
					_current = target
					player.stream = stream
					player.volume_linear = 0.
					player.play(fposmod(_resume.get(target,0.),stream.get_length()))
				else:
					_failed = target
					push_warning("Не удалось загрузить трек "+target)
			_pending = ""
	if _current!="" and _current!=target:
		_fade = move_toward(_fade,0.,delta/.15)
		player.volume_linear = _gain*smoothstep(0.,1.,_fade)
		if _fade>0.: return
		# Save the point only for a station that still owns this song.
		for i in TRACKS.size():
			if path(i+1,settings.radio_tracks[i])==_current:
				_resume[_current] = player.get_playback_position()
		_stop()
	if _pending!="": return
	if target=="" or _failed==target:
		set_process(false)
	elif _current=="":
		if ResourceLoader.load_threaded_request(target,"AudioStreamOggVorbis")==OK:
			_pending = target
		else:
			_failed = target
			push_warning("Нет файла радио "+target)
	else:
		_fade = move_toward(_fade,1.,delta/.42)
		player.volume_linear = _gain*smoothstep(0.,1.,_fade)
		set_process(_fade<1.)
