extends SceneTree
## Pass a loopback WebSocket URL and one of race, valley or authority.
const Session = preload("res://scripts/network/native_online_session.gd")
const Radio = preload("res://scripts/audio/car_radio.gd")
var drivers := []
var decks := []
var failed := 0
var catalog: Dictionary
var url: String
var valley: bool

func _initialize() -> void:
	AudioServer.set_bus_mute(0,true)
	print("Audio ",AudioServer.get_driver_name())
	var args := OS.get_cmdline_user_args()
	url = args[0]
	valley = args[1]=="valley"
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)

func wait_for(predicate: Callable, label: String, timeout := 4400) -> bool:
	var start := Time.get_ticks_msec()
	var last := start
	while Time.get_ticks_msec()-start<timeout:
		var now := Time.get_ticks_msec()
		for s in drivers:
			if s.net: s.step((now-last)*.001)
		last = now
		if predicate.call():
			check(true,label)
			return true
		await create_timer(.007).timeout
	check(false,label)
	return false

func delay(ms: int) -> void:
	var then := Time.get_ticks_msec()
	await wait_for(func(): return Time.get_ticks_msec()-then>=ms,"settle %d ms"%ms)

func radio(session, station: int) -> Radio:
	var r := Radio.new()
	root.add_child(r)
	r.enter(true,{"master":.6,"radio":.35,"radio_station":station,"radio_tracks":[0,1,2]},session.link)
	decks.append(r)
	return r

func same(a: Radio, b: Radio) -> bool:
	return a.player.playing and b.player.playing and a.player.stream.resource_path==b.player.stream.resource_path and absf(a.player.get_playback_position()-b.player.get_playback_position())<.105

func finish() -> void:
	for r in decks:
		r.enter(false,r.settings)
		r.queue_free()
	for s in drivers: s.leave()
	await process_frame
	await create_timer(.15).timeout
	print("RADIO NETWORK failures ",failed)
	quit(1 if failed else 0)

func playing(r: Radio) -> bool:
	return r.station > 0 and r.player.playing and r._current == Radio.path(r.station,r.track())

func schedule_checks() -> void:
	for channel in range(1,4):
		var lengths: Array = Radio.TRACKS[channel-1].map(func(song):return song.ms)
		var total := 0
		var ok := true
		for i in lengths.size():
			ok = ok and Radio.Air.programme(channel,total)==Vector2i(i,0)
			total += lengths[i]
			ok = ok and Radio.Air.programme(channel,total-1)==Vector2i(i,lengths[i]-1)
		check(ok and Radio.Air.programme(channel,total*2000000)==Vector2i.ZERO,"all track boundaries and wrap on station %d"%channel)
	var clock := Session.Link.new({"role":"client"}).server_time
	var utc := 1798128994490
	clock.observe(utc,-1,100)
	clock.observe(utc+80,40,200)
	clock.observe(utc+5000,450,300)
	clock.observe("bad",10,301)
	check(clock.at(300)==utc+200 and clock.revision==2,"RTT compensation and rejection of outliers")
	var other := Session.Link.new({"role":"host"}).server_time
	other.observe(utc+45,110,40600)
	check(clock.at(200)==other.at(40600),"different local clocks and RTTs agree on programme time")

# Hold the clock origin fixed, with real decoders but no external pongs.
# This does not depend on which file the live service is playing today.
func rollover() -> void:
	var cycle := 0
	for song in Radio.TRACKS[0]: cycle+=song.ms
	var start := Time.get_ticks_msec()
	for role in ["host","client"]:
		var link := Session.Link.new({"role":role})
		link.server_time.observe(cycle*3000000-1050,0,start)
		radio({"link":link},1)
	var a: Radio = decks[0]
	var b: Radio = decks[1]
	await wait_for(func():return a.track()==Radio.TRACKS[0].size()-1 and playing(a) and playing(b) and same(a,b),"both decoders on final track",1000)
	await wait_for(func():return a.track()==0 and playing(a) and playing(b) and same(a,b),"automatic wrap in sync")
	for r in decks:
		r.enter(false,r.settings)
		r.queue_free()
	decks.clear()

func run() -> void:
	schedule_checks()
	await rollover()
	# Exercise the old dedicated service's anonymous clock fallback locally.
	var fallback := Session.Link.new({"role":"client"}).server_time
	var relay := OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size()>2 else url
	if OS.get_cmdline_user_args()[1]!="authority" or relay!=url:
		await wait_for(func():
			fallback.poll_fallback(relay,Time.get_ticks_msec())
			return fallback.revision==1 and fallback._peer==null,"legacy authority obtains UTC without joining a room")
	var a := Session.new(catalog)
	var b := Session.new(catalog)
	var c := Session.new(catalog)
	drivers = [a,b,c]
	a.host({"server_url":url,"mode":"roam" if valley else "circuit","name":"Dial A","track_id":"apex-park"})
	if not await wait_for(func():return a.status=="waiting","host ready"):
		await finish()
		return
	var dedicated := OS.get_cmdline_user_args()[1]=="authority"
	check(a.link.authoritative==dedicated and a.link.server_time.revision>0,"correct transport")
	b.join({"server_url":url,"room":a.room,"name":"Dial B"})
	if not await wait_for(func():return b.net.you>0,"guest joined"):
		await finish()
		return
	a.start()
	await wait_for(func():return b.net.launched if valley else b.race.state in ["racing","countdown"],"live drive")
	var host := radio(a,1)
	var guest := radio(b,3)
	await wait_for(func():return playing(host) and playing(guest),"both receivers started")
	check(host.station==1 and guest.station==3 and host.title()!=guest.title(),"separate stations from personal presets")
	var picker := OptionButton.new()
	for name in Radio.STATIONS: picker.add_item(name)
	var controls := preload("res://scripts/presentation/radio_controls.gd").new()
	root.add_child(picker)
	root.add_child(controls)
	controls.build(guest,picker)
	check(not picker.disabled and picker.selected==3 and not controls.skip.visible,"guest can tune, live programme cannot be skipped")
	# Older organisers can still send their own station, which must be ignored.
	a.link.send({"k":"radio","s":2,"i":2,"p":15000,"r":0})
	await delay(240)
	check(host.station==1 and guest.station==3,"old host cannot hijack a receiver")
	guest.select(1)
	await wait_for(func():return same(host,guest) and playing(guest),"tune into the same moment of the same track")
	check(guest.settings.radio_station==1 and picker.selected==1 and controls.title.text.contains(guest.title()),"station preference and on-air label")
	var before := guest.air._start_ms
	guest.next_track()
	host.next_track()
	check(not host.can_skip() and not guest.can_skip() and guest.air._start_ms==before and guest.settings.radio_tracks==[0,1,2],"no skip on air or change to solo history")
	guest.player.seek(fposmod(guest.player.get_playback_position()+14.,guest.player.stream.get_length()))
	await delay(95)
	await wait_for(func():return same(host,guest),"recover from injected decoder drift")
	host.select(0)
	await wait_for(func():return not host.player.playing and playing(guest),"host can switch off without silencing the guest")
	host.select(1)
	await wait_for(func():return same(host,guest),"switching on follows the current programme")
	guest.settings.radio=0.
	guest.apply_settings()
	await delay(440)
	check(not guest.player.playing and host.player.playing,"local mute")
	guest.settings.radio=.35
	guest.apply_settings()
	await wait_for(func():return same(host,guest),"rejoin after local mute")
	await wait_for(func():return a.link.server_time.revision>=2 and b.link.server_time.revision>=2,"real server timestamps over both connections")
	await delay(380)
	check(same(host,guest),"stable after decoder warmup")
	print("Decoder delta ms ",roundi(absf(guest.player.get_playback_position()-host.player.get_playback_position())*1000.))
	c.join({"server_url":url,"room":a.room,"name":"Dial C"})
	if await wait_for(func():return c.net.you>0,"third driver joins in progress"):
		var late := radio(c,1)
		await wait_for(func():return same(late,guest) and playing(late),"third driver in phase")
		if dedicated:
			var id: int = c.link.id
			c.link.socket.close()
			await delay(140)
			host.select(3)
			await wait_for(func():return c.connected and c.link.id!=id and late.station==1 and same(late,guest),"recover personal station after a transport drop",8000)
		host.select(1)
		await wait_for(func():return same(host,guest) and same(late,guest),"all three return to Blue Mile")
		host.enter(false,host.settings)
		a.leave()
		if await wait_for(func():return b.role=="host" or c.role=="host","handoff",9500):
			var owner := guest if b.role=="host" else late
			var other := late if b.role=="host" else guest
			await wait_for(func():return same(owner,other),"handoff keeps programme playing")
			owner.select(2)
			await wait_for(func():return playing(owner) and other.station==1 and playing(other) and owner.title()!=other.title(),"new host tunes alone")
			other.select(2)
			await wait_for(func():return same(owner,other),"follow the new host by choice")
			other.select(0)
			await wait_for(func():return not other.player.playing and playing(owner),"personal off after handoff")
		late.select(2)
		late.enter(false,late.settings)
		check(late.air==null and late.station==2 and late.track()==1 and late.can_skip(),"return to personal solo song")
	controls.queue_free()
	picker.queue_free()
	await finish()
