extends RefCounted
# Structural components use the same metre grid as the wheel contacts.
# The scene owns all batches. This builder releases its reference after baking.
const Ramp=preload("res://scripts/roam/parking_ramp.gd")
var yard
const RUST=10
const PETROL=11
const WHITE=12
const RED=13
const BLACK=14
const YELLOW=15

func box(x,y,z,w,h,d,c,turn=0.,block=false):
	yard.part(x,y,z,w,h,d,c,block,turn)

func rod(a:Vector3,b:Vector3,w:float,c:int):
	var span:=b-a
	var side:=Vector3.UP if absf(span.normalized().y)<.99 else Vector3.RIGHT
	var basis:=Basis.looking_at(span,side)
	var p:Vector3=(a+b)*.5
	var cell:=Vector3i(floori(p.x/128.),c,floori(p.z/128.))
	if not yard.blocks.has(cell):yard.blocks[cell]=[]
	yard.blocks[cell].append(Transform3D(basis.scaled_local(Vector3(w,w,span.length())),p))

func paint_arrow(x:float,z:float,rise:float,start_width:float,end_width:float):
	# A painted stripe follows the tangent of each metre of the ramp.
	# Two short sections per leg avoid a floating end on a vertical curve.
	var n:=Vector3(0.,1.,-rise).normalized()
	var y:=Ramp.height(x,z)
	for side in [-1,1]:
		var a:=Vector3(x+start_width*side,y,z)
		var b:=Vector3(x+end_width*side,y+rise,z+1.)
		var half:=(a+b)*.5
		var axis:=(b-a).normalized()
		var basis:=Basis(n.cross(axis),n,axis)
		var key:=Vector3i(floori(half.x/128.),WHITE,floori(half.z/128.))
		if not yard.blocks.has(key):yard.blocks[key]=[]
		var stroke:=basis.scaled_local(Vector3(.21,.009,a.distance_to(b)+.01))
		yard.blocks[key].append(Transform3D(stroke,half+n*(.011+.0004*side)))

func sign_at(x,y,z,yaw,caption,width:float,height:float):
	yard.labels.append([Vector3(x,y,z),yaw,caption,Vector2(width,height)])

func joist(a:Vector3,b:Vector3,h:float,count:int,c:int):
	for k in [0.,1.]:rod(a+Vector3.UP*k*h,b+Vector3.UP*k*h,.14,c)
	for i in count:
		var low:=a.lerp(b,float(i)/count)
		var up:=a.lerp(b,float(i+1)/count)
		rod(low+Vector3.UP*(i%2)*h,up+Vector3.UP*(1-i%2)*h,.085,c)

func chevrons(x,y,z,count,spacing,yaw):
	for i in count:
		var p:Vector2=Vector2(x,z)+Vector2(cos(yaw),-sin(yaw))*spacing*i
		box(p.x,y,p.y,spacing-.06,1.08,.16,BLACK,yaw)
		for s in [-1,1]:
			var u:=Vector3(cos(yaw),0,-sin(yaw))
			var v:=Vector3(sin(yaw),0,cos(yaw))
			var origin:=Vector3(p.x,y,p.y)-v*.12
			rod(origin+u*.48+Vector3.UP*s*.43,origin-u*.12,.16,YELLOW)

func concrete():
	# Bearings, boxed beam ends and the transverse falsework seen on approach.
	for x in [-1463,-1437,-1416]:
		for z in [-4.6,-2.3,0.,2.3,4.6]:
			box(x,36.39,1153+z,2.1,.22,1.16,BLACK)
		for h in [25.,25.67,33.75,34.07]:
			box(x,h,1153,1.84,.18,1.84,2 if h<30 else 1)
		for s in [-1,1]:
			rod(Vector3(x,33.3,1153+s*.78),Vector3(x,35.6,1153+s*5.2),.34,8)
		for s in [-1,1]:
			box(x+s*.87,26.,1153,.08,4.2,1.74,2)
		for i in range(-2,3):box(x,25.83+i*.52,1153,1.9,.26,1.9,1)
	for z in [1146.8,1159.2]:
		joist(Vector3(-1468,36.48,z),Vector3(-1400,36.48,z),1.04,38,10)
		for i in 17:
			box(-1466+i*4,37.93,z,.16,1.12,.6,1)
			box(-1466+i*4,38.39,z,.33,.15,.61,YELLOW)
	for x in range(-1465,-1399,5):
		box(x,35.98,1153,.48,.46,12,8)
	for i in 21:
		var px:float=-1399.1+float(i%3)*.08
		box(px,38.08,1147.+i*.59,1.9+float(i%4)*.26,.048,.048,RUST)
	# Oncoming direction is +Z. Road signs are physical, clear of the HUD.
	box(-1425,35.17,1146.7,14.,2.,.32,11)
	sign_at(-1425,35.16,1146.5,PI,"02   /   ПАРКИНГ    »",11.6,2.)
	for x in [-1431,-1419]:
		box(x,35.25,1146.5,.18,1.8,.14,15)
	# Complete the frame with a second skeleton, exposed shuttering and mesh.
	for x in [-1424,-1410,-1396]:
		for z in [1168,1185]:
			box(x,33.5,z,.69,4.3,.69,0)
			for s in [-.21,.21]:
				box(x+s,36.,z,.048,1.85,.048,10)
			box(x,35.3,z,.94,.46,.94,8)
		box(x,35.62,1176.5,.66,.45,18,8)
	for z in [1168,1185]:
		box(-1410,35.64,z,29,.48,.59,0)
		joist(Vector3(-1424,31.61,z),Vector3(-1396,31.61,z),1.08,16,2)
		for x in range(-1423,-1396,2):
			box(x,30.77,z,.17,1.14,1.08,10)
		for x in [-1417,-1403]:
			box(x,29.52,z,3.8,1.2,.27,11)
			sign_at(x,29.5,z-.15,PI,"A1" if x==-1417 else "A2",3.8,1.2)
			sign_at(x,29.5,z+.15,0.,"A1" if x==-1417 else "A2",3.8,1.2)
	# Recess the front pair behind the diagonal access road. The canopy
	# overhang stays above a car even at the crest of the entry jump.
	for x in [-1446.,-1455.]:
		for z in [1178.,1195.]:
			yard.post(x,z,22.,8.,.68)
		rod(Vector3(x,27.7,1178.),Vector3(x,29.65,1172.),.24,10)
		joist(Vector3(x,29.65,1171),Vector3(x,29.65,1195),1.02,14,10)
	for j in 9:
		box(-1449,30.9,1171+j*3,13.2,.18,2.91,8 if j%2 else 0)
	box(-1449,30.2,1170.7,13.,1.38,.22,11)
	sign_at(-1449,30.16,1170.53,PI,"МОНТАЖ   /   03",13.,1.38)
	for x in [-1387,-1358]:
		# Channel sides, intermittent reflectors and guard rails over each rise.
		for s in [-1,1]:
			var last:=Vector3(x+s*6.28,Ramp.height(x,1200.)+1.04,1200.)
			for j in range(1,29):
				var top:=Vector3(last.x,Ramp.height(x,1200.+2*j)+1.04,1200.+2*j)
				rod(last,top,.09,14)
				if j%2==0:
					rod(top-Vector3.UP*.52,top,.085,14)
					box(top.x,top.y+.1,top.z,.21,.23,.09,6 if j%6==0 else WHITE)
				last=top
		for j in [5,11,17,23]:
			var z:float=1200.+2*j
			var y:=Ramp.height(x,z)
			var mid:=Ramp.height(x,z+1.)
			var end:=Ramp.height(x,z+2.)
			var start_width:=1.12 if x==-1387 else 0.
			paint_arrow(x,z,mid-y,start_width,.56)
			paint_arrow(x,z+1.,end-mid,.56,1.12-start_width)
	# Fit out the rear edge of P2 with a cantilevered crew shelter.
	for i in 6:
		var x:float=-1364.+i*3.4
		box(x,32.88,1293.35,.17,4.14,.18,1)
		rod(Vector3(x,34.55,1293.28),Vector3(x,35.28,1286.4),.15,1)
		rod(Vector3(x,33.56,1293.28),Vector3(x,34.85,1290.3),.12,1)
		for j in range(5):box(x,30.847,1289.55+j*.76,.13,.025,.5,3)
	for j in 14:box(-1355.5,35.46-j*.055,1286.4+j*.55,17.4,.09,.55,4 if j%2 else 11)
	box(-1355.44,35.,1286.3,17.45,1.3,.33,11)
	sign_at(-1355.45,35.,1286.1,PI,"ПЛОЩАДКА  02      /      ВСТРЕЧА",17.45,1.3)
	for x in [-1362,-1356,-1350]:box(x,34.79,1287.,3.8,.12,.17,6)
	chevrons(-1392.,32.12,1293.3,6,2.18,0.)
	# High visibility route through the top. Each painted dash has its own tangent.
	for i in 28:
		var a:=PI*(i+.33)/28.
		for r in [9.,20.]:
			box(-1372.5-cos(a)*r,30.819,1258.+sin(a)*r,.16,.026,r*.061,3,a)
	for z in [1261.,1277.]:
		for i in range(-2,3):
			box(-1339.+i,24.056,z,.84,.02,.22,2)
	# Side office with mullions, doors, rain drip and cable drops.
	for z in [1259.,1270.,1281.]:
		box(-1334.19,25.04,z+.12,.14,2.17,1.14,9)
		for i in range(-17,18):
			if abs(i)>13 or abs(i) in [4,5]:box(-1334.18,25.54,z+i*.25,.07,2.8,.058,11)
		for i in [-2.,1.7]:
			box(-1334.29,25.78,z+i,.045,1.16,.06,3)
			box(-1334.29,25.22,z+i,.15,.07,2.13,3)
		box(-1334.43,26.86,z,.46,.1,9.3,1)

# The playable square already has a hard stop in the Valley sweep. Mark
# its reachable sections with a rail on the same datum, leaving sheer
# rock faces alone. These are instances only, never a second solid.
func perimeter():
	var edge:=int(yard.heights.extent)
	for normal:Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var across:=normal.orthogonal()
		var base:=normal*edge
		var prev:=Vector3.ZERO
		for i in range(-edge,edge+1,2):
			var q:=base+across*i
			var ground:float=yard.height(q.x,q.y)
			var p:=Vector3(q.x,ground,q.y)
			if i>-edge and absf(ground-prev.y)<3.:
				var inset:=q-normal*2.
				var slope:float=ground-yard.height(inset.x,inset.y)
				if absf(slope)<2.8:
					rod(prev+Vector3.UP*.78,p+Vector3.UP*.78,.18,0)
					rod(prev+Vector3.UP*.42,p+Vector3.UP*.42,.10,1)
					box(q.x,ground+.34,q.y,.15,1.63,.15,1)
					box(q.x,ground+1.,q.y,.17,.22,.17,YELLOW if i%4==0 else WHITE)
			prev=p

func install(owner):
	yard=owner
	if not yard.heights.colour.is_empty():perimeter()
	concrete()
	preload("res://scripts/roam/yard_sites.gd").new().install(self)
	preload("res://scripts/roam/roadside_sites.gd").new().install(self)
	yard=null
