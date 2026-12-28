extends RefCounted
## Input-only route fixtures for the four districts. Build turns on actual
## sampled road intersections; do not move a live car to its destination.
const Driver=preload("res://tests/valley_driver.gd")

static func near(path:PackedVector2Array,p:Vector2)->int:
	var best:=INF
	var found:=0
	for i in path.size():
		var d:=p.distance_squared_to(path[i])
		if d<best:
			found=i
			best=d
	return found

static func stitch(world,at:Vector3,roads:Array)->PackedVector2Array:
	var path:=PackedVector2Array([Vector2(at.x,at.z)])
	for i in roads.size():
		var line:PackedVector2Array=world.routes[roads[i]].path
		var first:=near(line,path[-1])
		var last:=line.size()-1 if first<line.size()/2 else 0
		if i<roads.size()-1:
			var next:PackedVector2Array=world.routes[roads[i+1]].path
			var distance:=INF
			for j in line.size():
				var d:=line[j].distance_squared_to(next[near(next,line[j])])
				if d<distance and abs(j-first)>1:
					last=j
					distance=d
					if d<15.95 and roads[i+1]=="ridge-trail":break
		var step:=1 if last>=first else -1
		for j in range(first,last+step,step):
			if line[j].distance_to(path[-1])>=4.:path.append(line[j])
	return path

static func run(world,job:String,alternate:bool=false,speed:float=17.,lat:=3.6)->Driver:
	var site:String={"range":"strip","forest":"grove","pit":"pit","night":"factory"}[job]
	var roads:Array
	match job:
		"range":
			roads=["runway","grids","airway","lakeside","oak","pass"]
			if alternate:roads.append("ridge-trail")
		"forest":roads=["pines","secret-willow"]
		"pit":roads=["pit-entry","shelf" if alternate else "sand-chute"]
		"night":roads=["stack","silos","eastmill","core"]
	return Driver.new().lay(stitch(world,world.spawn(site),roads),speed,lat)

# The player accelerates from the south gate, links opposing arcs in the
# paved forecourt and releases the steering. The steering feedback is
# purely from measured body slip and yaw, with no tyre state edits.
class Slalom:
	var frame:=-1
	var period:=43
	var legs:=4
	var magnitude:=.91
	var power:=.72
	var tug:=6
	func controls(car)->Dictionary:
		if frame<0 and car.speed<=18.:return {"throttle":1.}
		frame+=1
		var leg:=frame/period
		var turn:=magnitude*(-1. if leg%2==1 else 1.) if leg<legs else 0.
		var feedback:float=turn-car.omega*.27+car.slip*.54
		return {"throttle":power if leg<legs else .18,"steer":clampf(feedback,-1.,1.),
			"handbrake":frame%period>=5 and frame%period<5+tug and leg<legs}

# The long test does not reposition the player or reset the physics between
# laps. It starts at the normal forest site, climbs to the timber road,
# descends the highway and returns along the south shore.
static func tour(world,repeats:int=4,gravel:float=11.4,tarmac:float=27.,lat:float=2.8)->Driver:
	var site:Vector3=world.spawn("grove")
	var route:=PackedVector2Array([Vector2(site.x,site.z)])
	var cap:=PackedFloat32Array([gravel])
	var lines:=["pines","timberline","bypass","lakeside","oak","pass"]
	for lap in repeats:
		for i in lines.size():
			var key:String=lines[i]
			var road:PackedVector2Array=world.routes[key].path
			var target:PackedVector2Array=world.routes[lines[(i+1)%lines.size()]].path
			var finish:=road.size()-1
			if key in ["bypass","oak","pass"]:finish=near(road,target[-1] if key=="bypass" else target[0])
			elif key=="lakeside":finish=0
			var start:=near(road,route[-1])
			var step:=1 if finish>start else -1
			for knot in range(start,finish+step,step):
				if route[-1].distance_to(road[knot])<5.4:continue
				route.append(road[knot])
				cap.append(gravel if i==0 else tarmac)
	var pilot:=Driver.new()
	pilot.lay(route,tarmac,lat)
	for i in range(route.size()-2,-1,-1):
		var next:=pilot.speeds[i+1]
		var braking:=sqrt(next*next+5.42*(pilot.distance[i+1]-pilot.distance[i]))
		pilot.speeds[i]=minf(pilot.speeds[i],minf(braking,cap[i]))
	return pilot

class Outing extends Driver:
	func depart(start:Vector3,line:PackedVector2Array,speed:float,lat:float):
		# Meet the centreline at speed without snapping to a waypoint or
		# swerving out of the signed lane to reach it at full throttle.
		var path:=PackedVector2Array([Vector2(start.x,start.z)])
		var heading:=Vector2(-sin(start.y),cos(start.y))
		for p in line:
			var station:=heading.dot(p-path[0])
			if station<3. and path.size()==1:continue
			var target:=p
			if path[-1].distance_to(path[0])<35.:
				target=(path[0]+heading*station).lerp(p,smoothstep(3.,35.,station))
			if path[-1].distance_to(target)>2.0:path.append(target)
		return lay(path,speed,lat)

	func controls(car)->Dictionary:
		var action:=super.controls(car)
		var rear:float=maxf(absf(car.wheels[2].kappa),absf(car.wheels[3].kappa))
		var limit:=.99-.33*smoothstep(.04,.64,absf(action.steer))
		var takeoff:=lerpf(.71,.99,smoothstep(.0,15.,car.speed))
		var skid:=maxf(smoothstep(.105,.47,rear),smoothstep(.056,.2,absf(car.slip)))
		action.throttle=minf(limit,minf(takeoff,action.throttle))*(1.-skid*.81)
		return action

# The marsh road crosses a sunken channel. Choose the visible gravel lip,
# as a driver would. The full-depth run is tested separately.
static func launch(g,site:String,bank:bool=true)->Driver:
	var rec:Dictionary
	for item in g.launch_sites:
		if item.id==site:
			rec=item
			break
	var start:Vector3=g.spawn(site)
	var speeds:Dictionary={"grove":10.8,"pass":22.,"fen":10.65,"pit":14.4,"factory":17.,"skid":21.,
		"lake":11.8,"works":16.,"fuel":11.8,"summit":22.}
	var speed:float=speeds.get(site,41.)
	var lat:=1.86 if site in ["grove","fen","lake","fuel","pit","works"] else 3.15
	if site=="pit" or site=="grove":
		var roads:=["pit-entry","shelf"] if site=="pit" else ["pines","secret-willow"]
		var path:=stitch(g,start,roads)
		return Outing.new().depart(start,path,speed,lat)
	if site=="fuel":
		var line:PackedVector2Array=g.routes["machine-shop"].path.duplicate()
		line.reverse()
		return Outing.new().depart(start,PackedVector2Array([Vector2(start.x,598.),Vector2(115.,565.),Vector2(111.,528.)])+line,speed,lat)
	var path:PackedVector2Array=g.routes[rec.road].path
	var i:=near(path,Vector2(start.x,start.z))
	var dir:=Vector2(-sin(start.y),cos(start.y))
	if dir.dot(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)])<0:
		i=path.size()-1-i
		path=path.duplicate()
		path.reverse()
	path=path.slice(i)
	if site=="fen" and bank:
		var lip:=PackedVector2Array([Vector2(1011,-1097),Vector2(1021,-1095),Vector2(1032,-1092),Vector2(1045,-1087),Vector2(1060,-1080),Vector2(1075,-1075),Vector2(1084,-1066),Vector2(1088,-1058)])
		path=lip+path.slice(near(path,lip[-1])+1)
	return Outing.new().depart(start,path,speed,lat)
