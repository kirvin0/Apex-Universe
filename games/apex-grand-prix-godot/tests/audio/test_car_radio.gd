extends SceneTree
## Runs against both the project and exported, offline packs.
const Radio = preload("res://scripts/audio/car_radio.gd")
const Keys = preload("res://scripts/presentation/cabin_bindings.gd")
var failures := 0
var checks := 0
var deck: Radio

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func settled(file: int) -> bool:
	var deadline := Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if deck.is_processing(): continue
		if file==0:
			if not deck.player.playing and deck.player.stream==null: return true
		elif deck.player.playing and deck.player.stream.resource_path==Radio.DIR+"%02d.ogg"%file:
			return true
	return false

func _run() -> void:
	var local := OS.get_user_data_dir().replace("\\","/").to_lower()
	var root_dir := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if root_dir.is_empty() or not local.begins_with(root_dir+"/"):
		push_error("Isolated profile required")
		quit(2)
		return
	var before := AudioServer.bus_count
	var names := {}
	for station in range(1,4):
		check(Radio.TRACKS[station-1].size()==7,"Station rotation")
		for index in Radio.TRACKS[station-1].size():
			var song = Radio.TRACKS[station-1][index].title
			check(not names.has(song),"Distinct title "+song)
			names[song] = true
			var stream := load(Radio.path(station,index)) as AudioStreamOggVorbis
			check(stream!=null and stream.get_length()>130 and not stream.loop,"Full programme "+song)
			check(stream and absi(roundi(stream.get_length()*1000.)-Radio.TRACKS[station-1][index].ms)<=1,"Room clock duration "+song)
	var latest := {"radio_tracks":[5.,6.,6]}
	Radio.normalize(latest)
	check(latest.radio_tracks==[5,6,6],"Load new presets from JSON")
	var transfer = preload("res://scripts/presentation/save_transfer.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	check(transfer._settings_valid({"radio_tracks":[0,3,4]},catalog),"Earlier save slots remain valid")
	check(transfer._settings_valid({"radio_tracks":[5.,6.,6.]},catalog),"Import expanded station presets")
	check(not transfer._settings_valid({"radio_tracks":[7,1,2]},catalog),"Reject unknown track")
	check(not transfer._settings_valid({"radio_tracks":[1,2.5,2]},catalog),"Reject fractional track")
	var invalid := {"radio":NAN,"radio_station":"x","radio_tracks":[99,1,null]}
	Radio.normalize(invalid)
	check(invalid.radio_station==2 and invalid.radio==.25 and invalid.radio_tracks==[0,1,0],"Repair invalid radio settings")
	var probe := Radio.new()
	for i in 12: probe._adjust_playhead([.1,0.,-.1][i%3],300*i)
	check(not probe._retune and is_equal_approx(probe.player.pitch_scale,1.),"Isolated jitter never skips or bends music")
	for i in 8: probe._adjust_playhead(.092,4000+250*i)
	check(not probe._retune and probe.player.pitch_scale>1. and probe.player.pitch_scale<=1.00301,"Persistent drift uses bounded trim")
	for i in 8: probe._adjust_playhead(-.11,6500+250*i)
	check(not probe._retune and probe.player.pitch_scale<1. and probe.player.pitch_scale>=.99699,"Reverse trim without seeking")
	probe._reset_sync()
	for i in 2: probe._adjust_playhead(.7,9000+250*i)
	check(not probe._retune,"No seek on a brief clock excursion")
	probe._adjust_playhead(.7,9500)
	check(probe._retune,"Confirm sustained large drift before fading and seeking")
	probe._reset_sync()
	check(is_equal_approx(probe.player.pitch_scale,1.),"Rate reset")
	probe.player.free()
	probe.free()
	var bound := Keys.bindings({"cabin_keys":{"horn_switch":KEY_T}})
	check(bound.horn_switch==KEY_T and bound.radio_station==0,"Preserve old custom bindings")
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.settings_path = "user://radio-test.json"
	app.settings.reduced_motion = true
	app.set_setting("master",.75)
	app.set_setting("radio",.25)
	app.set_setting("radio_station",1)
	app.settings.radio_tracks = [0,0,0]
	deck = app.radio
	app.show_screen("settings")
	app.body.find_child("SettingsTab_audio",true,false).pressed.emit()
	await process_frame
	check(await settled(0),"Radio silent on menu entry")
	var fields = app.body.find_child("SettingsFields",true,false)
	var picker = fields.find_child("Setting_radio_station",true,false)
	check(picker.item_count==4 and picker.selected==1,"Three stations and off")
	var listen = fields.find_child("RadioPreview",true,false)
	listen.pressed.emit()
	check(await settled(1) and deck.preview and app._menu_audio.audition,"Solo preview")
	var slider = fields.find_child("Setting_radio",true,false)
	slider.value = .4
	check(await settled(1) and is_equal_approx(deck.player.volume_linear,.75*.4*.84),"Independent volume")
	picker.select(2)
	picker.item_selected.emit(2)
	check(await settled(6) and deck.title()=="Rain Check","Tune to Tape Deck")
	fields.find_child("RadioNext",true,false).pressed.emit()
	check(await settled(7),"Skip from settings")
	app.show_screen("home")
	check(await settled(0) and not deck.preview and not app._menu_audio.audition,"Release preview")
	app._set_stage(false,true)
	check(await settled(7) and not app._menu_audio.music.any(func(p):return p.playing),"Resume in car with menu music off")
	var start := deck.player.get_playback_position()
	deck.select(1)
	check(await settled(1),"Retune to Blue Mile")
	deck.select(2)
	check(await settled(7) and deck.player.get_playback_position()>=start,"Resume playback point")
	# A solo drive can become an online convoy without leaving the car.
	var cursor := deck.player.get_playback_position()
	var guest := Radio.Air.Link.new({"role":"client"})
	deck.enter(true,app.settings,guest)
	check(deck.air!=null and not deck.can_skip(),"Mid-drive invite enters live radio")
	deck.select(3)
	deck.select(2)
	deck.enter(true,app.settings)
	check(await settled(7) and deck.player.get_playback_position()>=cursor and deck.player.get_playback_position()<cursor+2.,"Solo cursor survives live radio")
	for i in 12:
		deck.select(1+i%3)
		await process_frame
	check(await settled(11),"Rapid tuning leaves only the last request")
	for i in 4: deck.next_track()
	check(await settled(15),"Original Redline slots preserved")
	deck.next_track()
	check(await settled(20) and deck.title()=="Vector Coast","Extended Redline rotation")
	deck.next_track()
	check(await settled(21) and deck.title()=="Brake Lights","Last Redline track")
	deck.player.seek(deck.player.stream.get_length()-.14)
	check(await settled(11) and deck.title()=="Cold Start","Natural end advances and wraps")
	deck.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(await settled(0),"Focus loss")
	deck.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(await settled(11),"Resume after focus")
	deck.set_testing(true)
	check(await settled(0),"Bench solo")
	deck.set_testing(false)
	check(await settled(11),"Return from audio bench")
	app.set_setting("master",0.)
	check(await settled(0),"Master mute")
	app.set_setting("master",.75)
	app.set_setting("radio",0.)
	check(await settled(0),"Radio mute")
	app.set_setting("radio",.4)
	check(await settled(11),"Unmute")
	deck.select(0)
	check(await settled(0),"Off")
	app._flush_settings()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(app.settings_path))
	check(saved.radio_station==0 and is_equal_approx(saved.radio,.4) and saved.radio_tracks[1]==1,"Pilot preferences")
	app.queue_free()
	await create_timer(.17).timeout
	check(AudioServer.bus_count==before,"Receiver removes its bus")
	print("CAR RADIO ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
