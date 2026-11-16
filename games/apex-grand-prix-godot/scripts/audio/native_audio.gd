class_name NativeAudio
extends Node

const Model = preload("res://scripts/audio/native_audio_model.gd")
const Voice = preload("res://scripts/audio/native_audio_voice.gd")
const Bed = preload("res://scripts/audio/native_audio_bed.gd")
const RATE := 22050.0
const BLOCK := 256
var profiles: Dictionary = {}
var settings: Dictionary = {}
var bus_names: Dictionary = {}
var bus_indices: Dictionary = {}
var voices: Array = []
var players: Array[AudioStreamPlayer] = []
var playbacks: Array = []
var beds: Array = []
var event_players: Array[AudioStreamPlayer] = []
var event_cache: Dictionary = {}
var noise := PackedFloat32Array()
var active_rivals := 0
var max_rivals := 4
var paused := false
var race_active := false
var last_event := ""
var camera_mode := "chase"
var elapsed := 0.0
var render_ms := 0.0
var configured_spec: Dictionary = {}
var _raw_settings := {}
var _initialized := false
var _previous_gear := 0
var _previous_throttle := 0.0
var _previous_rpm := 0.0
var _impact_cooldown := 0.0
var _pop_cooldown := 0.0
var _limiter_cooldown := 0.0
var _nearest: Array = [null,null,null,null]
var _distances := PackedFloat32Array([INF,INF,INF,INF])
var _compressor: AudioEffectCompressor
var _stereo: AudioEffectStereoEnhance

func _ready() -> void:
	process_priority=-40
	if _initialized: _start_players()

func configure(car_spec: Dictionary,audio_settings: Dictionary = {}) -> void:
	configured_spec=car_spec
	if not _initialized: _setup()
	apply_settings(audio_settings)
	voices[0].configure(str(car_spec.get("id","aurora")))
	_previous_gear=0
	_prepare_profile_events(voices[0].profile)

func _setup() -> void:
	var data := Model.load_library()
	profiles=data.profiles
	# Decode every small shared bank during configuration. Voice switches later
	# only select cached arrays; no disk access or waveform construction in play.
	for id_value in profiles: Model.wave_bank(id_value)
	for path in data.clips: Model.clip(path)
	noise.resize(65536)
	var rng := RandomNumberGenerator.new()
	rng.seed=918271
	var pink := 0.0
	for i in range(noise.size()):
		pink=pink*0.93+rng.randf_range(-1.0,1.0)*0.07
		noise[i]=pink*2.8
	_make_buses()
	for i in range(5):
		voices.append(Voice.new())
		_add_generator("engineVolume" if i==0 else "rivalVolume")
	for kind in ["road","gearbox","ambient"]:
		beds.append(Bed.new(kind,noise))
		_add_generator({"road":"roadVolume","gearbox":"gearboxVolume","ambient":"ambientVolume"}[kind])
	var scrub := Model.clip("assets/audio/tyres/scrub.wav")
	var slide := Model.clip("assets/audio/tyres/slide.wav")
	beds[0].scrub=scrub.samples
	beds[0].slide=slide.samples
	beds[0].scrub_rate=scrub.sample_rate
	beds[0].slide_rate=slide.sample_rate
	beds[0].tyre_phases=PackedFloat64Array([scrub.loop_start+(scrub.samples.size()-scrub.loop_start)*0.37,slide.loop_start+(slide.samples.size()-slide.loop_start)*0.37])
	for _i in range(4):
		var player := AudioStreamPlayer.new()
		player.bus=bus_names.uiVolume
		add_child(player)
		event_players.append(player)
	for kind in ["click","back","select","error","countdown","go","lap","finish","respawn","horn","contact","wall"]:
		event_cache[kind]=_make_event(kind,{})
	_initialized=true
	if is_inside_tree(): _start_players()

func _make_buses() -> void:
	var suffix := str(get_instance_id())
	for key in ["master"]+Model.BUS_KEYS:
		var name_value: String = "APEX_"+key+"_"+suffix
		AudioServer.add_bus()
		var index := AudioServer.bus_count-1
		AudioServer.set_bus_name(index,name_value)
		bus_names[key]=name_value
		bus_indices[key]=index
		AudioServer.set_bus_send(index,"Master" if key=="master" else bus_names.master)
	_compressor=AudioEffectCompressor.new()
	_compressor.attack_us=12000.0
	_compressor.release_ms=240.0
	AudioServer.add_bus_effect(bus_indices.master,_compressor)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db=-0.5
	limiter.threshold_db=-1.0
	AudioServer.add_bus_effect(bus_indices.master,limiter)
	_stereo=AudioEffectStereoEnhance.new()
	_stereo.surround=0.0
	_stereo.time_pullout_ms=0.0
	AudioServer.add_bus_effect(bus_indices.master,_stereo)

func _add_generator(bus_key: String) -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate=RATE
	generator.buffer_length=0.12
	var player := AudioStreamPlayer.new()
	player.stream=generator
	player.bus=bus_names[bus_key]
	add_child(player)
	players.append(player)
	playbacks.append(null)

func _start_players() -> void:
	for i in range(players.size()):
		if not players[i].playing: players[i].play()
		playbacks[i]=players[i].get_stream_playback()
		players[i].stream_paused=paused

func apply_settings(raw: Dictionary) -> void:
	var incoming := raw.duplicate()
	for key in Model.ALIASES:
		if incoming.has(Model.ALIASES[key]) and not incoming.has(key): incoming[key]=incoming[Model.ALIASES[key]]
	_raw_settings.merge(incoming,true)
	settings=Model.normalize_settings(_raw_settings)
	camera_mode=str(settings.camera)
	max_rivals=int({"low":1,"medium":2,"high":4,"auto":4}[settings.audioQuality])
	if settings.audioQuality=="auto" and OS.get_processor_count()<=4: max_rivals=2
	if not _initialized: return
	for key in bus_names:
		var level := float(settings.master) if key=="master" else Model.mix_level(settings,key)
		var index := AudioServer.get_bus_index(bus_names[key])
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(0.00001,level)))
		AudioServer.set_bus_mute(index,level<=0.00001)
	var night: bool=settings.audioRange=="night"
	_compressor.threshold=-24.0 if night else -16.0 if settings.audioRange=="dynamic" else -10.0
	_compressor.ratio=7.0 if night else 4.0 if settings.audioRange=="dynamic" else 2.5
	_stereo.pan_pullout=0.0 if settings.audioOutput=="mono" else 1.0
	for bed in beds: bed.mono=settings.audioOutput=="mono"
	for i in range(max_rivals+1,voices.size()): voices[i].quiet()
	active_rivals=mini(active_rivals,max_rivals)

func update_vehicle(player,others: Array,dt: float) -> void:
	if player==null or not is_finite(dt) or dt<=0.0: return
	if not _initialized: configure(Model.value(player,"spec",{}),{})
	if paused: return
	if not race_active:
		race_active=true
		if is_inside_tree(): _start_players()
	elapsed+=dt
	_impact_cooldown=maxf(0.0,_impact_cooldown-dt)
	_pop_cooldown=maxf(0.0,_pop_cooldown-dt)
	_limiter_cooldown=maxf(0.0,_limiter_cooldown-dt)
	var cabin := camera_mode=="cockpit"
	var mode_tone: Dictionary={"chase":{"level":1.0,"lp":7200.0,"rear":0.95},"cockpit":{"level":0.91,"lp":2800.0,"rear":0.42},"hood":{"level":0.95,"lp":8200.0,"rear":0.1},"tv":{"level":0.8,"lp":5200.0,"rear":0.7}}.get(camera_mode,{"level":1.0,"lp":7200.0,"rear":0.95})
	mode_tone.time=elapsed
	mode_tone.pan=0.0
	voices[0].set_vehicle(player,mode_tone,dt)
	if cabin: voices[0].parameters.lp=voices[0].profile.cabin
	_select_rivals(player,others,dt)
	_update_beds(player,dt)
	_transients(player)

func _select_rivals(player,others: Array,dt: float) -> void:
	_nearest.fill(null)
	_distances.fill(INF)
	var limit := max_rivals if Model.mix_level(settings,"rivalVolume")>0.001 else 0
	var radius := 125.0 if limit>2 else 90.0 if limit>1 else 58.0
	var origin: Vector3=Model.value(player,"pos",Vector3.ZERO)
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
	for i in range(4):
		var voice=voices[i+1]
		var rival=_nearest[i]
		if rival==null or i>=limit:
			voice.quiet()
			continue
		active_rivals+=1
		voice.target_car=weakref(rival)
		var delta: Vector3=Model.value(rival,"pos",origin)-origin
		var distance := maxf(1.0,Vector2(delta.x,delta.z).length())
		var right: Vector3=Model.value(player,"right",Vector3(-1,0,0))
		var forward: Vector3=Model.value(player,"forward",Vector3(0,0,1))
		var side := (delta.x*right.x+delta.z*right.z)/distance
		var behind := delta.dot(forward)<0.0
		var closing := -((float(Model.value(rival,"vx",0.0))-float(Model.value(player,"vx",0.0)))*delta.x+(float(Model.value(rival,"vz",0.0))-float(Model.value(player,"vz",0.0)))*delta.z)/distance
		var facing: Vector3=Model.value(rival,"forward",Vector3(0,0,1))
		var pan := 0.0 if settings.audioOutput=="mono" else clampf(side*(1.0 if settings.audioOutput=="headphones" else 0.7),-0.95,0.95)
		voice.set_vehicle(rival,{"time":elapsed,"dop":clampf(343.0/(343.0-closing*0.75),0.86,1.17),"lp":clampf((2950.0 if camera_mode=="cockpit" else 7700.0)-distance*31.0-(450.0 if behind else 0.0),850.0,7600.0),
			"level":0.76/(1.0+pow(distance/12.0,2.0))*(0.62 if camera_mode=="cockpit" else 1.0)*(0.8 if behind else 1.0),"rear":clampf(0.5+(delta.x*facing.x+delta.z*facing.z)/distance*0.5,0.0,1.0),
			"intake":distance<32.0 and limit>1,"recordings":distance<26.0 and limit>1,"pan":pan},dt)

func _update_beds(car,_dt: float) -> void:
	var speed := absf(float(Model.value(car,"speed",0.0)))
	var contact := Model.contact_mix(car)
	var state: Dictionary=voices[0].signal_state
	var profile: Dictionary=voices[0].profile
	var cabin: float = 0.72+0.19*profile.transfer if camera_mode=="cockpit" else 1.0
	var road=beds[0]
	road.gains[0]=minf(0.045,pow(speed/44.0,1.5)*0.024)*contact.road*cabin
	road.frequencies[0]=145.0+speed*3.0+clampf(absf(float(Model.value(car,"last_lat_accel",0.0)))/3.4,0.0,1.0)*28.0+contact.rough*160.0
	road.gains[1]=contact.runoff*clampf(speed/32.0,0.0,1.0)*0.079*cabin
	road.frequencies[1]=175.0+speed*10.0
	road.gains[2]=contact.kerb*clampf(speed/24.0,0.0,1.0)*(0.045+0.022*sin(float(Model.value(car,"surface",{}).get("s",0.0))*6.0))*cabin
	road.frequencies[2]=105.0+speed*6.0
	road.gains[3]=pow(float(Model.value(car,"brake",0.0)),2.0)*clampf(speed/23.0,0.0,1.0)*0.008*cabin
	road.frequencies[3]=1100.0+speed*18.0
	var slips := Model.tyre_slip_levels(car)
	var spec: Dictionary=Model.value(car,"spec",{})
	var setup: Dictionary=Model.value(car,"setup",{})
	var temperatures: Array=Model.value(car,"tyre_temp",[65.0,65.0])
	var wear: Array=Model.value(car,"tyre_wear",[0.0,0.0])
	var contacts: Array=Model.value(car,"contact",[1.0,1.0])
	var optimum := float({"road":55.0,"sport":65.0,"soft":80.0,"hard":85.0}.get(setup.get("compound","sport"),65.0))
	for i in range(2):
		var thermal := minf(0.16,absf(temperatures[i]-optimum)*0.0025)
		var pressure := float(setup.get("values",{}).get("pressureF" if i==0 else "pressureR",28.0))
		var response: float=contacts[i]*(1.0-thermal*0.7+wear[i]*0.12)
		var tone: float=float(Model.TYRE_TONE.get(spec.get("id","aurora"),0.0))+(pressure-28.0)*0.004+wear[i]*0.022+thermal*0.08+(0.025 if i==0 else 0.0)
		var level: float = (slips.x*0.68 if i==0 else slips.y)*(contact.road+contact.kerb*0.6)*response
		road.tyre_gains[i]=pow(maxf(0.0,level),0.7)*0.44*(0.64 if camera_mode=="cockpit" else 0.68 if camera_mode=="tv" else 1.0)
		road.tyre_rates[i]=0.92+minf(speed/90.0,1.0)*0.14+level*0.025+tone
	var gearbox=beds[1]
	gearbox.gains[0]=clampf(speed/13.0,0.0,1.0)*(0.0018+state.effort*0.013+state.coast*0.004)*profile.whine*(1.18 if camera_mode=="cockpit" else 0.75)
	gearbox.frequencies[0]=clampf(state.meshHz,48.0,4600.0)
	var ambient=beds[2]
	var wind_power := pow(clampf(speed/76.0,0.0,1.05),1.9)
	var gust := 0.84+0.12*sin(elapsed*0.31)+0.055*sin(elapsed*0.79+1.2)+0.025*sin(elapsed*1.63+0.4)
	ambient.gains[0]=0.03*wind_power*gust*(0.96 if camera_mode=="cockpit" else 0.76)
	ambient.frequencies[0]=125.0+speed*3.7+24.0*gust
	ambient.gains[1]=wind_power*0.009*(0.14 if camera_mode=="cockpit" else 0.71)*gust
	ambient.frequencies[1]=260.0+speed*13.0+38.0*gust
	var track=Model.value(car,"track",null)
	var arc := float(Model.value(car,"surface",{}).get("s",100000.0))
	var near := minf(arc,maxf(0.0,float(Model.value(track,"length",1000000.0))-arc))
	var crowd := clampf(1.0-near/190.0,0.0,1.0) if str(Model.value(track,"theme",""))=="park" else 0.0
	ambient.gains[2]=crowd*(0.78+0.16*sin(elapsed*0.83)+0.06*sin(elapsed*2.1+0.7))*0.014*(0.4 if camera_mode=="cockpit" else 1.0)
	ambient.frequencies[2]=760.0+95.0*sin(elapsed*0.37)

func _transients(car) -> void:
	var gear := int(Model.value(car,"gear",1))
	var throttle := float(Model.value(car,"throttle",0.0))
	var rpm := float(Model.value(car,"rpm",0.0))
	var profile: Dictionary=voices[0].profile
	if not profile.electric:
		if _previous_gear>0 and gear!=_previous_gear: _play_event("shift:"+voices[0].profile_id,"gearboxVolume")
		if _previous_throttle>0.55 and throttle<0.18 and _previous_rpm>0.42 and voices[0].boost>0.25: _play_event("bov:"+voices[0].profile_id,"engineVolume")
		if _previous_throttle>0.6 and throttle<0.1 and _previous_rpm>0.55 and _pop_cooldown<=0.0:
			_pop_cooldown=0.12
			_play_event("pop:"+voices[0].profile_id,"engineVolume")
		if Model.value(car,"over_rev",false) and float(Model.value(car,"power_cut",1.0))<0.2 and _limiter_cooldown<=0.0:
			_limiter_cooldown=0.1
			_play_event("pop:"+voices[0].profile_id,"engineVolume")
	if float(Model.value(car,"impact",0.0))>0.4 and _impact_cooldown<=0.0:
		_impact_cooldown=0.14
		_play_event("wall","impactVolume")
	_previous_gear=gear
	_previous_throttle=throttle
	_previous_rpm=rpm

func update_bench(frame: Dictionary,spec: Dictionary = {}) -> void:
	var selected := configured_spec if spec.is_empty() else spec
	if not _initialized: configure(selected,{})
	var profile: Dictionary=profiles.get(selected.get("id","aurora"),profiles.aurora)
	var actual_rpm := float(frame.get("actualRpm",frame.get("rpm",profile.idle)))
	var normalized: float = actual_rpm if actual_rpm<=1.2 else (actual_rpm-profile.idle)/maxf(1.0,profile.redline-profile.idle)
	var powertrain: Dictionary=frame.get("powertrain",selected.get("powertrain",{}))
	var speed := float(frame.get("speedKmh",frame.get("speed",0.0)))/3.6
	var sample := {"spec":selected,"powertrain":powertrain,"rpm":normalized,"throttle":float(frame.get("throttle",frame.get("load",0.0))),"speed":speed,"driven_wheel_speed":speed,"gear":frame.get("gear",1),"audio_free_rev":bool(frame.get("freeRev",false))}
	if profile.electric: sample.electric={"effort":frame.get("load",sample.throttle),"regenKw":frame.get("regenKw",0.0)}
	update_vehicle(sample,[],1.0/60.0)

func _process(_dt: float) -> void:
	if not _initialized or paused or not race_active or settings.get("master",0.0)<=0.00001: return
	var started := Time.get_ticks_usec()
	for i in range(players.size()):
		var playback=playbacks[i]
		if playback==null: continue
		var blocks := mini(12,int(playback.get_frames_available()/BLOCK))
		for _block in range(blocks): playback.push_buffer(voices[i].render_block() if i<5 else beds[i-5].render_block())
	render_ms=lerpf(render_ms,(Time.get_ticks_usec()-started)/1000.0,0.07)
	if settings.audioQuality=="auto" and render_ms>1.2 and max_rivals>2:
		max_rivals=2
		for i in range(3,voices.size()): voices[i].quiet()
		active_rivals=mini(active_rivals,2)

func set_paused(value: bool) -> void:
	paused=value
	# Pausing the stream preserves its phase and queued samples, as suspending the
	# original AudioContext does. It also avoids allocating replacement playbacks.
	for player in players: player.stream_paused=value

func stop_all() -> void:
	race_active=false
	active_rivals=0
	for voice in voices: voice.quiet()
	for player in players: player.stop()
	for i in range(playbacks.size()): playbacks[i]=null
	for player in event_players: player.stop()
	for bed in beds:
		bed.gains.fill(0.0)
		bed.tyre_gains.fill(0.0)

func ui_event(kind: String) -> void:
	if not _initialized:
		_setup()
		apply_settings({})
	last_event=kind
	var selected := "go" if kind in ["start","go","countdown_5"] else "countdown" if kind.begins_with("countdown") else kind
	_play_event(selected,"impactVolume" if selected in ["contact","wall"] else "uiVolume")

func _prepare_profile_events(profile: Dictionary) -> void:
	var id_value := str(configured_spec.get("id","aurora"))
	for kind in ["shift","bov","pop"]:
		var key: String = kind+":"+id_value
		if not event_cache.has(key): event_cache[key]=_make_event(kind,profile)

func _play_event(key: String,bus_key: String) -> void:
	if not event_cache.has(key) or not is_inside_tree(): return
	var selected: AudioStreamPlayer=event_players[0]
	for player in event_players:
		if not player.playing: selected=player; break
	selected.stop()
	selected.bus=bus_names[bus_key]
	selected.stream=event_cache[key]
	selected.play()

func _make_event(kind: String,profile: Dictionary) -> AudioStreamWAV:
	var preset: Array={"click":[0.016,2350.0,0.035,0.0],"select":[0.022,1500.0,0.03,0.0],"back":[0.04,150.0,0.025,0.024],"error":[0.08,88.0,0.04,0.05],
		"countdown":[0.16,828.0,0.055,0.015],"go":[0.3,1040.0,0.085,0.02],"lap":[0.24,620.0,0.036,0.02],"finish":[0.64,420.0,0.055,0.025],
		"respawn":[0.3,440.0,0.075,0.06],"horn":[0.42,405.0,0.043,0.0],"wall":[0.35,96.0,0.3,0.3],"contact":[0.22,390.0,0.12,0.25],
		"shift":[0.07,150.0,0.16,0.16],"bov":[0.27,float(profile.get("bovHz",3600.0)),0.0,0.095],"pop":[0.07,float(profile.get("pipeHz",720.0)),0.07,0.18]}.get(kind,[0.03,620.0,0.03,0.02])
	var frames := int(preset[0]*RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in range(frames):
		var t := i/RATE
		var u := float(i)/maxi(1,frames-1)
		var envelope := minf(1.0,t/0.008)*pow(1.0-u,2.0)
		var tone: float = sin(TAU*preset[1]*t+(u*u*30.0 if kind in ["lap","finish","respawn"] else 0.0))*preset[2]
		if kind=="horn": tone+=sin(TAU*480.0*t)*0.043+sin(TAU*810.0*t)*0.009
		var sample := clampf((tone+noise[(i*7)%noise.size()]*preset[3])*envelope,-0.95,0.95)
		pcm.encode_s16(i*2,int(sample*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=int(RATE)
	stream.stereo=false
	stream.data=pcm
	return stream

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
