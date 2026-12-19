extends SceneTree
const Route=preload("res://scripts/roam/echo_trail.gd")
const Ledger=preload("res://scripts/roam/ledger.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Guide=preload("res://scripts/roam/navigator.gd")
const Driver=preload("res://tests/valley_driver.gd")
const DT=1./60.
var fails:=0

func check(ok:bool,msg:String)->void:
	if not ok:
		fails+=1
		printerr("FAIL ",msg)

func _initialize():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var profile:=NativeProfile.new(catalog)
	profile.path="user://tests/valley-signal-%s.json"%Time.get_ticks_usec()
	var career:=NativeCareer.new(catalog,profile.data)
	var shared:=Map.new()
	if not shared.open(false):quit(1);return
	var old:=Ledger.normalize({"found":true,"signal_found":"false"})
	check(old.found and not old.signal_found,"A legacy lake discovery does not reveal the second secret")
	var path:=Route.passage()
	var state:=Route.new()
	for pt in path:state.step(pt,DT,true)
	check(state.age<0. and state.gate==0,"No airborne activation")
	state.reset()
	for pt in path:state.step(pt,DT,false)
	state.step(Vector2.ZERO,DT,false)
	check(not state.step(Route.CLEARING,2.,false) and state.gate==0,"No teleport credit")
	state.step(Route.CLEARING,1.,false)
	var stamp:=state.age
	state.step(Route.CLEARING,0.,false)
	check(stamp>0. and state.age==stamp,"Animation follows the simulation clock")
	var nav:=Guide.new()
	var old_trace:=nav.trail.duplicate()
	var start:=int(profile.data.credits)
	var xp:=int(profile.data.xp)
	for attempt in 2:
		if attempt==1:
			var path_on_disk:=profile.path
			profile=NativeProfile.new(catalog)
			check(profile.load_from(path_on_disk),"Profile reloaded from disk")
			career=NativeCareer.new(catalog,profile.data)
		var driver:=Driver.new()
		driver.stop_at_end=true
		driver.lay(path,3.45,2.1)
		var sim:=Drive.new()
		if not sim.start_profile(shared,profile,career,"aurora",driver.departure()):quit(2);return
		check(sim.journey.records.signal_found==(attempt==1),"Persistent ownership")
		for i in 3450:
			sim.step(DT,driver.controls(sim.player))
			if sim.collisions>0:break
			if driver.along>driver.total-4.:break
		print("run ",attempt," ",driver.along," / ",driver.total," hits=",sim.collisions," max lateral error=",driver.max_error," p=",sim.player.pos)
		check(driver.along>driver.total-6. and sim.collisions==0,"Stock car reaches the clearing without contact")
		check(sim.journey.echo.age>=1.8,"Event plays even on replay")
		check(sim.save_drive() and profile.data.native.valley.signal_found,"Discovery saved")
		nav.follow(sim.player,sim.journey)
		check(not nav.found and not nav.destination().is_finite(),"No map overlay or navigation target")
		check(nav.trail==old_trace and not old_trace.is_empty(),"Existing lake route stays unchanged")
		check(sim.journey.records.signal_found,"New record survives normalization")
		check(int(profile.data.credits)==start+404 and int(profile.data.xp)==xp+101,"Paid only once")
		sim.journey.relocate()
		check(sim.journey.echo.age<0. and sim.journey.echo.gate==0,"Fast travel clears local progress")
	print("Valley signal failures: ",fails)
	quit(1 if fails else 0)
