extends SceneTree
# Production map, authored vehicle hulls and real fixed-step manoeuvres. No
# scene mocks: the same check can run externally against a Windows export.
const Valley=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Crew=preload("res://scripts/roam/convoy_view.gd")
const Structures=preload("res://scripts/roam/structures.gd")
const Stops=preload("res://scripts/roam/roadside.gd")
const Sweep=preload("res://scripts/driving/physics/sweep.gd")
var world:=Valley.new()
var lots:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_sites.json"))
var fleet:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
var checks:=0
var failures:=0

func check(ok:bool,what:String):
	checks+=1
	if ok:return
	if failures<18:push_error(what)
	failures+=1

func over(car,p:Vector2,axis:Vector2,y:float)->bool:
	car.dynamics.height=y
	car.dynamics.ground=y
	return car.overlap_depth(p,axis)>.001

func at(row:Array,x:float,z:float)->Vector2:
	return Vector2(row[0],row[2])+Vector2(x,z).rotated(row[3])

func passages(car):
	for kind in ["BatchPlant","Cooling","BlueHall","JetBay","GarageTent"]:
		var sideways:bool=kind in ["BatchPlant","Cooling"]
		for row:Array in lots[kind]:
			var axis:Vector2=(Vector2.RIGHT if sideways else Vector2.DOWN).rotated(row[3])
			var centre:=at(row,0.,4. if kind=="Cooling" else 0.)
			var size:=28 if kind in ["BlueHall","JetBay"] else 7
			for i in range(-size,size+1):
				var p:=centre+axis*i
				check(not over(car,p,axis,world.field_height(p)),kind+" obstructed "+str(p)+" "+car.spec.id)
			var corner:Vector2
			match kind:
				"BatchPlant":corner=at(row,6.9,2.7)
				"Cooling":corner=at(row,-7.92,0.)
				"GarageTent":corner=at(row,6.26,0.)
				"BlueHall":corner=at(row,15.5,0.)
				"JetBay":corner=at(row,29.5,0.)
			check(over(car,corner,axis,row[1]),kind+" missing post "+str(corner))
	for id in Stops.SITES:
		var s:Dictionary=Stops.SITES[id]
		var along:=Vector2.DOWN.rotated(-s.yaw)
		for j in range(-7,8):
			var p:Vector2=s.at+along*j
			check(not over(car,p,along,world.field_height(p)),id+" obstructed bay "+car.spec.id)
	# Same XZ, different levels. Neither the parked cars nor their deck
	# should become a solid at ground level.
	var bay:=Vector2(-1352,1290)
	check(over(car,bay,Vector2.DOWN,30.8),"Upper parked car missing")
	check(not over(car,bay,Vector2.DOWN,24.),"Parked car hit from below")
	check(not over(car,Vector2(-1387,1227.72),Vector2.DOWN,27.34),"Ramp obstructed")
	check(over(car,Vector2(-1387,1227.72),Vector2.DOWN,24.),"Low underside accessible")

func try_lane(row:Array,x:float,z:float,heading:float,speed:float,ticks:int,minimum:float):
	var sim:=Drive.new()
	var p:=at(row,x,z)
	var yaw:float=row[3]+heading
	var axis:=Vector2.DOWN.rotated(yaw)
	sim.open(world,fleet[0],Vector3(p.x,yaw,p.y))
	var car=sim.player
	car.vx=axis.x*speed
	car.vz=axis.y*speed
	var peak:=0.
	for i in ticks:
		var previous:Vector3=car.pos
		sim.step(1./60.,{"throttle":.25})
		peak=maxf(peak,previous.distance_to(car.pos))
	var along:float=(Sweep.position(car)-p).dot(axis)
	print("LANE ",p," distance ",snappedf(along,.01)," hits ",sim.collisions," max step ",snappedf(peak,.001))
	check(sim.collisions==0 and along>=minimum and peak<.5,"Passage "+str(p))

func causeways():
	# Sample the lip just inside/outside each side. The ford can still
	# bog a tyre, but a sideways crossing must not create a tall step.
	var runs=[preload("res://scripts/roam/field_runs.gd").dry_bank(world.routes["reed-gate"].path),
			world.routes["marsh-cut"].path]
	world.prepare(INF)
	for route in 2:
		var line:PackedVector2Array=runs[route]
		var lip:float=[2.675,2.32][route]
		var largest:=0.
		for j in range(4 if route==0 else 7,46 if route==0 else 37):
			var normal:=line[j-1].direction_to(line[j]).orthogonal()
			for s in [-1,1]:
				for f in [.25,.5,.75]:
					var mid:=line[j-1].lerp(line[j],f)
					var top:=world.base_height(mid+normal*s*(lip-.035))
					var bank:=world.base_height(mid+normal*s*(lip+.035))
					largest=maxf(largest,absf(top-bank))
					check(absf(top-bank)<.17,"Side step at "+str(mid)+" "+str(top-bank))
		print("BANK ",route," max step ",snappedf(largest,.001))

func entrances():
	for id in Stops.SITES:
		var s:Dictionary=Stops.SITES[id]
		for direction in [-1,1]:
			var axis:Vector2=Vector2.DOWN.rotated(-s.yaw)*direction
			var path:=PackedVector2Array()
			for j in range(-10,22):path.append(s.at+axis*j)
			var pilot=preload("res://scripts/roam/line_driver.gd").new().lay(path,9.,4.)
			var sim:=Drive.new()
			sim.open(world,fleet[0],pilot.departure())
			var air:=0
			for tick in 240:
				sim.step(1./60.,pilot.controls(sim.player))
				if sim.player.airborne:air+=1
				if pilot.along>=21.:break
			check(sim.collisions==0 and pilot.along>20. and air==0,"Entrance "+id+" "+str(direction))

func convoy():
	var crew=Crew.new({"net":{"meet":null}})
	var origins:=world.road_points.duplicate()
	for site in world.launch_sites:origins.append(world.spawn(site.id))
	for start in origins:
		var taken:=PackedVector2Array([Vector2(start.x,start.z)])
		for seat in range(1,4):
			var at_seat:=crew.offset(world,start,seat)
			var p:=Vector2(at_seat.x,at_seat.z)
			check(world.separated(p,taken) and world.clear_pad(p),"Unsafe convoy seat "+str(start)+" "+str(p))
			taken.append(p)
	print("CONVOY ",origins.size()," origins, ",origins.size()*3," passenger placements")

func barriers():
	for label in world.yards.props:
		for row in world.yards.props[label]:
			var point:=at(row,1.31,1.31) if label=="Cable" else Vector2(row[0],row[2])
			check(not world.obstacles.available(point,row[1],.2),"Hollow "+label+" "+str(row))
	for label in ["deadwood","fences","rootwood","fittings","rail"]:
		var bytes:PackedByteArray=world.obstacles.bytes(label)
		var cursor:=4
		for i in bytes.decode_u32(0):
			var vertices:=bytes.decode_u32(cursor)
			var bounds:=AABB()
			var points:=bytes.slice(cursor+4,cursor+4+vertices*12).to_vector3_array()
			bounds.position=points[0]
			for point in points:bounds=bounds.expand(point)
			var reach:=Structures.tile_range(bounds,64.)
			check(reach-Structures.MARGIN>=bounds.size.length()*.5+Structures.APPROACH-.001,label+" fades too close")
			cursor+=4+vertices*40
	check(Structures.tile_range(AABB(),0.)==0.,"Permanent structures should not fade")
	for idx in [0,3,5,7,10]:
		for speed in [6.,32.,62.]:
			var sim:=Drive.new()
			sim.open(world,fleet[idx],Vector3(-1167.,0.,311.))
			var car=sim.player
			car.vz=speed
			for i in 115:
				sim.step(1./60.,{"throttle":.25})
				check(car.pos.z<321.9,"Crossed solid container "+car.spec.id)
			check(sim.collisions>0,"Expected a real impact "+car.spec.id)
			# A stale saved pose must never be ejected from the middle of
			# the container by a large collision impulse on the next tick.
			sim.place(Vector3(-1167.,0.,328.))
			var p:=Sweep.position(car)
			check(world.clear_pad(p) and p.distance_to(Vector2(-1167.,328.))<=12.01,"Embedded spawn")
			check(car.overlap_depth(p,Sweep.facing(car))<=.001,"Second blocked placement")
			sim.step(1./60.,{})
			check(Sweep.position(car).distance_to(p)<.1,"Spawn jump")
			sim.respawn()
			check(world.clear_pad(Sweep.position(car)) and Sweep.position(car).is_equal_approx(Vector2(world.recovery(p).x,world.recovery(p).z)),"Reset to open road")

func _initialize():
	if not world.open(false):quit(2);return
	fleet.append(preload("res://traccia/spec.gd").build())
	for spec in fleet:
		var sim:=Drive.new()
		sim.open(world,spec,world.spawn("factory"))
		passages(sim.player)
	barriers()
	entrances()
	causeways()
	convoy()
	try_lane(lots.BatchPlant[0],-13.,0.,-PI/2.,8.,146,21.)
	try_lane(lots.Cooling[0],-12.,4.,-PI/2.,7.,195,24.)
	try_lane([0.,24.,0.,0.],-1387.,1186.,0.,10.,422,73.)
	print("VALLEY CLEARANCE ",fleet.size()," cars ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
