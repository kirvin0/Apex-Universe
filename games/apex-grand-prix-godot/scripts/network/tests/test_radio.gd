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

func run() -> void:
	# Simulate a first beacon before either endpoint has received a pong.
	var probe := Session.Link.new({"role":"client"})
	var clock := Radio.Air.new(probe,{"radio_tracks":[0,0,0],"radio_station":1})
	clock._receive({"k":"radio","s":1,"i":0,"p":1200,"r":0},0)
	probe.rtt = 140.
	clock._receive({"k":"radio","s":1,"i":0,"p":1200,"r":120},0)
	check(absf(clock.position()-1.33)<.02,"first RTT pair replaces the uncalibrated clock")
	clock.free()
	var old := Session.Link.new({"role":"host","room":"OLD7"})
	old.authoritative = true
	old.state = "up"
	old.welcome = {"authority":1}
	var first := radio({"link":old},2)
	old.role = "client"
	var second := radio({"link":old},1)
	check(first.air.automatic and not second.can_tune() and first.station==second.station and first.title()==second.title() and absf(first.air.position()-second.air.position())<.05,"shared programme on legacy authority")
	for receiver in [first,second]:
		receiver.enter(false,receiver.settings)
		receiver.queue_free()
	decks.clear()
	var a := Session.new(catalog)
	var b := Session.new(catalog)
	var c := Session.new(catalog)
	drivers = [a,b,c]
	a.host({"server_url":url,"mode":"roam" if valley else "circuit","name":"Dial A","track_id":"apex-park"})
	if not await wait_for(func():return a.status=="waiting","host ready"):
		await finish()
		return
	var dedicated := OS.get_cmdline_user_args()[1]=="authority"
	check(a.link.authoritative==dedicated and (not dedicated or a.link.welcome.get("radio")==1),"correct transport")
	b.join({"server_url":url,"room":a.room,"name":"Dial B"})
	if not await wait_for(func():return b.net.you>0,"guest joined"):
		await finish()
		return
	a.start()
	await wait_for(func():return b.net.launched if valley else b.race.state in ["racing","countdown"],"live drive")
	var host := radio(a,1)
	# Drain the welcome and first broadcast without a receiver. The
	# subsequent request must still be answered inside one beacon period.
	await delay(32)
	var guest := radio(b,3)
	if not await wait_for(func():return guest.station==1 and same(host,guest),"late receiver, same playhead",950):
		await finish()
		return
	await delay(420)
	check(same(host,guest),"stable after decoder warmup")
	print("Late join delta ms ",roundi(absf(guest.player.get_playback_position()-host.player.get_playback_position())*1000.))
	guest.air._receive({"k":"radio","s":2,"i":0,"p":0,"r":0},17)
	guest.air._receive({"k":"radio","s":2,"i":0,"p":179999,"r":0},0)
	guest.air._receive({"k":"radio","s":2,"i":0,"p":"0","r":0},0)
	check(guest.station==1,"discard malformed and non-host packets")
	guest.select(2)
	guest.next_track()
	b.link.send({"k":"radio","s":2,"i":2,"p":15000,"r":0})
	await delay(170)
	check(host.station==1 and guest.station==1 and host.track()==0,"guest cannot retune the room")
	host.select(3)
	await wait_for(func():return guest.station==3 and guest.track()==2 and same(host,guest) and guest._current==Radio.path(3,2),"remote retune")
	host.next_track()
	await wait_for(func():return guest.track()==3 and same(host,guest) and guest._current==Radio.path(3,3),"skip")
	guest.player.seek(8.)
	await wait_for(func():return same(host,guest),"recover from injected decoder drift")
	guest.settings.radio=0.
	guest.apply_settings()
	await delay(440)
	check(not guest.player.playing and host.player.playing,"local mute")
	host.next_track()
	await delay(520)
	guest.settings.radio=.35
	guest.apply_settings()
	await wait_for(func():return guest.track()==4 and same(host,guest),"rejoin after silent skip")
	check(guest.settings.radio_station==3 and guest.settings.radio_tracks==[0,1,2],"preserve personal presets")
	c.join({"server_url":url,"room":a.room,"name":"Dial C"})
	if await wait_for(func():return c.net.you>0,"third driver joins in progress"):
		var late := radio(c,2)
		await wait_for(func():return late.track()==4 and late.station==3 and same(host,late),"third driver in phase")
		if dedicated:
			var id: int = c.link.id
			c.link.socket.close()
			await delay(140)
			host.select(1)
			await wait_for(func():return c.connected and c.link.id!=id and late.station==1 and late._current==Radio.path(1,0) and same(late,host),"fresh position after a transport drop",8000)
			host.select(3)
			await wait_for(func():return late.station==3 and same(late,host) and late.track()==4,"resume station after transport drop")
		host.air.start_ms=Time.get_ticks_msec()-Radio.Air.LENGTHS[2][4]+120
		host.air._send(Time.get_ticks_msec())
		await wait_for(func():return guest.track()==0 and late.track()==0 and guest._current==Radio.path(3,0) and same(host,guest),"automatic wrap")
		host.enter(false,host.settings)
		a.leave()
		if await wait_for(func():return b.role=="host" or c.role=="host","handoff",9500):
			var owner := guest if b.role=="host" else late
			var other := late if b.role=="host" else guest
			owner.select(2)
			await wait_for(func():return other.station==2 and same(owner,other) and other._current==Radio.path(2,1),"new leader tunes")
			owner.select(0)
			await wait_for(func():return other.station==0 and not owner.player.playing and not other.player.playing,"shared off")
		late.enter(false,late.settings)
		check(late.air==null and late.station==2,"return to solo")
	await finish()
