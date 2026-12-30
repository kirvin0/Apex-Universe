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

## Optional mesh check. The public clearance number describes a nominal
## rectangle. A low splitter, a tucked-in corner and the tyre path may all
## differ from that rectangle. Test the actual player shell in its sprung pose.
## Keep a low vertex per 60 mm cell, and revisit all low vertices at tight
## sections. Wheels and objects rendered only into the shadow map are excluded.
class BodyProbe:
	var samples:=PackedVector3Array()
	var labels:=PackedStringArray()
	var full:=PackedVector3Array()
	var parts:=PackedStringArray()
	var low:=INF
	var piece:=""
	var at:=Vector3.ZERO
	var pose_count:=0
	var dense:=0
	var tested:=0
	var nominal_at:=INF

	func build(scene:Node,spec:Dictionary)->bool:
		var path:="res://assets/cars/%s-player.glb"%spec.id
		if spec.id!="traccia" and not ResourceLoader.exists(path):return false
		var root:=Node3D.new()
		scene.add_child(root)
		var view:Node3D
		if spec.id=="traccia":
			var form:=preload("res://traccia/form.gd").new()
			root.add_child(form)
			form.setup()
			view=form
		else:
			view=(load(path) as PackedScene).instantiate()
			root.add_child(view)
			preload("res://assets/native_assets.gd").apply_source_visibility(view)
			preload("res://scripts/presentation/coachwork.gd").fit(view,spec.id,false,true,"high")
		var binding:=Geometry.bind(view,spec)
		var bins:={}
		var seen:={}
		for m:MeshInstance3D in view.find_children("*","MeshInstance3D",true,false):
			if not m.mesh or not m.is_visible_in_tree() or m.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:continue
			var tyre:=false
			for corner in binding.corners.values():
				var hub=corner.pivot
				if is_instance_valid(hub) and (hub==m or hub.is_ancestor_of(m)):tyre=true
			if tyre:continue
			var frame:Transform3D=root.global_transform.affine_inverse()*m.global_transform
			for s in m.mesh.get_surface_count():
				var points:PackedVector3Array=m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for point in points:
					var v:=frame*point
					# A hard normal or UV seam can duplicate a position many
					# times. Reuse exact points only, preserving the first label.
					if v.y>.255 or seen.has(v):continue
					seen[v]=true
					var k:=Vector2i(roundi(v.x/.06),roundi(v.z/.06))
					if not bins.has(k) or v.y<full[bins[k]].y:bins[k]=full.size()
					full.append(v)
					parts.append(str(m.name))
		for i in bins.values():
			samples.append(full[i])
			labels.append(parts[i])
		root.free()
		return samples.size()>10

	func scan(sim_car,frame:Transform3D,exhaustive:bool)->float:
		var current:=INF
		var points:=full if exhaustive else samples
		var names:=parts if exhaustive else labels
		tested+=points.size()
		for i in points.size():
			var p:=frame*points[i]
			var delta:float=p.y-sim_car.track.height(Vector2(p.x,p.z))
			current=minf(current,delta)
			if delta<low:
				low=delta
				piece=names[i]
				at=p
		return current

	func record(car,frame:Transform3D,at_minimum:bool)->void:
		pose_count+=1
		var gap:=scan(car,frame,false)
		if gap<.012 or at_minimum:
			dense+=1
			gap=scan(car,frame,true)
		if at_minimum:nominal_at=gap

	func report()->Dictionary:
		return {"model_clearance_mm":snappedf(low*1000.,.1),"body_part":piece,
			"nearest_vertex":str(at),"at_min_nominal_mm":snappedf(nominal_at*1000.,.1),
			"mesh_poses":pose_count,"points":samples.size(),"source_points":full.size(),
			"dense_poses":dense,"sampled_vertices":tested}

## The cliff wall at the overlook used to release the chase boom in 0.58 m
## steps. Measure the actual view vector at fixed 60 Hz with no orbit input.
## --lens also follows other lanes, including both floors of the deck.
## --pan feeds a steady right-stick command through the game's orbit code.
class ViewProbe:
	const Lens=preload("res://scripts/roam/lens.gd")
	var lens:=Lens.new()
	var orbit:=preload("res://scripts/presentation/race_look.gd").new()
	var pan:=.0
	var chase:=preload("res://scripts/presentation/race_camera_motion.gd").new()
	var last_ray:=Vector3.ZERO
	var max_turn:=0.
	var max_step:=0.
	var last_eye:=Vector3.ZERO
	var overlaps:=0
	var ticks:=0

	func record(c,pose:Transform3D):
		chase.aspect=16./9.
		var v:=Vector3(c.vx,0.,c.vz)
		for _warm in (31 if ticks==0 else 1):
			var frame:Dictionary=chase.sample("chase",pose,pose,Vector3.ZERO,v,v.length(),1./60.,ticks==0,float(c.spec.body.L))
			if ticks>30 and not is_zero_approx(pan):
				orbit.orbit(frame,chase.anchor,1./60.,Vector2(pan,0.),false,c.speed_kmh/3.6)
			lens.adjust(frame,"chase",c,1./60.,ticks==0)
			var eye:Vector3=frame.position
			var ray:Vector3=(frame.target-eye).normalized()
			if ticks>30:
				max_turn=maxf(max_turn,rad_to_deg(last_ray.angle_to(ray)))
				max_step=maxf(max_step,last_eye.distance_to(eye))
			last_eye=eye
			last_ray=ray
			ticks+=1
			var q:=Vector2(eye.x,eye.z)
			if eye.y<=Lens._floor(c.track,q,c.ride_y)+.04 or eye.y>=Lens._ceiling(c.track,q,c.ride_y)-.04 or c.track.obstacles.correction(q,Vector2.ZERO,0.,.04,eye.y-.04,eye.y+.04)!=Vector2.ZERO:
				overlaps+=1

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
	var probe:ViewProbe
	if options.has("lens") or options.has("pan") or (title=="Alpine" and reverse):
		probe=ViewProbe.new()
		if options.has("pan"):probe.pan=-.48 if reverse else .48
	var body:BodyProbe
	if fleet[car].id in options.get("body","").split(",") and title in options.get("body-lanes","Parking").split(","):
		body=BodyProbe.new()
		if not body.build(root,fleet[car]):
			check(false,"No player shell for "+str(fleet[car].id))
			return
	var name_tag:=title+(" R " if reverse else " F ")+str(fleet[car].id)
	for tick in range(int(60.*(driver.total/3.+12.))):
		sim.step(1./60.,driver.controls(sim.player))
		if sim.player.airborne:
			if air==0:lifted=str(sim.player.pos)
			air+=1
		var here:Vector3=sim.player.pos
		floor_peak=maxf(floor_peak,sim.player.dynamics.floor_load*sim.player.dynamics.mass)
		ceiling=maxf(ceiling,here.y)
		if probe or body or options.has("gap") or title in ["Parking","Lower","Underdeck"]:
			var ground:=clearance(sim.player,visual)
			if probe:probe.record(sim.player,rig.global_transform)
			if body:body.record(sim.player,rig.global_transform,ground<low)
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
			"FuelSouth","Refuge","TimberCut","Alpine","Portal","Spur","Haul","Loading",
			"ScaleThrough","ScaleCentre","ScaleStreet","ScaleEdge"]:
			check(low>.0,name_tag+" apron clip "+str(narrow))
			check(floor_peak<=.05,name_tag+" floor force "+str(floor_peak))
		if title in ["Parking","Lower","Underdeck"]:
			check(ceiling>=30.75 if title=="Parking" else ceiling<29.,name_tag+" wrong level")
	print("ROAD ",name_tag," ",data.metres," m ",data.seconds," s ",data.top," km/h air ",air,
			" hits ",data.hits," ",first," left ",data.missed," max ",data.max_step," offset ",data.offset)
	if body:
		data.merge(body.report())
		print("METAL ",name_tag," ",data.model_clearance_mm," mm ",body.piece," at ",body.at," poses ",body.pose_count)
		check(body.low>0. and body.pose_count>0,name_tag+" mesh intrusion at "+str(body.at))
	if probe:
		data.merge({"camera_clips":probe.overlaps,"camera_turn_deg":probe.max_turn,"camera_step_m":probe.max_step})
		check(probe.overlaps==0,name_tag+" chase eye inside an obstruction")
		if options.has("pan"):
			data.stick_x=probe.pan
			if fleet[car].id=="pinnacle" and title in ["Repair","Portal","Foundry","Underdeck"]:
				check(probe.max_turn<12. and probe.max_step<2.,name_tag+" abrupt orbit "+str(probe.max_turn))
		elif title=="ScaleEdge":
			# The car still fits under the repeater when the rear camera
			# does not. A clean contact log alone misses this failure.
			check(probe.max_turn<2. and probe.max_step<.69,name_tag+" camera under the canopy head")
		elif title=="Alpine" and reverse:
			check(probe.ticks>90 and probe.max_turn<2.,name_tag+" abrupt wall release "+str(probe.max_turn))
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
		"Wings","Relay":return 11.4
		"Skidder","Timber","TimberCut":return 9.
		"Rescue","Marina","Slip","Outlook","Trailer":return 10.
		"Screen","Bench","LowerBelt","Tipper","Sampling","Load":return 11.2
		"Portal","Spur","Alpine","Layby","FuelNorth","FuelSouth","Refuge":return 11.6
	return 35. if label.ends_with("Street") else 16.

# At T-01 both access roads climb to the garage. Their raised shoulder
# must not reshape the neighbouring 12.6 m road or its wheel tracks.
func verify_pass():
	var road:Dictionary=world.routes["pass"]
	var line:PackedVector2Array=road.path
	var worst:=0.
	var at:=Vector2i.ZERO
	for i in range(469,480):
		var tangent:=line[i].direction_to(line[i+1])
		for j in 20:
			var p:=line[i].lerp(line[i+1],j*.05)
			for side in range(-13,14):
				var xy:=Vector2i((p+tangent.orthogonal()*(float(side)/13.*road.width*.5)).round())
				var cut:=absf(world.yards.cut.get((xy.y+2048)*4096+xy.x+2048,0.))
				if cut>worst:
					at=xy
					worst=cut
	check(worst<.0005,"T-01 fill on main carriageway "+str(at)+" displacement "+str(worst))

func verify_approaches():
	const Ground=preload("res://scripts/roam/ground.gd")
	var tyre:=Ground.Patch.new()
	var edge:=Ground.Patch.new()
	# Some seams looked sealed from the roof, but reached grass or
	# deep gravel on the outer tyre line. Probe the actual substrate.
	var waypoints:={
		"Cargo":[.0,492.,Ground.CONCRETE,.0,0.],
		"Wings":[.0,425.,Ground.CONCRETE,.0,0.],
		"Relay":[.0,453.,Ground.CONCRETE,.0,0.],
		"Sampling":[90.,109.,Ground.GRAVEL,.003,.017],
		"Skidder":[48.,97.,Ground.GRAVEL,.008,.024]}
	var finish_count:=0
	for lane in world.yards.courts.plan.paths:
		if not waypoints.has(lane[0]):continue
		var target:Array=waypoints[lane[0]]
		var drawn:=points(lane[2])
		var distance:=0.
		var probes:=0
		var seam:=""
		for i in range(1,drawn.size()):
			var delta:=drawn[i]-drawn[i-1]
			var length:=delta.length()
			var n:=ceili(length/.4)
			for j in n:
				var at:=distance+length*float(j)/n
				if at<target[0] or at>target[1]:continue
				for side:float in [-.94,0.,.94]:
					var v:=drawn[i-1]+delta*(float(j)/n)+side*delta.normalized().orthogonal()
					world.base_material(v,tyre)
					probes+=1
					if seam=="" and (tyre.ground!=target[2] or tyre.depth<target[3] or tyre.depth>target[4]):
						seam=str(lane[0])+" surface discontinuity at "+str(v)
			distance+=length
		check(seam=="",seam)
		check(probes>120,"Missing approach samples "+str(lane[0]))
		finish_count+=1
	check(finish_count==waypoints.size(),"Missing surfaced links")
	for sample in [[-1165,-439,-432],[-1142,-248,-254]]:
		world.base_material(Vector2(sample[0],sample[1]),tyre)
		world.base_material(Vector2(sample[0],sample[2]),edge)
		check(tyre.ground==Ground.SAND and tyre.depth>.003 and tyre.depth<.035,"Truck lane lost its working layer")
		check(edge.ground==Ground.SAND and edge.depth>.18 and edge.depth>tyre.depth*6.,"Sand flattened off the haul road")
	world.base_material(Vector2(1140,-1339),tyre)
	world.base_material(Vector2(1135,-1337),edge)
	check(tyre.ground==Ground.GRAVEL and tyre.water==0.,"Mud across dry exit from gauge yard")
	check(edge.water>.0 and edge.depth>.06,"The shoulder of the ford must stay soft and wet")
	var deck:=Vector2(1140,-1337)
	world.base_material(deck,tyre)
	check(tyre.ground==Ground.ROAD and tyre.water==0.,"Missing dry deck at the gauge")
	check(absf(world.field_height(deck)-world.base_height(deck))<.015,"Step from the apron onto the deck")
	var visible:=world.visible_bed().to_float32_array()
	for p:Vector2i in [Vector2i(-710,-1400),Vector2i(-706,-1387),Vector2i(-731,-1358),Vector2i(-1165,-439),
			Vector2i(1140,-1337),Vector2i(545,-417),Vector2i(1848,-375),Vector2i(-1280,1207)]:
		var k:=(p.y+2048)*4096+p.x+2048
		check(absf(visible[k]-world.field_height(Vector2(p)))<.0001,"Road collision and relief disagree at "+str(p))
	for x in [573,574]:
		var wet:=Vector2(x,-431)
		world.base_material(wet,tyre)
		check(tyre.ground==Ground.CONCRETE and tyre.water>.01,"Trailer needs grip below the water line")
		check(absf(world.field_height(wet)+tyre.water-10.)<.005,"Slipway changed the lake level")
	# The lower panel must remain above the highest bank across its width.
	for row in world.yards.courts.plan.hard:
		if absf(row[0]+704.666)<.08 and absf(row[2]+1400.552)<.08:
			var grade:=world.field_height(Vector2(row[0],row[2]))
			var head:float=row[1]+row[4]*.5-grade
			check(head>1.92 and head<2.71,"Pass sign covered by the new fill")
			check(row[1]-row[4]*.5<grade,"Pass sign above terrain")
			return
	check(false,"Missing pass sign")

func verify_logging_road():
	const Ground=preload("res://scripts/roam/ground.gd")
	var tyre:=Ground.Patch.new()
	var edge:=Ground.Patch.new()
	var ford:=Ground.Patch.new()
	world.base_material(Vector2(-57,-557),tyre)
	world.base_material(Vector2(-61,-557),edge)
	world.base_material(Vector2(-44,-603),ford)
	check(tyre.ground==Ground.LOAM and tyre.depth>.010 and tyre.depth<.024,"Lost the shallow working layer on the timber road")
	check(edge.depth>tyre.depth*3.,"Shoulder was hardened with the loading lane")
	check(is_equal_approx(ford.water,.025),"Timber grade drained the low point")

func verify_ramps():
	const Ramp=preload("res://scripts/roam/parking_ramp.gd")
	const Spans=preload("res://scripts/roam/corridors.gd")
	# The baked underside is also checked by the generator. Check the
	# independently batched concrete, arrows and acoustic levels here.
	var concrete:=0
	var stripes:=0
	for key in world.yards.blocks:
		for xf:Transform3D in world.yards.blocks[key]:
			var p:=xf.origin
			if p.z<Ramp.START or p.z>=Ramp.END:continue
			var x:float=-1387. if p.x<-1372.5 else -1358.
			if absf(x-p.x)>5.39:continue
			if key.y==8 and is_equal_approx(xf.basis.x.length(),13.):
				concrete+=1
				var surface:=p+xf.basis.y*.5
				check(absf(surface.y-Ramp.height(x,surface.z))<.001,"P2 concrete step at "+str(p))
			if key.y==12 and absf(p.x-x)<1.17:
				stripes+=1
				for sign_z in [-.5,.5]:
					var tip:Vector3=xf*Vector3(0.,.5,sign_z)
					var gap:=tip.y-Ramp.height(x,tip.z)
					check(gap>.0 and gap<.019,"Raised arrow at "+str(tip))
	check(concrete==2*(Ramp.END-Ramp.START) and stripes==32,"Missing ramp or arrows")
	for x in [-1387.,-1358.]:
		for i in range(2*(Ramp.END-Ramp.START)+1):
			var z:=Ramp.START+.5*i
			var expected:=Ramp.height(x,z)
			var road:=Spans.elevation(world.structures.bridges,Vector2(x,z))
			check(absf(road-expected)<.001,"P2 tyre at "+str(z))
			check(world.yards.courts.enclosure(Vector3(x,road+.18,z))<.01,"Echo on open ramp at "+str(z))
		check(world.yards.courts.enclosure(Vector3(x,25.19,1252.))>.68,"No echo below P2")

func verify_airfield_links():
	const Ground=preload("res://scripts/roam/ground.gd")
	var tyre:=Ground.Patch.new()
	var count:=0
	var probes:=0
	for site in world.yards.premises.by_id.values():
		if site.existing or not str(site.id).begins_with("air-"):continue
		count+=1
		var face:=Vector2(site.door.x,site.door.z)
		var street:PackedVector2Array=world.routes[site.street].path
		var end:=Vector2(INF,INF)
		for i in range(1,street.size()):
			var q:=Geometry2D.get_closest_point_to_segment(face,street[i-1],street[i])
			if q.distance_squared_to(face)<end.distance_squared_to(face):end=q
		var outward:=face.direction_to(end)
		var start:=face+outward*3.36
		var n:=ceili(start.distance_to(end)/.27)
		var soft:=0
		var turf:=0
		var blocked:=0
		for i in n+1:
			var centre:=start.lerp(end,float(i)/n)
			if not world.obstacles.available(centre,world.field_height(centre),1.37):blocked+=1
			for dx:float in [-.955,.0,.955]:
				var p:=centre+dx*outward.orthogonal()
				world.base_material(p,tyre)
				probes+=1
				if tyre.water>0. or tyre.ground>Ground.CONCRETE or tyre.depth>.001:soft+=1
				if not world.colour.is_empty() and tyre.ground==Ground.CONCRETE:
					var k:=((roundi(p.y)+2048)*4096+roundi(p.x)+2048)*4
					if world.splat[k]<231 or world.colour[k+1]>world.colour[k]+11:turf+=1
		check(blocked==0,"Blocked frontage "+str(site.id))
		check(soft==0,"Unfinished frontage "+str(site.id))
		check(turf==0,"Visible turf under concrete "+str(site.id))
	check(count==24 and probes>6500,"Airfield frontage survey incomplete")
	print("APRON ",count," doors ",probes," probes with art ",not world.colour.is_empty())

# Four continuous traversals around the weighing platform. The last
# follows the dispatch side instead of the centre of a marked lane.
func station_lanes()->Array:
	var deck:Array=world.yards.courts.plan.stops.scale
	var origin:=Vector2(deck[0],deck[1])
	var lines:={
		"ScaleThrough":[[0,40],[.2,35],[1.2,28],[2.6,23],[3.8,19],[4.5,13],[4.5,8],[4.5,2]],
		"ScaleStreet":[[0,40],[-.38,34],[-1.48,28],[-2.87,22],[-4.1,17],[-4.46,12],[-4.46,5]],
		"ScaleCentre":[[0,41],[0,20],[0,7]],
		"ScaleEdge":[[5,39],[6.5,34],[6.89,29],[6.89,26],[6.38,20],[5.4,14],[4.68,8]],
	}
	var paths:=[]
	for key in lines:
		var half:Array=lines[key]
		var route:=[]
		for n in half.size()*2:
			var point:Array=half[mini(n,2*half.size()-1-n)]
			var p:=origin+Vector2(point[0]-4.5,point[1] if n<half.size() else -point[1]).rotated(deck[4])
			route.append([p.x,p.y])
		paths.append([key,20.,route])
	return paths

func run():
	root.add_child(rig)
	for arg in OS.get_cmdline_user_args():
		var pair:=arg.trim_prefix("--").split("=",true,1)
		options[pair[0]]=pair[1] if pair.size()>1 else "true"
	if not world.open(options.has("art")):quit(2);return
	verify_ramps()
	verify_logging_road()
	verify_approaches()
	verify_pass()
	verify_airfield_links()
	fleet.append(preload("res://traccia/spec.gd").build())
	var paths:Array=world.yards.courts.plan.paths.duplicate()
	if options.has("station"):
		paths=station_lanes()
		options["lens"]="true"
		if not options.has("cap"):options["cap"]="18.2"
		if not options.has("lat"):options["lat"]="4.2"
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
