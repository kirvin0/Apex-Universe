extends RefCounted
## Valley road pilot, inputs only. No transform, velocity, contact, assist or
## reward overrides. Follows a world route with speed set by lateral demand.
var route:PackedVector2Array
var distance:=PackedFloat32Array()
var speeds:=PackedFloat32Array()
var cursor:=0
var along:=0.
var total:=0.
var offset:=0.
var lane_offset:=0.
var max_error:=0.
var highest:=0.
var maximum:=18.
var aggression:=1.
var stop_at_end:=false
var braking:=3.84

func lay(p:PackedVector2Array,speed:=18.,lat:=4.3):
	route=p
	cursor=0
	along=0.
	total=0.
	offset=0.
	max_error=0.
	highest=0.
	maximum=speed
	distance.resize(p.size())
	speeds.resize(p.size())
	speeds.fill(speed)
	distance[0]=0.
	for i in range(1,p.size()):
		total+=p[i].distance_to(p[i-1])
		distance[i]=total
		if i+1<p.size():
			var a:=p[i]-p[i-1]
			var b:=p[i+1]-p[i]
			var arc:=maxf(.5,(a.length()+b.length())*.5)
			var curve:=absf(a.angle_to(b))/arc
			speeds[i]=maxf(5.,minf(speed,sqrt(lat/maxf(.0001,curve))))
	if stop_at_end:speeds[-1]=0.
	plan_braking()
	return self

func plan_braking():
	for i in range(route.size()-2,-1,-1):
		var next:=speeds[i+1]
		speeds[i]=minf(speeds[i],sqrt(next*next+2.*braking*(distance[i+1]-distance[i])))

func sample(s:float)->Vector2:
	var i:=clampi(distance.bsearch(s)-1,0,route.size()-2)
	var t:=(s-distance[i])/maxf(.001,distance[i+1]-distance[i])
	return route[i].lerp(route[i+1],t)

func departure()->Vector3:
	var d:=route[1]-route[0]
	return Vector3(route[0].x,atan2(-d.x,d.y),route[0].y)

func track_line(car)->float:
	var p:=Vector2(car.pos.x,car.pos.z)
	var near:=INF
	for i in range(maxi(0,cursor-1),mini(route.size()-1,cursor+5)):
		var c:=Geometry2D.get_closest_point_to_segment(p,route[i],route[i+1])
		var w:=c.distance_squared_to(p)
		if w<near:
			cursor=i
			near=w
			along=distance[i]+route[i].distance_to(c)
	offset=sqrt(near)
	max_error=maxf(max_error,offset)
	highest=maxf(highest,car.speed)
	var look:=maxf(5.3,car.speed*.62+1.6)
	var goal:=sample(along+look)
	if lane_offset!=0.:
		var tangent:=sample(along).direction_to(goal)
		goal+=tangent.orthogonal()*lane_offset
	var f:=Vector2(car.forward.x,car.forward.z)
	var dest:=goal-p
	var e:=f.angle_to(dest)
	var radius:=maxf(2.5,dest.length())
	var target:float=2.*car.phys.wb*sin(e)/radius
	var lateral:=atan2(car.lateral_speed,maxf(4.,car.forward_speed))
	var command:float=(target+e*.29-.32*lateral-car.omega*.076)/car.max_steer_angle(car.phys,car.speed)
	return clampf(command,-1.,1.)

func controls(car)->Dictionary:
	var steer:=track_line(car)
	var i:=mini(speeds.size()-1,distance.bsearch(along+maxf(1.,car.speed*.21)))
	var desired:=minf(speeds[i],speeds[cursor]+1.)
	var delta:float=desired-car.speed
	var gas:=clampf(.14+.24*delta-car.g_pitch*.9,0.,aggression)
	var brake:=clampf(-.34*(delta+.36)+car.g_pitch*.54,0.,1.)
	return {"steer":steer,"throttle":gas,"brake":brake}
