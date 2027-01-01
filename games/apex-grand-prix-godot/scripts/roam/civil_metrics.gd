extends RefCounted
## Opt-in developer recorder, no HUD, scoring, random calls or control feedback.
var passes:=[]
var encounters:Dictionary={}
var intervals:=[]
var active:Dictionary={}
var minimum:=999.
var road_edge:=999.
var player_hits:=0
var lane_changes:=0
var wall:=0.
var longest:=0.
var clear_m:=0.
var free_runs:=[]
var horizon:=0.
var changes_at_start:=-1
var first:=0.
var last:=0.
var lane:=-1
var trace:=[]
var trips:=[]
var nearby:=0
var viable:=0.
var windows:=0
var available:=false
var _road:PackedVector2Array
var _segment:=-1
var _normal:=Vector2.ZERO
var survey:=true

func hit(a,b,h):
	if a.id<=4:player_hits+=1
	if trips.size()<128:trips.append([a.id,b.id,h.speed,a.pos.x,a.pos.z])

func tick(m,car,dt:float):
	if changes_at_start<0:
		changes_at_start=m.changes
		first=m.time
	var a:Dictionary=m._seats[0]
	if survey:
		if _road.is_empty():_road=car.track.routes.bypass.path
		var point:=Vector2(a.pos.x,a.pos.z)
		var dist:=INF
		if _segment<0 or point.distance_squared_to(_road[_segment])>2500.:
			for j in _road.size()-1:
				var d:=point.distance_squared_to(_road[j])
				if d<dist:
					dist=d
					_segment=j
		for j in range(maxi(0,_segment-2),mini(_segment+4,_road.size()-1)):
			var d:=point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,_road[j],_road[j+1]))
			if d<dist:
				dist=d
				_segment=j
		if dist>196.:
			active.clear()
			return
		var tangent:=_road[_segment].direction_to(_road[_segment+1])
		_normal=tangent.orthogonal()
		line(-_normal.dot(point-_road[_segment]),car.speed_kmh,m.Contact.support(a,_normal))
	var occupied:=0
	var front:=Vector2(500.,500.)
	var rear:=Vector2(500.,500.)
	nearby=0
	for b in m.fleet:
		var r:=Vector2(b.pos.x-a.pos.x,b.pos.z-a.pos.z)
		if r.length_squared()>14400. or absf(a.pos.y-b.pos.y)>3.5:continue
		var longitudinal:float=a.dir.dot(r)
		var lateral:float=a.dir.cross(r)
		var width:float=a.width*.5+m.Contact.support(b,a.dir.orthogonal())
		var span:float=(a.length+b.length)*.5
		if r.length_squared()<121.:
			var gap:=-INF
			for axis:Vector2 in [a.dir,b.dir,a.dir.orthogonal(),b.dir.orthogonal()]:
				gap=maxf(gap,absf(r.dot(axis))-m.Contact.support(a,axis)-m.Contact.support(b,axis))
			minimum=minf(minimum,gap)
		if a.dir.dot(b.dir)<.67 or b.sample.road!="bypass":continue
		nearby+=1
		var n:=roundi(b.lateral)
		var dv:float=car.speed-b.speed
		if longitudinal>=0.:
			front[n]=minf(front[n],longitudinal-span-maxf(.0,dv)*1.12)
		else:rear[n]=minf(rear[n],-longitudinal-span-maxf(.0,-dv)*1.1)
		if absf(lateral)>9. or absf(longitudinal)>53.:continue
		if longitudinal>span:
			encounters[b.id]=true
			active[b.id]=true
		elif longitudinal< -span and active.has(b.id) and car.speed>b.speed:
			active.erase(b.id)
			if not passes.has(b.id):
				passes.append(b.id)
				intervals.append([m.time,car.speed,b.id,b.kind])
	for n in 2:
		if front[n]<maxf(a.width*1.35,car.speed*.3) or rear[n]<a.width:occupied+=1
	if occupied==2:wall+=dt
	else:wall=0.
	longest=maxf(longest,wall)
	if front.x>65. and front.y>65.:clear_m+=car.speed*dt
	else:
		if clear_m>15.:free_runs.append(clear_m)
		clear_m=.0
	var open:bool=occupied==1 and maxf(minf(front.x,rear.x),minf(front.y,rear.y))>a.width+1.
	if open:
		viable+=dt
		if not available:windows+=1
	available=open
	last=m.time

func line(offset:float,kmh:float,half:float):
	road_edge=minf(road_edge,minf(offset-.46,11.28-offset)-half)
	var current:=1 if offset<5.3 else (0 if offset>6.8 else lane)
	if lane>=0 and current!=lane:lane_changes+=1
	lane=current
	if last>=horizon:
		horizon=last+.25
		trace.append([last,kmh,offset,nearby,passes.size(),minimum])

func result(m)->Dictionary:
	return {"seed":m.seed,"density":m.density,"time":last-first,"passed":passes,"pass_data":intervals,"encountered":encounters.size(),
		"changes":lane_changes,"ai_changes":m.changes-changes_at_start,"contacts":player_hits,"npc_hits":m.crashes,
		"closest":minimum,"edge":road_edge,"blocked_s":longest,"free_m":free_runs,"openings":windows,
		"viable_s":viable,"trace":trace,"impacts":trips}
