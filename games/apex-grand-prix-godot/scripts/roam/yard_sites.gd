extends RefCounted
## Local right, elevation, distance along the road. Only the foundations,
## not the whole canopy, own ground collisions. Keep main lanes open.
const LOCATIONS={
	"factory":["freight",21,10.4],
	"skid":["s-ribbon",107,13.8],
	"pit":["shelf",205,9.5],
	"pass":["pass",389,8.35],
	"grove":["logging",23,5.3],
	"fen":["marsh-cut",21,5.6],
	"lake":["dunes",54,6.8],
	"strip":["taxiway",100,11.9],
	"highway":["bypass",400,15.2]
}
var kit
var centre:Vector2
var along:Vector2
var side:Vector2
var yaw:float
var base:float
var edge:float

func spot(x:float,y:float,z:float)->Vector3:
	var p:=centre+side*x+along*z
	return Vector3(p.x,base+y,p.y)

func piece(x,y,z,w,h,d,c,solid:=false):
	var p:=spot(x,y,z)
	kit.box(p.x,p.y,p.z,w,h,d,c,yaw,solid)

func ground(x,z)->float:
	var p:=spot(x,0,z)
	return kit.yard.height(p.x,p.z)-base

func post(x,z,h,w,c):
	var floor_y:=ground(x,z)-.35
	piece(x,(floor_y+h)*.5,z,w,h-floor_y,w,c,true)
	piece(x,floor_y+.56,z,w+.14,1.12,w+.14,8)
	for i in 3:piece(x,floor_y+.86+i*.32,z,w+.16,.14,w+.16,2 if i%2==0 else 1)

func fascia(x,y,z,w,c,caption):
	piece(x,y,z,w,1.34,.24,c)
	kit.sign_at(spot(x,y,z-.16).x,base+y,spot(x,y,z-.16).z,yaw+PI,caption,w,1.34)
	kit.sign_at(spot(x,y,z+.16).x,base+y,spot(x,y,z+.16).z,yaw,caption,w,1.34)

func dock():
	# Roof monitors and daylight bands over a covered transshipment lane.
	for i in range(-2,3):
		var z:=i*4.4
		for s in [-1,1]:
			post(edge*s,z,7.,.5,11)
			kit.rod(spot(edge*s,4.7,z),spot((edge-2.)*s,7.,z),.19,2)
			piece((edge-.34)*s,4.5,z,.38,1.04,.22,6)
		kit.joist(spot(-edge,6.4,z),spot(edge,6.4,z),1.,16,1)
		if i<2:
			for j in 8:piece(0,7.53+j*.11,z+.27+j*.55,edge*2.+1.,.165,.57,8 if j%2 else 11)
			piece(0,7.91,z+4.4,edge*2.,.7,.1,4)
	fascia(0,6.75,-9.21,12.,11,"ТРАНЗИТ   /   05")
	for s in [-1,1]:
		for i in 5:
			piece((edge+.47)*s,1.68,-7+i*3.5,.15,3.8,3.48,4 if i%2 else 11,true)
			for j in 5:piece((edge+.36)*s,1.76,-8.4+i*3.5+j*.7,.11,3.47,.12,1)
		for j in 14:
			var z:=j*1.3-8.
			piece(8.7*s,ground(8.7*s,z)+.032,z,.17,.029,.9,2)
	# Faded turning lines leading off the approach.
	for m in [-1,1]:
		for n in 26:
			var a:=float(n)*.039
			var x:float=1.22*m+7.5*(1.-cos(a))
			var z:float=-10.-7.5*sin(a)
			var q:=spot(x,ground(x,z)+.039,z)
			kit.box(q.x,q.y,q.z,.19,.021,.31,9,yaw-a)

func gallery():
	# Reinforced snow shed with an open valley face and angled buttresses.
	for i in range(-4,5):
		var z:=i*3.6
		for s in [-1,1]:
			post(s*edge,z,6.35,.76,0)
			kit.rod(spot(s*edge,4.,z),spot(s*(edge-2.),6.4,z),.39,0)
			piece(s*(edge-.45),2.,z,.08,.28,.4,6 if i%3==0 else 15)
		piece(0,6.41,z,edge*2+1.4,.66,3.57,0)
		piece(0,6.84,z,edge*2+2.,.22,3.56,8)
		piece(0,5.94,z,.98,.18,.91,6)
		if i<4:
			piece(edge+.38,2.,z+1.79,.23,8.,3.64,8,true)
			kit.rod(spot(-edge,1.35,z),spot(-edge,1.35,z+3.6),.14,1)
	fascia(0,6.,-16.32,10.,1,"ГАЛЕРЕЯ   /   221 м")

# A narrow service road alongside the bottom of the marsh cut. Bridges are
# registered in the same grid as the original deck. The mud remains driveable.
func access():
	var path:PackedVector2Array=kit.yard.heights.routes["marsh-cut"].path
	var guide:=[]
	var prev:=Vector3.ZERO
	for j in range(6,37):
		var q:=path[j]
		var normal:=path[j-1].direction_to(path[mini(36,j+1)]).orthogonal()
		var floor_y:float=kit.yard.height(q.x,q.y)
		# Ease back to ground before the eastern-shore crossing.
		var raised:=smoothstep(6.,11.,j)*(1.-smoothstep(32.,36.,j))
		var h:=lerpf(floor_y,maxf(12.99,floor_y+.15),raised)
		var at:=Vector3(q.x,h,q.y)
		guide.append_array([q.x,h,q.y,0.])
		if j>6:
			var delta:=at-prev
			var turn:=atan2(delta.x,delta.z)
			var pitch:=-asin(delta.normalized().y)
			var length:=delta.length()
			var mid:=prev.lerp(at,.5)
			kit.yard.part(mid.x,mid.y-.36,mid.z,4.66,.64,length+.37,7,false,turn,pitch)
			for k in 6:
				var pos:=prev.lerp(at,(k+.5)/6.)
				kit.yard.part(pos.x,pos.y-.05,pos.z,4.65,.1,length/6.-.024,8 if j%3 else 0,false,turn,pitch)
			for sign_dir in [-1,1]:
				var p:Vector2=q+normal*2.53*sign_dir
				if j%2==1 and not (sign_dir<0 and j==21):
					kit.box(p.x,h+.13,p.y,.19,1.52,.19,7,turn)
					kit.box(p.x,h+.83,p.y,.23,.19,.23,15,turn)
		prev=at
	kit.yard.causeway(guide,3.94)

func express():
	# Inspection lay-by, separate from the two main lanes.
	for z in [-8.,8.]:
		kit.joist(spot(-edge,6.3,z),spot(edge,6.3,z),1.2,26,1)
		for s in [-1,1]:post(s*edge,z,7.56,.36,1)
	for s in [-1,1]:
		kit.joist(spot(s*edge,6.3,-8.),spot(s*edge,6.3,8.),1.2,13,1)
		for z in [-8.,8.]:
			for i in [4.1,8.5]:
				piece(i*s,6.51,z,1.25,1.05,1.,9)
				for m in [-1,1]:
					kit.rod(spot(i*s,6.17,z-.54),spot(i*s+.42*m,6.8,z-.54),.12,4)
	for z in [-6.,0.,6.]:
		post(-edge-8.,z,4.21,.31,1)
		kit.rod(spot(-edge-8.,4.18,z),spot(-edge,4.18,z),.24,1)
	for j in 16:piece(-edge-4.,4.33,-6.+j*.8,8.35,.17,.79,11 if j%3 else 4)
	fascia(-edge-4.,3.91,-6.69,8.,11,"ОСМОТР")
	fascia(0.,7.53,-8.51,15.,11,"BLACKSTONE    /    СЕВЕР")

func install(builder):
	kit=builder
	for place in LOCATIONS:
		var spec:Array=LOCATIONS[place]
		var line:PackedVector2Array=kit.yard.heights.routes[spec[0]].path
		var idx:int=spec[1]
		centre=line[idx]
		along=line[idx-1].direction_to(line[idx+1])
		side=along.orthogonal()
		base=kit.yard.height(centre.x,centre.y)
		yaw=atan2(along.x,along.y)
		edge=spec[2]
		match place:
			"factory":dock()
			"skid":pass # same post, integrated with pit lane
			"pit":pass # same shelf point, now part of the continuous feed
			"pass":gallery()
			"grove":pass # same team checkpoint inside the continuous band mill
			"fen":access() # original deck, walk and calibrated gauge in courts
			"lake":pass # same protective gate and boat, now on its trailer
			"strip":pass # same chainage, built with its yard and works equipment
			"highway":express()
	kit=null
