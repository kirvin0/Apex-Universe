class_name NativeAudio
extends Node

const Model = preload("res://scripts/audio/native_audio_model.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const Voice = preload("res://scripts/audio/native_audio_voice.gd")
const Tyres = preload("res://scripts/audio/tyre_sound.gd")
const Bed = preload("res://scripts/audio/native_audio_bed.gd")
const Sound = preload("res://scripts/audio/race_sound.gd")
const Acoustics = preload("res://scripts/audio/track_acoustics.gd")
const TerrainSound=preload("res://scripts/roam/undertray.gd")
var terrain_sound:TerrainSound
const RATE := 22050.0
const BLOCK := 256
var profiles: Dictionary = {}
var settings: Dictionary = {}
var bus_names: Dictionary = {}
var bus_indices: Dictionary = {}
var voices: Array = []
var players: Array[AudioStreamPlayer] = []
var playbacks: Array = []
var _blocks_due := PackedInt32Array()
const ChannelBatch=preload("res://scripts/audio/channel_batch.gd")
var _batch:ChannelBatch
var beds: Array = []
var event_players: Array[AudioStreamPlayer] = []
var event_cache: Dictionary = {}
var shift_waves: Dictionary = {}
var noise := PackedFloat32Array()
var active_rivals := 0
var max_rivals := 4
var paused := false
var race_active := false
var _race_ended := false
var last_event := ""
var camera_mode := "chase"
var elapsed := 0.0
var render_ms := 0.0
var configured_spec: Dictionary = {}
var _raw_settings := {}
var _initialized := false
var _previous_gear := 0
var _pending_shift := 0
var _shift_direction := 0
var _shift_load := 0.0
var _previous_throttle := 0.0
var _lift_remaining := 0.0
var _lift_boost := 0.0
var _lift_rev := 0.0
var air_sample:=Vector3.ZERO
var _perspective:=0.
var _slide:AudioStreamPlayer3D
var _scrape_gain:=0.
var _scrape_target:=0.
var _slide_pitch:=1.
var _slide_filter:=AudioEffectLowPassFilter.new()
var _slide_position:=Vector3.ZERO
var _impact_variation:=0
var _hit_clock:=0.
var _hit_strength:=0.

# A single seamless friction source takes over between the initial hit
# and release. Shape the project's gravel recording with two resonances.
static func _sliding_loop(samples:PackedFloat32Array)->AudioStreamWAV:
	var wave:=AudioStreamWAV.new()
	var size:=22050
	var bytes:=PackedByteArray()
	bytes.resize(size*2)
	var z:=0.
	var old:=0.
	var grain:=0.
	var random:=RandomNumberGenerator.new()
	random.seed=7451
	for i in size:
		var noise:=random.randf_range(-1.,1.)
		var grit:=samples[i%samples.size()] if not samples.is_empty() else noise*.24
		var scan:=1.52*z-.87*old+noise*.045
		old=z
		z=scan
		grain=lerpf(grain,noise,.24)
		var pulse:float=.62+.24*sin(TAU*19*i/size)+.09*sin(TAU*43*i/size)
		var sample_value:=clampf((scan+grain*.8+grit*.72)*pulse,-.95,.95)
		bytes.encode_s16(i*2,roundi(sample_value*32767.*smoothstep(0.,53.,minf(i,size-i))))
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=size
	wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
	wave.loop_end=size
	wave.data=bytes
	return wave

func contact_step(dt:float):
	_hit_clock=maxf(0.,_hit_clock-dt)

func contact_reset():
	_hit_clock=0.
	_hit_strength=0.
	_scrape_target=0.
	_scrape_gain=0.
	if _slide:_slide.stop()
	if _impact_player:_impact_player.stop()

func contact_start(e:Dictionary,dv:float,substance:String):
	if not race_active or paused or _focus_suspended:return
	var kind:="wall" if substance in ["steel","concrete"] else "contact"
	var gain:=clampf((dv*.065+e.closing_mps*.015),.018,1.)
	# Preserve the transient of the main impact during a weak rebound.
	# A stronger strike can still take priority on the next physics step.
	if _hit_clock>0. and gain<_hit_strength*1.35:return
	_hit_strength=gain
	_hit_clock=lerpf(.066,.205,gain)
	var pitch:=float({"steel":1.17,"concrete":.88,"panel":.99,"trim":1.25,"rubber":.61,"wood":.72,"glass":1.36,"gravel":1.19}.get(substance,1.))
	if substance in ["rubber","wood"]:kind="suspension"
	_impact_variation=(_impact_variation+1)%5
	_play_impact(kind,gain,e.world,pitch*(.964+_impact_variation*.019))

func touch_down(strength:float,at:Vector3):
	if race_active and _hit_clock<=0.:
		_hit_strength=minf(.86,strength*.139)
		_play_impact("suspension",_hit_strength,at,.83)
		_hit_clock=.085

func contact_drag(force:float,speed:float,_side:float,material:String,_dt:float):
	_scrape_target=force
	_slide_pitch=clampf((.66+speed*.018)*float({"steel":1.35,"concrete":.93,"panel":1.14,"wood":.62,"rubber":.52,"trim":.78,"gravel":.85}.get(material,.8)),.42,1.72)

func _mix_contact(dt:float):
	_perspective=lerpf(_perspective,1. if camera_mode=="cockpit" else 0.,1.-exp(-dt*13.))
	if not _slide:return
	_slide_filter.cutoff_hz=lerpf(15400.,lerpf(2350.,8200.,_open_window),_perspective)
	_scrape_gain=lerpf(_scrape_gain,_scrape_target,1.-exp(-dt*(37. if _scrape_gain<_scrape_target else 15.)))
	if _scrape_gain<.002:
		if _slide.playing:_slide.stop()
		return
	_slide.global_position=_slide_position
	_slide.volume_db=linear_to_db(.33*_scrape_gain*(1.-_perspective*.44))
	_slide.pitch_scale=lerpf(_slide.pitch_scale,_slide_pitch,1.-exp(-dt*18.))
	if not _slide.playing and not paused and not _focus_suspended:_slide.play()

var _impact_cooldown := 0.0
var _pop_cooldown := 0.0
var _limiter_cooldown := 0.0
var _nearest: Array = [null,null,null,null]
var _distances := PackedFloat32Array([INF,INF,INF,INF])
var _cabin_reflections: AudioEffectDelay
var _compressor: AudioEffectCompressor
var _room: AudioEffectReverb
var _venue: Acoustics
var _width: AudioEffectStereoEnhance
var _airflow := 0.0
var _wind: AudioStreamPlayer
var _track_bus: StringName
var _venue_ambience: AudioStreamPlayer
var _impact_player: AudioStreamPlayer3D
var _rival_tyres: Array[AudioStreamPlayer3D] = []
var _rival_levels := Vector4.ZERO
var _rival_rate := 1.0
var _rival_source: WeakRef
var _cabin_road: AudioEffectLowPassFilter
var _ambience_id := ""
var _focus_suspended := false
var _listener_position := Vector3.ZERO
var _listener_right := Vector3.ZERO
var _listener_forward := Vector3.FORWARD
var _listener_velocity := Vector3.ZERO
var _previous_listener := Vector3.ZERO
var _listener_valid := false
var _camera_changed := true
var _open_window := 0.0
var _impact_previous := 0.0
var _start_pending := true
var _contact: Dictionary = {}
var _road_shock := 0.0
var _suspension_cooldown := 0.0
var _bus_mutes: Dictionary = {}
var _previous_reverse := false
var _previous_handbrake := false
var _previous_lap := 0
var _previous_best := 0.0
var _was_invalid := false
var _previous_lights := 0
var _race_state := ""
var _ambient_mix := 0.0
var _last_peak_db := -80.0
var _dsp_samples := 0
var skipped_frames := 0

func _ready() -> void:
	process_priority=-40
	get_window().focus_exited.connect(_set_window_focus.bind(false))
	get_window().focus_entered.connect(_set_window_focus.bind(true))
	if _initialized and race_active: _start_players()

func configure(car_spec: Dictionary,audio_settings: Dictionary = {}) -> void:
	if car_spec.get("id")!=configured_spec.get("id"):
		last_event=""
		for player in event_players:
			if is_instance_valid(player) and player.bus!=bus_names.uiVolume: player.stop()
	_race_ended=false
	if terrain_sound:terrain_sound.stop()
	configured_spec=car_spec
	if not _initialized: _setup()
	apply_settings(audio_settings)
	voices[0].configure(str(car_spec.get("id","aurora")))
	# Front engines reflect off the dash. Mid engines arrive through the
	# rear bulkhead earlier, with a different shell resonance for each car.
	var tone: Dictionary=voices[0].profile
	_cabin_reflections.tap1_delay_ms=3.7+.002*tone.pipeHz+tone.motorZ*.98
	_cabin_reflections.tap2_delay_ms=8.1+tone.transfer*2.7-tone.motorZ*.87
	_cabin_reflections.tap1_level_db=-24.0+tone.transfer*8.0
	_cabin_reflections.tap2_level_db=-26.0+tone.transfer*6.0
	_previous_gear=0
	_pending_shift=0
	_shift_direction=0
	_shift_load=0.0
	if beds.size()>1: beds[1].engagement = PackedFloat32Array()
	_previous_throttle=0.0
	_lift_remaining=0.0
	_pop_cooldown=0.0
	_limiter_cooldown=0.0
	_previous_lap=0
	_previous_best=0.0
	_was_invalid=false
	_previous_lights=0
	_previous_reverse=false
	_previous_handbrake=false
	_race_state=""
	_impact_previous=0.0
	_start_pending=true
	_camera_changed=true
	beds[0].reset_tyres()
	_stop_rival_tyres()
	_prepare_profile_events(voices[0].profile)

func _setup() -> void:
	var data := Model.load_library()
	profiles=data.profiles
	# Decode every small shared bank during configuration. Voice switches later
	# only select cached arrays; no disk access or waveform construction in play.
	for id_value in profiles:
		Model.wave_bank(id_value)
		Sound.intake(id_value)
	for field in Model.field_bank().cars.values():
		for bank in ["steady", "coast", "power"]:
			for anchor in field.get(bank, []): Model.field_loop(anchor.file)
	noise.resize(65536)
	var rng := RandomNumberGenerator.new()
	rng.seed=918271
	var pink := 0.0
	for i in range(noise.size()):
		pink=pink*0.93+rng.randf_range(-1.0,1.0)*0.07
		noise[i]=pink*2.8
	_make_buses()
	for i in range(5):
		var voice := Voice.new()
		voice.air_noise=noise
		voices.append(voice)
		_add_generator("engineVolume" if i==0 else "rivalVolume")
	for kind in ["road","gearbox","ambient"]:
		beds.append(Bed.new(kind,noise))
		_add_generator({"road":"roadVolume","gearbox":"gearboxVolume","ambient":"ambientVolume"}[kind])
	if OS.get_processor_count()>=6 and not OS.get_cmdline_user_args().has("--mix-path=serial"):
		_batch=ChannelBatch.new(voices+beds)
	Tyres.prepare()
	beds[0].tyre_samples=Tyres.samples
	var gravel := Model.field_loop("gravel")
	beds[0].gravel=gravel.get("samples", PackedFloat32Array())
	_wind=AudioStreamPlayer.new()
	_wind.bus=bus_names.ambientVolume
	_wind.volume_db=-80.0
	add_child(_wind)
	_venue_ambience=AudioStreamPlayer.new()
	_venue_ambience.bus=bus_names.ambientVolume
	_venue_ambience.volume_db=-80.0
	add_child(_venue_ambience)
	_impact_player=AudioStreamPlayer3D.new()
	_impact_player.bus=bus_names.impactVolume
	_impact_player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	_impact_player.panning_strength=.68
	_impact_player.max_polyphony=1
	add_child(_impact_player)
	_slide=AudioStreamPlayer3D.new()
	_slide.bus=bus_names.impactVolume
	_slide.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	_slide.panning_strength=.72
	_slide.stream=_sliding_loop(beds[0].gravel)
	add_child(_slide)
	AudioServer.add_bus_effect(bus_indices.impactVolume,_slide_filter)
	# A single spatial patch for the loudest nearby rival. All layers share a
	# cursor and keep running through changes of grip until the patch fades.
	for clip in Tyres.clips:
		var layer := AudioStreamPlayer3D.new()
		layer.stream=clip
		layer.bus=bus_names.rivalVolume
		layer.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		layer.volume_db=-80.0
		add_child(layer)
		_rival_tyres.append(layer)
	for _i in range(4):
		var player := AudioStreamPlayer.new()
		player.bus=bus_names.uiVolume
		add_child(player)
		event_players.append(player)
	for kind in ["click","back","select","error","countdown","go","lap","finish","respawn","horn","contact","wall","suspension","reverse","hold","release"]:
		event_cache[kind]=_make_event(kind,{})
	for kind in Model.field_bank().events:
		var stream := Model.field_stream(Model.field_bank().events[kind].file)
		if stream != null: event_cache[kind]=stream
	_initialized=true

func _make_buses() -> void:
	var suffix := str(get_instance_id())
	for key in ["master"]+Model.BUS_KEYS:
		var name_value: String = "APEX_"+key+"_"+suffix
		AudioServer.add_bus()
		var index := AudioServer.bus_count-1
		AudioServer.set_bus_name(index,name_value)
		bus_names[key]=name_value
		bus_indices[key]=index
		if key=="master":
			AudioServer.set_bus_send(index,"Master")
			_track_bus="APEX_Track_"+suffix
			AudioServer.add_bus()
			var track_index := AudioServer.bus_count-1
			AudioServer.set_bus_name(track_index,_track_bus)
			AudioServer.set_bus_send(track_index,name_value)
		else:
			var dry_bus: bool=key in ["ambientVolume","uiVolume"]
			AudioServer.set_bus_send(index,bus_names.master if dry_bus else _track_bus)
	# First returns from the side glass and dash. Only the player's motor excites this space.
	_cabin_reflections=AudioEffectDelay.new()
	_cabin_reflections.dry=1.0
	_cabin_reflections.tap1_delay_ms=5.8
	_cabin_reflections.tap2_delay_ms=9.7
	_cabin_reflections.tap1_pan=-.72
	_cabin_reflections.tap2_pan=.58
	_cabin_reflections.tap1_level_db=-17.0
	_cabin_reflections.tap2_level_db=-20.0
	_cabin_reflections.feedback_active=false
	AudioServer.add_bus_effect(bus_indices.engineVolume,_cabin_reflections)
	_cabin_road=AudioEffectLowPassFilter.new()
	_cabin_road.cutoff_hz=2200.0
	_cabin_road.resonance=.32
	AudioServer.add_bus_effect(bus_indices.roadVolume,_cabin_road)
	_compressor=AudioEffectCompressor.new()
	_compressor.attack_us=12000.0
	_compressor.release_ms=240.0
	AudioServer.add_bus_effect(bus_indices.master,_compressor)
	_room=AudioEffectReverb.new()
	_room.dry=1.0
	_room.wet=0.0
	_room.room_size=.27
	_room.damping=.76
	_room.hipass=.36
	_room.predelay_msec=17.0
	_room.predelay_feedback=.10
	AudioServer.add_bus_effect(AudioServer.get_bus_index(_track_bus),_room)
	_venue=Acoustics.new()
	_venue.install(self,bus_names.ambientVolume,AudioServer.get_bus_index(_track_bus),_room)
	_width=AudioEffectStereoEnhance.new()
	_width.time_pullout_ms=0.0
	_width.surround=0.0
	AudioServer.add_bus_effect(bus_indices.master,_width)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db=-0.5
	limiter.threshold_db=-1.0
	AudioServer.add_bus_effect(bus_indices.master,limiter)

func _add_generator(bus_key: String) -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate=RATE
	generator.buffer_length=0.16
	var player := AudioStreamPlayer.new()
	player.stream=generator
	player.bus=bus_names[bus_key]
	add_child(player)
	players.append(player)
	playbacks.append(null)
	_blocks_due.append(0)

func _start_players() -> void:
	for i in range(players.size()):
		if not players[i].playing:
			players[i].play()
			playbacks[i]=players[i].get_stream_playback()
			var playback: AudioStreamGeneratorPlayback=playbacks[i]
			if playback!=null:
				var lead_in := PackedVector2Array()
				# Prime at least one 2048-frame callback including resampling.
				lead_in.resize(BLOCK*9)
				playback.push_buffer(lead_in)
		players[i].stream_paused=paused or _focus_suspended or float(settings.get("master",1.0))<=.00001

func apply_camera(mode: String) -> void:
	if camera_mode==mode: return
	apply_settings({"camera":mode})

func apply_settings(raw: Dictionary) -> void:
	var incoming := raw.duplicate()
	for key in Model.ALIASES:
		if incoming.has(Model.ALIASES[key]) and not incoming.has(key): incoming[key]=incoming[Model.ALIASES[key]]
	_raw_settings.merge(incoming,true)
	settings=Model.normalize_settings(_raw_settings)
	_camera_changed = _camera_changed or camera_mode != str(settings.camera)
	camera_mode=str(settings.camera)
	max_rivals=int({"low":1,"medium":2,"high":4,"auto":4}[settings.audioQuality])
	if settings.audioQuality=="auto" and OS.get_processor_count()<=4: max_rivals=2
	if not _initialized: return
	for key in bus_names:
		var level := float(settings.master) if key=="master" else Model.mix_level(settings,key)
		var index := AudioServer.get_bus_index(bus_names[key])
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(0.00001,level)))
		AudioServer.set_bus_mute(index,level<=0.00001 or _bus_mutes.get(key,false))
	AudioServer.set_bus_effect_enabled(bus_indices.engineVolume,0,camera_mode=="cockpit" and settings.audioOutput!="mono")
	_width.pan_pullout=0.0 if settings.audioOutput=="mono" else 1.0
	AudioServer.set_bus_effect_enabled(bus_indices.master,1,settings.audioOutput=="mono")
	var night: bool=settings.audioRange=="night"
	_compressor.threshold=-24.0 if night else -16.0 if settings.audioRange=="dynamic" else -10.0
	_compressor.ratio=7.0 if night else 4.0 if settings.audioRange=="dynamic" else 2.5
	for bed in beds: bed.mono=settings.audioOutput=="mono"
	_impact_player.panning_strength=0.0 if settings.audioOutput=="mono" else .68
	AudioServer.set_bus_effect_enabled(bus_indices.roadVolume,0,camera_mode=="cockpit")
	for layer in _rival_tyres:
		layer.panning_strength=0.0 if settings.audioOutput=="mono" else .78
	if settings.master<=.00001 or Model.mix_level(settings,"roadVolume")<=.00001 or Model.mix_level(settings,"rivalVolume")<=.00001:
		_stop_rival_tyres()
	for player in players: player.stream_paused=paused or _focus_suspended or settings.master<=.00001
	if terrain_sound:terrain_sound.suspend(paused or _focus_suspended or settings.master<=.00001)
	for i in range(max_rivals+1,voices.size()): voices[i].quiet()
	active_rivals=mini(active_rivals,max_rivals)

func update_vehicle(player,others: Array,dt: float, frame: Dictionary = {}) -> void:
	if _race_ended: return
	if frame.get("state")=="finished" or frame.get("player_finished",false):
		finish_race()
		return
	if player==null or not is_finite(dt) or dt<=0.0: return
	if not _initialized: configure(Model.value(player,"spec",{}),{})
	if paused or _focus_suspended: return
	if not race_active:
		race_active=true
		skipped_frames=0
		_dsp_samples=0
		if is_inside_tree(): _start_players()
	dt=minf(dt,0.10)
	elapsed+=dt
	_listener(player,frame,dt)
	_open_window=lerpf(_open_window,clampf(float(frame.get("window",0.0)),0,1),1-exp(-dt*6.0))
	_suspension_cooldown=maxf(0.0,_suspension_cooldown-dt)
	_impact_cooldown=maxf(0.0,_impact_cooldown-dt)
	_pop_cooldown=maxf(0.0,_pop_cooldown-dt)
	_limiter_cooldown=maxf(0.0,_limiter_cooldown-dt)
	var cabin := camera_mode=="cockpit"
	var mode_tone: Dictionary={"chase":{"level":1.0,"lp":7200.0,"rear":0.95},"cockpit":{"level":0.91,"lp":2800.0,"rear":0.42},"hood":{"level":0.95,"lp":8200.0,"rear":0.1},"tv":{"level":0.8,"lp":5200.0,"rear":0.7}}.get(camera_mode,{"level":1.0,"lp":7200.0,"rear":0.95})
	mode_tone.time=elapsed
	var position: Vector3=Model.value(player,"pos",Vector3.ZERO)
	var forward: Vector3=Model.value(player,"forward",Vector3.BACK)
	var car_velocity := Vector3(Model.value(player,"vx"),0,Model.value(player,"vz"))
	if camera_mode=="tv":
		var space := Model.spatial(position-_listener_position,car_velocity-_listener_velocity,_listener_right,13.0)
		mode_tone.level*=space.x
		mode_tone.dop=space.z
		mode_tone.pan=space.y if settings.audioOutput!="mono" else 0.0
		mode_tone.pass_gain=.32*smoothstep(8.0, 50.0,car_velocity.length())*(1.0-smoothstep(5.0,21.0,position.distance_to(_listener_position)))
		mode_tone.rear=clampf(.5+(_listener_position-position).normalized().dot(-forward)*.5,0,1)
	else:
		mode_tone.pan=0.0
	voices[0].set_vehicle(player,mode_tone,dt)
	if cabin: voices[0].parameters.lp=lerpf(voices[0].profile.cabin,6100.0,maxf(.58 if voices[0].profile_id=="pinnacle" else 0.0,_open_window*.7))
	_select_rivals(player,others,dt)
	_update_rival_skid(dt)
	_update_beds(player,dt,frame.get("state",""))
	_transients(player,dt)
	_scene_events(player,frame)

func _select_rivals(player,others: Array,dt: float) -> void:
	_nearest.fill(null)
	_distances.fill(INF)
	var limit := max_rivals if Model.mix_level(settings,"rivalVolume")>0.001 else 0
	var radius := 125.0 if limit>2 else 90.0 if limit>1 else 58.0
	var origin := _listener_position
	var used_slots: Array[int] = []
	for rival in others:
		if rival==player: continue
		var position: Vector3=Model.value(rival,"pos",origin)
		var distance := Vector2(position.x-origin.x,position.z-origin.z).length()
		if distance>radius: continue
		var retained := false
		for voice in voices:
			if voice.target_car!=null and voice.target_car.get_ref()==rival: retained=true
		var priority := distance*(0.83 if retained else 1.0)
		var at := limit
		for i in range(limit):
			if priority<_distances[i]: at=i; break
		if at>=limit: continue
		for i in range(limit-1,at,-1):
			_nearest[i]=_nearest[i-1]
			_distances[i]=_distances[i-1]
		_nearest[at]=rival
		_distances[at]=priority
	active_rivals=0
	# Preserve each source's wavetable phase and envelopes when ranking changes.
	for rival in _nearest:
		if rival==null: continue
		for i in range(1,limit+1):
			var owner: WeakRef=voices[i].target_car
			if owner!=null and owner.get_ref()==rival:
				used_slots.append(i)
				_update_rival(voices[i],rival,origin,dt)
				break
	for rival in _nearest:
		if rival==null: continue
		var retained := false
		for i in used_slots:
			if voices[i].target_car.get_ref()==rival: retained=true
		if retained: continue
		for i in range(1,limit+1):
			if i in used_slots: continue
			used_slots.append(i)
			_update_rival(voices[i],rival,origin,dt)
			break
	for i in range(1,voices.size()):
		if i not in used_slots: voices[i].quiet()
	active_rivals=used_slots.size()

func _listener(car,frame: Dictionary,dt: float) -> void:
	_listener_position=frame.get("position",Model.value(car,"pos",Vector3.ZERO))
	_listener_right=frame.get("right",Model.value(car,"right",Vector3.LEFT))
	_listener_forward=frame.get("forward",Model.value(car,"forward",Vector3.BACK))
	var offset := _listener_position-_previous_listener
	_listener_velocity = Vector3(Model.value(car,"vx"),0,Model.value(car,"vz")) if camera_mode!="tv" else Vector3.ZERO
	if _listener_valid and not _camera_changed and camera_mode!="tv" and offset.length()<8.0:
		_listener_velocity=offset/maxf(.001,dt)
	_camera_changed=false
	_listener_valid=true
	_previous_listener=_listener_position

func _update_rival(voice,rival,origin: Vector3,dt: float) -> void:
	voice.target_car=weakref(rival)
	var offset: Vector3=Model.value(rival,"pos",origin)-origin
	var velocity := Vector3(Model.value(rival,"vx"),0,Model.value(rival,"vz"))
	var spatial := Model.spatial(offset,velocity-_listener_velocity,_listener_right,12.0)
	var distance := offset.length()
	var behind := offset.dot(_listener_forward)<0.0
	var facing: Vector3=Model.value(rival,"forward",Vector3.BACK)
	var pan := 0.0 if settings.audioOutput=="mono" else spatial.y*(1.0 if settings.audioOutput=="headphones" else .78)
	var cabin := camera_mode=="cockpit"
	# A close pass moves air on the same side as the motor. Adjacent cars
	# moving at the same speed should not make a pass-by sound.
	var relative := (velocity-_listener_velocity).length()
	var pass_gain := .38*smoothstep(3.0,26.0,relative)*(1.0-smoothstep(3.0,13.0,distance))
	var exposure := lerpf(.53,.91,_open_window) if cabin else 1.0
	var density := 1.0/sqrt(1.0+.24*maxi(0,_nearest.size()-_nearest.count(null)-1))
	voice.set_vehicle(rival,{"time":elapsed,"dop":spatial.z,
		"lp":clampf((lerpf(2250.0,5800.0,_open_window) if cabin else 7700.0)-distance*30.0-(450.0 if behind else 0.0),850.0,7600.0),
		"level":.72*density*spatial.x*exposure*(.87 if behind else 1.0),
		"pass_gain":pass_gain*exposure,"field_weight":1.0-smoothstep(20.0,34.0,distance),
		"rear":clampf(.5+.5*offset.normalized().dot(facing),0,1),
		"intake":distance<29.0,"recordings":distance<34.0,"pan":pan},dt)

func _stop_rival_tyres() -> void:
	for layer in _rival_tyres:
		if layer.playing: layer.stop()
	_rival_levels=Vector4.ZERO
	_rival_rate=1.0
	_rival_source=null

func _update_rival_skid(dt: float) -> void:
	if _rival_tyres.is_empty() or settings.master<=.00001 or settings.roadVolume<=.00001: return
	var best = null
	var strongest := 0.0
	var best_slip := 0.0
	var front := false
	var previous = _rival_source.get_ref() if _rival_source!=null else null
	for rival in _nearest:
		if rival==null: break
		var distance: float=_listener_position.distance_to(rival.pos)
		if distance>29.0: continue
		var slips := Model.tyre_slip_levels(rival,true)
		if maxf(slips.x,slips.y)<.06: continue
		var wheels: Array=Model.contact_mix(rival).wheels
		for i in 4:
			var wheel: Dictionary=wheels[i]
			var slip: float=slips.x if i<2 else slips.y
			var contact: float=wheel.load*(wheel.road+wheel.kerb*.54)
			if contact<=0.0: continue
			var strength := smoothstep(.055,.91,slip)*minf(1.0,contact)/(1.0+pow(distance/10.0,2.0))
			var priority := strength*(1.15 if rival==previous else 1.0)
			if priority<=strongest: continue
			best=rival
			strongest=priority
			best_slip=slip
			front=i<2
	var target := Vector4.ZERO
	var location: Vector3=_rival_tyres[0].global_position
	if best!=null:
		if best==previous: strongest/=1.15
		elif previous!=null and _rival_levels.length()>.015:
			# Fade before moving the spatial sound to a different car.
			best=null
	if best!=null:
		if best!=previous: _rival_source=weakref(best)
		location=best.pos
		var axle := Tyres.axle(best,front,best_slip,best.speed)
		var spatial := Model.spatial(location-_listener_position,Vector3(best.vx,0,best.vz)-_listener_velocity,_listener_right,10.0)
		var pitch: float=(axle.pitch+Tyres.character(best.spec.id,front))*spatial.z
		_rival_rate=lerpf(_rival_rate,pitch,1.0-exp(-dt*14.0))
		var cabin := lerpf(.42,.82,_open_window) if camera_mode=="cockpit" else 1.0
		target=Tyres.weights(axle.wet,axle.along)*strongest*.18*cabin*Model.mix_level(settings,"roadVolume")
	if target==Vector4.ZERO and _rival_levels==Vector4.ZERO: return
	_rival_levels=_rival_levels.lerp(target,1.0-exp(-dt*(24.0 if best!=null else 14.0)))
	if _rival_levels.length()<.001:
		_stop_rival_tyres()
		return
	for i in _rival_tyres.size():
		var layer := _rival_tyres[i]
		layer.global_position=location
		layer.pitch_scale=_rival_rate
		layer.volume_db=linear_to_db(maxf(.0001,_rival_levels[i]))
		if not layer.playing: layer.play(fmod(elapsed,layer.stream.get_length()))

func _update_beds(car,_dt: float, race_state: String="") -> void:
	var speed := absf(float(Model.value(car,"speed",0.0)))
	var contact := Model.contact_mix(car)
	_contact=contact
	var state: Dictionary=voices[0].signal_state
	var profile: Dictionary=voices[0].profile
	_mix_contact(_dt)
	var cabin:float=lerpf(1.,.72+.19*profile.transfer,_perspective)
	var road=beds[0]
	var loading := clampf(absf(float(Model.value(car,"last_lat_accel",0.0)))/12.0,0.0,1.0)
	var tread: float=(.85+contact.rough*.32+loading*.19)*(.92+profile.transfer*.13)
	road.gains[0]=minf(.126,pow(speed/44.0,1.21)*.077)*contact.road*cabin*tread
	road.gains[5]=.029*smoothstep(4,48,speed)*contact.road*cabin*tread
	road.frequencies[5]=820.0+speed*16.0
	road.frequencies[0]=145.0+speed*3.0+clampf(absf(float(Model.value(car,"last_lat_accel",0.0)))/3.4,0.0,1.0)*28.0+contact.rough*160.0
	road.gains[1]=contact.runoff*clampf(speed/32.0,0.0,1.0)*0.079*cabin
	road.frequencies[1]=175.0+speed*10.0
	road.gravel_gain=contact.runoff*smoothstep(4.0, 34.0, speed)*0.16*cabin
	road.gravel_rate=lerpf(.75, 1.48, clampf(speed/45.0, 0.0, 1.0))
	road.gains[2]=contact.kerb*clampf(speed/24.0,0.0,1.0)*.144*cabin
	road.kerb_hz=clampf(speed/.69,1.0,132.0)
	road.frequencies[2]=105.0+speed*6.0
	var thermal: Dictionary=Model.value(car,"thermal",{})
	var brake := float(Model.value(car,"brake",0.0))
	var modulation := float(Model.value(car,"brake_modulation",0.0))
	var hot := smoothstep(80.0,450.0,float(thermal.get("brakes",25.0)))
	# Electrical braking power is in kW. Do not mix it with wheel force in N.
	var mass := float(Model.value(car,"powertrain",{}).get("mass",1450.0))
	var braking_kw := mass*speed*brake*9.81/1000.0
	var friction := 1.0-clampf(float(Model.value(car,"electric",{}).get("regenKw",0.0))/maxf(1.0,braking_kw),0.0,.96)
	road.gains[3]=brake*friction*clampf(speed/13.0,0.0,1.0)*(.021+hot*.016+modulation*.021)*cabin
	road.gains[4]=contact.grass*clampf(speed/26.0,0.0,1.0)*.095*cabin
	road.frequencies[4]=112.0+speed*4.0
	var shock := float(Model.value(car,"thermal_input",{}).get("roadLoad",0.0))
	if shock>0.48 and shock-_road_shock>.22 and speed>5.0 and _suspension_cooldown<=0:
		_suspension_cooldown=.18
		var mount := float(Model.value(car,"setup",{}).get("components",{}).get("dampers",0))
		_play_event("suspension","gearboxVolume",clampf(shock*.59,.2,1.0),.85+.08*mount+.13*profile.transfer)
	_road_shock=shock
	road.frequencies[3]=1100.0+speed*18.0
	var slips := Model.tyre_slip_levels(car,true)
	var spec: Dictionary=Model.value(car,"spec",{})
	var setup: Dictionary=Model.value(car,"setup",{})
	var temperatures: Array=Model.value(car,"wheel_tyre_temp",[])
	var pressures: Array=Model.value(car,"wheel_tyre_pressure",[])
	var wear: Array=Model.value(car,"wheel_tyre_wear",[])
	var measured:bool=car is Object and car.has_method("patch_slip") and car.has_method("rolling_at")
	var axles:=[] if measured else [Tyres.axle(car,true,slips.x,speed),Tyres.axle(car,false,slips.y,speed)]
	var tyre_volume := 1.0
	var doppler := 1.0
	if camera_mode=="cockpit":
		tyre_volume=lerpf(.58,.87,_open_window)
		_cabin_road.cutoff_hz=lerpf(2100.0,5550.0,_open_window)
	elif camera_mode=="tv":
		var car_velocity := Vector3(Model.value(car,"vx"),0,Model.value(car,"vz"))
		var spatial := Model.spatial(Model.value(car,"pos",Vector3.ZERO)-_listener_position,car_velocity-_listener_velocity,_listener_right,13.0)
		tyre_volume=.78*spatial.x
		doppler=spatial.z
	var compound: Dictionary=Vehicle.COMPOUNDS.get(setup.get("compound","sport"),Vehicle.COMPOUNDS.sport)
	var surface_pan := 0.0
	var car_position: Vector3=Model.value(car,"pos",Vector3.ZERO)
	for i in range(4):
		var axle := i/2
		var wheel: Dictionary=contact.wheels[i]
		var deviation := minf(0.16,absf(temperatures[i]-compound.optimum)*0.0025) if temperatures.size()==4 else 0.0
		var pressure_delta := float(pressures[i])-28.0 if pressures.size()==4 else 0.0
		var worn := float(wear[i]) if wear.size()==4 else 0.0
		var shape: Dictionary=Tyres.axle(car,axle==0,slips[axle],speed,i) if measured else axles[axle]
		var grip: float=clampf(wheel.load,0.0,1.65)
		var tone := Tyres.character(spec.get("id","aurora"),axle==0)
		tone+=pressure_delta*.004+worn*.022+deviation*.08
		tone+=(.006 if i%2 else -.006)-.031*(grip-1.0)
		var response: float=(1.0-deviation*.7+worn*.12)*sqrt(grip)
		var pavement: float=wheel.road+wheel.kerb*.54
		var effort: float=pow(shape.level,.75)*(.74+.32*shape.stress)
		road.tyre_slide[i]=shape.wet
		road.tyre_along[i]=shape.along
		road.tyre_gains[i]=.202*effort*response*pavement*tyre_volume
		road.tyre_rates[i]=clampf((shape.pitch+tone)*doppler,.64,1.42)
		road.tyre_pan[i]=clampf((car_position+wheel.offset-_listener_position).normalized().dot(_listener_right)*.76,-.8,.8)
		surface_pan+=road.tyre_pan[i]*(wheel.kerb+wheel.gravel+wheel.grass)*wheel.load*.25
	road.rolling_pan=surface_pan
	if contact.get("roam",false):
		# Preserve the common brake and friction layers. Replace the generic
		# road bed with the independently loaded patches under the vehicle.
		road.gains[0]=0.
		road.gains[5]=0.
		if not terrain_sound:prepare_ambience("valley")
		var audible:bool=Model.mix_level(settings,"roadVolume")>.001 and settings.master>.00001
		var closed:=1.-_open_window if camera_mode=="cockpit" else 0.
		terrain_sound.mix(car,_dt,tyre_volume if audible else 0.,doppler,_listener_position,road.mono,closed,
			Model.mix_level(settings,"ambientVolume")>.001)
		_venue.landscape=Vector3(terrain_sound.mountain,terrain_sound.environment.y,terrain_sound.environment.w)
	var gearbox=beds[1]
	var gear := maxi(1,int(Model.value(car,"gear",1)))
	var straight_cut: bool=profile.gearbox in ["sequential","rally"]
	var moving := smoothstep(.8,14.0,speed)
	var transmitted: float=state.effort*.027+state.coast*(.024 if straight_cut else .014)
	if profile.electric: transmitted=state.effort*.013+state.coast*.018
	gearbox.gains[0]=moving*(.0012+transmitted)*profile.whine*(1.18 if camera_mode=="cockpit" else .62)
	# Differential follows the wheels. The selected gear pair follows the input shaft.
	gearbox.frequencies[0]=clampf(state.meshHz,30.0,4300.0)
	var pinion_teeth := 17+mini(gear,7)
	gearbox.input_mesh_hz=clampf(state.rpm*pinion_teeth/60.0,40.0,4800.0)
	gearbox.input_mesh_gain=0.0 if profile.electric else state.engagement*(.62 if straight_cut else .26)
	gearbox.gains[2]=moving*(.01+.034*state.effort+.024*state.coast)*profile.transfer*(1.0 if camera_mode=="cockpit" else .62)
	gearbox.frequencies[2]=155.0+state.rev*(495.0 if profile.electric else 255.0)
	var coolant := maxf(float(thermal.get("coolant",25.0)),float(thermal.get("inverter",25.0)))
	var fan := smoothstep(84.0,107.0,coolant)*float(setup.get("values",{}).get("fanDuty",70.0))*.01
	gearbox.gains[1]=fan*.027/(1.0+speed*.08)
	gearbox.frequencies[1]=520.0+600.0*fan
	var ambient=beds[2]
	var air_speed := speed
	if car is NativeVehicle:air_speed=(Vector3(car.vx,0.,car.vz)-air_sample).length()
	if camera_mode=="tv": air_speed=minf(air_speed,7.0)
	var wind_power := pow(clampf(air_speed/76.0,0.0,1.05),1.9)
	var gust := 0.84+0.12*sin(elapsed*0.31)+0.055*sin(elapsed*0.79+1.2)+0.025*sin(elapsed*1.63+0.4)
	ambient.gains[0]=.082*wind_power*gust*lerpf(.86,lerpf(.52,1.11,_open_window),_perspective)
	ambient.frequencies[0]=125.0+speed*3.7+24.0*gust
	ambient.gains[1]=wind_power*.037*lerpf(.81,lerpf(.14,.9,_open_window),_perspective)*gust
	ambient.gains[2]=ambient.gains[1]*.92
	ambient.frequencies[2]=500.0+speed*11.0
	ambient.rolling_pan=.58 if settings.audioOutput=="headphones" else .46
	ambient.frequencies[1]=260.0+speed*13.0+38.0*gust
	var track=Model.value(car,"track",null)
	var arc := float(Model.value(car,"surface",{}).get("s",Model.value(car,"audio_arc",100000.0)))
	var length := float(Model.value(track,"length",1000000.0))
	var theme := str(Model.value(track,"theme",""))
	if Model.value(car,"audio_room",false): theme="garage"
	var surface: Dictionary=Model.value(car,"surface",{})
	var bend := 0.0
	if track!=null and theme!="valley" and surface.get("index",-1)>=0 and int(surface.index)<track.radius.size():
		bend=1.0-smoothstep(48,283,float(track.radius[surface.index]))
	var perspective := lerpf(.29,.83,_open_window) if camera_mode=="cockpit" else 1.0
	var enabled := Model.mix_level(settings,"ambientVolume")>.001
	var width := 0.0 if settings.audioOutput=="mono" else 1.0
	_venue.update(theme,arc,length,speed,bend,race_state,width,perspective,enabled,_dt)
	var wind_mix := 0.0
	if track!=null and enabled:
		var air := smoothstep(0,81,air_speed)
		var base := .128 if theme=="mountain" else .039 if theme=="harbor" else .027
		wind_mix=(base+air*.42)*gust*perspective
		if camera_mode=="hood": wind_mix*=1.24
		_airflow=lerpf(_airflow,air,1.0-exp(-_dt*3.2))
		_wind.pitch_scale=.88+.35*_airflow
	_ambient_mix=lerpf(_ambient_mix,wind_mix,1.0-exp(-_dt*4.2))
	if wind_mix>.001 and not _wind.playing:
		if _wind.stream==null: _wind.stream=_ambience_loop("track-wind.ogg")
		if _wind.stream: _wind.play()
	if wind_mix<=.001 and _ambient_mix<.001: _wind.stop()
	_wind.volume_db=linear_to_db(maxf(.0001,_ambient_mix))
	_update_venue_ambience(theme,_venue.crowd,speed,_dt)

func _ambience_loop(file: String) -> AudioStreamOggVorbis:
	if file.is_empty(): return null
	var clip := load("res://assets/audio/environment/"+file) as AudioStreamOggVorbis
	if clip: clip.loop=true
	return clip

func _venue_loop(key: String) -> AudioStreamOggVorbis:
	return _ambience_loop(Model.field_bank().get("ambience",{}).get(key,{}).get("file",""))

# Resolve this circuit's streams while the loading card is visible.
# Playback, volume and perspective are still controlled by the live mix.
func prepare_ambience(theme: String) -> void:
	if theme=="valley" and not terrain_sound:
		terrain_sound=TerrainSound.new()
		terrain_sound.install(self,bus_names,_venue_loop("forest"),_venue_loop("mountain"))
		terrain_sound.suspend(paused or _focus_suspended or settings.master<=.00001)
	_venue.prepare(theme)
	_ambience_id = "forest" if theme=="park" else theme
	_wind.stream = _ambience_loop("track-wind.ogg")
	_venue_ambience.stream = _venue_loop(_ambience_id)

func _update_venue_ambience(theme: String, stand_proximity: float, speed: float, dt: float) -> void:
	var key := "forest" if theme=="park" else theme
	var enabled := Model.mix_level(settings,"ambientVolume")>.001
	var perspective := lerpf(.45,.88,_open_window) if camera_mode=="cockpit" else 1.0
	var level := float({"mountain":.32,"harbor":.46,"forest":.16}.get(key,0.0))
	if theme=="park": level*=1.0-.86*stand_proximity
	var exposure := perspective / (1.0+speed*(.016 if camera_mode!="tv" else .003))
	if key != _ambience_id:
		_venue_ambience.stop()
		_venue_ambience.stream=null
		_venue_ambience.volume_db=-80
		_ambience_id=key
	_mix_venue_layer(_venue_ambience,key,level*exposure if enabled else 0.0, dt)

func _mix_venue_layer(player: AudioStreamPlayer, key: String, target: float, dt: float) -> void:
	var gain := lerpf(db_to_linear(player.volume_db),target,1.0-exp(-3.5*dt))
	if target>.001 and not player.playing:
		if not player.stream: player.stream=_venue_loop(key)
		if not player.stream: return
		player.play()
	elif target<=.001 and gain<.001 and player.playing:
		player.stop()
	player.volume_db=linear_to_db(maxf(.0001,gain))

var _starting := false

func _transients(car, dt: float) -> void:
	var gear := int(Model.value(car,"gear",1))
	var throttle := float(Model.value(car,"throttle",0.0))
	var profile: Dictionary=voices[0].profile
	var starting:bool=car is NativeVehicle and car.crank_left>0.
	if starting and not _starting:
		_play_event("ignition:"+voices[0].profile_id,"engineVolume",.82)
	_starting=starting
	if _start_pending:
		if (not car is NativeVehicle or car.engine_running) and absf(float(Model.value(car,"speed",0.0)))<1.0 and voices[0].signal_state.rev<.1:
			_play_event("ignition:"+voices[0].profile_id,"engineVolume",.82)
		_start_pending=false
	if not profile.electric and (not car is NativeVehicle or car.engine_running):
		_update_shift(car, gear, profile)
		_throttle_release(throttle, voices[0].signal_state.rev, voices[0].boost, profile, dt)
		if Model.value(car,"over_rev",false) and float(Model.value(car,"power_cut",1.0))<0.2 and _limiter_cooldown<=0.0 and Model.value(car,"shift_flash",0.0)<=0.0 and profile.crackle>=.36:
			_limiter_cooldown=0.1
			_play_event("pop:"+voices[0].profile_id,"engineVolume",clampf(profile.crackle,.15,.85))
	var impact := 0. if car is NativeVehicle and car.dynamics.ready and not car.network_stock else float(Model.value(car,"wall_impact",0.0))
	if impact>.1 and impact>_impact_previous+.075 and _impact_cooldown<=0.0:
		_impact_cooldown=.14
		_play_impact("wall", impact, Model.value(car,"wall_contact",Vector3.ZERO))
	_impact_previous=impact
	var handbrake := bool(Model.value(car,"handbrake",false))
	if handbrake and not _previous_handbrake and camera_mode=="cockpit":
		_play_event("handbrake","gearboxVolume",.28)
	_previous_handbrake=handbrake
	var reverse := bool(Model.value(car,"reverse",false))
	if reverse!=_previous_reverse: _play_event("reverse","gearboxVolume",.45,1.11 if reverse else .91)
	_previous_reverse=reverse
	_previous_gear=gear
	_previous_throttle=throttle

func _throttle_release(throttle: float, rev: float, boost: float, profile: Dictionary, dt: float) -> void:
	# The pedal can cross from full load to overrun over several input frames.
	if throttle>=.62:
		_lift_remaining=.32
		_lift_boost=boost
		_lift_rev=rev
		return
	if _lift_remaining<=0.0: return
	_lift_remaining=maxf(0.0,_lift_remaining-dt)
	if throttle>.18 or _lift_remaining<=0.0: return
	var release := sqrt(_lift_remaining/.32)
	_lift_remaining=0.0
	var id_value: String=voices[0].profile_id
	if _lift_boost>.12 and _lift_rev>.34:
		var pressure := smoothstep(.08,.81,_lift_boost)
		_play_event("bov:"+id_value,"engineVolume",release*lerpf(.30,.87,pressure),lerpf(1.09,.90,pressure))
	if _lift_rev>.55 and _pop_cooldown<=0.0 and profile.crackle>=.36:
		_pop_cooldown=.2
		_play_event("pop:"+id_value,"engineVolume",release*profile.crackle*smoothstep(.44,.9,_lift_rev),lerpf(.91,1.08,_lift_rev))

func _update_shift(car, gear: int, profile: Dictionary) -> void:
	if Model.value(car, "reverse", false):
		_pending_shift=0
		return
	if _previous_gear>0 and gear!=_previous_gear:
		_pending_shift=gear
		_shift_direction=1 if gear>_previous_gear else -1
		_shift_load=_previous_throttle
	if _pending_shift!=gear: return
	var transition := Model.gearbox_transition(car, profile)
	if transition.progress < .78: return
	var direction := "up" if _shift_direction>0 else "down"
	var key: String=voices[0].profile_id+":"+direction
	if shift_waves.has(key):
		var speed := absf(float(Model.value(car, "speed", 0.0)))
		var effort := _shift_load*smoothstep(1.0, 23.0, speed)
		var perspective := 1.0 if camera_mode=="cockpit" else .27 if camera_mode=="hood" else .43
		if camera_mode=="tv": perspective *= voices[0].parameters.level
		var gain := perspective*lerpf(.40, .97, effort)
		beds[1].play_engagement(shift_waves[key], gain)
		last_event="shift:"+direction
	_pending_shift=0

func _scene_events(car,frame: Dictionary) -> void:
	var state := str(frame.get("state",""))
	var lights := int(frame.get("lights",0))
	if state=="countdown" and lights>_previous_lights:
		_play_event("countdown","uiVolume",.9,1.0+lights*.035)
	if state=="racing" and _race_state=="countdown": ui_event("go")
	var lap := int(Model.value(car,"lap",0))
	var best := float(Model.value(car,"best_lap",0.0))
	if lap>_previous_lap and _previous_lap>0:
		if best>0 and (_previous_best<=0 or best<_previous_best): _play_event("lap","uiVolume",1.0,1.18)
		else: ui_event("lap")
	_previous_best=best
	var invalid := bool(Model.value(car,"lap_invalid",false))
	if invalid and not _was_invalid: _play_event("error","uiVolume",.55)
	_was_invalid=invalid
	_previous_lap=lap
	_race_state=state
	_previous_lights=lights

func contact_event(strength: float, contact_position: Vector3 = Vector3.ZERO) -> void:
	if not race_active or _impact_cooldown>0.0 or strength<.08: return
	_impact_cooldown=.12
	_play_impact("contact", strength, contact_position)

func _play_impact(kind: String, strength: float, contact_position: Vector3,variation:=1.) -> void:
	if paused or _focus_suspended or not is_inside_tree(): return
	var id_value := kind
	if strength>=.23 and kind!="suspension": id_value="impact-barrier" if kind=="wall" else "impact-panel"
	var clip = event_cache.get(id_value,event_cache.get(kind))
	if clip==null: return
	last_event=kind
	var distance := contact_position.distance_to(_listener_position)
	var transfer: float=voices[0].profile.transfer if not voices[0].profile.is_empty() else .8
	var depth := 1.0 if camera_mode!="cockpit" else .43+.32*transfer
	var gain := clampf(strength*1.2,.07,1.0)*depth/(1.0+pow(distance/12.0,2.0))
	_impact_player.stop()
	_impact_player.global_position=contact_position
	_impact_player.stream=clip
	_impact_player.volume_db=linear_to_db(maxf(.0001,gain))
	var mass := float(configured_spec.get("powertrain",{}).get("mass",1400.0))
	_impact_player.pitch_scale=variation*lerpf(1.17,.91,clampf(strength,0.0,1.0))*clampf(pow(1400.0/mass,.22),.9,1.13)
	_impact_player.play()

func update_bench(frame: Dictionary,spec: Dictionary = {}) -> void:
	var selected := configured_spec if spec.is_empty() else spec
	if not _initialized or selected.get("id")!=configured_spec.get("id"): configure(selected,{})
	var profile: Dictionary=profiles.get(selected.get("id","aurora"),profiles.aurora)
	var actual_rpm := float(frame.get("actualRpm",frame.get("rpm",profile.idle)))
	var normalized: float = actual_rpm if actual_rpm<=1.2 else (actual_rpm-profile.idle)/maxf(1.0,profile.redline-profile.idle)
	var powertrain: Dictionary=frame.get("powertrain",selected.get("powertrain",{}))
	var speed := float(frame.get("speedKmh",frame.get("speed",0.0)))/3.6
	var sample := {"spec":selected,"powertrain":powertrain,"rpm":normalized,"throttle":float(frame.get("throttle",frame.get("load",0.0))),"speed":speed,"driven_wheel_speed":speed,"gear":frame.get("gear",1),"audio_free_rev":bool(frame.get("freeRev",false))}
	if profile.electric: sample.electric={"effort":frame.get("load",sample.throttle),"regenKw":frame.get("regenKw",0.0)}
	for key in ["track","surface","off_track","contact","kap_f","kap_r","af_rel","ar_rel","slip","drifting","brake","handbrake","power_cut","shift_flash","thermal","setup","audio_room","audio_arc"]:
		if frame.has(key): sample[key]=frame[key]
	update_vehicle(sample,[],float(frame.get("dt",1.0/60.0)))

func _process(dt: float) -> void:
	if not _initialized or paused or _focus_suspended or not race_active or settings.master<=.00001: return
	var started := Time.get_ticks_usec()
	# When a frame runs late, feed the emptiest queues first. A whole engine's
	# catch-up batch must not delay the first playable block of the other buses.
	# A device callback can free 2048 frames on all eight streams at once.
	# Share the refill across display frames while there is buffered sound.
	# If the queue is nearly empty, immediately restore a full callback.
	var budget := clampi(ceili(dt*RATE/BLOCK)+1,3,16)
	var deepest := 0
	for i in range(playbacks.size()):
		var missing: int=playbacks[i].get_frames_available()/BLOCK if playbacks[i]!=null else 0
		_blocks_due[i]=mini(missing,maxi(budget,missing-5))
		deepest=maxi(deepest,_blocks_due[i])
	# Independent channels are expensive on a full grid. Keep the queue
	# depths, per-stream block order and main-thread playback unchanged.
	var mixed:bool=deepest>0 and _batch and _batch.fill(_blocks_due)
	for remaining in range(deepest,0,-1):
		for i in range(playbacks.size()):
			if _blocks_due[i]>=remaining:
				var pcm:PackedVector2Array=_batch.take(i,remaining) if mixed else (voices[i].render_block() if i<5 else beds[i-5].render_block())
				playbacks[i].push_buffer(pcm)
	_dsp_samples+=1
	if _dsp_samples%30==0:
		var total_skips := 0
		for playback in playbacks:
			if playback!=null: total_skips+=playback.get_skips()
		skipped_frames=total_skips
		_last_peak_db=AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(bus_names.master),0)
	render_ms=lerpf(render_ms,(Time.get_ticks_usec()-started)/1000.0,0.07)
	if settings.audioQuality=="auto" and render_ms>1.2 and max_rivals>2:
		max_rivals=2
		for i in range(3,voices.size()): voices[i].quiet()
		active_rivals=mini(active_rivals,2)

func set_paused(value: bool) -> void:
	if paused==value: return
	paused=value
	# Pausing the stream preserves its phase and queued samples, as suspending the
	# original AudioContext does. It also avoids allocating replacement playbacks.
	for player in players: player.stream_paused=value or _focus_suspended or settings.master<=.00001
	if _venue: _venue.suspend(value or _focus_suspended)
	if terrain_sound:terrain_sound.suspend(value or _focus_suspended or settings.master<=.00001)
	if _wind: _wind.stream_paused=value or _focus_suspended
	if _venue_ambience: _venue_ambience.stream_paused=value or _focus_suspended
	# 3D playback is scheduled for a physics tick. Cancel pending starts as
	# well as live streams. The next update cues them at the current race time.
	if value: _stop_rival_tyres()
	if value and _impact_player: _impact_player.stop()
	if _slide:_slide.stream_paused=paused or _focus_suspended
	if value:
		for player in event_players:
			if player.bus!=bus_names.uiVolume: player.stop()

func _set_window_focus(focused: bool) -> void:
	_focus_suspended=not focused
	for player in players: player.stream_paused=paused or _focus_suspended or float(settings.get("master",1.0))<=.00001
	for player in event_players: player.stream_paused=_focus_suspended
	if _venue: _venue.suspend(paused or _focus_suspended)
	if terrain_sound:terrain_sound.suspend(paused or _focus_suspended or settings.master<=.00001)
	if _wind: _wind.stream_paused=paused or _focus_suspended
	if _venue_ambience: _venue_ambience.stream_paused=paused or _focus_suspended
	if _impact_player: _impact_player.stream_paused=paused or _focus_suspended
	if _slide:_slide.stream_paused=paused or _focus_suspended
	if _focus_suspended: _stop_rival_tyres()
	_listener_valid=false

func stop_all() -> void:
	contact_reset()
	race_active=false
	if _venue: _venue.stop()
	if terrain_sound:terrain_sound.stop()
	_airflow=0.0
	_ambient_mix=0.0
	if _wind: _wind.stop()
	if _venue_ambience: _venue_ambience.stop()
	if _impact_player: _impact_player.stop()
	_stop_rival_tyres()
	active_rivals=0
	for voice in voices: voice.quiet()
	for player in players: player.stop()
	for i in range(playbacks.size()): playbacks[i]=null
	for player in event_players: player.stop()
	for bed in beds:
		bed.gains.fill(0.0)
		bed.reset_tyres()
		bed.levels.fill(0.0)
		bed.engagement=PackedFloat32Array()
	_pending_shift=0
	_previous_gear=0
	_lift_remaining=0.0
	_ambience_id=""

func ui_event(kind: String) -> void:
	if not _initialized:
		_setup()
		apply_settings({})
	last_event=kind
	var selected := "go" if kind in ["start","go","countdown_5"] else "countdown" if kind.begins_with("countdown") else kind
	_play_event(selected,"impactVolume" if selected in ["contact","wall"] else "uiVolume")

func _prepare_profile_events(profile: Dictionary) -> void:
	var id_value := str(configured_spec.get("id","aurora"))
	for kind in ["bov","pop","ignition"]:
		var key: String = kind+":"+id_value
		if event_cache.has(key): continue
		if kind=="ignition" and Sound.VOICING.has(id_value):
			event_cache[key]=Sound.clip(id_value+"-start")
			continue
		var file: String = Model.field_bank().cars.get(id_value, {}).get(kind, "")
		var recorded := Model.field_stream(file)
		if recorded!=null:
			event_cache[key]=recorded
		elif kind!="ignition" and not profile.electric:
			event_cache[key]=_make_event(kind,profile)
	if profile.electric or shift_waves.has(id_value+":up"): return
	shift_waves[id_value+":up"]=_engagement_wave(profile, false)
	shift_waves[id_value+":down"]=_engagement_wave(profile, true)

func _engagement_wave(profile: Dictionary, downshift: bool) -> PackedFloat32Array:
	var character: Dictionary=Model.SHIFT_PROFILES.get(profile.gearbox, Model.SHIFT_PROFILES.road)
	var direction := "down" if downshift else "up"
	var take := Model.field_loop("selector-%s-%s"%[profile.gearbox,direction])
	var recording: PackedFloat32Array=take.get("samples",PackedFloat32Array())
	var samples := PackedFloat32Array()
	# A brief driveline reaction follows the selector. Its resonance and time
	# to settle depend on the linkage, direction and engine mounting.
	var duration: float=character.tail*(1.14 if downshift else 1.0)
	var knock_hz: float=(58.0+profile.bump*.24)*(1.12 if downshift else .95)
	samples.resize(maxi(recording.size(),ceili(RATE*duration*2.7)))
	# Soften the selector in a dual-clutch car. A sequential linkage transmits more contact noise.
	var level: float=(character.body+character.mesh)*lerpf(.72,1.05,profile.transfer)
	var high_cut := 1.0-exp(-TAU*(profile.shiftHz+profile.pipeHz)*1.45/RATE)
	var filtered := 0.0
	for i in range(samples.size()):
		var t := float(i)/RATE
		var d := maxf(0.0,t-.005)
		var pulse := (1.0-exp(-940*d))*exp(-d*2.36/duration)
		var shell := sin(TAU*knock_hz*d*(1.0-.12*d/duration))+.26*sin(TAU*knock_hz*d*2.84)
		var dry := recording[i] if i<recording.size() else 0.0
		filtered+=(dry-filtered)*high_cut
		samples[i]=filtered*level*1.72+shell*pulse*level*1.33
	return samples

func _play_event(key: String,bus_key: String,gain: float=1.0,pitch: float=1.0) -> void:
	if not event_cache.has(key) or not is_inside_tree() or _focus_suspended: return
	if paused and bus_key!="uiVolume": return
	last_event=key
	var selected: AudioStreamPlayer=event_players[0]
	for player in event_players:
		if not player.playing:
			selected=player
			break
		# When the pool is full, give the next cue to the oldest sound.
		if player.get_playback_position()>selected.get_playback_position(): selected=player
	selected.stop()
	selected.bus=bus_names[bus_key]
	selected.stream=event_cache[key]
	if bus_key=="engineVolume":
		if camera_mode=="cockpit":
			gain*=lerpf(.46,.86,_open_window)
		elif camera_mode=="tv" and not voices[0].parameters.is_empty():
			gain*=voices[0].parameters.level
	selected.volume_db=linear_to_db(maxf(.001,gain))
	selected.pitch_scale=pitch
	selected.play()

func _make_event(kind: String,profile: Dictionary) -> AudioStreamWAV:
	var preset: Array={"click":[.033,1120.0,.052,.025],"select":[.069,740.0,.057,.018],"back":[.054,370.0,.052,.024],"error":[.145,185.0,.071,.016],
		"countdown":[.15,740.0,.133,.008],"go":[.32,1108.73,.14,.012],"lap":[.29,554.36,.1,.011],"finish":[.72,369.99,.105,.009],
		"hold":[.077,294.0,.058,.021],"release":[.064,440.0,.064,.017],
		"respawn":[.25,369.99,.084,.018],"horn":[0.42,405.0,0.043,0.0],"wall":[0.35,96.0,0.3,0.3],"contact":[0.22,390.0,0.12,0.25],
		"suspension":[.12,74.0,.12,.16],"reverse":[.065,310.0,.065,.08],
		"bov":[0.27,float(profile.get("bovHz",3600.0)),0.0,0.095],"pop":[.17,float(profile.get("pipeHz",720.0)),.19,.25]}.get(kind,[0.03,620.0,0.03,0.02])
	var vent := kind=="bov"
	var afterfire := kind=="pop"
	var duration := float(preset[0])
	if vent: duration=clampf(float(profile.spoolOut)*1.12,.14,.38)
	var frames := int(duration*RATE)
	var air_low := 0.0
	var air_high := 0.0
	var offset := int(profile.get("pipeHz",0))*13
	var cue := kind in ["countdown","go","lap","finish","select","respawn","error","back","click","hold","release"]
	var second := .75 if kind in ["error","back"] else 1.5
	var flutter := 18.0+float(profile.get("turbo",0))*17.0
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in range(frames):
		var t := i/RATE
		var u := float(i)/maxi(1,frames-1)
		var envelope := minf(1.0,t/(.0017 if cue or afterfire else .006))*pow(1.0-u,2.0)
		var tone: float = sin(TAU*preset[1]*t*(1.0-.38*u if kind in ["wall","suspension","contact"] else 1.0))*preset[2]
		if kind=="horn": tone+=sin(TAU*480.0*t)*0.043+sin(TAU*810.0*t)*0.009
		var texture: float = noise[(i*7+offset)%noise.size()]
		if cue:
			# Shared F-sharp motif: a mechanical tick, the pad and a short
			# perfect fifth. A new lap and the finish resolve differently.
			texture*=exp(-t*210.0)
			tone*=.86+.14*cos(TAU*preset[1]*t)
			if kind not in ["countdown","click","hold"]:
				var d := maxf(0.0,t-duration*.23)
				tone+=preset[2]*sin(TAU*preset[1]*second*d)*minf(1,d*370)*.84
			if kind=="finish":
				tone+=preset[2]*sin(TAU*preset[1]*2.0*maxf(0,t-.27))*.96
		elif vent:
			# The pressure drop opens a noisy band which darkens as the valve closes.
			var center := float(profile.bovHz)*lerpf(1.0,.48,u)
			air_low+=(texture-air_low)*(1.0-exp(-TAU*center*.38/RATE))
			air_high+=(texture-air_high)*(1.0-exp(-TAU*center*1.7/RATE))
			var ripple: float= sin(TAU*flutter*t*(1.0-.34*u))*.28*profile.turbo
			texture=(air_high-air_low)*(3.7+ripple*4.4)
		elif afterfire:
			# A brief broadband pulse excites the exhaust, then the resonance dies away.
			var echo := maxf(0,t-.044-.027*profile.spoolOut)
			var secondary: float= (1.0-exp(-1200*echo))*exp(-100*echo)*profile.crackle
			var body: float=profile.pipeHz*.18
			tone=.24*sin(TAU*body*t)*exp(-t*51.0)+.16*secondary*sin(TAU*body*echo*.86)
			texture*=(exp(-t*128.0)+secondary)*2.4
		var sample := clampf((tone+texture*preset[3])*envelope,-0.95,0.95)
		pcm.encode_s16(i*2,int(sample*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=int(RATE)
	stream.stereo=false
	stream.data=pcm
	return stream

func finish_race() -> void:
	if _race_ended: return
	# A last vehicle update or a waiting online peer must not restart the mixer.
	_race_ended=true
	stop_all()
	_ambient_mix=0.0
	if _room: _room.wet=0.0

func set_bus_solo(bus: String) -> void:
	for key in Model.BUS_KEYS: _bus_mutes[key]=not bus.is_empty() and key!=bus
	apply_settings({})

func diagnostics(car = null) -> String:
	if not _initialized or voices[0].signal_state.is_empty(): return "Аудиодиагностика  ·  ожидание данных"
	var state: Dictionary=voices[0].signal_state
	var spec: Dictionary=Model.value(car,"spec",configured_spec)
	var setup: Dictionary=Model.value(car,"setup",{})
	var thermal: Dictionary=Model.value(car,"thermal",{})
	var wheels: Array[String]=[]
	for wheel in _contact.get("wheels",[]):
		wheels.append("%s %.0f%%"%[wheel.material,wheel.load*100.0])
	var temperatures := ("Мотор %.0f °C · инвертор %.0f °C"%[thermal.motor,thermal.inverter] if voices[0].profile.electric else
		"ОЖ %.0f °C · масло %.0f °C · тормоза %.0f °C"%[thermal.coolant,thermal.oil,thermal.brakes]) if thermal.has("brakes") else "Температуры —"
	var electric: bool=voices[0].profile.electric
	var sample_state := "Многослойная запись" if voices[0].has_field_bank and not electric else "Запись электромеханики + синтез" if voices[0].has_field_bank else "Синтез"
	var layers: String="%s · мотор %.2f · инвертор %.2f · рекуперация %.0f%%"%[sample_state,voices[0].parameters.exhaust_gain,voices[0].parameters.intake_gain,state.coast*100.0] if electric else "%s · впуск %.2f · выпуск %.2f · наддув %.2f"%[sample_state,voices[0].parameters.intake_gain,voices[0].parameters.exhaust_gain,voices[0].boost]
	var gear := "R" if Model.value(car,"reverse",false) else "D" if electric else str(Model.value(car,"gear",1))
	var event_label := str({"ignition":"Запуск","shift":"Смена передачи","reverse":"Задний ход","bov":"Сброс наддува","pop":"Выхлоп","lap":"Круг","go":"Старт","finish":"Финиш","countdown":"Стартовые огни","wall":"Ограждение","contact":"Касание машин","suspension":"Подвеска","handbrake":"Ручник","error":"Предупреждение","click":"Нажатие","select":"Выбор"}.get(last_event.get_slice(":",0),"—"))
	if last_event=="shift:up": event_label="Переключение вверх"
	if last_event=="shift:down": event_label="Переключение вниз"
	if _pending_shift>0: event_label="Разрыв тяги при переключении"
	return "\n".join([
		"%s · %s"%[spec.get("name","MOTERRAIN"),voices[0].profile.layout],
		"%d об/мин · газ %.0f%% · нагрузка %.0f%% · %.0f Н·м"%[state.rpm,state.throttle*100,state.load*100,state.torque],
		"Передача %s · %.0f км/ч · %s"%[gear,absf(float(Model.value(car,"speed")))*3.6,setup.get("compound","—")],
		"Проскальзывание осей %.2f / %.2f · увод %.1f° / %.1f°"%[Model.value(car,"kap_f"),Model.value(car,"kap_r"),rad_to_deg(Model.value(car,"af_rel")),rad_to_deg(Model.value(car,"ar_rel"))],
		"ЛП / ПП / ЛЗ / ПЗ   "+" · ".join(wheels),temperatures,
		layers,
		"Машины %d · микс %.1f дБ · синтез %.2f мс/кадр · пропуски %d"%[active_rivals+1,_last_peak_db,render_ms,skipped_frames],
		"Последнее событие   "+event_label
	])

func debug_render_finite(frames: int = 512) -> bool:
	if not _initialized: return false
	for _block in range(maxi(1,int(ceil(frames/256.0)))):
		for source in voices+beds:
			var buffer: PackedVector2Array=source.render_block()
			for sample in buffer:
				if not sample.is_finite() or absf(sample.x)>1.0 or absf(sample.y)>1.0: return false
	return true

func _exit_tree() -> void:
	stop_all()
	for key in bus_names:
		var index := AudioServer.get_bus_index(bus_names[key])
		if index>0: AudioServer.remove_bus(index)
	var track_index := AudioServer.get_bus_index(_track_bus)
	if track_index>0: AudioServer.remove_bus(track_index)
