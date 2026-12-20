extends SceneTree
## Run under the same isolated HOME / APEX_ISOLATED_ROOT as start_menu_test.
const Menu = preload("res://scripts/audio/menu_audio.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _loop(clip: AudioStreamOggVorbis) -> void:
	var title := clip.resource_path.get_file()
	check(clip.loop and clip.loop_offset==0 and clip.get_length()>140.,title+" whole track loop")
	var playback := clip.instantiate_playback()
	playback.start(clip.get_length()-.25)
	var frames := playback.mix_audio(1.,roundi(AudioServer.get_mix_rate()*.5))
	check(playback.get_loop_count()==1 and playback.is_playing(),title+" crosses the boundary in the mixer")
	playback.stop()
	var middle := frames.size()/2
	var jump := 0.
	var energy := 0.
	for i in range(middle-128,middle+128):
		jump = maxf(jump,frames[i].distance_to(frames[i-1]))
		energy += frames[i].length_squared()
	check(jump<.04 and energy>.015,title+" no hard cut or silence at wrap")

func _run() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolated+"/"):
		push_error("Use an isolated test profile")
		quit(2)
		return
	var before := AudioServer.bus_count
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.settings.reduced_motion = true
	app.settings_path = "user://test-menu-mix.json"
	var deck: Menu = app._menu_audio
	await process_frame
	for player in deck.music: _loop(player.stream)
	for key in Menu.KEYS:
		var variants: Array = deck.takes.get(key,[deck.keys[key]])
		check(variants.size()==(3 if key in Menu.MULTIPLE_TAKES else 1),"Variant count "+key)
		for clip: AudioStreamWAV in variants:
			check(clip!=null and clip.stereo and clip.mix_rate==44100 and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED and clip.get_length()<.55,"Short stereo contact "+key)
	deck._process(3.)
	check(deck.theme==0 and deck.music[0].playing and not deck.is_processing(),"Stable home state")
	var original := deck.music[0].get_stream_playback()
	app.show_screen("settings")
	deck._process(.1)
	check(original==deck.music[0].get_stream_playback(),"Same theme is not restarted on settings")
	var audio_tab: Button = app.body.find_child("SettingsTab_audio",true,false)
	audio_tab.grab_focus()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.keycode = KEY_ENTER
	for down in [true,false]:
		key = key.duplicate()
		key.pressed = down
		root.push_input(key)
	await process_frame
	check(deck.voices[0].stream==deck.keys.page and deck.voices[1].stream==null,"Single tab cue on keyboard activation and rebuild")
	var slider := app.body.find_child("Setting_music",true,false) as Slider
	if slider==null:
		check(false,"Keyboard reached music slider")
	else:
		slider.grab_focus()
		# The limiter uses wall time, not scaled game time or the previous UI frame.
		var ready_at := Time.get_ticks_msec()+120
		while Time.get_ticks_msec()<ready_at: await process_frame
		var fields := app.body.get_node("SettingsFields") as ScrollContainer
		check(fields.get_v_scroll_bar().max_value<=fields.size.y,"All menu mixer controls fit")
		for i in 12: slider.value = .4+.01*i
		check(deck.voices[1].stream==deck.keys.step and deck.voices[2].stream==null,"Slider burst throttled")
		ready_at = Time.get_ticks_msec()+95
		while Time.get_ticks_msec()<ready_at: await process_frame
		slider.value = .6
		check(deck.voices[2].stream in deck.takes.step and deck.voices[2].stream!=deck.voices[1].stream,"Consecutive detents have different contacts")
		slider.value = 0.
		deck._process(.3)
		check(not deck.music[0].playing and deck.key_gain>0.,"Music mute leaves UI available")
		slider.value = .32
		app._flush_settings()
		var saved = JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
		check(is_equal_approx(saved.music,.32),"Menu level stored with pilot")
	deck._process(3.)
	deck.enter("garage",app.settings)
	deck._process(.30)
	check(deck.music[0].playing and deck.music[1].playing and not deck.music[2].playing,"Two sources in transition")
	check(deck.music[1].volume_linear<deck.music[0].volume_linear,"Incoming beat stays behind the outgoing rhythm")
	deck._process(.33)
	check(not deck.music[0].playing and deck.music[1].playing,"Only the new beat continues")
	deck.enter("workshop",app.settings)
	deck._process(2.)
	check(not deck.music[0].playing and deck.music[1].playing and deck.position[0]>0.,"Garage and workshop share one transport")
	deck.enter("settings",app.settings)
	check(deck.theme==1,"Settings retain workshop theme")
	deck.set_audition(true)
	deck._process(.9)
	check(not deck.music[1].playing,"Bench solo")
	deck.set_audition(false)
	for page in ["races","briefing","career","valley"]: deck.enter(page,app.settings)
	deck._process(3.)
	check(deck.music[2].playing and not deck.music[1].playing,"Map music")
	app.set_setting("ui",0.)
	check(deck.key_gain==0. and deck.music[2].volume_linear>0.,"UI mute independent")
	app.set_setting("master",0.)
	deck._process(1.)
	check(deck.music.all(func(p):return not p.playing),"Master mute")
	app.set_setting("master",.75)
	deck._process(3.)
	deck.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	deck._process(.2)
	check(not deck.music[2].playing,"Inactive application")
	deck.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	deck._process(3.)
	check(deck.music[2].playing,"Recover after focus")
	deck.enter("race",app.settings)
	deck._process(1.)
	check(deck.music.all(func(p):return not p.playing) and not deck.is_processing(),"No menu playback in race")
	app.queue_free()
	await process_frame
	# Pending stops are released on the audio thread, not the next UI frame.
	# In headless mode many frames can pass before even one mixer callback.
	var deadline := Time.get_ticks_msec()+120
	while Time.get_ticks_msec()<deadline: await process_frame
	check(AudioServer.bus_count==before,"Menu bus released")
	print("MENU AUDIO ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
