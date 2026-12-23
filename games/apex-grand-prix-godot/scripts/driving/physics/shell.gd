extends RefCounted
## Low-pass envelope of Shell vertices in the race GLBs (see outline.py).
## Ignore mirrors, aerials, splitters and wings. Metres from the axle midpoint:
## tail, nose, half beam, roof, rear/forward roof limits, roof half beam, chamfer.
# Proximity for continuing contacts, slightly larger than two float32
# coordinate steps at the valley boundary. Does not enlarge the car.
const SKIN:=.0012
const HULLS := {
	"traccia":[2.02,2.0,.925,1.15,-1.13,.14,.625,.18],
	"aurora":[2.04,2.05,0.895,1.51,-1.47,0.40,0.680,0.15],
	"veloce":[2.28,2.30,0.930,1.31,-1.05,0.22,0.635,0.24],
	"nord":[2.31,2.30,0.930,1.33,-1.14,0.04,0.685,0.14],
	"tempest":[2.29,2.27,1.030,1.16,-0.98,0.12,0.630,0.26],
	"pinnacle":[2.33,2.31,0.980,1.05,-0.92,0.11,0.570,0.26],
	"kerbside":[2.14,2.14,0.895,1.78,-1.04,0.17,0.510,0.14],
	"cinder":[2.43,2.45,0.930,1.32,-1.18,0.02,0.620,0.16],
	"volt":[2.23,2.23,0.960,1.56,-1.64,0.03,0.740,0.20],
	"stratos":[2.02,2.02,0.820,1.20,-0.96,0.08,0.570,0.19],
	"apex-gt":[2.25,2.25,1.005,1.11,-1.08,0.04,0.630,0.22]
}
var tail:float
var nose:float
var width:float
var roof:float
var back:float
var brow:float
var top:float
var cut:float
var radius:float
var offset:float
var cg:float
var wheelbase:float
var supports:=PackedVector3Array()
var reactions:=PackedVector4Array()

func configure(c)->void:
	var b:Dictionary=c.spec.body
	var l:=float(b.L)*.5
	var dims:Array=HULLS.get(c.spec.get("id",""),[l,l,b.W*.5,1.38,-l*.5,.15,b.W*.36,.16])
	tail=dims[0]
	nose=dims[1]
	width=dims[2]
	roof=dims[3]
	back=dims[4]
	brow=dims[5]
	top=dims[6]
	cut=dims[7]
	wheelbase=c.phys.wb
	offset=.5*(c.lr-c.lf)
	radius=sqrt(pow(maxf(nose,tail),2)+width*width)+.08
	# No measured inertia tensor or corner weights in the catalogue. Keep
	# its axle split, approximate the sprung CG from sill and roof height.
	var ride:float=(c.setup.values.rideF+c.setup.values.rideR)*.0005
	cg=clampf(roof*.34+ride-.10-(.055 if c.powertrain.electric else 0.),.33,.68)
	_build_supports(ride)

# Samples in the same model frame as the GLB. Keep the two bumper rows
# separate from the roof and the wide part of the flanks. A rolled car
# can land on either end even when its centre is metres above the road.
func _build_supports(ride:float)->void:
	supports.clear()
	for z:float in [-tail,nose]:
		for x:float in [cut-width,0.,width-cut]:
			supports.append(Vector3(x,ride,z))
			supports.append(Vector3(x,roof*(.57 if z<0. else .45),z))
	for side:float in [-1.,1.]:
		for z:float in [-tail+cut,0.,nose-cut]:
			supports.append(Vector3(width*side,ride,z))
			supports.append(Vector3(width*side,roof*.52,z))
		for z:float in [back,(back+brow)*.5,brow]:
			supports.append(Vector3(top*side,roof,z))
	for z:float in [back,(back+brow)*.5,brow]:
		supports.append(Vector3(0.,roof,z))
	reactions.resize(supports.size())

func tipped(tilt:float,lean:float)->bool:
	# Leave working springs, rut sinkage and the compliant undertray in
	# charge on ordinary gradients (including a 30% sandy climb).
	return absf(tilt)>.36 or absf(lean)>.25

func body_pose(at:Vector3,yaw:float,tilt:float,lean:float)->Transform3D:
	var b:=Basis.from_euler(Vector3(tilt,-yaw,lean))
	# ride_y measures the CG minus its standing height. Rotate the model
	# around that CG, blending out for the ordinary sprung wheel pose.
	var weight:=maxf(smoothstep(.30,.36,absf(tilt)),smoothstep(.16,.25,absf(lean)))
	if weight>0.:
		var pivot:=Vector3(0.,cg,offset)*weight
		at+=pivot.rotated(Vector3.UP,-yaw)-b*pivot
	return Transform3D(b,at)

# Positive depth means penetration. The visual extrapolator and remote
# playback may also query this without modifying the physical contacts.
func terrain_depth(track,pose:Transform3D,record:=false)->float:
	var deepest:=-INF
	var pitch_axis:=pose.basis.z.y
	var cp:=sqrt(maxf(.0001,1.-pitch_axis*pitch_axis))
	for i in supports.size():
		var vertex:=supports[i]
		var point:=pose*vertex
		var depth:float=track.height(Vector2(point.x,point.z))-point.y
		deepest=maxf(deepest,depth)
		if record:
			# Partial derivatives of point.y for Godot YXZ Euler angles.
			var h:=vertex.y-cg
			var up:=pose.basis.x.y*vertex.x+pose.basis.y.y*h
			var dp:=up*pitch_axis/cp-cp*(vertex.z-offset)
			var dr:=pose.basis.y.y*vertex.x-pose.basis.x.y*h
			reactions[i]=Vector4(depth,dp,dr,0.)
	return deepest

func polygon(p:Vector2,f:Vector2,lean:float,height:float=0.)->PackedVector2Array:
	var r:=Vector2(-f.y,f.x)
	var t:=smoothstep(.59*roof,.89*roof,height)
	var a:=lerpf(tail,-back,t)
	var b:=lerpf(nose,brow,t)
	var w:=lerpf(width,top,t)
	var h:=minf(cut,w*.32)
	if absf(lean)>.25:
		var s:=sin(lean)
		var lower:=(.1-cg)*s
		var upper:=(roof-cg)*s
		var ww:=w*absf(cos(lean))
		var low:=minf(lower-ww,upper-top*absf(cos(lean)))
		var high:=maxf(lower+ww,upper+top*absf(cos(lean)))
		p+=r*((low+high)*.5)
		w=(high-low)*.5
	return PackedVector2Array([p-f*a-r*(w-h),p-f*(a-h)-r*w,p+f*(b-h)-r*w,p+f*b-r*(w-h),
		p+f*b+r*(w-h),p+f*(b-h)+r*w,p-f*(a-h)+r*w,p-f*a+r*(w-h)])

static func box(p:Vector2,x:Vector2,z:Vector2)->PackedVector2Array:
	return PackedVector2Array([p-x-z,p+x-z,p+x+z,p-x+z])

# Project paired convex features onto their separating axis. In a face-on
# impact the common support interval has a centre, not an arbitrary corner.
static func separate(a:PackedVector2Array,b:PackedVector2Array,skin:=0.)->Dictionary:
	var depth:=INF
	var normal:=Vector2.ZERO
	for poly:PackedVector2Array in [a,b]:
		for i in poly.size():
			var edge:=poly[i]-poly[i-1]
			var n:=Vector2(-edge.y,edge.x).normalized()
			if n.is_zero_approx():continue
			var al:=INF
			var ah:=-INF
			var bl:=INF
			var bh:=-INF
			for p in a:
				var s:=p.dot(n)
				al=minf(al,s)
				ah=maxf(ah,s)
			for p in b:
				var s:=p.dot(n)
				bl=minf(bl,s)
				bh=maxf(bh,s)
			if al>=bh+skin or bl>=ah+skin:return {}
			if bh-al<depth:
				depth=bh-al
				normal=n
			if ah-bl<depth:
				depth=ah-bl
				normal=-n
	if normal.is_zero_approx():return {}
	var ra:=feature(a,normal)
	var rb:=feature(b,-normal)
	var tangent:=Vector2(-normal.y,normal.x)
	var start:=maxf(ra.y,-rb.z)
	var end:=minf(ra.z,-rb.y)
	var u:=(start+end)*.5
	return {"n":normal,"depth":depth,"p":normal*((ra.x-rb.x)*.5)+tangent*u,"lo":start,"hi":end}

static func feature(poly:PackedVector2Array,n:Vector2)->Vector3:
	var d:=INF
	var lo:=INF
	var hi:=-INF
	for p in poly:d=minf(d,n.dot(p))
	for p in poly:
		if p.dot(n)-d>.002:continue
		var x:=n.cross(p)
		lo=minf(lo,x)
		hi=maxf(hi,x)
	return Vector3(d,lo,hi)

static func post(a:PackedVector2Array,p:Vector2,radius_m:float)->Dictionary:
	var nearest:=INF
	var point:=Vector2.ZERO
	var plane:=-INF
	var outward:=Vector2.ZERO
	for i in a.size():
		var e:=a[i]-a[i-1]
		var n:=Vector2(e.y,-e.x).normalized()
		var d:=n.dot(p-a[i])
		if d>radius_m:return {}
		if d>plane:
			plane=d
			outward=n
		var closest:=Geometry2D.get_closest_point_to_segment(p,a[i-1],a[i])
		var dd:=closest.distance_squared_to(p)
		if dd<nearest:
			nearest=dd
			point=closest
	if plane<=0.:return {"n":-outward,"p":p-outward*plane,"depth":radius_m-plane}
	if nearest>=radius_m*radius_m:return {}
	return {"n":(point-p).normalized(),"p":point,"depth":radius_m-sqrt(nearest)}
