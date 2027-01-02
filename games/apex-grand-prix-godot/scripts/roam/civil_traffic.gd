extends RefCounted
## One population per valley. The road survey belongs to the active world,
## never to a camera. Guests consume snapshots, only the elected host drives.
const Roads=preload("res://scripts/roam/civil_roads.gd")
const Driver=preload("res://scripts/roam/civil_driver.gd")
const Contact=preload("res://scripts/roam/civil_impact.gd")
const COUNTS=[0,39,88,176]
const NAMES=["Выкл.","Редкий","Обычный","Плотный"]
const CELL:=74.
const HIDDEN2:=1530.*1530.
const RESTART_CLEARANCE:=115.
const EMPTY:Array=[]
const STEP:=1./60.
const HIGHWAY:=542.46
const JOIN_FIELDS=["pos","dir","speed","accel","steer","pitch","roll","damage","lamps","age","target","phase",
	"lateral","parked","kick","drift","spin","omega","abort","merge","recover","cool","wait_until","brake_until"]
var fleet:Array=[]
var peers:Array=[]
var hits:Array=[]
var roads:=Roads.new()
var authoritative:=true
var density:=2
var time:=.0
var seed:=1
var next_id:=1001
var physical:=0
var exempt:=false
var resume_grace:=.0
var diagnostic
var completed:=0
var passed_bays:=0
var changes:=0
var cancellations:=0
var crashes:=0
var impacts:=0
var _rng:=RandomNumberGenerator.new()
var _grid:Dictionary={}
var _lanes:Dictionary={}
var _seats:Array=[]
var _slots:Dictionary={}
var _right_of_way:Dictionary={}
var _pairs:Dictionary={}
var _next_grid:=.0
var _next_fill:=.0
var _idle:=.0
var _frame:=0
var _active:Array=[]
var _last_count:=-1
var _awake_until:=0.
var _load:=.0
var _entry:=0
var _corridor:=0
var _turn:=0
var _next_supply:=0.

func prepare(world,options:int,initial_seed:int,host:=true):
	density=clampi(options,0,3)
	authoritative=host
	seed=maxi(1,initial_seed&0x7fffffff)
	_rng.seed=seed
	roads.build(world)

func feedback(dt:float):
	# A sustained backlog affects presentation and distant cruising only.
	# Contacts and all drivers with a decision pending retain their clock.
	var pressure:=clampf((dt-.028)/.016,0.,1.)
	_load=lerpf(_load,pressure,1.-exp(-minf(dt,.1)*.7))
	return _load

func set_density(value:int):
	if not authoritative:return
	density=clampi(value,0,3)
	_next_fill=time
	if density==0:
		# Explicit off takes effect under the planner/pause overlay. No new
		# contacts are admitted. Other reductions retire only out of sight.
		fleet.clear()
		hits.clear()
		_slots.clear()
		_pairs.clear()
		_grid.clear()
		_active.clear()
		_right_of_way.clear()
		_lanes.clear()
		physical=0

func snapshot()->Dictionary:
	return {"density":density,"time":time,"seed":seed,"next_id":next_id,"fleet":fleet.duplicate(true)}

func restore(keyframe:Dictionary)->bool:
	var rows=keyframe.get("fleet")
	if not rows is Array or rows.size()>180:return false
	var seen:Dictionary={}
	var loaded:Array=[]
	for row in rows:
		if not row is Dictionary or not row.has_all(["id","kind","seed","route","s","lane","pos","dir","speed"]):return false
		if row.id<1001 or row.id>1999 or seen.has(row.id) or row.kind<0 or row.kind>=8:return false
		if not row.pos.is_finite() or not row.dir.is_finite() or not is_finite(row.s) or not is_finite(row.speed):return false
		if row.route<0 or row.route>=roads.routes.size() or row.lane not in [0,1] or row.get("target",-1) not in [-1,0,1]:return false
		seen[row.id]=true
		var c:=Driver.make(row.id,row.kind,row.seed,row.route,fposmod(row.s,roads.routes[row.route].length),row.lane)
		for key in JOIN_FIELDS:
			if row.has(key):c[key]=row[key]
		c.sample=roads.sample(c.route,c.s,c.lateral)
		c.vel=c.dir*c.speed+c.kick
		c.update=c.age
		c.demand=c.accel
		c.think=0.
		loaded.append(c)
	time=keyframe.get("time",0.)
	seed=keyframe.get("seed",1)
	next_id=clampi(keyframe.get("next_id",1001),1001,1999)
	_rng.seed=seed^next_id
	density=clampi(keyframe.get("density",2),0,3)
	fleet=loaded
	_slots.clear()
	_pairs.clear()
	for c:Dictionary in fleet:
		if c.parked>0.:
			c.bay=c.sample.bay
			_slots[c.bay]=c.id
	_next_grid=time
	_next_fill=time+.5
	return true

func begin(car):
	if not authoritative or not density or roads.routes.is_empty() or not fleet.is_empty():return
	_seats=[Contact.player(car,true)]
	_seats.append_array(peers)
	_populate(2200.)

# Seed the roads that are actually occupied first. Work outwards in rings,
# taking turns between pilots so that two ends of the map share one budget.
# An anchor is a station on a connected route, never a camera-space offset.
func _seed_approaches(amount:int,clearance2:float):
	var streams:=[]
	for seat:Dictionary in _seats:
		var pair:=roads.approaches(seat.pos,seat.dir)
		for anchor:Vector2 in pair:
			for sense in [1.,-1.]:
				var s:=sqrt(clearance2)+_rng.randf_range(14.,55.)
				streams.append([int(anchor.x),anchor.y,sense,s])
	var budget:=roundi(amount*(.51 if density==3 else .34))
	for ring in 27:
		var more:=false
		for stream:Array in streams:
			if fleet.size()>=budget:return
			var offset:float=stream[3]
			if offset>[0.,740.,1100.,1520.][density]:continue
			more=true
			var r:int=stream[0]
			var s:=fposmod(stream[1]+offset*stream[2],roads.routes[r].length)
			var q:=roads.sample(r,s)
			var lane:=int(q.change and _rng.randf()<(.36 if density==3 else .19))
			var kind:=_kind(r,lane)
			_try_add(r,s,lane,kind,clearance2)
			# Short platoons, plus gaps for merging and passing. Leave room
			# to brake at a bend and don't bunch both lanes side by side.
			var spacing:float=[0.,305.,142.,56.][density]
			var interval:=spacing*_rng.randf_range(.80,1.26)
			if q.lanes==1:interval*=1.24
			if _rng.randf()<.17:interval*=1.54
			stream[3]+=interval
		if not more:break

# Feed the next unobserved part of a live corridor. Only retire a distant
# through car, never a stopped, merging or damaged car near another driver.
# One bounded batch per second keeps network keyframes and CPU work bounded.
func _supply(limit:int,recycle:bool)->int:
	if density<2 or _seats.is_empty():return 0
	var seat:Dictionary=_seats[_turn%_seats.size()]
	_turn+=1
	var streams:=roads.approaches(seat.pos,seat.dir)
	if streams.is_empty():return 0
	var donor:=-1
	if recycle:
		var far:=HIDDEN2
		for i in fleet.size():
			var c:Dictionary=fleet[i]
			if c.recover>0. or c.target!=-1 or c.bay!="" or c.speed<3. or c.damage>0.:continue
			var d:=_distance2(c.pos)
			if d>far and d>pow(790.*c.height,2):
				far=d
				donor=i
		if donor<0:return 0
	var added:=0
	var first:=_rng.randi_range(0,streams.size()-1)
	for i in (6 if recycle else 14):
		var anchor:Vector2=streams[(i+first)%streams.size()]
		var r:=int(anchor.x)
		var sense:=1. if _rng.randf()<.65 else -1.
		var offset:=_rng.randf_range(1060.,1740.)
		var s:=fposmod(anchor.y+sense*offset,roads.routes[r].length)
		var q:=roads.sample(r,s)
		var lane:=int(q.change and _rng.randf()<.34)
		var kind:=_kind(r,lane)
		var exclusion:=maxf(970.,Driver.CARS[kind][2]*655.+15.)
		# Do not pump extra cars into a queue. Check both directions of
		# approach on a shared lane regardless of the itinerary identifier.
		var space:=68. if density==3 else 157.
		var available:=true
		for c:Dictionary in fleet:
			if c.sample.road==q.road and c.sample.reverse==q.reverse and c.lane==lane and absf(c.sample.station-q.station)<space:
				available=false
				break
		if not available or not _try_add(r,s,lane,kind,exclusion*exclusion):continue
		if recycle:fleet.remove_at(donor)
		_next_grid=time
		added+=1
		if recycle or added>=limit:break
	return added

# Initial load or an explicit switch from Off. Never replace an active fleet.
func _populate(clearance2:float):
	var amount:int=COUNTS[density]
	_seed_approaches(amount,clearance2)
	_next_supply=time+1.
	# Convoys separated by stretches of open highway.
	var length:=6000.
	for direction in 2:
		var count:=roundi(amount*(.20 if direction==0 else .16))
		var group:=0
		var s:=145.+_rng.randf_range(0.,75.)
		var spacing:=length/count
		for i in count:
			var lane:=1 if _rng.randf()<( .26 if density==3 else .18) else 0
			var route:=direction
			if direction==0 and s<2160. and roads.routes.size()>3 and _rng.randf()<.69:
				route=_rng.randi_range(2,3)
			var kind:=_kind(route,lane)
			_try_add(route,s,lane,kind,clearance2)
			if group<=0:
				group=_rng.randi_range(1,density+1)
				s+=spacing*_rng.randf_range(1.38,1.91)
			else:
				s+=maxf(53.,spacing*_rng.randf_range(.43,.88))
				group-=1
			if s>6150.:s-=5820.
	# Populate both sides of the branching flyover if a pilot is about
	# to take it. The main through itineraries never use these ramps.
	if density==3 and roads.routes.size()>=4:
		var forks:={}
		for seat:Dictionary in _seats:
			for leg:Vector3 in roads.feeder_lanes(seat.pos):
				if forks.has(leg):continue
				forks[leg]=true
				var n:=maxi(1,roundi((leg.z-leg.y)/116.))
				for j in n:
					if fleet.size()>=amount:break
					var t:float=(j+_rng.randf_range(.2,.8))/n
					var r:=int(leg.x)
					_try_add(r,lerpf(leg.y,leg.z,t),0,_kind(r,0),clearance2)
	# Reserve both directions through the long mountain roads even on
	# a highway start. Random route origins alone strongly favour yards.
	if roads.routes.size()>=2:
		var quota:=roundi(amount*.065)
		for r in 2:
			var p:=roads._paths[r]
			for leg in p.legs:
				if leg.road not in ["timberline","pass"]:continue
				var n:=maxi(1,roundi(quota*(.31 if leg.road=="timberline" else .69)))
				for j in n:
					if fleet.size()>=amount:break
					var t:float=(j+_rng.randf_range(.15,.85))/n
					var s:=lerpf(leg.s,leg.last,t)+p.offset
					_try_add(r,s,0,_kind(r,0),clearance2)
	var tries:=0
	while fleet.size()<amount and tries<amount*5:
		tries+=1
		var r:=_rng.randi_range(0,roads.routes.size()-1)
		var s:=_rng.randf()*float(roads.routes[r].length)
		_try_add(r,s,0,_kind(r,0),clearance2)
	_rebuild()

func _kind(r:int,lane:int)->int:
	var pool:=[0,0,1,1,2,3,4,4,5,6]
	if r<2:pool=[0,1,1,2,3,3,4,5,6]
	if roads.routes[r].heavy:pool=[1,2,4,5,5,6,6,6,7,7,7]
	if lane==1:pool=[1,1,2,3,3,3,4]
	return pool[_rng.randi()%pool.size()]

func _distance2(pos:Vector3)->float:
	var best:=INF
	for a:Dictionary in _seats:best=minf(best,a.pos.distance_squared_to(pos))
	return best

func _try_add(route:int,s:float,lane:int,kind:int,clearance2:float)->bool:
	var q:=roads.sample(route,s,lane)
	if lane and not q.change:return false
	if absf(q.stop)<22. or q.priority<=0:return false
	if _distance2(q.pos)<clearance2:return false
	for b in fleet:
		if b.pos.distance_squared_to(q.pos)>4900.:continue
		var dir:Vector2=q.dir
		var delta:=Contact.flat(b.pos-q.pos)
		var min_dist:=maxf(15.,minf(q.limit,32.)*1.52)
		if delta.length_squared()<121. or (absf(dir.cross(delta))<3. and absf(dir.dot(delta))<min_dist):return false
		if b.kind==kind and absf(dir.cross(delta))<3.:return false
	var c:=Driver.make(next_id,kind,_rng.randi_range(1,2147483646),route,s,lane)
	c.sample=q
	c.pos=q.pos
	c.dir=q.dir
	c.pitch=q.pitch
	c.roll=q.roll
	c.speed=Driver.wanted(c)*_rng.randf_range(.78,.97)
	c.vel=c.dir*c.speed
	c.age=_rng.randf_range(0.,1.4)
	c.update=c.age
	c.think+=c.age
	fleet.append(c)
	next_id=1001+(next_id-1000)%999
	while _used(next_id):next_id=1001+(next_id-1000)%999
	return true

func _used(number:int)->bool:
	for b in fleet:
		if b.id==number:return true
	return false

func _admit():
	var target:int=COUNTS[density]
	_next_fill=time+.23+_load*.85
	if fleet.size()>target:
		for i in range(fleet.size()-1,-1,-1):
			var c:Dictionary=fleet[i]
			if c.recover<=0. and _distance2(c.pos)>HIDDEN2 and c.parked<=0.:
				if _slots.get(c.bay)==c.id:_slots.erase(c.bay)
				fleet.remove_at(i)
				_next_grid=time
				break
	elif fleet.size()<target:
		# Four drivers in different districts can cover every route origin.
		# Sample the entire route, retaining the exclusion zone of *each*
		# driver. Batch insertions to avoid sending one full snapshot per car.
		var pending:=mini(5,target-fleet.size())
		pending-=_supply(pending,false)
		if pending==0:return
		for attempt in 20:
			var r:=_entry%roads.routes.size()
			_entry+=1
			if attempt%3==0:r=_rng.randi_range(0,mini(3,roads.routes.size()-1))
			var station:=_rng.randf()*float(roads.routes[r].length)
			var lane:=1 if r<2 and density==3 and _rng.randf()<.26 else 0
			if _try_add(r,station,lane,_kind(r,lane),HIDDEN2):
				_next_grid=time
				pending-=1
				if pending==0:break

	elif density==3 and time>=_next_supply:
		_next_supply=time+1.05
		_supply(1,true)

func safe_start(world,where:Vector3)->Vector3:
	if density==0:return where
	var p:=Vector2(where.x,where.z)
	var start:Vector3=world.spawn("highway")
	if p.distance_squared_to(Vector2(start.x,start.z))<1.:
		var q:=roads.sample(0,HIGHWAY,0.)
		where=Vector3(q.pos.x,atan2(-q.dir.x,q.dir.y),q.pos.z)
		p=Vector2(where.x,where.z)
	var avoid:=PackedVector2Array()
	for c:Dictionary in fleet:
		var at:=Contact.flat(c.pos)
		if p.distance_squared_to(at)>6400.:continue
		for t in [0.,.24,.49,.75,1.]:
			var center:Vector2=at+c.dir*c.speed*t
			avoid.append(center)
			avoid.append(center+c.dir*float(c.length)*.43)
			avoid.append(center-c.dir*float(c.length)*.43)
	for a in peers:avoid.append(Contact.flat(a.pos))
	if avoid.is_empty() or world.separated(p,avoid):return where
	return world.recovery(p,avoid)

static func cell(p:Vector3)->Vector2i:
	return Vector2i(floori(p.x/CELL),floori(p.z/CELL))

static func lane_key(sample:Dictionary,lane:int)->String:
	return sample.road+("-" if sample.reverse else "+")+str(lane)

func _rebuild():
	_next_grid=time+.145
	if fleet.size()!=_last_count:
		_last_count=fleet.size()
		_awake_until=time+.25
	_grid.clear()
	_lanes.clear()
	physical=0
	_corridor=0
	_right_of_way.clear()
	for c:Dictionary in fleet:
		var q:Dictionary=c.sample
		if q.junction!="" and q.stop<46.:
			var first:Dictionary=_right_of_way.get(q.junction,{})
			# Claim the conflict until the rear axle is clear. Use arrival
			# order on connecting roads, not visual/iteration order.
			if first.is_empty() or _earlier(c,first):_right_of_way[q.junction]=c
		if c.sample.road=="bypass":_corridor+=1
		var distance:=_distance2(c.pos)
		c.near=distance<(50176. if c.near else 35344.) or c.recover>0.
		c.medium=distance<(390625. if c.medium else 291600.)
		if c.near:physical+=1
		var key:=cell(c.pos)
		if not _grid.has(key):_grid[key]=[]
		_grid[key].append(c)
		for lane in 2:
			if lane!=c.lane and lane!=c.target:continue
			var bucket:=lane_key(c.sample,lane)
			if not _lanes.has(bucket):_lanes[bucket]=[]
			_lanes[bucket].append(c)
	for key in _lanes:
		var list:Array=_lanes[key]
		if list.size()>1:list.sort_custom(_ordered)
	for key in _pairs.keys():
		if time-_pairs[key]>1.5:_pairs.erase(key)

static func _ordered(a:Dictionary,b:Dictionary)->bool:
	return a.sample.station<b.sample.station

static func _earlier(c:Dictionary,b:Dictionary)->bool:
	var p:Dictionary=c.sample
	var q:Dictionary=b.sample
	if p.stop<=0. or q.stop<=0.:return p.stop<q.stop
	if p.road==q.road and p.reverse==q.reverse:return p.stop<q.stop
	if (p.stop<10.)!=(q.stop<10.):return p.stop<10.
	if c.junction_time!=b.junction_time and c.junction_time*b.junction_time>0.:return c.junction_time<b.junction_time
	if p.priority!=q.priority:return p.priority>q.priority
	return c.id<b.id

# Positive x is the free space in front of our bumper, z behind. y and
# w are the respective lead and following velocities, not closing rates.
static func _consider(pair:Vector4,d:float,v:float,size:float)->Vector4:
	if d>=0.:
		if d-size<pair.x:
			pair.x=d-size
			pair.y=v
	elif -d-size<pair.z:
		pair.z=-d-size
		pair.w=v
	return pair

func _lane(c:Dictionary,lane:int)->Vector4:
	var q:Dictionary=c.sample
	var pair:=Vector4(999.,0.,999.,0.)
	var sign_s:float=-1. if q.reverse else 1.
	var members:Array=_lanes.get(lane_key(q,lane),EMPTY)
	var station:float=q.station
	for b:Dictionary in members:
		if b.id==c.id:continue
		var longitudinal:float=b.sample.station-station
		# Lists refresh at 0.145 s. Margin includes both vehicles moving.
		if longitudinal>258.:break
		var d:float=longitudinal*sign_s
		if absf(d)>230.:continue
		if b.lane!=lane and (b.target!=lane or (b.phase<=0. and (not b.merge or c.id<b.id))):continue
		pair=_consider(pair,d,b.speed,(b.length+c.length)*.5)
	return pair

func _human(c:Dictionary,lane:int,pair:Vector4)->Vector4:
	var f:Vector2=c.sample.dir
	for a:Dictionary in _seats:
		if not a.solid:continue
		var dv:Vector3=a.pos-c.pos
		if dv.length_squared()>48400. or absf(dv.y)>2.6+dv.length()*.065:continue
		var r:=Contact.flat(dv)
		var d:=r.dot(f)
		var side:float=f.cross(r)+(lane-c.lateral)*Roads.SPACING
		# Follow the bend rather than a straight ray on the motorway.
		if absf(d)>16.:
			var point:=roads.sample(c.route,c.s+d,lane)
			var local:=Contact.flat(a.pos-point.pos)
			if absf(a.pos.y-point.pos.y)>2.4:continue
			side=point.dir.cross(local)
			d+=local.dot(point.dir)
		var lateral:float=f.cross(a.vel)
		var margin:float=.5*c.width+Contact.support(a,f.orthogonal())+.28
		var speed:=f.dot(a.vel)
		var arrival:=clampf(d/maxf(.25,c.speed-speed),.0,.62)
		if absf(side)>margin and (d<0. or absf(side+lateral*arrival)>margin):continue
		var span:float=.5*c.length+Contact.support(a,f)
		if d>=-span and d<.0 and absf(speed)<.95*c.speed:d=.001
		pair=_consider(pair,d,speed,span)
		if d>0. and d<maxf(10.,c.speed*.72) and c.speed-speed>5. and c.age-c.last_horn>12.:
			c.last_horn=c.age
			if c.courtesy<.55:c.horn=c.age+.24
	return pair

# Project both paths through the junction rather than extrapolating a
# tangent across a flyover. Samples are shared by all neighbouring drivers.
func _preview(c:Dictionary)->PackedVector3Array:
	if c.get("projected",-1)==_frame:return c.ribbon
	var count:=clampi(ceili(c.speed*1.45)+8,13,57)
	if c.sample.stop<32. and c.sample.stop>=.0:count=maxi(count,maxi(29,ceili((maxf(.0,c.sample.stop)+c.sample.clearance)/3.)+3))
	var line:=PackedVector3Array()
	line.resize(count)
	line[0]=c.pos
	for i in range(1,count):
		line[i]=roads.pos_only(c.route,c.s+3.*i,c.lateral)
	c.ribbon=line
	c.projected=_frame
	return line

func _conflict(c:Dictionary,b:Dictionary,pair:Vector4)->Vector4:
	var a:=_preview(c)
	var path:=_preview(b)
	var radius:float=(b.width+c.width)*.5+.23
	var span:float=(c.length+b.length)*.5
	var ca:float=maxf(3.,c.speed)
	var cb:float=maxf(2.5,b.speed)
	var queue:bool=c.junction_time>0. and b.junction_time>0.
	var yield_to:bool=c.id>b.id
	if queue and c.junction_time!=b.junction_time:yield_to=c.junction_time>b.junction_time
	if c.sample.priority!=b.sample.priority:yield_to=c.sample.priority<b.sample.priority
	if c.sample.turn and not b.sample.turn and b.sample.priority>=c.sample.priority:yield_to=true
	if b.sample.turn and not c.sample.turn and c.sample.priority>=b.sample.priority:yield_to=false
	# Closest shared ribbon: distinguish a leader already on the path from
	# a crossing, a zipper merge, or two parallel paths that never touch.
	var best:=INF
	var ahead:=0.
	var theirs:=0.
	var alignment:=.0
	for i in range(1,a.size()):
		var end:=a[i]
		var start:=a[i-1]
		var u:=end-start
		var length2:=maxf(.01,u.length_squared())
		var near:=end.distance_to(b.pos)
		if near>float(path.size())*3.+4.:continue
		if end.distance_squared_to(path[mini(path.size()-1,int(near*.33333))])>pow(10.+near*.43,2.) and near>37.:continue
		var first:=maxi(0,floori((near-7.)/3.))
		# The road ribbon is sampled at 3 m. Advance conservatively along
		# separated segments, staying at full precision inside the envelope.
		var cursor:=first
		while cursor<path.size():
			var j:=cursor
			cursor+=1
			var r:=path[j]-start
			if r.length_squared()>40.:
				if r.length_squared()>225.:cursor+=int((r.length()-11.)*.20)
				continue
			var t:=clampf(r.dot(u)/length2,0.,1.)
			var dist:=r-u*t
			if absf(dist.y)>1.65 or dist.x*dist.x+dist.z*dist.z>radius*radius:continue
			var dx:=(i-1+t)*3.
			var dy:=float(j)*3.
			if dx+dy>=best:break
			alignment=u.normalized().dot((path[j]-path[j-1] if j else path[1]-path[0]).normalized())
			if alignment>.65 and dx<.35 and dy>0.:return pair
			ahead=dx
			theirs=dy
			best=dx+dy
			break
		if i*3.>best:break
	if best==INF:return pair
	if alignment>.65 and theirs<1. and ahead>0.:
		return _consider(pair,ahead,maxf(.0,b.speed*alignment),span)
	if ahead<1.:return pair
	if theirs>span and b.speed<.35 and b.stop_time>.8:return pair
	if yield_to and c.sample.stop>=.0 and c.sample.stop<28. and ahead>c.sample.stop and b.speed>2.:
		var enter_time:float=c.sample.stop/ca
		var cross_time:float=(ahead-c.sample.stop+span)/maxf(5.,ca)
		if theirs/cb>enter_time-1.6 and theirs/cb<enter_time+cross_time+1.5:
			return _consider(pair,c.sample.stop,0.,.5*c.length)
	if c.stop_time>3. and b.stop_time>3. and (not yield_to or c.stop_time>b.stop_time+6.):return pair
	var eta:=ahead/ca
	var eta_b:=theirs/cb
	# A ramp vehicle already past the hold line cannot surrender the gap.
	# Its current crawl underpredicts how soon it reaches the main road.
	# Allow for modest acceleration, especially after a complete stop.
	if c.sample.road=="bypass" and c.speed>24. and b.sample.stop<0. and b.sample.junction=="airway/bypass" and ahead>span and alignment>.28:
		var arriving:=2.*theirs/(cb+sqrt(cb*cb+1.6*theirs))
		if absf(eta-arriving)<1.9 and ahead>theirs:
			return _consider(pair,ahead-theirs,b.speed*alignment,span)
	if alignment>.72 and ahead-theirs>span and absf(eta-eta_b)<2.6:
		return _consider(pair,ahead-theirs,b.speed,span)
	if theirs>span:
		if eta+(.95+span/ca)<eta_b:return pair
		if not yield_to and eta_b+.8>eta:return pair
		if eta_b+1.25+span/cb<eta and b.speed>2.:return pair
	elif ahead<theirs:return pair
	var line:=ahead
	if c.sample.stop>0. and c.sample.stop<ahead and ahead-c.sample.stop<22.:line=c.sample.stop
	if line<8. and c.stop_time>5. and b.stop_time>4. and not yield_to:return pair
	if alignment>.7 and theirs>span and c.courtesy>.55 and pair.z>pair.w*1.4:
		return _consider(pair,line,b.speed*.78,span)
	return _consider(pair,line,0.,span*.72)

func _cross(c:Dictionary,pair:Vector4)->Vector4:
	var q:Dictionary=c.sample
	var at:=cell(c.pos)
	var junction:bool=q.stop>=0. and q.stop<32.
	if q.stop>0. and q.stop<44. and _right_of_way.has(q.junction):
		var first:Dictionary=_right_of_way[q.junction]
		if first.id!=c.id and (first.sample.road!=q.road or first.sample.reverse!=q.reverse):
			pair=_consider(pair,q.stop,0.,.5*c.length)
			junction=false
	var look:=maxf(48.,c.speed*3.55)
	if junction:look=152.
	var reach:=2 if junction else 1
	for x in range(at.x-reach,at.x+reach+1):
		for z in range(at.y-reach,at.y+reach+1):
			var bucket:Array=_grid.get(Vector2i(x,z),EMPTY)
			for b:Dictionary in bucket:
				if b.id==c.id:continue
				# Same itinerary across a connector: the leader keeps priority
				# until its rear clears the merge, even at a crawl. Changing
				# road names does not turn a queue into opposing cross traffic.
				if c.route==b.route and q.road!=b.sample.road and (q.lanes==1 or b.sample.lanes==1) and minf(c.speed,b.speed)<1.5:
					var delta:float=b.s-c.s
					if absf(delta)<16. and c.pos.distance_squared_to(b.pos)<256.:
						if delta>0.:pair=_consider(pair,delta,b.speed,(b.length+c.length)*.5)
						continue
				if q.stop<=0. and q.junction!="" and b.sample.junction==q.junction and b.sample.stop>0.:continue
				if b.sample.road==q.road and b.recover<=0. and not b.sample.turn and not q.turn and q.stop>100. and b.sample.stop>100.:continue
				var dv:Vector3=b.pos-c.pos
				if dv.length_squared()>look*look or absf(dv.y)>3.6+dv.length()*.18:continue
				if q.road==b.sample.road and q.reverse==b.sample.reverse and c.lane==b.lane:continue
				var r:=Contact.flat(dv)
				if not junction and r.dot(c.dir)<-7. and r.dot(b.dir)<3.:continue
				pair=_conflict(c,b,pair)
	return pair

func _plan(c:Dictionary):
	var q:Dictionary=c.sample
	if q.stop<42. and c.junction_time==0.:c.junction_time=time
	if q.stop>=42.:c.junction_time=0.
	if q.park<285. and q.park>=0. and c.visited!=q.bay and c.bay=="":
		if not _slots.has(q.bay):
			c.bay=q.bay
			_slots[c.bay]=c.id
		else:
			c.visited=q.bay
			c.reroute=c.age
	if q.park>300.:c.visited=""
	if c.age>=c.reroute and c.target<0 and c.lane==0 and c.bay=="" and c.recover<=0.:
		c.reroute=c.age+28.+float(c.seed%23)
		var service:bool=_corridor*4<fleet.size() and c.route not in [2,3,4,5] and c.id%3!=0
		if service or c.stop_time>8. or c.visited!="" or c.style==5 or int(c.age+c.id)%5==0:
			var choices:=roads.alternatives(c.route,c.s,c.kind==7)
			for i in choices.size():
				var option:Dictionary=choices[(i+c.seed+int(c.age/60.))%choices.size()]
				if service and c.visited=="" and option.route not in [2,3,4,5]:continue
				if option.bay!="" and _slots.has(option.bay):continue
				var dest:=roads.sample(option.route,option.s)
				if c.pos.distance_squared_to(dest.pos)>.25 or c.dir.dot(dest.dir)<.998:continue
				c.route=option.route
				c.s=option.s
				c.sample=dest
				break
	if c.parked>0.:
		c.demand=0.
		return
	var desired:=Driver.wanted(c)
	var own:=_lane(c,c.lane)
	if c.near:own=_human(c,c.lane,own)
	own=_cross(c,own)
	if c.bay!="" and c.bay==q.bay and q.park>=0.:
		desired=minf(desired,sqrt(maxf(0.,q.park-.15)*3.))
	if c.stop_time>7. and c.bay=="":
		c.reroute=minf(c.reroute,c.age+1.)
		if own.x>c.gap+.15 and own.y>=0.:
			desired=minf(desired,2.1)
	c.demand=Driver.follow(c,desired,own.x,own.y)
	if c.lane==1 and not q.change and c.target==0 and c.phase<=0. and q.lane_end<maxf(22.,c.speed*c.speed/4.+c.speed*.55):
		c.demand=minf(c.demand,Driver.follow(c,desired,maxf(.1,q.lane_end),0.))
	if q.lanes==1 and c.lane==1:
		c.lane=0
		c.target=-1
		c.lateral=0.
	if q.lanes==1 and c.target<0 and c.lane==0:return
	var other:=_lane(c,1-c.lane)
	if c.near:other=_human(c,1-c.lane,other)
	var safe:=Driver.clear_to_change(c,other.x,other.y,other.z,other.w)
	# Resolve lane drops while there is still a full width escape. The right
	# lane has priority. The passing vehicle falls in behind the adjacent one.
	if c.lane==1 and not q.change and c.target!=0:
		if not safe:
			if q.lane_end<maxf(22.,c.speed*c.speed/4.+c.speed*.55):
				c.demand=minf(c.demand,Driver.follow(c,desired,maxf(.1,q.lane_end),0.))
			if other.x<55.:c.demand=minf(c.demand,Driver.follow(c,desired,other.x,other.y))
			if other.z<12. and other.w>c.speed-2.:c.demand=minf(c.demand,-1.15)
		else:
			Driver.intend(c,0,true)
		return
	var gain:float=desired-own.y
	var catch:bool=own.x<maxf(25.,c.speed*c.headway+maxf(.0,gain)*(3.1+c.patience)) and gain>1.35
	if catch:
		if c.slow_since==0.:c.slow_since=c.age
	else:c.slow_since=0.
	if c.target>=0:
		if c.phase<=0. and c.target==1 and (not q.change or not catch):
			c.target=-1
			c.cool=c.age+.9
			return
		Driver.reconsider(c,safe,Driver.clear_to_change(c,own.x,own.y,own.z,own.w))
		if (c.phase>0. or not q.change) and not c.abort:c.demand=minf(c.demand,Driver.follow(c,desired,other.x,other.y))
		return
	if c.recover>0. or (c.age<c.cool and q.change) or (c.speed<1. and c.lane==0):return
	if c.lane==0 and q.change and catch and c.age-c.slow_since>c.patience*.35:
		if other.x>own.x+5. or other.y>own.y+2.:
			Driver.intend(c,1,safe)
	elif c.lane==1:
		var soon:bool=other.x<maxf(c.speed*1.6,(desired-other.y)*6.8+c.speed*c.headway) and desired>other.y+.8
		var abandon:bool=c.age-c.left_since>12. and absf(other.y-c.speed)<1.6 and other.x<45.
		if not q.change or not soon or abandon:
			if not q.change and not safe:c.demand=minf(c.demand,-1.35)
			if safe or not q.change:Driver.intend(c,0,safe)

func _advance(c:Dictionary,dt:float):
	if c.age>=c.think:
		_plan(c)
		c.think=c.age+(clampf(c.reaction*.21,.086,.165) if c.near else (.21 if c.medium else .36))
		if _load>.45 and not c.medium and c.target<0 and c.sample.stop>150. and c.demand>=0.:
			c.think+=(_load-.45)*.15
	if c.parked>0.:
		c.parked=maxf(.0,c.parked-dt)
		c.lamps=6
		if c.parked<=0.:
			c.visited=c.bay
			if _slots.get(c.bay)==c.id:_slots.erase(c.bay)
			c.bay=""
			passed_bays+=1
		return
	var change:=Driver.shift(c,dt)
	if change==1:changes+=1
	elif change==-1:cancellations+=1
	var old:float=c.speed
	var demand:float=c.demand
	if c.held>c.age:demand=-6.
	elif c.bypass>c.age and c.speed<1.6 and c.recover<=0.:demand=.9
	if c.recover>0.:
		c.recover=maxf(0.,c.recover-dt)
		demand=minf(demand,-6.)
	# A sudden stop needs immediate brake authority. Once the leader
	# moves away, release hard braking smoothly instead of keeping an
	# emergency deceleration for another two seconds.
	var jerk:=3.25
	if demand< -3.25 and demand<c.accel:jerk=48.
	elif c.accel< -2. and demand>c.accel:jerk=10.
	c.accel=move_toward(c.accel,demand,dt*jerk)
	c.speed=maxf(.0,old+dt*c.accel)
	if c.speed==0. and c.accel<0.:c.accel=0.
	c.stop_time=c.stop_time+dt if c.speed<.31 else 0.
	if c.bay!="" and c.sample.park>=-.2 and c.sample.park<maxf(.6,c.speed*dt+.15) and c.bay==c.sample.bay:
		c.parked=c.park_for
		c.speed=0.
		c.accel=0.
		c.vel=Vector2.ZERO
		return
	if c.accel<-.82:c.brake_until=c.age+.3
	c.s+=dt*.5*(old+c.speed)
	var length:float=roads.routes[c.route].length
	if c.s>=length:
		c.s-=length
		completed+=1
	var q:=roads.sample(c.route,c.s,c.lateral)
	var axis:Vector2=q.dir
	var yaw:=0.
	if c.target>=0 and c.phase>.0:
		var slope:float=(c.target-c.lane)*6.*c.phase*(1.-c.phase)*Roads.SPACING/c.change_time
		slope*=clampf(c.speed*.17,.23,1.)
		yaw=atan2(slope*(1. if c.abort else -1.),maxf(5.9,c.speed))
	c.sample=q
	var p:Vector3=q.pos
	if c.drift!=Vector2.ZERO or c.kick!=Vector2.ZERO or c.spin!=0. or c.omega!=.0:
		c.kick=c.kick*exp(-2.28*dt)
		c.drift=(c.drift+c.kick*dt).limit_length(5.)
		c.spin=clampf(c.spin+c.omega*dt,-1.15,1.15)
		c.omega=move_toward(c.omega,.0,dt*3.1)
		if c.recover<=0. and c.held<=c.age:
			c.drift=c.drift.move_toward(Vector2.ZERO,1.42*dt)
			c.spin=move_toward(c.spin,.0,dt*.81)
		if c.kick.length_squared()<.0001:c.kick=Vector2.ZERO
		p+=Vector3(c.drift.x,0,c.drift.y)
	var heading:=axis.rotated(yaw+c.spin)
	var delta:Vector2=Contact.flat(p-c.pos)
	c.vel=delta/maxf(.001,dt)
	c.steer=lerpf(c.steer,clampf(c.dir.angle_to(heading)*c.length*.62/maxf(.08,delta.length()),-.48,.48),minf(1.,dt*10.))
	c.pitch=q.pitch
	c.roll=q.roll
	c.pos=p
	c.dir=heading
	c.lamps=8
	if c.brake_until>c.age or c.speed<.3:c.lamps|=1
	if c.recover>0.:c.lamps|=6
	elif c.target>=0:c.lamps|=2 if c.target==1 else 4
	elif q.turn and q.stop<50. and q.stop> -6.:c.lamps|=2 if q.turn<0 else 4
	if c.horn>c.age:c.lamps|=32

func _guest_contacts(car,dt:float):
	# Snapshot rows can also be the next host's checkpoint. Read only.
	var a:=Contact.player(car,true)
	for c:Dictionary in fleet:
		if c.pos.distance_squared_to(a.pos)>100.:continue
		var face:=Contact.boundary(a,c,dt,dt)
		if face.is_empty():continue
		var velocity:Vector2=c.get("vel",Vector2.ZERO)
		car.hold_traffic(face.n,face.current,.0 if c.parked>0. else velocity.dot(face.n),dt,int(c.id))
		a=Contact.player(car,true)

func _contacts(c:Dictionary,car,dt:float):
	for a:Dictionary in _seats:
		if not a.solid or c.pos.distance_squared_to(a.pos)>100.:continue
		var local:=is_same(a,_seats[0])
		var token:int=c.id*2048+a.id
		var hit:=Contact.sweep(a,c,dt,dt) if local else Contact.sweep(a,c,.065)
		var repeated:bool=local and time-_pairs.get(token,-1.)<.145
		if hit.is_empty():
			if repeated and Contact.still_close(a,c,dt):_pairs[token]=time
			continue
		if local:
			var kick:Vector2=c.kick
			if not repeated and hit.speed>=.04:
				var packet:=Contact.packet(a,c,hit)
				packet.offset=0 # The local boundary handles the full overlap below.
				if not car.accept_contact(packet):continue
				Contact.knock(c,-hit.j,hit.rb,-hit.n,0.)
				if c.parked>0.:
					c.kick=Vector2.ZERO
					c.omega=0.
				_awake_until=time+.25
				impacts+=1
				if diagnostic:diagnostic.hit(a,c,hit)
			if repeated or hit.speed>=.04:_pairs[token]=time
			var velocity:Vector2=c.vel+c.kick-kick
			car.hold_traffic(hit.n,hit.overlap,.0 if c.parked>0. else velocity.dot(hit.n),dt)
			a.vel=Vector2(car.vx,car.vz)
			a.pos=car.pos+Vector3(a.shift.x,0.,a.shift.y)
			a.omega=car.omega
			continue
		if time-_pairs.get(token,-1.)<.36:
			# One impulse for a continuous touch. Resolve persistent overlap on
			# the yielding shell, without re-sending a second damage event.
			if hit.depth>.002:
				_pairs[token]=time
				c.drift=(c.drift-hit.n*minf(hit.depth,.065)).limit_length(4.)
				c.recover=maxf(c.recover,.34)
			continue
		if hit.speed<.04 and hit.depth<.045:continue
		if hits.size()<24:hits.append(Contact.packet(a,c,hit))
		_pairs[token]=time
		Contact.knock(c,-hit.j,hit.rb,-hit.n,hit.depth*c.mass/(a.mass+c.mass))
		_awake_until=time+.25
		impacts+=1
		if diagnostic:diagnostic.hit(a,c,hit)

func _bump(c:Dictionary):
	if time>_awake_until and c.recover<=0. and c.get("clear_until",.0)>time:return
	var nearest:=4096.
	var here:Vector3=c.pos
	var at:=cell(here)
	for x in range(at.x-1,at.x+2):
		for z in range(at.y-1,at.y+2):
			for b:Dictionary in _grid.get(Vector2i(x,z),EMPTY):
				if c.id>=b.id:continue
				var distance:=here.distance_squared_to(b.pos)
				nearest=minf(nearest,distance)
				if distance>90.:continue
				var token:int=c.id*2048+b.id
				var hit:=Contact.sweep(c,b,STEP if c.near else .16)
				if hit.is_empty():continue
				# A sustained overlap is one incident. Separate the bodies and
				# let the leading (or already committed) vehicle clear first.
				if time-_pairs.get(token,-2.)<.62 or (hit.speed<1. and time-_pairs.get(token,-2.)<1.45):
					_pairs[token]=time
					var yield_car:Dictionary=c if c.dir.dot(hit.n)<b.dir.dot(-hit.n) else b
					var lead:Dictionary=b if c.id==yield_car.id else c
					var normal:Vector2=hit.n if c.id==yield_car.id else -hit.n
					yield_car.held=yield_car.age+1.6
					yield_car.demand=-6.
					yield_car.drift=(yield_car.drift+normal*minf(hit.depth,.12)).limit_length(4.)
					yield_car.recover=maxf(yield_car.recover,.78)
					lead.recover=minf(lead.recover,.5)
					lead.bypass=lead.age+1.6
					continue
				if hit.speed<=.25:continue
				_pairs[token]=time
				Contact.knock(c,hit.j,hit.ra,hit.n,hit.depth*.5)
				Contact.knock(b,-hit.j,hit.rb,-hit.n,hit.depth*.5)
				_awake_until=time+.25
				crashes+=1
				if diagnostic:diagnostic.hit(c,b,hit)

	# 120 m/s closing speed plus a step of background extrapolation.
	if nearest>1681.:c.clear_until=time+(.21 if c.near else .16)
	elif nearest>576. and c.near:c.clear_until=time+.075

func idle(player,dt:float):
	_idle+=minf(.15,dt)
	while _idle>=STEP:
		_idle-=STEP
		step(player,STEP,true)

func step(car,dt:float,event:bool):
	if exempt and not event:resume_grace=1.5
	exempt=event
	if resume_grace>0.:
		resume_grace-=dt
		if resume_grace<=0.:
			for c:Dictionary in fleet:
				if c.pos.distance_squared_to(car.pos)<64.:resume_grace=.35
	if not density:return
	if not authoritative:
		if not exempt and resume_grace<=0.:_guest_contacts(car,dt)
		return
	time+=dt
	_frame+=1
	_seats=[Contact.player(car,not exempt and resume_grace<=0.)]
	for a in peers:
		_seats.append(a)
	# Off removes all drivers immediately. Wait for the first active host
	# tick so the spawn exclusions include current poses and live peers.
	if fleet.is_empty() and not roads.routes.is_empty() and time>=_next_fill:
		var gap:=RESTART_CLEARANCE
		for seat:Dictionary in _seats:
			var velocity:Vector2=seat.get("vel",Vector2.ZERO)
			gap=maxf(gap,65.+velocity.length()*2.)
		_populate(gap*gap)
		_next_fill=time+.5
	elif time>=_next_fill and not roads.routes.is_empty():_admit()
	if time>=_next_grid:_rebuild()
	_active.clear()
	for c:Dictionary in fleet:
		c.age+=dt
		var period:=1 if c.near else (3 if c.medium else 9)
		var phase:int=_frame+c.id
		if period>1 and phase%period!=0:continue
		if period==1 or phase%9==0:_active.append(c)
		var delta:float=c.age-c.update
		c.update=c.age
		_advance(c,maxf(.001,delta))
	for c:Dictionary in _active:
		if c.near:_contacts(c,car,dt)
		_bump(c)
	if diagnostic:diagnostic.tick(self,car,dt)
