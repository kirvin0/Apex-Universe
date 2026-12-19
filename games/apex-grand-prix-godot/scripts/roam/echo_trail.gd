extends RefCounted
## A visual trace through an existing gap in the forest. Never feed these
## points to the road network, discovery overlays, recovery or the survey.
const CLEARING:=Vector2(-370,-643)
const BEACON:=Vector2(-485.4,-611.9)
const GATES:=[Vector2(-480,-608),Vector2(-441,-594),Vector2(-414,-592),Vector2(-394,-626)]
var gate:=0
var age:=-1.
var previous:=Vector2.INF

static func passage()->PackedVector2Array:
	var pts:=PackedVector2Array([
		Vector2(-493,-610),Vector2(-488,-610),Vector2(-483,-610),Vector2(-478,-606),
		Vector2(-473,-605),Vector2(-468,-607),Vector2(-463,-604),Vector2(-458,-602),
		Vector2(-453,-600),Vector2(-448,-598),Vector2(-443,-594),Vector2(-438,-593),
		Vector2(-433,-593),Vector2(-428,-590),Vector2(-423,-588),Vector2(-419.5,-588.5),
		Vector2(-416.7,-590.6),Vector2(-414.3,-594.3),Vector2(-413,-597.1),Vector2(-411,-600),Vector2(-406,-605),
		Vector2(-404,-610),Vector2(-399,-615),Vector2(-395,-620),Vector2(-394,-625),
		Vector2(-393,-630),Vector2(-388,-635),Vector2(-383,-635),Vector2(-378,-637),
		Vector2(-373,-642),CLEARING])
	var line:=PackedVector2Array([pts[0]])
	for i in range(1,pts.size()):
		line.append(pts[i-1].lerp(pts[i],.25))
		line.append(pts[i-1].lerp(pts[i],.75))
	line.append(pts[-1])
	return line

# Reuse the terrain's signed distance / wear planes. Only write the local
# ribbon, never the source files, soil simulation, collision map or atlas.
static func imprint(bytes:PackedByteArray,n:int,colour:PackedByteArray)->Dictionary:
	var path:=passage()
	var nearest:={}
	var boughs:={}
	var arc:=0.
	for i in range(1,path.size()):
		var a:=path[i-1]
		var b:=path[i]
		var axis:=a.direction_to(b)
		for z in range(floori(minf(a.y,b.y))-4,ceili(maxf(a.y,b.y))+5):
			for x in range(floori(minf(a.x,b.x))-4,ceili(maxf(a.x,b.x))+5):
				var p:=Vector2(x,z)
				var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
				var d:=q.distance_to(p)
				if d<4.2 and arc>14.:boughs[Vector2i(x,z)]=true
				if d>3.:continue
				var k:=(z+(n>>1))*n+x+(n>>1)
				if d>=nearest.get(k,INF):continue
				var s:=arc+a.distance_to(q)
				var wear:=smoothstep(8.,22.,s)*smoothstep(6.,15.,q.distance_to(CLEARING))
				wear*=1.-smoothstep(1.46,2.77,d)
				wear*=.88+.09*sin(s*.39)+.03*sin(s*1.35)
				if wear<=0.:continue
				nearest[k]=d
				bytes[k]=roundi(128.+32.*d*signf(axis.cross(p-q)))
				bytes[n*n+k]=roundi(255.*wear)
		arc+=a.distance_to(b)
	# Weathered needles between the wheel marks. Only touch each texel once.
	const LITTER:=[159.,118.,71.]
	for k:int in nearest:
		var faded:=bytes[n*n+k]/255.*.59
		for c in 3:colour[4*k+c]=roundi(lerpf(colour[4*k+c],LITTER[c],faded))
	return boughs

func reset()->void:
	previous=Vector2.INF
	gate=0
	age=-1.

func step(p:Vector2,dt:float,airborne:bool)->bool:
	if dt<=0.:return false
	if previous.distance_squared_to(p)>144.:reset()
	previous=p
	var r2:=p.distance_squared_to(CLEARING)
	if r2>155.*155.:
		gate=0
	elif not airborne and gate<GATES.size() and p.distance_squared_to(GATES[gate])<100.:
		gate+=1
	# Visitors coming from any side can see the encounter. Only an actual
	# approach by the track qualifies for the one-time discovery.
	if r2>62.*62.:
		age=-1.
	elif age>=0.:
		age+=dt
	elif not airborne and r2<25.*25.:
		age=0.
	if gate==GATES.size() and age>=1.8 and r2<19.*19. and not airborne:
		gate=0
		return true
	return false
