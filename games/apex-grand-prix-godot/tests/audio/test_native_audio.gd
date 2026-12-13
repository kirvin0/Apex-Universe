extends SceneTree
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/audio/native_audio.gd"):
		push_error("Native source-profile audio is missing")
		quit(1)
		return
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		failures.append(message)
		push_error(message)

func run() -> void:
	var Audio=load("res://scripts/audio/native_audio.gd")
	var Model=load("res://scripts/audio/native_audio_model.gd")
	var Race=load("res://scripts/driving/native_race.gd")
	if not Audio.can_instantiate() or not Model.can_instantiate():
		quit(1)
		return
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var library: Dictionary=Model.load_library()
	for fixture in library.fixtures:
		var spec: Dictionary={}
		for entry in catalog.cars:
			if entry.id==fixture.car: spec=entry
		var car := {"spec":spec,"powertrain":spec.powertrain,"rpm":fixture.rev,"throttle":0.7,"power_cut":1.0,"driven_wheel_speed":32.0,"speed":30.0,"shift_flash":0.0}
		if spec.id=="volt": car.electric={"effort":0.65,"regenKw":0.0}
		var state: Dictionary=Model.engine_state(car,library.profiles[spec.id])
		for key in fixture.state:
			check(absf(float(state[key])-float(fixture.state[key]))<0.000001,"%s rev%.1f %s matches source engineState"%[spec.id,fixture.rev,key])
	var audio=Audio.new()
	root.add_child(audio)
	audio.configure(catalog.cars[0],{"master":0.7,"engine":0.8,"tyres":0.6,"ui":0.4,"audioQuality":"high"})
	audio.prepare_ambience("park")
	var forest_stream = audio._venue_ambience.stream
	check(forest_stream is AudioStreamOggVorbis and forest_stream.loop and audio._wind.stream is AudioStreamOggVorbis and audio._wind.stream.loop,
		"The circuit and wind loops are ready before the first race frame")
	check(not audio._wind.playing and not audio._venue_ambience.playing,"Loading the grid does not start ambience")
	check(audio.bus_names.size()==8,"Audio owns seven source buses and an independent master")
	check(absf(audio.settings.master-0.7)<0.00001 and absf(audio.settings.engineVolume-0.8)<0.00001,"Native volume aliases map to source bus controls")
	check(audio.profiles.size()==10,"Every car retains its own original acoustic profile")
	var race=Race.create(catalog.cars[0],catalog.tracks[0],{"opponents":8,"skip_countdown":true})
	for i in range(race.cars.size()):
		race.cars[i].pos=race.player.pos+Vector3(i*3.0,0.0,4.0)
		race.cars[i].rpm=0.55
		race.cars[i].throttle=0.8
		race.cars[i].driven_wheel_speed=20.0
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.active_rivals<=4,"High quality bounds rival voices at four")
	check(audio.debug_render_finite(512),"All generated stereo buffers contain finite bounded samples")
	var close_rival = race.cars[1]
	close_rival.vz=26.0
	close_rival.refresh_frames()
	close_rival.kap_r=.7
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio._rival_tyres.size()==4 and audio._rival_tyres.all(func(layer):return layer.playing and layer.global_position.is_equal_approx(close_rival.pos)),"Nearby rival slip uses the spatial tyre bank")
	check(audio._rival_levels.z>audio._rival_levels.y,"Nearby opponent is spinning the rear wheels")
	audio.set_paused(true)
	check(audio._rival_tyres.all(func(layer):return not layer.playing),"Pause cancels all rival tyre layers, including pending starts")
	audio.set_paused(false)
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio._rival_tyres.all(func(layer):return layer.playing),"Audible sliding opponents resume with the race")
	audio._set_window_focus(false)
	check(audio._rival_tyres.all(func(layer):return not layer.playing),"Switching apps silences the spatial tyres")
	audio._set_window_focus(true)
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	audio.apply_settings({"tyres":0.0})
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio._rival_tyres.all(func(layer):return not layer.playing),"Road mute also silences the rival tyre sources")
	audio.apply_settings({"tyres":.6})
	close_rival.kap_r=0.0
	var wet_contact: Dictionary=Model.contact_mix({"contact":[0.0,1.0],"off_track":1.0})
	check(wet_contact.road==0.0 and is_equal_approx(wet_contact.runoff,.5), "Missing front contact does not amplify the remaining axle")
	check(wet_contact.wheels.size()==4 and wet_contact.wheels[0].load==0.0 and wet_contact.wheels[3].load>0.0,"Contact has four independent positions and correct axle lift")
	var cornering: Dictionary=Model.contact_mix({"wheel_load_ratio":[1.45,.55,1.3,.7],"contact":[1.0,0.5]})
	check(is_equal_approx(cornering.wheels[0].load,1.45) and is_equal_approx(cornering.wheels[3].load,.35),"Wheel sound follows physical corner load and the axle contact fraction")
	var left: Vector3=Model.spatial(Vector3(-8,0,4),Vector3(12,0,-6),Vector3.RIGHT,10.0)
	var right: Vector3=Model.spatial(Vector3(8,0,4),Vector3(12,0,6),Vector3.RIGHT,10.0)
	check(left.y<0.0 and right.y>0.0 and left.z>1.0 and right.z<1.0,"Passing sound pans and Doppler changes sign")
	var low_load: Dictionary=Model.engine_state({"spec":catalog.cars[0],"driveline_torque_nm":35.0,"powertrain":catalog.cars[0].powertrain,"throttle":1.0,"rpm":.5,"speed":20.0},audio.voices[0].profile)
	check(low_load.torque==35.0 and low_load.load<.25,"Full pedal retains actual torque cut in engine mix")
	race.player.thermal.coolant=109.0
	race.player.kap_f=.42
	race.player.kap_r=.58
	race.player.contact=[0.0,1.0]
	race.player.vx=0
	race.player.vz=22
	race.player.speed=22
	race.player.surface={}
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.beds[0].tyre_gains[0]==0.0 and audio.beds[0].tyre_gains[2]>0.0,"Loaded rear can squeal while airborne front is quiet")
	var rates: PackedFloat32Array = audio.beds[0].tyre_rates.duplicate()
	race.player.wheel_tyre_pressure[2]+=5.0
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(is_equal_approx(float(audio.beds[0].tyre_rates[2]-rates[2]),0.02) and is_equal_approx(audio.beds[0].tyre_rates[3],rates[3]),"Gauge pressure changes the pitch of its own wheel")
	check(audio.beds[1].gains[1]>0.0,"Heat requests a cooling fan layer")
	check(audio._venue_ambience.playing and audio._ambience_id=="forest","Park ambience selects the natural trackside bed")
	check(audio._venue_ambience.stream == forest_stream,"Race playback keeps the preloaded circuit loop")
	check(audio.beds[0].tyre_samples.size()==9*22050 and audio.Tyres.clips.all(func(clip):return clip.loop_end==9*22050 and clip.loop_begin==0),"Tyre friction beds share the same circular grid")
	check(not Model.field_bank().ambience.has("grandstand"),"Venue bank excludes the spoken crowd loop")
	check(AudioServer.get_bus_send(audio.bus_indices.engineVolume)==audio._track_bus and AudioServer.get_bus_send(audio.bus_indices.uiVolume)==audio.bus_names.master,"Track reflections apply to the engine and spare the UI")
	for frame in 60: audio._update_venue_ambience("park",1.0,15.0,1.0/60.0)
	var tree_db:float=audio._venue_ambience.volume_db
	for frame in 60: audio._update_venue_ambience("park",0.05,15.0,1.0/60.0)
	check(audio._venue_ambience.volume_db>tree_db+8,"Trees become audible away from the stands")
	audio._update_venue_ambience("drag",1.0,15.0,1.0/60.0)
	check(not audio._venue_ambience.playing,"Drag start has no repeating crowd")
	race.player.contact=[1.0,1.0]
	race.player.kap_f=-.8
	race.player.kap_r=0
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.beds[0].tyre_slide[0]>.8 and audio.beds[0].tyre_along[0]<-.9 and audio.beds[0].tyre_slide[2]<.1,"Front lockup enables sliding texture on the affected wheels")
	audio.contact_event(.6,race.player.pos+Vector3(1.2,0.35,0.0))
	check(audio.last_event=="contact" and audio._impact_player.stream==audio.event_cache["impact-panel"],"Panel impact uses the vehicle source position and material recording")
	audio._impact_cooldown=0.0
	race.player.wall_impact=.75
	race.player.wall_contact=race.player.pos+Vector3(-2.0,.3,0.0)
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.last_event=="wall" and audio._impact_player.stream==audio.event_cache["impact-barrier"] and audio._impact_player.global_position.is_equal_approx(race.player.wall_contact),"Barrier uses its own source and material")
	race.player.wall_impact=0.0
	audio.apply_camera("tv")
	audio.update_vehicle(race.player,race.cars,1.0/60.0,{"position":race.player.pos+Vector3(90,6,0),"right":Vector3.RIGHT})
	check(audio.voices[0].parameters.level<.04,"Distant television camera attenuates the player")
	audio.apply_camera("chase")
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	audio.set_bus_solo("roadVolume")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(audio.bus_names.engineVolume)) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(audio.bus_names.roadVolume)),"Monitor isolates selected source bus")
	audio.set_bus_solo("")
	audio._set_window_focus(false)
	check(audio.players[0].stream_paused,"Window focus loss suspends sound")
	audio._set_window_focus(true)
	check(not audio.players[0].stream_paused,"Focus resumes active stream")
	audio.stop_all()
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.race_active and audio.playbacks[0]!=null,"Race restarts with a clean generator queue")

	audio.ui_event("horn")
	audio.update_vehicle(race.player,race.cars,1.0/60.0,{"state":"racing","player_finished":true})
	check(not audio.race_active and audio.active_rivals==0 and audio.players.all(func(p):return not p.playing),"Local finish silences all race sources while the session is still racing")
	check(audio.event_players.all(func(p):return not p.playing) and audio.playbacks.all(func(p):return p==null),"Finishing clears pending sounds and generator buffers")
	audio.update_vehicle(race.player,race.cars,1.0/60.0,{"state":"racing"})
	audio.apply_settings({"master":0.5})
	audio._set_window_focus(true)
	check(not audio.race_active and not audio.players[0].playing,"Further frames, settings and refocus cannot restart audio on results")
	audio.configure(catalog.cars[0],{})
	audio.update_vehicle(race.player,race.cars,1.0/60.0,{"state":"countdown"})
	check(audio.race_active and audio.players[0].playing and audio.playbacks[0]!=null,"A new session brings back the engine")
	var render_start := Time.get_ticks_usec()
	for _block in range(32):
		for source in audio.voices+audio.beds: source.render_block()
	print("Audio DSP: %.3f ms CPU for %.3f s output, five engine voices plus three beds"%[(Time.get_ticks_usec()-render_start)/1000.0,32.0*256.0/22050.0])
	audio.apply_settings({"audioQuality":"low","audioOutput":"mono","audioRange":"night","audioPreset":"competitive"})
	audio.update_vehicle(race.player,race.cars,1.0/60.0)
	check(audio.active_rivals<=1,"Low quality uses one nearest rival voice")
	check(audio.settings.audioOutput=="mono" and audio.settings.audioRange=="night","Output and dynamic range settings apply")
	audio.set_paused(true)
	check(audio.paused,"Pause gates race audio")
	audio.ui_event("click")
	check(audio.last_event=="click","UI feedback remains callable while paused")
	audio.set_paused(false)
	var identities: Array=[]
	for spec in catalog.cars:
		audio.configure(spec,{"master":0.5})
		identities.append(audio.profiles[spec.id].layout)
	check(identities.size()==10 and identities[6]!=identities[0] and identities[7]=="electric-awd","Cinder, Stratos, Apex GT and EV use distinct source identities")
	_check_acoustics(catalog, audio)
	_check_shift_timing(catalog, audio, Race)
	_check_recorded_banks(catalog.cars, audio, Model)
	audio.update_bench({"rpm":3600.0,"throttle":0.7,"load":0.8,"speedKmh":75.0},catalog.cars[7])
	check(audio.debug_render_finite(256),"Loaded bench can render the electric profile without race nodes")
	_check_drift(catalog,audio)
	_check_circuits(audio,catalog.cars[0])
	audio.stop_all()
	check(audio.active_rivals==0 and not audio.race_active,"Stop clears race and rival voices")
	audio.queue_free()
	await process_frame
	_check_tyre_presets(catalog.cars)
	await create_timer(0.5).timeout
	print("NATIVE AUDIO CHECKS: %d, failures: %d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

func _check_tyre_presets(cars: Array) -> void:
	var bench = preload("res://scripts/audio/audio_bench.gd").new()
	root.add_child(bench)
	bench.open(cars,{"master":.6,"tyres":.8})
	bench.find_child("AudioPlay",true,false).pressed.emit()
	bench.audio._set_window_focus(true)
	for i in cars.size():
		var spec: Dictionary=cars[i]
		var drive: String=spec.powertrain.drive
		bench.car_select.select(i)
		bench.car_select.item_selected.emit(i)
		for preset in [1,2,3]:
			bench.tyre_mode.select(preset)
			bench.tyre_mode.item_selected.emit(preset)
			bench._process(1.0/60)
			var road=bench.audio.beds[0]
			match preset:
				1:
					check(road.tyre_gains[2]>.01 and road.tyre_slide[2]>.9 and absf(road.tyre_along[2])<.1,spec.id+" drift preset isolates lateral friction")
				2:
					for axle in [0,2]:
						var driven := (drive!="RWD" if axle==0 else drive!="FWD")
						check((road.tyre_gains[axle]>.01 and road.tyre_along[axle]>.9)==driven,spec.id+" spin preset follows "+drive)
				3:
					check(road.tyre_along[0]<-.9 and road.tyre_along[2]<-.9,spec.id+" braking preset locks both axles")
	_check_run(bench,cars)
	bench.confirmed.emit()

func _check_run(bench,cars: Array) -> void:
	var starts := {}
	var inlets := {}
	var run_button=bench.find_child("AudioRun",true,false)
	for i in cars.size():
		var car: Dictionary=cars[i]
		bench.car_select.select(i)
		bench.car_select.item_selected.emit(i)
		bench.venue.select(1+i%4)
		var manual := [bench.tyre_mode.selected,bench.gas.value,bench.rpm.value,bench.speed.value]
		run_button.pressed.emit()
		bench._process(1.0/60)
		var voice=bench.audio.voices[0]
		var start: AudioStreamWAV=bench.audio.event_cache["ignition:"+car.id]
		check(bench.audio.last_event=="ignition:"+car.id and not starts.has(hash(start.data)),car.id+" has an independent startup cue")
		starts[hash(start.data)]=true
		check(voice.inlet.size()==52920 and not inlets.has(hash(voice.inlet)),car.id+" has an independent inlet or reduction layer")
		inlets[hash(voice.inlet)]=true
		check(bench.audio._venue.circuit==bench.VENUES[bench.venue.selected],car.id+" has the selected circuit")
		bench.play.pressed.emit()
		var elapsed: float=bench.demo_time
		bench._process(.05)
		check(bench.demo_time==elapsed,car.id+" audition pauses")
		bench.play.pressed.emit()
		var highest := 1
		var braking := false
		var lift := false
		for n in 244:
			bench._process(.05)
			if not bench.demo: break
			highest=maxi(bench.gear,highest)
			braking=braking or bench.braking.value>40
			lift=lift or voice.signal_state.coast>.4
			if n%32==0: check(bench.audio.debug_render_finite(256),car.id+" finite audition block")
		check(highest==1 if car.powertrain.electric else highest>=3,car.id+" uses the actual gearbox")
		check(braking and lift,car.id+" audition includes overrun or regen")
		check(not bench.demo and bench.paused and not bench.audio.race_active,car.id+" audition stops automatically")
		check(manual==[bench.tyre_mode.selected,bench.gas.value,bench.rpm.value,bench.speed.value],car.id+" restores manual values")

func _check_circuits(audio,spec: Dictionary) -> void:
	audio.configure(spec,{"master":.6,"audioOutput":"speakers","camera":"chase"})
	var venue=audio._venue
	var frame := {"actualRpm":3650.0,"throttle":.81,"speedKmh":0,"audio_arc":80.0,
		"track":{"theme":"park","length":2600.0},"dt":.05}
	for n in 24: audio.update_bench(frame,spec)
	var parked: float=audio._wind.volume_db
	var stock: float=audio.voices[0]._airbox
	frame.speedKmh=210
	for n in 24: audio.update_bench(frame,spec)
	check(audio._wind.volume_db>parked+12,"Wind follows car speed")
	check(venue.group.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and venue.group.playing and venue.crowd>.8,"Stands speak only in the spectator zone")
	frame.setup={"components":{"induction":2}}
	stock=audio.voices[0]._airbox
	audio.update_bench(frame,spec)
	check(audio.voices[0]._airbox>stock*1.1,"Installed intake changes the loaded engine")
	audio.set_paused(true)
	check(venue.group.stream_paused,"Pausing suspends the stands")
	audio.set_paused(false)
	audio._set_window_focus(false)
	check(venue.group.stream_paused,"Backgrounding suspends the stands")
	audio._set_window_focus(true)
	frame.audio_arc=923
	for n in 34: audio.update_bench(frame,spec)
	check(venue.crowd==0 and not venue.group.playing,"Crowd fades clear of the grandstands")
	frame.audio_arc=8
	frame.track.theme="drag"
	audio.update_bench(frame,spec)
	check(venue.group.stream.resource_path.ends_with("staging.wav") and venue.crowd==0,"Drag staging uses its own machinery")
	frame.track.theme="mountain"
	audio.update_bench(frame,spec)
	var mountain: float=venue.taps.tap2_delay_ms
	frame.track.theme="harbor"
	audio.update_bench(frame,spec)
	check(mountain>venue.taps.tap2_delay_ms and venue.group.stream==null,"Return time follows location without stray voices")
	audio.apply_settings({"audioOutput":"mono"})
	audio.update_bench(frame,spec)
	check(venue.taps.tap1_pan==0 and venue.taps.tap2_pan==0,"Mono centers track reflections")
	audio.stop_all()
	check(not venue.group.playing and not audio._wind.playing and not audio._venue_ambience.playing,"Stop clears circuit audio")

func _check_drift(catalog: Dictionary, audio) -> void:
	var road = audio.beds[0]
	var hashes := {}
	for clip: AudioStreamWAV in audio.Tyres.clips:
		hashes[hash(clip.data)] = true
		check(clip.format==AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate==22050 and not clip.stereo,"Uncompressed native tyre samples")
		var n := clip.data.size()
		check(abs(clip.data.decode_s16(0)-clip.data.decode_s16(n-2))<4096,"Tyre loop wraps without a full-scale jump")
	check(hashes.size()==4,"Four independent recordings for scrub, drift, spin and lock")
	for spec in catalog.cars:
		audio.configure(spec,{"camera":"chase","audioOutput":"speakers","master":.55,"tyres":.75})
		var frame := {"speedKmh":99.0,"throttle":.6,"ar_rel":.42,"af_rel":.02,"kap_f":0.0,"kap_r":.03}
		audio.update_bench(frame,spec)
		check(road.tyre_gains[0]==0.0 and road.tyre_gains[2]>.1 and road.tyre_slide[2]>.95 and absf(road.tyre_along[2])<.01,spec.id+" lateral slide stays on the loaded axle")
		var chase: float=road.tyre_gains[2]
		audio.apply_camera("cockpit")
		audio.update_bench(frame,spec)
		check(road.tyre_gains[2]<chase*.7 and AudioServer.is_bus_effect_enabled(audio.bus_indices.roadVolume,0),spec.id+" cockpit dulls and attenuates road sound")
		audio.apply_camera("hood")
		frame.ar_rel=0.0
		frame.kap_r=.68
		audio.update_bench(frame,spec)
		check(road.tyre_along[2]>.95 and road.tyre_slide[2]>.95,spec.id+" powered wheelspin has a separate layer")
		frame.kap_r=-.65
		frame.brake=.95
		audio.update_bench(frame,spec)
		check(road.tyre_along[2]<-.95 and audio.last_event!="skid",spec.id+" lock uses the sustained recording without a second triggered squeal")
		frame.off_track=1.0
		audio.update_bench(frame,spec)
		check(road.tyre_gains[2]==0.0 and road.gravel_gain>0.0,spec.id+" gravel replaces the asphalt squeal")
		frame.off_track=0.0
		frame.kap_r=0.0
		frame.ar_rel=.05
		audio.update_bench(frame,spec)
		check(road.tyre_gains[2]==0.0,spec.id+" grip is quiet")
	var focus := {"spec":catalog.cars[0],"speed":24.0,"pos":Vector3.ZERO,"ar_rel":.4,"kap_r":.26,"contact":[1.0,1.0]}
	audio.apply_camera("tv")
	audio.update_vehicle(focus,[],1.0/60,{"position":Vector3(0,2,80)})
	check(road.tyre_gains[2]<.01,"Distant trackside camera attenuates the car's tyres")
	audio.apply_camera("chase")
	audio.update_vehicle(focus,[],1.0/60)
	check(road.tyre_along[2]>.0 and road.tyre_along[2]<1.0,"Combined slip mixes spin with lateral friction")
	audio.apply_settings({"audioOutput":"mono"})
	var peak := 0.0
	var mono := true
	road.tyre_phases[2]=road.tyre_samples.size()-.5
	for block in 30:
		for sample in road.render_block():
			mono = mono and sample.is_finite() and sample.x==sample.y
			peak=maxf(peak,absf(sample.x))
	check(mono and peak>.01 and peak<.9,"Drift renders across the loop boundary with mono compatibility and headroom")
	focus.speed=0.0
	focus.kap_r=0.0
	audio.update_vehicle(focus,[],1.0/60)
	check(road.tyre_gains[2]==0.0,"Residual angle at rest cannot hold a squeal")
	focus.driven_wheel_speed=16.0
	focus.throttle=1.0
	focus.ar_rel=0.0
	focus.kap_r=.87
	audio.update_vehicle(focus,[],1.0/60)
	check(road.tyre_gains[2]>.1 and road.tyre_along[2]>.9,"Burnout is audible even before the car moves")
	audio.stop_all()
	check(road.render_block().count(Vector2.ZERO)==256,"Restart clears friction, smoothing and gravel tails")

func _check_recorded_banks(cars: Array, audio, model) -> void:
	var hashes := {}
	for car in cars:
		var bank: Dictionary = model.field_bank().cars.get(car.id, {})
		check(not bank.is_empty(), car.id+" has a native field recording bank")
		for mode in ["steady", "coast", "power"]:
			var last_rpm := 0.0
			for clip in bank.get(mode, []):
				var recording: Dictionary = model.field_loop(clip.file)
				var samples: PackedFloat32Array = recording.get("samples", PackedFloat32Array())
				check(clip.rpm > last_rpm and not str(clip.source).is_empty(), clip.file+" has a sorted, credited anchor")
				last_rpm = clip.rpm
				check(samples.size()>4096, clip.file+" is an imported PCM loop")
				if samples.is_empty(): continue
				var hash_value := hash(samples)
				check(not hashes.has(hash_value), clip.file+" has a distinct waveform")
				hashes[hash_value] = true
				var squared := 0.0
				for sample in samples: squared += sample*sample
				var nearby_steps := PackedFloat32Array()
				for offset in range(-128, 128):
					if offset != -1: nearby_steps.append(absf(samples[offset]-samples[offset+1]))
				nearby_steps.sort()
				var seam := absf(samples[-1]-samples[0])
				check(sqrt(squared/samples.size())>.045 and seam<=maxf(.1,nearby_steps[248]), clip.file+" has usable level and a continuous loop boundary")
		audio.update_bench({"rpm":car.powertrain.idle+2300.0,"throttle":.8,"load":.8,"speedKmh":110.0}, car)
		var voice = audio.voices[0]
		for _block in range(16): voice.render_block()
		check(voice.has_field_bank and voice.field_mix>.22, car.id+" mixes its recordings into the active engine")
		var recorded_energy := 0.0
		for sample in voice.field_samples: recorded_energy += sample*sample
		check(recorded_energy>0.22, car.id+" produces a prominent recorded component")
	check(audio.event_cache.has("skid"), "Rasterloom skid transient is available in the game mixer")
	for field in model.field_bank().ambience.values():
		check(load("res://assets/audio/environment/"+field.file) is AudioStreamOggVorbis, field.file+" is available in the native runtime")

func _check_shift_timing(catalog: Dictionary, audio, race_class) -> void:
	var waveforms := {}
	for car_spec in catalog.cars:
		var race = race_class.create(car_spec, catalog.tracks[0], {"opponents": 0, "transmission": "manual", "skip_countdown": true})
		var car = race.player
		audio.stop_all()
		audio.configure(car_spec, {"camera": "cockpit"})
		var dt := 1.0/120.0
		var wheel_speed: float=car.powertrain.redline*.72*TAU*car.powertrain.radius/(60.0*car.powertrain.ratios[0]*car.powertrain.final)
		car.throttle=.83
		car.driven_wheel_speed=wheel_speed
		car.vz=wheel_speed
		for _step in range(40): car.step_gearbox(dt, wheel_speed, wheel_speed)
		audio.update_vehicle(car, [], dt)
		if car_spec.powertrain.electric:
			check(not car.shift_up() and not audio.shift_waves.has(car_spec.id+":up") and audio.voices[0].parameters.shift_gain==1.0, "Volt does not fake a gear change")
			continue
		var input_frequency: float=audio.beds[1].input_mesh_hz
		var axle_frequency: float=audio.beds[1].frequencies[0]
		var settled_rpm: float=car.rpm
		check(car.shift_up(), car_spec.id+" can request a manual shift")
		car.step_gearbox(dt, wheel_speed, wheel_speed)
		audio.update_vehicle(car, [], dt)
		check(audio._pending_shift==2 and not audio.last_event.begins_with("shift:") and audio.voices[0].parameters.shift_gain<1.0, car_spec.id+" cuts engine sound before mechanical engagement")
		var fired := 0
		for _step in range(30):
			var ready: bool=audio._pending_shift>0
			car.step_gearbox(dt, wheel_speed, wheel_speed)
			audio.update_vehicle(car, [], dt)
			if ready and audio._pending_shift==0: fired+=1
		check(fired==1 and audio.last_event=="shift:up" and car.rpm<settled_rpm, car_spec.id+" engages once after the upshift and drops RPM")
		check(audio.beds[1].input_mesh_hz<input_frequency and is_equal_approx(audio.beds[1].frequencies[0],axle_frequency),car_spec.id+" changes gear-mesh tone while the differential follows wheel speed")
		var up: PackedFloat32Array=audio.shift_waves[car_spec.id+":up"]
		var down: PackedFloat32Array=audio.shift_waves[car_spec.id+":down"]
		check(not up.is_empty() and hash(up)!=hash(down) and not waveforms.has(hash(up)), car_spec.id+" has distinct upshift and downshift waveforms")
		waveforms[hash(up)]=true
		check(car.shift_down(), car_spec.id+" can request a downshift")
		for _step in range(30):
			car.step_gearbox(dt, wheel_speed, wheel_speed)
			audio.update_vehicle(car, [], dt)
		check(audio.last_event=="shift:down", car_spec.id+" has its own downshift event")
		car.manual=false
		wheel_speed=(car.powertrain.shiftRpm+100.0)*TAU*car.powertrain.radius/(60.0*car.powertrain.ratios[0]*car.powertrain.final)
		car.step_gearbox(dt, wheel_speed, wheel_speed)
		audio.update_vehicle(car, [], dt)
		check(car.gear==2 and audio._pending_shift==2, car_spec.id+" uses the same audio timing in automatic mode")

func _check_acoustics(catalog: Dictionary, audio) -> void:
	var spec: Dictionary=catalog.cars.filter(func(car): return car.id=="veloce")[0]
	audio.configure(spec,{"camera":"cockpit","audioOutput":"headphones"})
	var bus: int=audio.bus_indices.engineVolume
	check(AudioServer.is_bus_effect_enabled(bus,0),"Cockpit motor has stereo early reflections")
	audio.apply_settings({"audioOutput":"mono"})
	check(not AudioServer.is_bus_effect_enabled(bus,0),"Mono cockpit bypasses stereo taps")
	audio.apply_settings({"camera":"chase","audioOutput":"headphones"})
	check(not AudioServer.is_bus_effect_enabled(bus,0),"Chase camera leaves the cabin acoustic")
	var profile: Dictionary=audio.voices[0].profile
	var veloce_valve: AudioStreamWAV=audio._make_event("bov",profile)
	var kerbside_valve: AudioStreamWAV=audio._make_event("bov",audio.profiles.kerbside)
	check(kerbside_valve.get_length()>veloce_valve.get_length() and kerbside_valve.data!=veloce_valve.data,"Pressure release follows the car-specific valve")
	for hz in [30,60,120]:
		var dt:=1.0/float(hz)
		audio._throttle_release(1.0,.8,.42,profile,dt)
		audio.last_event=""
		var fired:=0
		for i in range(1,ceili(hz*.3)+1):
			audio._throttle_release(maxf(0.0,1.0-i*dt/.18),.8,.22,profile,dt)
			if audio.last_event=="bov:veloce":
				fired+=1
				audio.last_event=""
		check(fired==1,"Quick analogue throttle release vents once at %d Hz"%hz)
		audio._throttle_release(1.0,.8,.42,profile,dt)
		for i in range(1,hz+1):
			audio._throttle_release(1.0-float(i)/hz,.7,.08,profile,dt)
		check(audio.last_event=="","Easing off slowly avoids a spurious dump valve at %d Hz"%hz)
