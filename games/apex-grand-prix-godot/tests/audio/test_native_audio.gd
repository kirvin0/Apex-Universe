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
	audio.update_bench({"rpm":3600.0,"throttle":0.7,"load":0.8,"speedKmh":75.0},catalog.cars[7])
	check(audio.debug_render_finite(256),"Loaded bench can render the electric profile without race nodes")
	audio.stop_all()
	check(audio.active_rivals==0 and not audio.race_active,"Stop clears race and rival voices")
	audio.queue_free()
	await process_frame
	await create_timer(0.5).timeout
	print("NATIVE AUDIO CHECKS: %d, failures: %d"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
