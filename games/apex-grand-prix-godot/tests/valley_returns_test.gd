extends SceneTree
## Road recovery and long, full-throttle approaches to the motorway services.
## A single spawn per run, then only normal controls, including reset.
const Valley=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Driver=preload("res://scripts/roam/line_driver.gd")
var fleet:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
var world:=Valley.new()
var checks:=0
var failures:=0
var options:Dictionary={}
var entries:=[]
var returns:=[]
var lines:=[]

func check(condition:bool,note:String):
	checks+=1
	if condition:return
	if failures<24:push_error(note)
	failures+=1

func _initialize():
	for token in OS.get_cmdline_user_args():
		var pair:=token.trim_prefix("--").split("=",true,1)
		options[pair[0]]=pair[1] if pair.size()>1 else "true"
	call_deferred("run")

func restore(lane:String,line:PackedVector2Array,spec:Dictionary):
	var i:=line.size()/2
	var p:=line[i]
	var sign_vector:=line[i+1]-p
	var drive:=Drive.new()
	drive.open(world,spec,Vector3(p.x,atan2(-sign_vector.x,sign_vector.y),p.y))
	var c=drive.player
	var start:=Vector2(c.pos.x,c.pos.z)
	for j in 15:drive.step(1./60.,{"brake":1.})
	var anchor:=world.recovery(Vector2(c.pos.x,c.pos.z))
	drive.step(1./60.,{"reset":true})
	var here:=Vector2(c.pos.x,c.pos.z)
	var label:String=spec.id+" "+lane
	check(drive.resets==1 and here.distance_to(Vector2(anchor.x,anchor.z))<.12,label+" reset")
	check(world.clear_pad(here),label+" unsafe reset "+str(here))
	check(drive.bays.active=="",label+" retained a service ticket")
	for j in 100:drive.step(1./60.,{"throttle":.71})
	var moved:=here.distance_to(Vector2(c.pos.x,c.pos.z))
	check(drive.collisions==0 and moved>1.8,label+" stuck after reset at "+str(here))
	returns.append([spec.id,lane,[start.x,start.y],[here.x,here.y],moved,drive.collisions])

static func layout(line:PackedVector2Array,split:int,limit:float,braking:float)->Driver:
	var driver:=Driver.new()
	driver.braking=braking
	driver.lay(line,91.,limit)
	# Take the actual service road. Brake *before* the first short-radius
	# bend and finish at the light vehicle pumps. No speed or force writes.
	var parking:Driver=Driver.new().lay(line.slice(split-3),11.61,3.8)
	for i in range(split-3,line.size()):
		driver.speeds[i]=parking.speeds[i-split+3]
	driver.plan_braking()
	return driver

func fast(lane:String,target:PackedVector2Array,spec:Dictionary):
	var highway:PackedVector2Array=world.routes.bypass.path
	var north:=lane=="FuelNorth"
	var path:=PackedVector2Array()
	for k in range(321,425) if north else range(539,452,-1):path.append(highway[k])
	var split:=path.size()+3
	path.append_array(target)
	var tag:=lane+"Fast"
	if not lines.any(func(t):return t[0]==tag):
		var pairs:=[]
		for xy in path:pairs.append([xy.x,xy.y])
		lines.append([tag,7.,pairs,split])
	var driver:=layout(path,split,float(options.get("lat",8.6)),float(options.get("braking",6.46)))
	var sim:=Drive.new()
	sim.open(world,spec,driver.departure())
	var peak:=0.
	var max_cross:=0.
	var sign_at:=(406-321 if north else 539-478)
	var entry:=driver.distance[split]
	var road_sign:=Vector2(1721.198,15.735) if north else Vector2(1898.635,-661.402)
	var tangent:=path[sign_at-1].direction_to(path[sign_at+1])
	var advance:=driver.distance[sign_at]+tangent.dot(road_sign-path[sign_at])
	var at_sign:=0.
	var on_ramp:=0.
	var tick_sign:=-1
	var tick_split:=-1
	var pre:=0.
	var event_log:=[]
	var error_at:=""
	var car=sim.player
	for tick in 5200:
		var action:=driver.controls(car)
		if driver.along>advance and tick_sign<0:
			tick_sign=tick
			at_sign=car.speed_kmh
		if driver.along>entry and tick_split<0:
			tick_split=tick
			on_ramp=car.speed_kmh
		if driver.along>advance-100. and driver.along<advance+40.:pre=maxf(pre,car.speed_kmh)
		sim.step(1./60.,action)
		if tick%20==0:event_log.append([tick,car.pos.x,car.pos.z,car.speed_kmh,action.throttle,action.brake,driver.offset])
		if sim.collisions>0 or driver.offset>14. or (tick>600 and car.speed<.077):
			error_at=str(car.pos)
			break
		peak=maxf(peak,car.speed_kmh)
		max_cross=maxf(max_cross,driver.offset)
		if driver.along>=driver.total-.33:break
	var left:=driver.total-driver.along
	var label:String=spec.id+" "+lane
	check(peak>140.,label+" did not approach at speed")
	check(tick_sign>0 and tick_split>tick_sign,label+" never reached the slip")
	check(sim.collisions==0 and sim.resets==0 and left<.36,label+" failed at "+error_at)
	entries.append({"car":spec.id,"road":lane,"v_peak":peak,"v_approach":pre,"v_sign":at_sign,"v_exit":on_ramp,"advance_m":entry-advance,
		"lead_s":(tick_split-tick_sign)/60.,"cross":max_cross,"hits":sim.collisions,"left":left,"stop":error_at,"trace":event_log})
	print("EXIT ",label," peak ",roundi(peak)," sign ",roundi(at_sign)," turn ",roundi(on_ramp),
		" offset ",snappedf(max_cross,.01)," m   left ",snappedf(left,.01)," ",error_at)


# Check sight lines to both repeat signs from a low seat. An upright in
# front of the south sign used to obscure the exit legend all the way from
# 180 km/h to the start of the taper. Also check the sign on the other side.
func repeat_sign(zone:Vector2,eyes:Array):
	var panel:Array=[]
	for box in world.yards.courts.plan.hard:
		if box[3]>8. and box[4]>2.2 and zone.distance_to(Vector2(box[0],box[2]))<9.:
			panel=box
			break
	check(not panel.is_empty(),"Missing service area sign near "+str(zone))
	if panel.is_empty():return
	var centre:=Vector2(panel[0],panel[2])
	var axis:=Vector2(cos(panel[6]),sin(panel[6]))
	for start:Vector2 in eyes:
		var eye:=world.field_height(start)+1.08
		var occluded:=false
		for i in range(-10,11):
			var target:Vector2=centre+axis*(i*.045*panel[3])
			var steps:=ceili(start.distance_to(target)/.25)
			for k in range(1,steps-2):
				var t:=float(k)/steps
				var p:=start.lerp(target,t)
				var h:=lerpf(eye,panel[1],t)
				if world.obstacles.correction(p,Vector2.ZERO,0.,.11,h-.22,h+.22)!=Vector2.ZERO:
					occluded=true
					break
			if occluded:break
		check(not occluded,"Roadside furniture in front of "+str(centre)+" viewed from "+str(start))

func run():
	if not world.open(false):
		quit(2)
		return
	fleet.append(preload("res://traccia/spec.gd").build())
	repeat_sign(Vector2(1886.,-530.),[Vector2(1916.831,-598.765),Vector2(1913.675,-574.32),Vector2(1910.513,-556.014)])
	repeat_sign(Vector2(1728.,-65.),[Vector2(1706.382,-39.431)])
	for lane in world.yards.courts.plan.paths:
		var line:=PackedVector2Array()
		for coord in lane[2]:line.append(Vector2(coord[0],coord[1]))
		if not options.has("only-fast"):
			for i in [0,3]:restore(lane[0],line,fleet[i])
		if lane[0] in ["FuelNorth","FuelSouth"] and not options.has("only-reset"):
			for i in options.get("cars","0,3,4,9,10").split(","):fast(lane[0],line,fleet[int(i)])
	if not options.has("only-fast"):check(returns.size()>50,"no recoveries")
	if not options.has("only-reset"):check(not entries.is_empty(),"no service areas")
	if options.has("output"):
		var save:=FileAccess.open(options.output,FileAccess.WRITE)
		save.store_string(JSON.stringify({"resets":returns,"entries":entries,"paths":lines}))
		save.close()
	print("RETURN ",returns.size()," resets, ",entries.size()," fast approaches, ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
