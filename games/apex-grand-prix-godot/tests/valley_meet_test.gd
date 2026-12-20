extends SceneTree
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
const Book=preload("res://scripts/roam/trials.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
func _initialize():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var profile=Profile.new(catalog)
	profile.path="user://tour-%s.json"%Time.get_ticks_usec()
	var career=Career.new(catalog,profile.data)
	var w=Map.new()
	if not w.open(false):quit(1);return
	var s=Drive.new()
	if not s.start_profile(w,profile,career,"aurora",w.spawn("works")):quit(1);return
	var t=s.journey.tour
	t.enabled=true

	# Only wheel, steering and throttle inputs, including the unscripted
	# approach. No manual gate crossings or direct changes to the wallet.
	var route=Book.deck(false)
	var approach=Book.dense(Book.points([-1489,1085,-1473,1113,-1464,1128]))
	approach.append_array(route.slice(0,route.find(Vector2(-1382,1273))+1))
	var pilot=Driver.new()
	pilot.stop_at_end=true
	pilot.lay(approach,14.,3.8)
	for frame in 1790:
		s.step(1./60.,pilot.controls(s.player))
		if t.id!="":push_error("Attempt started without consent");quit(1);return
	if not t.peer or t.peer.ride_y<30. or s.player.ride_y<30. or t.offer!="deck":
		push_error("Missing meeting or upper deck invitation")
		quit(1)
		return
	print("ENCOUNTER ",s.player.pos," vs ",t.peer.pos)
	for alt in [false,true]:
		if alt:
			var saved=Profile.new(catalog)
			if not saved.load_from(profile.path):quit(1);return
			s=Drive.new()
			if not s.start_profile(w,saved,Career.new(catalog,saved.data),"aurora",w.spawn("works")):quit(1);return
			profile=saved
			t=s.journey.tour
			t.enabled=true
			if not t.data.places.has("bays") or not t.data.best.has("deck/1/aurora"):quit(1);return
		var credit=profile.data.credits
		var fuel=s.journey.energy.left
		if not t.enter(s,"deck",alt):quit(1);return
		pilot=Driver.new().lay(t.course.line,19.,4.7)
		var contacts=0
		for i in 5500:
			s.step(1./60.,pilot.controls(s.player))
			if s.player.airborne or s.player.belly>.001:contacts+=1
			if t.id=="":break
		print("DECK ",alt," ",t.result," contact frames ",contacts," hits ",t.bumps)
		if not t.result.get("won",false) or t.bumps>0 or contacts>0 or not s.save_drive():
			quit(1)
			return
		if profile.data.credits!=credit+t.result.cash.x or s.journey.energy.left>=fuel:
			quit(1)
			return
	print("VALLEY ENCOUNTER OK")
	quit()
