extends RefCounted
## Local velocities in world m/s, independent of the vehicle's aero solver.
## One field for all views, tyres and drivers. No collision or terrain writes.
const Grid=preload("res://scripts/roam/blackstone.gd")
const Volumes=preload("res://scripts/roam/obstacles.gd")
const Corridors=preload("res://scripts/roam/corridors.gd")
const WATER_DIRECTION:=Vector3(.014,0.,.019)
const TAIL:=16
const CELL:=8.
var terrain:Grid
var time:=0.
var background:=WATER_DIRECTION.normalized()*1.32
var fixed:=false
var bodies:Dictionary={}
var stream:Dictionary={}
var shelter:Dictionary={}
var heights:Dictionary={}
var wakes:Dictionary={}
var live:Array[Body]=[]
var frame:=0
var enabled:=true

class Eddy:
	var at:Vector3
	var side:Vector3
	var axis:Vector3
	var width:float
	var bias:float
	var impulse:float
	var birth:float

class Body:
	var pos:Vector3
	var nose:Vector3
	var width:float
	var height:float
	# Hull height alone is not the ground-to-roof clearance. Soft plants
	# use the upper envelope; the pre-existing flow solver still uses height.
	var bonnet:float
	var roof:float
	var cabin_half:float
	var length:float
	var dir:Vector3
	var side:Vector3
	var yaw:float
	var speed:float
	var stamp:float
	var here:=Vector3.INF
	var last:=-1.
	var generation:=-1
	var ring:Array[Eddy]=[]
	var index:=0
	func _init():
		for i in TAIL:
			var e:=Eddy.new()
			e.birth=-5.
			ring.append(e)

func _init(venue=null):
	if venue is Grid:terrain=venue

func reset():
	time=0.
	bodies.clear()
	stream.clear()
	shelter.clear()
	heights.clear()
	live.clear()
	wakes.clear()

func ambient(p:Vector3)->Vector3:
	if fixed:return background
	# Two curls of convected stream functions. Their frequencies and decay
	# lengths differ, while neighbouring wheels see the same coherent gust.
	var q:=p-background*time
	var gust:=.94+.23*sin(q.x*.033+q.z*.056-time*.28)+.11*cos(q.z*.107-time*.63)
	var u:=q.x*.47+q.z*.33+time*.49
	var v:=q.z*.52-q.y*.61-time*.74
	var bend:=cos(u)*.48
	var large:=Vector3(.33*bend,.23*cos(v),-.47*bend+.19*cos(v))
	var small:=Vector3(.12*sin(q.z*2.7+time),.086*cos(2.1*q.x-time*1.7),.14*cos(2.4*q.y+q.x*1.7+time))
	return background*gust+large+small

func begin(dt:float):
	time+=dt
	frame+=1
	if frame%3==1:stream.clear()
	if frame%6==1:wakes.clear()
	live.clear()
	if frame%12==1 or heights.size()>240:heights.clear()
	if frame%15==0 or shelter.size()>260:shelter.clear()
	if frame%30==0:
		for id in bodies.keys():
			if time-bodies[id].stamp>1.55:bodies.erase(id)

func register(car:NativeVehicle):
	var id:=car.get_instance_id()
	var body:Body=bodies.get(id)
	if not body:
		body=Body.new()
		bodies[id]=body
	live.append(body)
	var spec:Dictionary=car.spec.body
	var stamp:=int(car.get_meta("visual_placement",0))
	if stamp!=body.generation or body.pos.distance_squared_to(car.pos)>64.:
		body.generation=stamp
		body.here=Vector3.INF
		for e in body.ring:e.birth=-5.
		stream.clear()
		wakes.clear()
	body.stamp=time
	body.pos=car.pos
	body.nose=car.forward
	body.width=.5*float(spec.get("W",float(spec.track)+.26))
	body.height=float(spec.get("H",1.24))
	body.bonnet=maxf(float(spec.get("nose",body.height)),body.height+.64*float(spec.get("wheelR",0.)))
	body.roof=maxf(body.bonnet,body.height+float(spec.get("cabin",0.)))
	body.cabin_half=.5*float(spec.get("cabinL",0.))
	body.length=.5*float(spec.get("L",4.15))
	var relative:=Vector3(car.vx,0.,car.vz)-ambient(car.pos)
	relative.y=0.
	body.speed=minf(68.,relative.length())
	if body.speed<1.6:return
	body.dir=relative.normalized()
	body.side=body.dir.cross(Vector3.UP)
	var crossflow:=car.forward.dot(body.side)
	body.yaw=clampf(crossflow+car.omega*.13,-1.,1.)
	if car.speed<1.2 or (time-body.last<.088 and body.here.distance_squared_to(car.pos)<4.):return
	body.here=car.pos
	body.last=time
	var e:=body.ring[body.index]
	body.index=(body.index+1)%TAIL
	e.birth=time
	wakes.clear()
	e.at=car.pos-body.dir*(body.length-.6*absf(crossflow))+Vector3.UP*(.45*body.height)
	e.side=body.side
	e.axis=body.dir
	e.width=body.width+.48*absf(crossflow)*body.length
	e.bias=body.yaw
	e.impulse=clampf((body.speed-1.6)*.17*body.height,.0,7.8)

func _channel(p:Vector3,wind:Vector3)->Vector3:
	if not terrain:return wind
	var key:=Vector3i((p*.55).floor())
	if shelter.has(key):return shelter[key]
	var flat:=Vector2(p.x,p.z)
	var local:=wind
	var arch:=terrain.structures
	var spans=arch.bores.get(Corridors.cell(flat))
	if spans:
		var best:=INF
		for span in spans:
			var tangent:Vector2=span.tangent
			var rel:Vector2=flat-span.start
			var station:=rel.dot(tangent)
			var x:=absf(rel.cross(tangent))
			if station<-.6 or station>span.length+.6 or x>span.width or x>=best or absf(span.low-p.y)>7.1:continue
			best=x
			var axis:=Vector3(tangent.x,0.,tangent.y)
			local=axis*wind.dot(axis)*.84+wind*.055
	if Corridors.elevation(arch.bridges,flat)>p.y+1.6:local*=.52
	var dir:=Vector2(wind.x,wind.z).normalized()
	var geo:=terrain.obstacles
	if not geo.spans.is_empty():
		for d in [1.35,3.8,7.]:
			var test:=flat-dir*float(d)
			var cell:=Volumes.cell(test)
			var blocked:=false
			for i in range(geo.spans[cell],geo.spans[cell+1]):
				var n:=geo.offsets[i]
				var a:=geo.shapes
				if int(a[n+8]) in [Volumes.ROCK,Volumes.TREE] or a[n+5]<p.y+.3 or a[n+4]>p.y+.4:continue
				var offset:=test-Vector2(a[n],a[n+1])
				var axis:=Vector2(a[n+6],a[n+7])
				if absf(offset.dot(axis))<a[n+2]+1.17 and absf(offset.cross(axis))<a[n+3]+1.17:
					blocked=true
					break
			# Shelter behind natural cuts and the new detached shelves. The
			# same cell cache covers smoke and the near vegetation probes.
			if not blocked and geo.landscape and d>=3.8:
				var cliff=geo.landscape
				if terrain.field_height(test)>p.y+1.4:blocked=true
				for j in range(cliff.spans[cell],cliff.spans[cell+1]):
					var offset:int=cliff.offsets[j]
					var shape:PackedFloat32Array=cliff.shapes
					if shape[offset+5]<p.y+.6 or shape[offset+4]>p.y:continue
					var r:=test-Vector2(shape[offset],shape[offset+1])
					var tangent:=Vector2(shape[offset+6],shape[offset+7])
					if absf(r.dot(tangent))<shape[offset+2]+.57 and absf(r.cross(tangent))<shape[offset+3]+.57:
						blocked=true
						break
			if blocked:
				local*=.14+.047*float(d)
				break
	shelter[key]=local
	return local

# Cache nearby wake sections, including recently departed cars. This avoids
# scanning every car's entire history per parcel on a crowded grid.
func _local_eddies(p:Vector3)->Array:
	var key:=Vector3i((p/CELL).floor())
	if wakes.has(key):return wakes[key]
	var centre:=(Vector3(key)+Vector3.ONE*.5)*CELL
	var local:Array[Eddy]=[]
	for body:Body in bodies.values():
		for e in body.ring:
			if time-e.birth<=1.43 and centre.distance_squared_to(e.at)<170.:local.append(e)
	wakes[key]=local
	return local

func bounds(p:Vector3,floor_y:float,coarse:bool)->Vector2:
	var key:=Vector3i((p*Vector3(1.,.28,1.)).floor())
	if coarse and heights.has(key):return heights[key]
	var uv:=Vector2(p.x,p.z)
	var arches:=terrain.structures
	var deck:=Corridors.elevation(arches.bridges,uv)
	var roof:=arches.overhead(uv)
	if deck>floor_y+2.:
		roof=minf(roof,deck-1.6)
		deck=Corridors.EMPTY
	var bed:=terrain.field_height(uv)
	var result:=Vector2(maxf(bed,deck),minf(roof,10000.))
	if coarse:heights[key]=result
	return result

func velocity(p:Vector3)->Vector3:
	var wind:=_channel(p,ambient(p))
	if not enabled:return wind
	var extra:=Vector3.ZERO
	for b in live:
		var d:=p-b.pos
		if d.length_squared()<26. and b.speed>1.6 and time-b.stamp<.14:
			var axial:=d.dot(b.dir)
			var lateral:=d.dot(b.side)
			var radius:=b.width+.42*absf(b.yaw)
			var z:=1.-smoothstep(b.height,b.height+1.35,d.y)
			var gain:=minf(13.,.37*b.speed)*z*(1.-smoothstep(radius,2.9*radius,absf(lateral)))
			var bow:=smoothstep(-.4,b.length,axial)*(1.-smoothstep(b.length,b.length+1.92,axial))
			var flank:=1.-smoothstep(.2,b.length+.5,absf(axial))
			var spill:=1. if lateral+.062*b.yaw>0. else -1.
			extra+=gain*(b.side*spill*(.92*bow+.66*flank)+b.dir*(.36*bow-.31*flank)+Vector3.UP*(.27*bow+.21*flank))
	return wind+_trail(p,extra)

func _trail(p:Vector3,extra:Vector3)->Vector3:
	for e:Eddy in _local_eddies(p):
			var age:=time-e.birth
			if age>1.43:continue
			var r:=p-e.at
			if r.length_squared()>35.:continue
			var u:=r.dot(e.axis)
			var x:=r.dot(e.side)
			var arm:=e.width*(.94+.62*age)
			if absf(u)>3.4 or absf(x)>2.7*arm:continue
			var y:=r.y-age*.46
			var strength:=e.impulse*exp(-age*2.37-.58*u*u-.36*x*x/(arm*arm)-y*y)
			var bank:=1. if x>=0. else -1.
			# Counter-rotating shear layers with a low-pressure core.
			var eddy:=bank*(1.+bank*e.bias*.59)
			extra+=strength*(e.axis*.56+e.side*(-.36*x-.86*y*eddy+.58*e.bias)+Vector3.UP*((x-bank*arm)*eddy+.34))
	return extra.limit_length(15.)

func sample(p:Vector3)->Vector3:
	var key:=Vector3i((p*Vector3(.76,.52,.76)).floor())
	if stream.has(key):return stream[key]
	var air:=velocity(p)
	stream[key]=air
	return air

# Slab sweep through actual map boxes. Return normal * remaining travel.
# The same test catches fast gravel and thin guardrails in a single substep.
static func hit(p:Vector3,step:Vector3,centre:Vector3,axis:Vector3,extent:Vector3)->Vector3:
	var cross_axis:=axis.cross(Vector3.UP)
	var d:=p-centre
	var local:=Vector3(d.dot(axis),d.y,d.dot(cross_axis))
	var ray:=Vector3(step.dot(axis),step.y,step.dot(cross_axis))
	var lo:=0.
	var hi:=1.
	var normal:=Vector3.ZERO
	for j in 3:
		if absf(ray[j])<.000001:
			if absf(local[j])>extent[j]:return Vector3.ZERO
			continue
		var near:=(-extent[j]-local[j])/ray[j]
		var far:=(extent[j]-local[j])/ray[j]
		if minf(near,far)>lo:
			lo=minf(near,far)
			normal=(axis if j==0 else Vector3.UP if j==1 else cross_axis)*(-signf(ray[j]))
		hi=minf(hi,maxf(near,far))
		if hi<lo:return Vector3.ZERO
	return normal*(1.-lo)

func sweep(p:Vector3,travel:Vector3,r:float)->Vector3:
	var best:=Vector3.ZERO
	for b in live:
		if time-b.stamp>.1 or b.pos.distance_squared_to(p)>22.:continue
		var extent:=Vector3(b.length,b.height*.45,b.width)+Vector3.ONE*r
		var contact:=hit(p,travel,b.pos+Vector3.UP*(b.height*.55),b.nose,extent)
		if contact.length_squared()>best.length_squared():best=contact
	if not terrain or terrain.obstacles.spans.is_empty():return best
	var geo:=terrain.obstacles
	var a:=geo.shapes
	var start:=Volumes.cell(Vector2(p.x,p.z))
	var finish:=Volumes.cell(Vector2(p.x+travel.x,p.z+travel.z))
	for pass_id in (1 if start==finish else 2):
		var cell:=start if pass_id==0 else finish
		for i in range(geo.spans[cell],geo.spans[cell+1]):
			var n:=geo.offsets[i]
			if p.y+absf(travel.y)+r<a[n+4] or p.y-absf(travel.y)-r>a[n+5]:continue
			if absf(p.x-a[n])+absf(p.z-a[n+1])>1.5*(a[n+2]+a[n+3])+2.5:continue
			var axis:=Vector3(a[n+6],0.,a[n+7])
			var centre:=Vector3(a[n],(a[n+4]+a[n+5])*.5,a[n+1])
			var dims:=Vector3(a[n+2],(a[n+5]-a[n+4])*.5,a[n+3])+Vector3.ONE*r
			var contact:=hit(p,travel,centre,axis,dims)
			if contact.length_squared()>best.length_squared():best=contact
	return best
