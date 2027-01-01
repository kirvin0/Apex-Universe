extends SceneTree
# Geometry and connectivity over the shipped survey, without a renderer.
# The same tests can be run with --headless against the Windows pack.
const World=preload("res://scripts/roam/blackstone.gd")
const Roads=preload("res://scripts/roam/civil_roads.gd")
var world:=World.new()
var roads:=Roads.new()
var failures:=0
var checked:=0
var steepest:=0.
var deviation:=0.
var alternatives:Dictionary={}
var visited:Dictionary={}
var bays:Dictionary={}
var bridges:Dictionary={}
var bed:=World.Ground.Patch.new()

func check(ok:bool,what:String):
	if ok:return
	if failures<16:push_error(what)
	failures+=1

func envelope(index:int,s:int,lane:int,q:Dictionary,heavy:bool):
	checked+=1
	var pos:Vector3=q.pos
	var p:=Vector2(pos.x,pos.z)
	var h:=pos.y
	world.prepare(h)
	var err:=absf(world.base_height(p)-h)
	steepest=maxf(steepest,absf(q.pitch))
	deviation=maxf(deviation,err)
	world.base_material(p,bed)
	# Conservative longitudinal capsules, including the long rear corners.
	var delta:=world.obstacles.correction(p,q.dir,3.2 if heavy else 1.76,
		1.36 if heavy else 1.12,h+.08,h+(3.9 if heavy else 2.85))
	if not delta.is_zero_approx() or err>.16 or absf(q.pitch)>.25 or bed.water>.08:
		check(false,"%d/%d lane %d %s at %s, obstacle %s, dh %.3f, grade %.3f, depth %.3f"%[
			index,s,lane,q.road,pos,delta,err,q.pitch,bed.water])
	if roads.pos_only(index,s,lane)!=pos:
		check(false,"Projection differs from simulation on "+q.road)
	if h>world.field_height(p)+2.5:bridges[q.road]=true

func drive(index:int):
	var route:=roads.routes[index]
	var previous:=roads.sample(index,-1)
	var link:={}
	check(route.loop and route.length>1000. and route.from!=route.to,route.name)
	for s in ceili(route.length):
		var q:=roads.sample(index,s)
		envelope(index,s,0,q,route.heavy)
		if q.lanes==2:envelope(index,s,1,roads.sample(index,s,1.),route.heavy)
		if q.change and (q.road!="bypass" or q.lane_end<250. or q.lanes!=2):
			check(false,"Lane change in taper "+route.name)
		if q.limit<2. or q.limit>36.2 or not q.dir.is_normalized():
			check(false,"Invalid lane controls "+route.name)
		var hop:float=previous.pos.distance_to(q.pos)
		var yaw:float=absf(previous.dir.angle_to(q.dir))
		if hop>1.3 or hop<.66 or yaw>.19:
			check(false,"%d/%d discontinuity %.2f %.2f"%[index,s,hop,yaw])
		previous=q
		if s%43==0:
			for other in roads.alternatives(index,s):
				link[other.route]=true
				var next:=roads.sample(other.route,other.s)
				check(next.pos.distance_squared_to(q.pos)<.011 and q.dir.dot(next.dir)>.999,
					"Disconnected branch "+route.name)
		if q.park>=0. and q.park<1.:
			bays[q.bay]=true
			var arrival:=s+float(q.park)
			check(q.priority==0 and q.limit<=5.,"Unprotected arrival "+q.bay)
			check(roads.sample(index,arrival+3.).park<0.,"Cannot leave "+q.bay)
			for distance in [285.,265.,240.]:
				var detour:=false
				for other in roads.alternatives(index,arrival-distance,route.heavy):
					if other.bay!=q.bay:detour=true
				check(detour,"Missing occupied-bay detour "+q.bay+" at "+str(distance))
		if q.stop>=0. and q.stop<1.:
			var inside:=roads.sample(index,s+2.)
			check(not q.junction.is_empty() and q.clearance>5. and inside.stop<0.,
				"Missing stop or clearance "+q.junction)
		visited[q.road]=true
	alternatives[index]=link

func network():
	for origin in roads.routes.size():
		var seen:={origin:true}
		var queue:=[origin]
		while not queue.is_empty():
			var index:int=queue.pop_front()
			for dest:int in alternatives[index]:
				if seen.has(dest):continue
				seen[dest]=true
				queue.append(dest)
		check(seen.size()==roads.routes.size(),"Isolated itinerary "+roads.routes[origin].name)
	for arm in ["outfall","trumpet","return-east","fork","slip","return-west",
			"pine-marsh","river-road","pass","timberline","switch","works","haul"]:
		check(visited.has(arm),"Disconnected arm "+arm)
	for name in Roads.BAYS:check(bays.has(name),"Missing bay "+name)
	for name in ["s-ribbon","clover","runway","marsh-cut","jump","slough","deep-cut"]:
		check(not visited.has(name),"Use of protected area "+name)
	for name in ["bypass","trumpet","lakeside","pass"]:
		check(bridges.has(name),"Missing elevated span "+name)
	# A slip crosses below the trumpet. XZ overlap must neither create
	# a route switch nor snap a tyre to the upper deck.
	var gap:=INF
	for a in range(2545,2575):
		var upper:=roads.sample(2,a)
		for b in range(2555,2595):
			var lower:=roads.sample(3,b)
			var delta:Vector3=upper.pos-lower.pos
			var plan:=Vector2(delta.x,delta.z).length()
			if plan>=gap:continue
			gap=plan
			check(delta.y>5.,"Merged levels under trumpet")
	check(gap<2.,"Missing slip crossing")
	check(not visited.has("bypass+>airway-"),"Unprotected crossing of the motorway")
	# Check the signed lateral gap to the passing lane through the exit
	# blend, excluding the longitudinal offset on the turning fillet.
	for s in range(2351,2414,2):
		var main:=roads.sample(0,s,1.)
		var branch:=roads.sample(2,s)
		var offset:Vector3=branch.pos-main.pos
		check(main.dir.cross(Vector2(offset.x,offset.z))>=Roads.SPACING-.1,"Exit cuts across passing lane")
	for s in range(150,6175,19):
		var f:=roads.sample(0,s)
		var p:=roads.sample(0,s,1.)
		var b:=roads.sample(1,float(world.routes.bypass.length)-s)
		check(f.dir.dot(b.dir)<-.999,"Opposing heading at "+str(s))
		check(absf(f.pos.distance_to(b.pos)-2.*Roads.OUTER)<.2,"Wrong side at "+str(s))
		var delta:Vector3=f.pos-p.pos
		check(absf(f.dir.cross(Vector2(delta.x,delta.z))-Roads.SPACING)<.05,"Bad stripe at "+str(s))

func _initialize():
	if not world.open(false):
		push_error(world.load_error)
		quit(1)
		return
	var started:=Time.get_ticks_msec()
	roads.build(world)
	print("LANES build ",Time.get_ticks_msec()-started," ms")
	for index in roads.routes.size():drive(index)
	network()
	print("LANES ",roads.routes.size()," routes, ",checked," metre checks, ",bays.size(),
		" bays, max grade ",steepest," max height error ",deviation," failures ",failures)
	quit(1 if failures else 0)
