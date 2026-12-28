extends SceneTree
## Drive from the same start to the same finish using the road pilot. Its
## throttle, brake and steering feed the game's fixed-step vehicle. The only
## transform write is Drive.open() before each run.
const Valley=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
var world:=Valley.new()
var rig:=Node3D.new()

func clearance(c,visual:Dictionary)->float:
	Geometry.ground_carrier(rig,visual,c,c.track,.0)
	var shell=c.dynamics.shell
	var pose:=rig.global_transform
	var gap:=INF
	for x:float in [-shell.width+shell.cut,shell.width-shell.cut]:
		for z:float in [-shell.tail,0.,shell.nose]:
			var sample:Vector3=pose*Vector3(x,c.clearance,z)
			gap=minf(gap,sample.y-c.track.height(Vector2(sample.x,sample.z)))
	return gap

var fleet:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
var errors:=0
var checks:=0
var output:Array=[]
var options:Dictionary={}

func check(ok:bool,what:String):
	checks+=1
	if ok:return
	if errors<30:push_error(what)
	errors+=1

static func points(raw:Array)->PackedVector2Array:
	var result:=PackedVector2Array()
	for u in raw:result.append(Vector2(u[0],u[1]))
	return result

func attempt(title:String,p:PackedVector2Array,car:int,reverse:bool,speed:float,lat:float,allowed_air:=0):
	# A packed route is shared by every driver. Keep its reference direction.
	if reverse:
		p=p.duplicate()
		p.reverse()
	var driver=Driver.new().lay(p,speed,lat)
	var sim=Drive.new()
	sim.open(world,fleet[car],driver.departure())
	var start:=Vector2(sim.player.pos.x,sim.player.pos.z)
	var air:=0
	var time:=0.
	var track:=0.
	var bump:=0.
	var last:=sim.player.pos as Vector3
	var visual={"chassis":{}}
	var low:=INF
	var floor_peak:=0.
	var low_surface:=-1
	var ceiling:=0.
	var narrow:Vector3
	var first:String=""
	var lifted:String=""
	var name_tag:=title+(" R " if reverse else " F ")+str(fleet[car].id)
	for tick in range(int(60.*(driver.total/3.+12.))):
		sim.step(1./60.,driver.controls(sim.player))
		if sim.player.airborne:
			if air==0:lifted=str(sim.player.pos)
			air+=1
		var here:Vector3=sim.player.pos
		floor_peak=maxf(floor_peak,sim.player.dynamics.floor_load*sim.player.dynamics.mass)
		ceiling=maxf(ceiling,here.y)
		if options.has("gap") or title in ["Parking","Lower","Underdeck"]:
			var ground:=clearance(sim.player,visual)
			if ground<low:
				low=ground
				narrow=here
				low_surface=sim.player.wheels[0].patch.ground
		time+=1./60.
		bump=maxf(bump,absf(last.y-here.y))
		track+=last.distance_to(here)
		last=here
		if sim.collisions>0 and first=="":first=str(here)
		if driver.along>driver.total-.33:break
		if driver.offset>16. or time>7. and sim.player.speed<.06:break
	var data:={"name":title,"reverse":reverse,"car":fleet[car].id,"metres":snappedf(track,.01),
		"seconds":snappedf(time,.001),"top":snappedf(driver.highest*3.6,.01),"air":air,
		"max_step":snappedf(bump,.001),"offset":snappedf(driver.max_error,.01),
		"hits":sim.collisions,"missed":snappedf(driver.total-driver.along,.01),"first":first,"first_lift":lifted}
	if is_finite(low):
		data.clearance_mm=snappedf(low*1000.,.1)
		data.ground=low_surface
		data.floor_peak_n=snappedf(floor_peak,.1)
		data.peak_y=snappedf(ceiling,.01)
		data.tightest=str(narrow)
		print("CLEAR ",name_tag," gap ",data.clearance_mm," mm at ",narrow," peak ",data.peak_y," bed ",low_surface," tray ",data.floor_peak_n," N")
		# A visible intersection and a solver load are different failures.
		# The loose, deformable approaches do not all have a paved floor.
		if title in ["Foundry","FoundryStreet","Casting","CastingStreet","Wheelshop","WheelStreet",
			"Parking","Lower","Underdeck","Cargo","Taxi","Pits","Repair","Bin","Layby","FuelNorth",
			"FuelSouth","Refuge","TimberCut","Alpine","Portal","Spur","Haul","Loading"]:
			check(low>.0,name_tag+" apron clip "+str(narrow))
			check(floor_peak<=.05,name_tag+" floor force "+str(floor_peak))
		if title in ["Parking","Lower","Underdeck"]:
			check(ceiling>=30.75 if title=="Parking" else ceiling<29.,name_tag+" wrong level")
	print("ROAD ",name_tag," ",data.metres," m ",data.seconds," s ",data.top," km/h air ",air,
			" hits ",data.hits," ",first," left ",data.missed," max ",data.max_step," offset ",data.offset)
	output.append(data)
	check(start.distance_to(p[0])<.31,name_tag+" displaced at departure")
	check(driver.total-driver.along<.36,name_tag+" did not arrive "+str(last))
	check(air<=allowed_air,name_tag+" airborne "+str(air)+" at "+lifted)
	check(sim.collisions==0,name_tag+" hit "+first)
	check(bump<.2,name_tag+" vertical step "+str(bump))

func _initialize():
	call_deferred("run")

# Approach speeds in m/s before curvature and grade limits. The quarry,
# slip, water gauge and narrow hairpins are manoeuvring checks. --cap and
# --lat can override both for paired measurements between two routes.
static func speed_limit(label:String)->float:
	match label:
		"Gauge","Basin":return 7.8
		"Skidder","Timber","TimberCut":return 9.
		"Rescue","Marina","Slip","Outlook","Trailer":return 10.
		"Screen","Bench","LowerBelt","Tipper","Sampling","Load":return 11.2
		"Portal","Spur","Alpine","Layby","FuelNorth","FuelSouth","Refuge":return 11.6
	return 35. if label.ends_with("Street") else 16.

func run():
	root.add_child(rig)
	for arg in OS.get_cmdline_user_args():
		var pair:=arg.trim_prefix("--").split("=",true,1)
		options[pair[0]]=pair[1] if pair.size()>1 else "true"
	if not world.open(false):quit(2);return
	fleet.append(preload("res://traccia/spec.gd").build())
	var paths:Array=world.yards.courts.plan.paths.duplicate()
	if options.has("paths"):
		paths=JSON.parse_string(FileAccess.get_file_as_string(options.paths))
	for lane in paths:
		if options.has("only") and not str(lane[0]) in options.only.split(","):continue
		var p:=points(lane[2])
		var bypass:bool=lane[0].ends_with("Street")
		for i in options.get("cars","0").split(","):
			for reverse in [false,true]:
				attempt(lane[0],p,int(i),reverse,float(options.get("cap",speed_limit(lane[0]))),
					float(options.get("lat",6.4 if bypass else 3.89)))
	if options.has("output"):
		var save:=FileAccess.open(options.output,FileAccess.WRITE)
		save.store_string(JSON.stringify(output,"\t"))
		save.close()
	check(not output.is_empty(),"No courtyards")
	print("YARDS ",output.size()," drives ",checks," checks ",errors," failures")
	rig.queue_free()
	quit(1 if errors else 0)
