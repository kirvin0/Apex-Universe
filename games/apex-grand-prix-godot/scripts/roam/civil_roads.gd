extends RefCounted
## Directed lanes over Blackstone's survey. In metres, in the same XZ frame as
## the vehicle. Only listed connections are drivable. Crossing a polyline on
## the map cannot create a turn (in particular, under the trumpet viaduct).
const Corridors=preload("res://scripts/roam/corridors.gd")
const STEP:=4.
# transport.py/paint_lines: 25.40 m, double amber, broken white and edge.
const OUTER:=(12.7-1.42+12.7*.457+.25)*.5
const INNER:=(.46+12.7*.457+.25)*.5
const SPACING:=OUTER-INNER
var routes:Array[Dictionary]=[]
var _paths:Array[Path]=[]
var _survey:Dictionary={}
var _world
var _decks:Dictionary={}
var _corridors:Dictionary={}
const PATCH:=160.

class Leg:
	var road:String
	var start:float
	var end:float
	var sign:float
	var trim_start:=.0
	var trim_end:=.0
	var offset:float
	var width:float
	var limit:float
	var spacing:=STEP
	var priority:int
	var length:float
	var points:PackedVector2Array
	var stations:PackedFloat32Array
	var circle:bool
	var junction:=""
	var connector:=""
	var priority_at_turn:=0
	var turn:=0
	var s:=.0
	var last:=.0
	func _init(line:Dictionary,entry:float,exit:float):
		road=line.id
		points=line.path
		length=line.length
		stations=line.get("stations",PackedFloat32Array())
		start=entry if entry>=0. else length
		end=exit if exit>=0. else length
		circle=line.kind=="circle"
		if circle and end<=start:end+=length
		sign=signf(end-start)
		width=(float(line.width)-1.34)*.5
		offset=width*.5
		priority=2
		match line.kind:
			"dual":
				priority=4
				width=12.7-1.42-(12.7*.457+.25)
				offset=OUTER
				limit=130./3.6
			"circle":
				priority=3
				limit=40./3.6
				offset=width*.3
			"alpine":
				limit=65./3.6
				spacing=2.5
			"link":
				priority=1
				limit=65./3.6
			"factory":
				priority=1
				limit=50./3.6
			"trail":
				priority=1
				limit=40./3.6
				spacing=1.6
			"taxi":
				priority=1
				offset=3.45
				limit=35./3.6
			"yard":
				priority=0
				spacing=2.
				width=line.width
				offset=0.
				limit=18./3.6
			_:limit=90./3.6
		if road in ["central","depots","haul"]:limit=60./3.6
		# The foundry's blue shed projects into the inside of the bend.
		if road=="through":offset=1.65
		if road=="forecourt":
			offset=0.
			width=line.width
			priority=0
			limit=10./3.6

	# Catmull-Rom with extrapolated endpoints. Its analytic derivative keeps
	# lane normals smooth across the 10 m control points of the minified map.
	func mark(station:float)->Vector4:
		if circle:station=fposmod(station,length)
		var count:=points.size()-1
		var u:=clampf(station/length*count,0.,count)
		var i:=mini(int(u),count-1)
		var t:=u-i
		if not stations.is_empty():
			i=clampi(stations.bsearch(station)-1,0,count-1)
			t=clampf((station-stations[i])/(stations[i+1]-stations[i]),0.,1.)
		var b:=points[i]
		var c:=points[i+1]
		var a:=points[i-1] if i>0 else (points[count-1] if circle else b*2.-c)
		var d:=points[i+2] if i+2<=count else (points[1] if circle else c*2.-b)
		var linear:=(c-a)*.5
		var cubic:=(d-a+(b-c)*3.)*.5
		if not stations.is_empty():
			# Apron pins are spaced by features rather than by chainage.
			var ds:=stations[i+1]-stations[i]
			linear=(c-a)*ds/(stations[i+1]-stations[i-1]) if i>0 else c-b
			var exit:=(d-b)*ds/(stations[i+2]-stations[i]) if i+2<=count else c-b
			cubic=linear+exit+(b-c)*2.
		var quadratic:=c-b-linear-cubic
		var axis:=(linear+t*(quadratic*2.+t*3.*cubic)).normalized()*sign
		var shift:=offset
		if road=="bypass":
			shift=lerpf(2.58,shift,smoothstep(0.,128.,length-station))
		var p:=b+t*(linear+t*(quadratic+t*cubic))+Vector2(-axis.y,axis.x)*shift
		return Vector4(p.x,p.y,axis.x,axis.y)

class Path:
	var legs:Array[Leg]=[]
	var line:Array[Leg]=[]
	var distance:=PackedFloat32Array()
	var station:=PackedFloat32Array()
	var pos:=PackedVector3Array()
	var dir:=PackedVector2Array()
	var pitch:=PackedFloat32Array()
	var roll:=PackedFloat32Array()
	var inner:=PackedFloat32Array()
	var speed:=PackedFloat32Array()
	var stop_at:=PackedFloat32Array()
	var stop_id:=PackedStringArray()
	var release:=PackedFloat32Array()
	var rank:=PackedByteArray()
	var indicators:=PackedInt32Array()
	var approach:=PackedFloat32Array()
	var park_at:=PackedFloat32Array()
	var bay_id:=PackedStringArray()
	var offset:=0.
	var length:=0.

func build(world)->void:
	routes.clear()
	_paths.clear()
	_decks.clear()
	_survey=world.routes.duplicate()
	_world=world
	for deck in world.atlas.decks:
		var spans:=Corridors.new()
		spans.add(deck)
		_decks[deck.id]=spans.bridges
	for row:Array in world.yards.courts.plan.paths:
		if row[0] not in BAYS and row[0]!="Cargo":continue
		var line:=PackedVector2Array()
		var stations:=PackedFloat32Array()
		for p:Array in row[2]:
			var v:=Vector2(p[0],p[1])
			stations.append(0. if line.is_empty() else stations[-1]+line[-1].distance_to(v))
			line.append(v)
		_survey[row[0]]={"id":row[0],"kind":"yard","width":row[1],
			"length":stations[-1],"path":line,"stations":stations}
	_highway()
	_interchange()
	_districts()
	_world=null
	# A sparse spatial index over the actual lane ribbons. Reusing the
	# sampled positions avoids projecting drivers on every path every tick.
	_corridors.clear()
	for r in _paths.size():
		var p:=_paths[r]
		for i in range(0,p.pos.size()-1,10):
			if p.line[i].priority<=0:continue
			var key:=patch(p.pos[i])
			if not _corridors.has(key):_corridors[key]=[]
			_corridors[key].append(Vector2i(r,i))

static func patch(at:Vector3)->Vector2i:
	return Vector2i(floori(at.x/PATCH),floori(at.z/PATCH))

# Pick a through itinerary in each available direction, not a lane on
# the road overhead. Positive offsets always follow the chosen itinerary.
func approaches(at:Vector3,heading:Vector2)->Array:
	var center:=patch(at)
	var cost:=[INF,INF]
	var found:=[null,null]
	var trunk:=[null,null]
	var nearest:=[INF,INF]
	for x in range(center.x-1,center.x+2):
		for z in range(center.y-1,center.y+2):
			for point:Vector2i in _corridors.get(Vector2i(x,z),[]):
				var p:=_paths[point.x]
				var i:=point.y
				var delta:=at-p.pos[i]
				var dir:=p.dir[i]
				var along:=clampf(dir.dot(Vector2(delta.x,delta.z)),-20.,20.)
				var side:=dir.cross(Vector2(delta.x,delta.z))
				var rise:=delta.y-along*tan(p.pitch[i])
				if absf(rise)>4.+.16*absf(side):continue
				var dot:=heading.dot(dir)
				var axis:=int(dot<0.)
				if point.x<2 and delta.length_squared()<nearest[point.x]:
					nearest[point.x]=delta.length_squared()
					trunk[point.x]=Vector2(point.x,p.distance[i]+p.offset+along)
				var score:=delta.length_squared()-along*along+rise*rise*4.+(1.-absf(dot))*310.
				# Prefer the through service over a short spur sharing
				# this exact stretch of road, e.g. the Oak exit to Central.
				if point.x>1:score+=64.
				if score>=cost[axis] or score>PATCH*PATCH:continue
				cost[axis]=score
				found[axis]=Vector2(point.x,p.distance[i]+p.offset+along)
	var streams:=[]
	for axis in 2:
		if found[axis]!=null and cost[axis]<minf(cost[0],cost[1])+2100.:
			streams.append(found[axis])
	# At a roundabout both directions turn the same way, but often
	# leave on opposite arms. Keep both itineraries through the junction.
	if streams.size()==1 and streams[0].x<2:
		var other:=1-int(streams[0].x)
		if nearest[other]<12100.:streams.append(trunk[other])
	return streams

# A trunk station can precede both arms of the grade-separated exit.
# Return actual lane intervals along the ramp and along the return viaduct.
func feeder_lanes(at:Vector3)->Array:
	var lanes:=[]
	for route in [2,3]:
		var p:=_paths[route]
		for leg in p.legs:
			if leg.road!="trumpet":continue
			var start:float=p.offset+leg.s
			var end:float=p.offset+leg.last
			var mouth:=sample(route,end if leg.sign<0. else start)
			if at.distance_squared_to(mouth.pos)<610.*610.:
				lanes.append(Vector3(route,start,end))
	return lanes

func _highway()->void:
	# Positive winding = anticlockwise around the three island kerbs. Ring
	# stations are surveyed at the centre of each arm, before turn fillets.
	_route("Ridge north","south","summit",false,[
		["bypass",0,-1],["timberline",-1,0],["pass",-1,0],
		["oak",129.9,274.6],["central",0,835.8],["depots",1186.3,307.5],
		["switch",0,-1],["south",101.4,63.8]])
	_route("Ridge south","summit","south",false,[
		["bypass",-1,0],["south",63.8,101.4],["switch",-1,0],
		["depots",307.5,1186.3],["central",835.8,0],["oak",274.6,129.9],
		["pass",0,-1],["timberline",0,-1]])

func _interchange()->void:
	_route("West freight","south","trumpet",true,[
		["bypass",0,2360.3],["trumpet",0,870.1],["return-east",-1,0],
		["trumpet",-1,1226.5],["outfall",0,-1],["bypass",1440.5,0],
		["south",63.8,63.8]])
	_route("Viaduct express","south","viaduct",true,[
		["bypass",0,2561.6],["slip",0,-1],["trumpet",1226.5,-1],
		["return-east",0,-1],["trumpet",870.1,0],["bypass",2360.3,0],
		["south",63.8,63.8]])
	_route("Shore service","trumpet","lake",true,[
		["fork",-1,133.],["bypass",2788.,4212.1],["lakeside",-1,410.9],
		["airway",0,-1],["bypass",1440.5,2360.3],["trumpet",0,870.1],
		["return-east",-1,0],["trumpet",-1,1115.9]])
	_route("Regional","lake","south",true,[
		["bypass",4212.1,0],["south",63.8,101.4],["switch",-1,0],
		["depots",307.5,-1],["airway",804.4,0],["lakeside",410.9,-1]])

# Keep static service triggers available while a visitor waits on the apron.
# In particular Pits 98.9 is the player's tyre gauge, not a parking place.
const BAYS={
	"Layby":109.4,"Tipper":86.3,"Pits":62.4,"Wings":134.,
	"forecourt":78.,"Foundry":64.}

func _districts()->void:
	_route("East station","south","fuel",false,[
		["bypass",0,4300.1],["Layby",53.7,234.],["bypass",4462.,-1],
		["timberline",-1,1905.3],["river-road",0,-1],["lakeside",622.7,-1],
		["bypass",4212.1,0],["south",63.8,63.8]])
	_route("Pine transfer","fen","grove",false,[
		["bypass",-1,4212.1],["lakeside",-1,622.7],["river-road",-1,821.],
		["basin",496.5,-1],["pine-marsh",0,-1]])
	_route("Mine dispatch","depots","pit",true,[
		["depots",587.6,0],["dock",81.,243.2],["moraine",0,1861.],
		["crushers",-1,0],["shelf",-1,159.8],["Tipper",178.1,0],
		["pit-entry",-1,0],["quarry-road",1013.7,658.1],["haul",0,808.5]])
	_route("Works delivery","south","works",true,[
		["south",191.3,101.4],["switch",-1,336.5],["works",614.,258.6],
		["viaduct",-1,0],["return-west",1280.,0]])
	_route("Tyre service","factory","skid",false,[
		["central",490.4,-1],["paddock-exit",0,60.],["Pits",26.2,149.8],
		["paddock-exit",167.2,-1],["haul",912.6,500.7],["freight",654.,-1]])
	_route("Cargo terminal","depots","strip",false,[
		["grids",0,299.1],["Cargo",0,72.5],["Wings",0,-1],["Cargo",291.,400.4],
		["taxiway",908.7,1147.],["last-chance",602.5,0],["airway",1183.8,804.4]])
	_route("Tank stop","factory","fuel",false,[
		["depots",1404.2,808.3],["stack",0,160.7],["silos",201.8,804.7],
		["forecourt",0,-1]])
	_route("Foundry shuttle","depots","warehouse",true,[
		["depots",1186.3,0],["dock",81.,162.1],["quarry-road",-1,1361.9],
		["through",-1,160.5],["Foundry",0,123.6],["freight",129.,-1],["central",490.4,835.8]])
	_route("Distribution","works","airfield",true,[
		["return-west",2122.,0],["south",191.3,101.4],["switch",-1,0],
		["depots",307.5,-1],["airway",804.4,0],["lakeside",410.9,0],["oak",58.1,202.3],
		["quarry-road",0,-1],["dock",162.1,243.2],["moraine",0,345.]])
	# Through services share the approach to each bay but stay on the main
	# road. They are also alternate destinations when the yard is reserved.
	_route("Quarry freight","pit","dock",true,[
		["quarry-road",1013.7,-1],["dock",162.1,243.2],["moraine",0,1861.],
		["crushers",-1,0],["shelf",-1,0],["pit-entry",-1,0]])
	_route("Mill service","mill","skid",true,[
		["central",145.,-1],["paddock-exit",0,-1],["haul",912.6,117.3],
		["storage",0,-1]])
	_route("Airport perimeter","freight","strip",false,[
		["grids",0,299.1],["Cargo",0,400.4],["taxiway",908.7,1147.],
		["last-chance",602.5,0],["airway",1183.8,653.4],["silos",-1,635.2],
		["central",622.1,835.8],["depots",1186.3,-1]])
	_route("Warehouse service","dock","haul",true,[
		["depots",587.6,0],["dock",81.,162.1],["quarry-road",-1,1361.9],
		["through",-1,0],["freight",185.3,654.],["haul",500.7,808.5]])
	_route("Silos","depots","mill",false,[
		["depots",1404.2,808.3],["stack",0,160.7],["silos",201.8,804.7],
		["pumps",0,-1]])

func _route(label:String,source:String,goal:String,heavy:bool,travel:Array)->void:
	var path:=Path.new()
	for edge:Array in travel:
		var leg:=Leg.new(_survey[edge[0]],edge[1],edge[2])
		path.legs.append(leg)
	var count:=path.legs.size()
	for i in count:
		_link(path.legs[i],path.legs[(i+1)%count])
	for i in count:
		var leg:=path.legs[i]
		var next:=path.legs[(i+1)%count]
		var origin:=leg.start+leg.sign*leg.trim_start
		var end:=leg.end-leg.sign*leg.trim_end
		var span:=absf(end-origin)
		var steps:=ceili(span/leg.spacing)
		leg.s=path.length
		for k in steps:
			var station:=lerpf(origin,end,float(k)/steps)
			_push(path,leg,leg.mark(station),station)
			path.length+=span/steps
		leg.last=path.length
		_connect(path,leg,next)
		_events(path,leg,next)
	path.offset=path.legs[0].trim_start
	_finish(path)
	_paths.append(path)
	routes.append({"name":label,"from":source,"to":goal,"length":path.length,
		"loop":true,"heavy":heavy,"parking":not path.park_at.is_empty()})

func _link(a:Leg,b:Leg)->void:
	var last:=a.mark(a.end)
	var first:=b.mark(b.start)
	var forward:=Vector2(last.z,last.w)
	var angle:=forward.angle_to(Vector2(first.z,first.w))
	var radius:=14. if angle>0. else 11.
	if a.circle or b.circle:radius=16.
	a.trim_end=radius
	b.trim_start=radius
	if a.road=="bypass":a.trim_end=24.
	if b.road=="bypass":b.trim_start=24.
	if a.road=="switch" and b.circle:a.trim_end=22.
	# The acute exit shares pavement with the rightmost through lane for
	# another 25 m. A blend ending at the survey origin cuts left across
	# the passing lane before turning right towards the viaduct.
	if a.road=="bypass" and b.road=="trumpet":
		a.trim_end=10.
		b.trim_start=56.
	if a.road=="airway" and b.road=="bypass":
		a.trim_end=21.
		b.trim_start=21.
	if a.road=="outfall" and b.road=="bypass":
		a.trim_end=17.
		b.trim_start=18.
	if a.road=="bypass" and b.road=="slip":
		a.trim_end=31.
		b.trim_start=35.
	if a.road=="lakeside" and b.road=="bypass":
		a.trim_end=36.
		b.trim_start=33.
	if a.road=="fork" and b.road=="bypass":
		a.trim_end=35.
		b.trim_start=63.
		a.junction="fork/bypass"
	if a.priority==0 or b.priority==0:
		a.trim_end=9.
		b.trim_start=9.
		if a.road=="bypass":a.trim_end=22.
		if b.road=="bypass":b.trim_start=22.
		if a.priority==0 and b.priority>0:a.junction=a.road+"/"+b.road
	if a.road=="paddock-exit" and b.road=="haul":
		a.trim_end=24.
		b.trim_start=24.
	if a.road=="works" and b.road=="viaduct":
		a.trim_end=15.
		b.trim_start=15.
	if a.road=="river-road" and b.road=="basin":
		a.trim_end=18.
		b.trim_start=18.
	if a.road=="grids" and b.road=="Cargo":
		a.trim_end=16.
		b.trim_start=18.
	if a.road=="taxiway" and b.road=="last-chance":
		a.trim_end=27.
		b.trim_start=27.
	a.turn=int(signf(angle)) if absf(angle)>.52 else 0
	if b.circle:
		a.junction=b.road+"/"+a.road
	elif not a.circle and absf(angle)>.52:
		a.junction=a.road+"/"+b.road if a.road<b.road else b.road+"/"+a.road
	a.connector=a.road+("+" if a.sign>0. else "-")+">"+b.road+("+" if b.sign>0. else "-")
	a.priority_at_turn=mini(a.priority,b.priority)
	if a.circle:a.priority_at_turn=3
	if b.circle:a.priority_at_turn=1

func _connect(path:Path,leg:Leg,next:Leg)->void:
	var end:=leg.end-leg.trim_end*leg.sign
	var enter:=next.start+next.trim_start*next.sign
	var a:=leg.mark(end)
	var b:=next.mark(enter)
	var p:=Vector2(a.x,a.y)
	var q:=Vector2(b.x,b.y)
	var f:=Vector2(a.z,a.w)
	var g:=Vector2(b.z,b.w)
	var gap:=p.distance_to(q)
	var arm:=gap*(.33+.07*(1.-f.dot(g)))
	var c:=p+f*arm
	var d:=q-g*arm
	var steps:=maxi(4,ceili(gap/1.6))
	var prev:=p
	for k in range(1,steps+1):
		var t:=float(k)/steps
		var at:=p.bezier_interpolate(c,d,q,t)
		var axis:=p.bezier_derivative(c,d,q,t).normalized()
		_push(path,leg,Vector4(prev.x,prev.y,f.x,f.y),end)
		path.length+=at.distance_to(prev)
		prev=at
		f=axis

func _push(path:Path,leg:Leg,pt:Vector4,station:float)->void:
	var xz:=Vector2(pt.x,pt.y)
	var normal:=Vector2(-pt.w,pt.z)
	var h:=_height(leg.road,xz)
	var rise:=_height(leg.road,xz+normal)-_height(leg.road,xz-normal)
	path.pos.append(Vector3(pt.x,h,pt.y))
	path.roll.append(atan(rise*.5))
	path.inner.append(_height(leg.road,xz-normal*SPACING) if leg.road=="bypass" else h)
	path.station.append(fposmod(station,leg.length) if leg.circle else station)
	path.distance.append(path.length)
	path.line.append(leg)

func _height(road:String,p:Vector2)->float:
	if _decks.has(road):
		var y:=Corridors.elevation(_decks[road],p)
		if y>Corridors.EMPTY:return y
	return _world.field_height(p)

func _line(path:Path,at:float,id:String,priority:int,clearance:float,turn:=0,cap:=INF)->void:
	path.stop_at.append(at)
	path.stop_id.append(id)
	path.release.append(at+clearance)
	path.rank.append(priority)
	path.indicators.append(turn)
	path.approach.append(cap)

# Station of the hold line and distance through the last conflicting lane,
# both in metres. The ramp centre and the actual conflict can be far apart:
# westbound traffic enters the outer lane 40 m before the trumpet origin.
func _events(path:Path,leg:Leg,next:Leg)->void:
	if BAYS.has(leg.road):
		var station:float=BAYS[leg.road]
		path.park_at.append(leg.s+(station-leg.start)*leg.sign-leg.trim_start)
		path.bay_id.append(leg.road)
	match leg.road:
		"slip":_line(path,leg.s+150.-leg.trim_start,"slip/outfall",0,26.,0,11.)
		"central":
			if leg.end>850.:
				_line(path,leg.s+820.-leg.start-leg.trim_start,"central/depots",1,31.,0,10.)
		"silos":
			if leg.sign>0.:_line(path,leg.s+613.-leg.start-leg.trim_start,"central/silos",1,36.,0,11.)
		"airway":
			if leg.start>804.4 and leg.end<804.4:
				_line(path,leg.s+leg.start-822.-leg.trim_start,"airway/depots",1,37.,0,11.)
		"haul":
			if leg.sign<0.:_line(path,leg.s+leg.start-828.-leg.trim_start,"depots/haul",1,37.,0,11.)
		"freight":
			if leg.start<600. and leg.end>680.:
				_line(path,leg.s+635.-leg.start-leg.trim_start,"freight/haul",1,31.,0,10.)
	match leg.connector:
		"trumpet->bypass-":_line(path,leg.last+leg.trim_end-52.,"trumpet/bypass",1,78.,-1,12.)
		"outfall+>bypass-":_line(path,leg.last+leg.trim_end-24.,"airway/bypass",1,49.,-1,10.)
		"Layby+>bypass+":_line(path,leg.last+leg.trim_end-19.,"layby/bypass",0,43.,-1,5.)
		"airway+>bypass+":_line(path,leg.last+leg.trim_end-24.,"airway/bypass",1,50.,-1,10.)
		"bypass+>lakeside-":_line(path,leg.last+8.,"lakeside/bypass",2,36.,-1,13.)
		"bypass->south+":_line(path,leg.last+10.,"south/bypass",1,25.,1,10.)
		"fork->bypass+":_line(path,leg.last+12.,"fork/bypass",1,84.,-1)
		"timberline->river-road+":_line(path,leg.last+leg.trim_end-25.,"timberline/river-road",0,42.,-1,6.5)
		"river-road+>lakeside+":_line(path,leg.last+leg.trim_end-28.,"river-road/lakeside",1,38.,-1,8.)
		"pine-marsh+>bypass-":_line(path,leg.last+leg.trim_end-23.,"pine-marsh/bypass",1,40.,1,8.)
		"bypass+>trumpet+","bypass+>Layby+","bypass+>slip+":_line(path,leg.last,"diverge/"+next.road,4,36.,1)
		_:
			if not leg.junction.is_empty():
				var rank:=leg.priority_at_turn
				if next.circle:rank=1
				_line(path,leg.last,leg.junction,rank,path.length-leg.last+4.,leg.turn)

func _finish(path:Path)->void:
	var n:=path.pos.size()
	for i in path.release.size():
		var next:=path.stop_at[i+1] if i+1<path.release.size() else path.length+path.stop_at[0]
		path.release[i]=minf(path.release[i],next-1.)
	for i in n:
		var p:=path.pos[i]
		var a:=p-path.pos[i-1]
		var b:=path.pos[(i+1)%n]-p
		var incoming:=Vector2(a.x,a.z)
		var outgoing:=Vector2(b.x,b.z)
		var span:=maxf(.1,(incoming.length()+outgoing.length())*.5)
		var bend:=absf(incoming.angle_to(outgoing))/span
		path.dir.append((incoming.normalized()+outgoing.normalized()).normalized())
		path.pitch.append(atan2(a.y+b.y,2.*span))
		path.speed.append(minf(path.line[i].limit,sqrt(3.55/maxf(.0001,bend))))
	for i in path.stop_at.size():
		if path.approach[i]==INF:continue
		var first:=path.distance.bsearch(path.stop_at[i]-5.)
		var end:=path.distance.bsearch(path.stop_at[i]+6.)
		for j in range(first,end):
			path.speed[j]=minf(path.speed[j],path.approach[i])
	# Carry braking demand backwards, including through the itinerary seam.
	# Two traversals allow the first turn to influence the final straight.
	for i in range(2*n-1,-1,-1):
		var k:=i%n
		var j:=(i+1)%n
		var delta:=(path.length if j==0 else path.distance[j])-path.distance[k]
		var v:=path.speed[j]
		path.speed[k]=minf(path.speed[k],sqrt(v*v+4.4*delta))
	path.distance.append(path.length)
	path.pos.append(path.pos[0])
	path.dir.append(path.dir[0])
	path.pitch.append(path.pitch[0])
	path.roll.append(path.roll[0])
	path.inner.append(path.inner[0])
	path.speed.append(path.speed[0])
	path.station.append(path.station[0])

func _position(path:Path,i:int,t:float,d:float,lane:float)->Vector3:
	var pos:=path.pos[i].lerp(path.pos[i+1],t)
	if lane<=0.:return pos
	var leg:=path.line[i]
	if leg.road!="bypass" or d>=leg.last:return pos
	var dir:=path.dir[i].lerp(path.dir[i+1],t).normalized()
	var lateral:=clampf(lane,0.,1.)*SPACING*smoothstep(0.,95.,leg.last-d)*smoothstep(0.,85.,d-leg.s)
	var station:=path.station[i]+(d-path.distance[i])*leg.sign
	lateral*=smoothstep(0.,128.,leg.length-station)
	pos+=Vector3(dir.y,0.,-dir.x)*lateral
	pos.y=lerpf(pos.y,lerpf(path.inner[i],path.inner[i+1],t),lateral/SPACING)
	return pos

func pos_only(route:int,s:float,lane:=.0)->Vector3:
	var path:=_paths[route]
	var d:=fposmod(s-path.offset,path.length)
	var i:=maxi(0,path.distance.bsearch(d)-1)
	var t:=(d-path.distance[i])/maxf(.001,path.distance[i+1]-path.distance[i])
	return _position(path,i,t,d,lane)

func sample(route:int,s:float,lane:=.0)->Dictionary:
	var path:=_paths[route]
	var d:=fposmod(s-path.offset,path.length)
	var i:=maxi(0,path.distance.bsearch(d)-1)
	var j:=i+1
	var t:=(d-path.distance[i])/maxf(.001,path.distance[j]-path.distance[i])
	var leg:=path.line[i]
	var pos:=_position(path,i,t,d,lane)
	var dir:=path.dir[i].lerp(path.dir[j],t).normalized()
	var roll:=lerpf(path.roll[i],path.roll[j],t)
	var station:=path.station[i]+(d-path.distance[i])*leg.sign
	var dual:=leg.road=="bypass"
	var left:=leg.last-d
	var lanes:=2 if dual and left>0. and station<6300. else 1
	var change:=lanes==2 and left>400. and d-leg.s>100.
	var lane_end:=left-95. if dual else .0
	if dual and leg.sign>0.:lane_end=minf(lane_end,leg.length-station-128.)
	var link:=left<=0.
	var stop:=INF
	var clearance:=0.
	var junction:=""
	var priority:=leg.priority_at_turn if link else leg.priority
	var turn:=0
	if not path.stop_at.is_empty():
		var chain:=d+path.length if d<=path.release[-1]-path.length else d
		var z:=path.release.bsearch(chain)
		var k:=z%path.stop_at.size()
		stop=path.stop_at[k]-chain+(.0 if k==z else path.length)
		junction=path.stop_id[k]
		clearance=path.release[k]-path.stop_at[k]
		if stop<80.:
			priority=path.rank[k]
			turn=path.indicators[k]
	var park:=INF
	var bay:=""
	if not path.park_at.is_empty():
		var z:=path.park_at.bsearch(d-5.)
		var k:=z%path.park_at.size()
		park=path.park_at[k]-d+(.0 if k==z else path.length)
		bay=path.bay_id[k]
	return {"pos":pos,"dir":dir,"pitch":lerpf(path.pitch[i],path.pitch[j],t),"roll":roll,
		"limit":lerpf(path.speed[i],path.speed[j],t),"road":leg.connector if link else leg.road,
		"lanes":lanes,"width":leg.width,"priority":priority,"lane_end":lane_end,
		"turn":turn,"change":change,"stop":stop,"clearance":clearance,
		"junction":junction,"park":park,"bay":bay,"station":-left if link else station,
		"reverse":false if link else leg.sign<0.}

func alternatives(route:int,s:float,heavy:=false)->Array:
	var at:=sample(route,s)
	var result:=[]
	for i in _paths.size():
		if route==i or (heavy and not routes[i].heavy):continue
		var path:=_paths[i]
		for leg in path.legs:
			if leg.road!=at.road or (leg.sign<0.)!=at.reverse:continue
			var d:float=leg.s+(at.station-leg.start)*leg.sign-leg.trim_start
			# Shared approaches branch only while both itineraries are still
			# on the same road. Keep braking distance when choosing an exit.
			var margin:=clampf(leg.limit*leg.limit/4.5,18.,195.)
			if at.park<300. and leg.road!="bypass":margin=12.
			if d<leg.s or leg.last-d<margin:continue
			var position:=d+path.offset
			var other:=sample(i,position)
			if other.pos.distance_squared_to(at.pos)>.01 or other.dir.dot(at.dir)<.999:continue
			result.append({"route":i,"s":position,"bay":other.bay,"to":routes[i].to})
	return result
