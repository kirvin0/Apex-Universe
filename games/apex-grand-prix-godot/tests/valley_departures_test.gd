extends SceneTree
## Runs real controls for the same launches as the GPU test. -- <car-id>
## limits this to one car; use parallel, separate process user directories.
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Routes=preload("res://tests/valley_routes.gd")
const DT:=1./60.
var g:=Map.new()
var checks:=0
var failed:=0

func _initialize():
	if not g.open(false):quit(1);return
	var args:=OS.get_cmdline_user_args()
	var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	for spec in cars:
		if args.size() and not spec.id in args:continue
		for site in g.launch_sites:
			try_line(site.id,spec,true)
		if spec.id in ["aurora","tempest","volt"]:try_line("fen",spec,false)
	print("VALLEY DEPARTURES ",checks," checks, ",failed," failures")
	quit(1 if failed>0 or checks==0 else 0)

func try_line(site:String,spec:Dictionary,edge:bool):
	# Give every trial the same untouched bank. Re-entering prior tracks
	# is a separate, deliberately retained case in valley_mobility_test.
	g.ruts=Map.RutField.new()
	g.seconds=0.
	var pilot=Routes.launch(g,site,edge)
	var sim:=Drive.new()
	sim.open(g,spec,g.spawn(site))
	var car=sim.player
	var airborne:=0.
	var wet:=.0
	var in_channel:=0.
	var creep:=0.
	for tick in (24 if edge else 36)*60:
		sim.step(DT,pilot.controls(car))
		if car.airborne:airborne+=DT
		if tick==719:
			in_channel=pilot.along
			creep=car.speed
		for wheel in car.wheels:
			wet=maxf(wet,wheel.patch.water)
	var ok:bool=sim.collisions==0 and pilot.max_error<5.0
	if edge:
		ok=ok and pilot.along>160. and pilot.along+2.<pilot.total and car.speed>1.
		if site=="works":ok=ok and airborne>.08
	else:
		ok=ok and in_channel>43. and in_channel<80. and wet>.15
		if spec.id=="volt":
			# Four driven contacts crawl through, then regain momentum.
			ok=ok and creep>.24 and creep<1. and pilot.along>110. and car.speed>8.
		else:
			ok=ok and creep<.24 and pilot.along<80. and car.speed<.24 and car.belly>.05
		print("Water crossing at 12s ",spec.id," ",in_channel," m / ",creep*3.6," km/h")
	var msg:="%s %s %s   %.0f m   v %.1f  max %.1f   dev %.2f   contacts %d  air %.2f  water %.3f"%[
		site,spec.id,"" if edge else "channel",pilot.along,car.speed_kmh,pilot.highest*3.6,
		pilot.max_error,sim.collisions,airborne,wet]
	checks+=1
	if ok:print(msg)
	else:
		push_error(msg)
		failed+=1
