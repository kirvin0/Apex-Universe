extends Node
## One local receiver per application. Only the current file is decoded.
## Solo presets resume locally. In multiplayer a station is a live broadcast.
signal changed
signal tuned
signal preference_changed
signal preview_changed(enabled: bool)

const DIR := "res://assets/audio/radio/"
const STATIONS := ["Выключено", "Blue Mile · джаз", "Tape Deck · lo-fi", "Redline · электроника"]
const Catalog = preload("res://scripts/audio/radio_catalog.gd")
const TRACKS = Catalog.SONGS
const DEFAULT_STATION := 2
const DEFAULT_VOLUME := .25

const Air = preload("res://scripts/network/radio_air.gd")
var air: Air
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
var _drift_samples := PackedFloat32Array()
var _retune := false
var _seek_cooldown := 0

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
			if Catalog.valid_index(i,index):
				slots[i] = int(index)
	prefs.radio_tracks = slots

static func path(channel: int, index: int) -> String:
	return DIR + "%02d.ogg" % TRACKS[channel-1][index].file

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

func enter(in_car: bool, prefs: Dictionary, connection=null) -> void:
	if not in_car: connection = null
	if air and air.link!=connection:
		remove_child(air)
		air.queue_free()
		air = null
		_stop()
	if not is_same(settings,prefs):
		_stop()
		_resume.clear()
		normalize(prefs)
		settings = prefs
	driving = in_car
	if connection and not air:
		# Inviting a friend can turn a local drive into a convoy mid-song.
		# Keep the solo cursor separate from the live station.
		_remember_solo()
		_stop()
		air = Air.new(connection,settings.radio_station)
		add_child(air)
		air.track_changed.connect(_on_air)
		air.check_playhead.connect(_correct_drift)
	set_preview(false)
	apply_settings()

func apply_settings() -> void:
	station = settings.radio_station
	if air and air.station!=station: air.tune(station)
	_gain = float(settings.master)*settings.radio*.84
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(_bus),0,settings.get("audio_output")=="mono")
	if station==0 or _gain<=0.: set_preview(false)
	_failed = ""
	set_process(true)
	changed.emit()

func can_skip() -> bool:
	return air==null and station>0

func track() -> int:
	if not station: return 0
	return air.track if air else settings.radio_tracks[station-1]

func _on_air() -> void:
	_failed = ""
	set_process(true)
	changed.emit()
	tuned.emit()

func _reset_sync() -> void:
	_drift_samples.clear()
	_retune = false
	player.pitch_scale = 1.

func _correct_drift() -> void:
	if not station or _current!=path(station,track()) or not player.playing or _retune: return
	var target := air.position()
	var actual := player.get_playback_position()+AudioServer.get_time_since_last_mix()
	_adjust_playhead(target-actual,Time.get_ticks_msec())

# Sampled four times per second. A single delayed frame or relay response
# must never repeat / skip a beat. Use a tiny rate trim for sustained skew.
func _adjust_playhead(error: float, now: int) -> void:
	if now < _seek_cooldown: return
	_drift_samples.append(error)
	if _drift_samples.size()<3: return
	var low := minf(_drift_samples[0],minf(_drift_samples[1],_drift_samples[2]))
	var high := maxf(_drift_samples[0],maxf(_drift_samples[1],_drift_samples[2]))
	_drift_samples.remove_at(0)
	var skew := low if low>0. else minf(high,0.)
	if absf(skew)>.24:
		# A resumed device or a large clock correction. Dip the gain before
		# touching the decoder and resolve the target again after the dip.
		_retune = true
		set_process(true)
		return
	var rate := 1. + signf(skew)*clampf((absf(skew)-.025)*.055,0.,.003)
	player.pitch_scale = move_toward(player.pitch_scale,rate,.00075)

func title() -> String:
	if station==0: return "Радио выключено"
	return TRACKS[station-1][track()].title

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
	if not can_skip(): return
	var slot := station-1
	_resume.erase(path(station,settings.radio_tracks[slot]))
	settings.radio_tracks[slot] = (settings.radio_tracks[slot]+1)%TRACKS[slot].size()
	_failed = ""
	changed.emit()
	preference_changed.emit()
	set_process(true)

func _finished() -> void:
	# A natural end can arrive during a fade to a different station.
	var advance := station>0 and _current==path(station,track())
	_stop()
	if advance and not air:
		next_track()
		if driving: tuned.emit()

func _remember_solo() -> void:
	if air or _current=="": return
	for i in TRACKS.size():
		if path(i+1,settings.radio_tracks[i])==_current:
			_resume[_current] = player.get_playback_position()
			return

func _stop() -> void:
	_reset_sync()
	_seek_cooldown = 0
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
		target = path(station,track())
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
					player.play(air.position() if air else fposmod(_resume.get(target,0.),stream.get_length()))
				else:
					_failed = target
					push_warning("Не удалось загрузить трек "+target)
			_pending = ""
	if _current!="" and _current!=target:
		_fade = move_toward(_fade,0.,delta/.15)
		player.volume_linear = _gain*smoothstep(0.,1.,_fade)
		if _fade>0.: return
		# Save the point only for a station that still owns this song.
		_remember_solo()
		_stop()
	if _retune and _current!="" and _current==target and air:
		_fade = move_toward(_fade,0.,delta/.045)
		player.volume_linear = _gain*smoothstep(0.,1.,_fade)
		if _fade>0.: return
		_reset_sync()
		player.seek(air.position())
		_seek_cooldown = Time.get_ticks_msec()+1500
		return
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
