extends "res://scripts/roam/civil_art_mesh.gd"
## Eight original road bodies, built once per valley. No imported racing
## interior, wing, race numbers or separate per-car texture allocation.
## Cabin stations are independent of wheelbase. Pickup bed and truck frame
## start behind their respective cabs.
const DIM:=[
	Vector3(3.88,1.76,1.50),Vector3(4.63,1.83,1.45),Vector3(4.83,1.86,1.52),
	Vector3(4.42,1.88,1.33),Vector3(4.58,1.89,1.71),Vector3(5.25,1.99,1.84),
	Vector3(5.52,2.06,2.50),Vector3(8.35,2.43,3.38)]
const RADIUS:=[.303,.326,.333,.338,.365,.405,.379,.506]
# windscreen foot, front roof, rear roof, rear screen foot
const CAB:=[
	Vector4(-1.04,-.36,1.34,1.78),Vector4(-1.16,-.33,.89,1.64),
	Vector4(-1.19,-.38,1.78,2.16),Vector4(-.91,-.21,.56,1.59),
	Vector4(-1.19,-.48,1.52,2.02),Vector4(-1.29,-.71,.56,.71),
	Vector4(-2.27,-1.62,2.55,2.70),Vector4(-4.11,-3.84,-2.14,-2.04)]
const AXLES:=[Vector2(-1.21,1.25),Vector2(-1.42,1.36),Vector2(-1.46,1.41),
	Vector2(-1.38,1.28),Vector2(-1.37,1.35),Vector2(-1.54,1.63),
	Vector2(-1.84,1.68),Vector2(-2.94,1.69)]
const BELTS:=[.89,.902,.93,.873,1.015,1.178,1.155,1.683]
const RUB:=Color("171a1d")
const GAP:=Color("0e1114")
const CHROME:=Color("b3babd")
const STEEL:=Color("656d71")
const SILL:=Color("303639")
var k:int
var lod:int
var hx:float
var hz:float
var base:float
var h:float
var belt:float
var radius:float
var cab:Vector4
var axles:Array[float]
var close:bool
var detailed:bool

func build(kind:int,level:int,body:ShaderMaterial,glass:ShaderMaterial)->ArrayMesh:
	k=kind
	lod=level
	close=level==0
	detailed=level<2
	var dim:Vector3=DIM[k]
	hx=dim.y*.5
	hz=dim.x*.5
	h=2.93 if k==7 else dim.z
	radius=RADIUS[k]
	belt=BELTS[k]
	base=radius*(.86 if k>=4 else .61)
	cab=CAB[k]
	var wheels:Vector2=AXLES[k]
	axles=[wheels.x,wheels.y]
	if k==7:axles.append(2.88)
	_lower_body()
	_cabin()
	_face(-1.)
	_face(1.)
	if k==5:_bed()
	if k==6:_delivery()
	if k==7:_freight()
	for axle in axles:
		for side:float in [-1.,1.]:_wheel(side,axle)
	if close:_interior()
	var mesh:=ArrayMesh.new()
	flush(mesh,body)
	if close:
		_windows()
		# Stand-in contact occlusion for the shadowless renderer.
		var r:=Vector3.RIGHT*(hx+.25)
		var v:=Vector3.BACK*(hz+.23)
		var p:=Vector3.UP*.036
		quad(p-r-v,p+r-v,p+r+v,p-r+v,Vector3.UP,SHADE)
		flush(mesh,glass)
	return mesh

func _width(z:float)->float:
	var tuck:=.11 if k<5 else .064
	return hx*(1.-tuck*smoothstep(hz-.42,hz,absf(z)))

func _height(z:float)->float:
	var front:=smoothstep(-cab.x,hz,-z)
	var rear:=smoothstep(cab.w,hz,z)
	if k==7:return belt
	if k==6:return belt-.17*front
	return belt-(.076 if k==5 else .128)*front+(.04 if k<5 else 0.)*rear

func _arch(z:float)->float:
	var y:=base
	for axle in axles:
		var r:=radius+.064
		var d:=absf(z-axle)
		if d<=r+.0001:y=maxf(y,radius+sqrt(maxf(0.,r*r-d*d)))
	return y

func _lower_body()->void:
	var end:=cab.w if k==7 else hz
	var steps:Array[float]=[-hz,-hz+.09,-hz+.29,cab.x,cab.w,end]
	if k!=7:steps.append_array([hz-.32,hz-.09])
	var count:=12 if close else 8 if detailed else 2
	for axle in axles:
		if k==7 and axle>0.:continue
		var r:=radius+.064
		steps.append_array([axle-r-.029,axle+r+.029])
		for i in count+1:steps.append(axle+cos(i*PI/count)*r)
	steps.sort()
	for i in range(1,steps.size()):
		var a:=steps[i-1]
		var b:=steps[i]
		if b-a<.0005:continue
		var wa:=_width(a)
		var wb:=_width(b)
		var ya:=_height(a)
		var yb:=_height(b)
		var fa:=_arch(a)
		var fb:=_arch(b)
		for s:float in [-1.,1.]:
			var n:=Vector3.RIGHT*s
			var p:=Vector3(s*wa,fa,a)
			var q:=Vector3(s*wb,fb,b)
			var r:=Vector3(s*wa,ya-.091,a)
			var t:=Vector3(s*wb,yb-.091,b)
			var u:=Vector3(.929*s*wa,ya,a)
			var v:=Vector3(.929*s*wb,yb,b)
			# Convex shoulder, turned-in rocker and a continuous wheel lip.
			var m:=p.lerp(r,.35)+n*.009
			var o:=q.lerp(t,.35)+n*.009
			if detailed:
				quad(p,q,o,m,n,PAINT,Color("d9dce1"))
				quad(m,o,t,r,n,PAINT)
				quad(p,q,q-n*.15,p-n*.15,Vector3.DOWN,RUBBER,RUB)
				if fa>base+.01 or fb>base+.01:
					quad(p+n*.012,q+n*.012,q+n*.012+Vector3.UP*.034,
						p+n*.012+Vector3.UP*.034,n,RUBBER if k>=4 else PAINT,SILL if k>=4 else Color.WHITE)
				elif close:
					quad(p+n*.003,q+n*.003,q+n*.009+Vector3.UP*.081,p+n*.009+Vector3.UP*.081,
						n,RUBBER if k>=4 else PAINT,SILL if k>=4 else Color("b4bcc2"))
			else:quad(p,q,t,r,n,PAINT)
			quad(r,t,v,u,n+Vector3.UP,PAINT)
			if b<=cab.x+.0001 or (a>=cab.w-.0001 and k!=5):
				var aa:=Vector3(0,ya+.046,a)
				var bb:=Vector3(0,yb+.046,b)
				var ridge:=u.lerp(aa,.27)+Vector3.UP*.025
				var next:=v.lerp(bb,.27)+Vector3.UP*.025
				quad(u,v,next,ridge,Vector3.UP,PAINT)
				quad(ridge,next,bb,aa,Vector3.UP,PAINT)
	var floor_y:=base+.025
	block(Vector3(0,floor_y+.19,(-hz+end)*.5),Vector3(hx*1.35,.38,hz+end-.09),RUBBER,GAP)
	if detailed:
		for side:float in [-1.,1.]:
			for z in axles:
				if k==7 and z>0.:continue
				block(Vector3(side*hx*.676,radius,z),Vector3(.078,radius*1.55,radius*2.30),RUBBER,GAP)

func _cab_corner(side:float,index:int)->Vector3:
	var z:=cab[index]
	var roof:=index==1 or index==2
	var x:=_width(z)*.929
	if roof:x=hx*(.865 if k>=6 else .748 if k==3 else .79)
	return Vector3(side*x,h-.071 if roof else _height(z),z)

func _cabin()->void:
	for s:float in [-1.,1.]:
		var a:=_cab_corner(s,0)
		var b:=_cab_corner(s,1)
		var c:=_cab_corner(s,2)
		var d:=_cab_corner(s,3)
		var e:=Vector3(0,h,cab.y)
		var f:=Vector3(0,h,cab.z)
		var u:=b.lerp(e,.18)+Vector3.UP*.04
		var v:=c.lerp(f,.18)+Vector3.UP*.04
		quad(b,c,v,u,Vector3.UP,PAINT)
		quad(u,v,f,e,Vector3.UP,PAINT)
		# Pillars and window seals are real geometry in every LOD.
		if detailed:
			link(a,b,.071 if k<6 else .116,PAINT)
			link(d,c,.132 if k<6 else .085,PAINT)
			link(b,c,.063,PAINT)
			link(a,d,.049,METAL,SILL)
			for p in [b,c]:
				var centre:=e if p==b else f
				var top:=u if p==b else v
				link(p,top,.048,PAINT)
				link(top,centre,.048,PAINT)
				quad(p,top,centre,centre+Vector3.DOWN*.036,
					Vector3.FORWARD if p==b else Vector3.BACK,PAINT)
		else:
			var facing:=Vector3.RIGHT*s
			var lip:=facing*.022
			quad(a+lip,b+lip,b+lip+Vector3.BACK*.093,a+lip+Vector3.BACK*.093,facing,PAINT)
			quad(d+lip,c+lip,c+lip+Vector3.FORWARD*.121,d+lip+Vector3.FORWARD*.121,facing,PAINT)
			for p in [b,c]:
				var top:=e if p==b else f
				quad(p,top,top+Vector3.DOWN*.035,p+Vector3.DOWN*.035,
					Vector3.FORWARD if p==b else Vector3.BACK,PAINT)
		if k<6 and detailed:
			var split:=.60 if k==3 else .50 if k==5 else .445 if k<2 else .375
			link(a.lerp(d,split),b.lerp(c,split),.079,TRIM,RUB)
			if k in [2,4]:link(a.lerp(d,.776),b.lerp(c,.806),.072,TRIM,RUB)
		elif k>=6:
			var t:=.32 if k==6 else .79
			var top:=b.lerp(c,t)
			var low:=a.lerp(d,t)
			quad(low,d,c,top,s*Vector3.RIGHT,PAINT)
			link(low,top,.09,TRIM,RUB)
			if k==6:
				quad(b,b.lerp(c,t),b.lerp(c,t)+Vector3.DOWN*.37,
					b+Vector3.DOWN*.37,s*Vector3.RIGHT,PAINT)
		if detailed:
			_doors(s)
			if k in [0,2,4,5]:
				var p:=u.lerp(v,.08)
				var q:=u.lerp(v,.92)
				for t:float in [.0,.54,1.]:
					var anchor:=p.lerp(q,t)
					link(anchor,anchor+Vector3.UP*.105,.05,RACK,SILL)
				link(p+Vector3.UP*.095,q+Vector3.UP*.095,.05,RACK,CHROME)
	if k>=5:
		var a:=_cab_corner(-1.,3)
		var b:=_cab_corner(1.,3)
		var c:=_cab_corner(1.,2)
		var d:=_cab_corner(-1.,2)
		if k==5:
			quad(a,b,b.lerp(c,.23),a.lerp(d,.23),Vector3.BACK,PAINT)
		else:quad(a,b,c,d,Vector3.BACK,PAINT)
	if not close:_windows()

func _windows()->void:
	var mat:=GLASS if close else SCREEN
	var tint:=Color("233947")
	for s:float in [-1.,1.]:
		var a:=_cab_corner(s,0)
		var b:=_cab_corner(s,1)
		var c:=_cab_corner(s,2)
		var d:=_cab_corner(s,3)
		var wind:=Vector3(.0,a.y+.04,a.z-.026)
		var top:=Vector3(.0,h-.018,b.z)
		quad(a,wind,top,b,Vector3.FORWARD,mat,tint)
		var t:=.32 if k==6 else .79 if k==7 else 1.
		quad(a,a.lerp(d,t),b.lerp(c,t),b,s*Vector3.RIGHT,mat,tint)
		if k<6:
			var rear:=Vector3(0,d.y+.034,d.z+.014)
			quad(d,rear,Vector3(.0,h-.017,c.z),c,Vector3.BACK,mat,tint)

func _doors(s:float)->void:
	var anchor:=_cab_corner(s,0).lerp(_cab_corner(s,1),.23)
	var head:=Vector3((hx+.113)*s,anchor.y+.015,anchor.z+.16)
	link(anchor,head,.052,TRIM,RUB)
	var size:=Vector3(.21,.32 if k==7 else .166 if k==6 else .11,.143)
	block(head,size,PAINT)
	if close:
		block(head+Vector3.BACK*.074,size*Vector3(.89,.84,.05),METAL,STEEL)
		var first:=cab.x+.085
		var last:=cab.w-.24
		var doors:=1 if k==3 or k>=6 else 2
		if k==6:last=lerpf(cab.x,cab.w,.32)
		elif k in [2,4]:last=lerpf(cab.x,cab.w,.775)
		for i in doors+1:
			var z:=lerpf(first,last,float(i)/doors)
			var end:=Vector3(s*(hx+.004),belt-.086,z)
			var start:=Vector3(s*(hx+.006),_arch(z)+.085,z)
			if end.y>start.y:link(start,end,.011,TRIM,SILL)
			if i>0:
				block(end+Vector3(s*.015,-.029,-.142),Vector3(.034,.036,.164),METAL,CHROME)
		var post:=Vector3(s*(hx+.009),belt-.17,first+.103)
		block(post,Vector3(.022,.036,.084),TURN)


func _face(s:float)->void:
	var front:=s<0.
	var truck:=k==7
	var width:=_width(hz)
	var z:=hz*s
	var normal:=Vector3.BACK*s
	var edge:=_height(z)
	if truck and not front:
		edge=1.054
		base=.47
	var p:=Vector3(0,base,z)
	var a:=Vector3(width,edge-.09,z)
	var b:=Vector3(width*.929,edge,z)
	quad(p-Vector3.RIGHT*width,p+Vector3.RIGHT*width,a,Vector3(-width,a.y,z),normal,PAINT)
	quad(Vector3(-width,a.y,z),a,b,Vector3(-b.x,b.y,z),normal,PAINT)
	for side:float in [-1.,1.]:
		var inner:=Vector3(b.x*side*.73,edge+.038,z)
		quad(Vector3(side*b.x,edge,z),inner,Vector3(0,edge+.046,z),Vector3(0,edge,z),normal,PAINT)
	var bumper:=Vector3(0,base+.095,z+s*.003)
	block(bumper,Vector3(width*1.95,.162,.083),RUBBER if k>=4 else PAINT,
		SILL if k>=4 else Color("dde0e1"))
	var y:=edge-(.225 if k>=5 else .141)
	if truck:y=.81
	if front:
		var tall:=.26 if k==5 else .174 if k==4 else .144
		if truck:tall=.744
		var intake:=Vector3(0,1.176 if truck else y,z-.012)
		var span:=width*(.94 if k>=4 else .76 if k==3 else .82)
		block(intake,Vector3(span,tall,.044),RUBBER,GAP)
		if detailed:
			var slats:=6 if truck else 3
			for i in slats:
				block(intake+Vector3(0,(float(i)/(slats-1)-.5)*tall*.89,-.026),
					Vector3(span,.026 if truck else .012,.015),METAL,STEEL)
			block(intake+Vector3(0,0,-.045),Vector3(.126,.066,.025),METAL,CHROME,Basis(Vector3.BACK,.2))
		if not truck:
			var opening:=1.68 if k==3 else 1.22 if k in [1,2] else .93
			block(bumper+Vector3(0,.034,-.042),Vector3(width*opening,.137,.037),TRIM,GAP)
			if detailed:
				for side:float in [-1.,1.]:
					if k in [0,2,4,5,6]:
						var recess:=bumper+Vector3(side*width*.765,.035,-.045)
						block(recess,Vector3(.188,.102,.033),TRIM,GAP)
						block(recess+Vector3(0,.013,-.019),Vector3(.126,.024,.016),METAL,CHROME)
					else:
						var edge_lip:=bumper+Vector3(side*width*.792,.04,-.048)
						link(edge_lip,edge_lip+Vector3(-side*.087,.129,0),.035,TRIM,SILL)
	elif k<5:
		block(Vector3(0,y,z+.006),Vector3(.107,.061,.022),METAL,CHROME)
		if k==3 or k==4:
			block(Vector3(0,y+.024,z+.011),Vector3(width*1.26,.036,.03),POSITION)
		if detailed:
			block(Vector3(0,base+.287,z+.022),Vector3(.585,.043,.082),TRIM,SILL)
	elif k==5:
		block(Vector3(0,edge-.136,z+.014),Vector3(.304,.059,.046),TRIM,RUB)
		block(Vector3(0,edge,z-.028),Vector3(width*2.,.052,.085),TRIM,RUB)
	for side:float in [-1.,1.]:
		var vertical:=not front and k in [0,2,5,6]
		var thick:=.189 if truck else .171 if k>=4 else .148 if k==0 else .125 if k!=3 else .098
		var w:=width*(.212 if vertical else .558 if k==3 else .405 if k in [0,5] else .482)
		var span:=.41 if vertical else thick
		var x:=side*(width*.966-w*.5)
		var at:=Vector3(x,y-.071 if vertical else y,z+.036*s)
		if detailed:block(at,Vector3(w+.031,span+.031,.066),TRIM,GAP)
		else:_light(at,Vector2(w+.031,span+.031),s,TRIM,GAP)
		var lens:=at+normal*.037
		if vertical:
			_light(lens+Vector3.UP*.087,Vector2(w,.213),s,STOP)
			_light(lens-Vector3.UP*.083,Vector2(w,.089),s,TURN)
			_light(lens-Vector3.UP*.168,Vector2(w,.058),s,REVERSE)
		else:
			var part:=.69 if front else .556
			_light(lens-Vector3.RIGHT*side*w*(.5-part*.5-(.144 if not front else 0.)),
				Vector2(w*part,span*.94),s,HEAD if front else STOP)
			_light(lens+Vector3.RIGHT*side*w*.356,Vector2(w*.258,span*.93),s,TURN)
			if not front:_light(lens-Vector3.RIGHT*side*w*.428,Vector2(w*.136,span*.84),s,REVERSE)
		if detailed:
			if front:
				_light(lens+Vector3(0,span*.457,-.004),Vector2(w,.022),s,POSITION)
			else:
				block(bumper+Vector3(side*width*.798,.005,.046),Vector3(width*.223,.047,.034),POSITION)
				if k in [1,3,4]:
					block(bumper+Vector3(side*width*.61,-.085,.024),Vector3(.184,.078,.115),METAL,STEEL)
					block(bumper+Vector3(side*width*.61,-.085,.085),Vector3(.154,.055,.01),TRIM,GAP)
	if not front:
		var centre:=Vector3(0,h-.058,cab.z+.067)
		if k>=6:centre=Vector3(0,DIM[k].z-.11,hz+.016)
		elif k==5:centre=Vector3(0,h-.045,cab.z+.089)
		_light(centre,Vector2(.382,.053),1.,HIGH_STOP)
	if detailed:
		var at:=Vector3(0,base+.19 if truck else lerpf(base,edge,.376),z+s*.111)
		if front and truck:at.y=.627
		block(at,Vector3(.535,.145,.023),RUBBER,GAP)
		_light(at+normal*.013,Vector2(.504,.115),s,PLATE)

func _light(p:Vector3,size:Vector2,s:float,mat:int,tone:=Color.WHITE)->void:
	var r:=Vector3.RIGHT*size.x*.5*s
	var u:=Vector3.UP*size.y*.5
	quad(p-r-u,p+r-u,p+r+u,p-r+u,Vector3.BACK*s,mat,tone)

func _bed()->void:
	var mid:=(cab.w+hz)*.5
	block(Vector3(0,.793,mid),Vector3(hx*1.85,.106,hz-cab.w),RUBBER,SILL)
	for s:float in [-1.,1.]:
		block(Vector3(s*hx*.865,.984,mid),Vector3(.129,.377,hz-cab.w),TRIM,RUB)
		block(Vector3(s*hx*.907,belt,mid),Vector3(.162,.038,hz-cab.w),RUBBER,SILL)
		block(Vector3(s*hx*.737,.832,axles[1]),Vector3(.30,.213,.91),RUBBER,SILL)
	if close:
		for i in range(-5,6):
			block(Vector3(i*.122,.863,mid),Vector3(.044,.045,hz-cab.w-.054),RUBBER,RUB)
		for s:float in [-1.,1.]:
			var p:=Vector3(.798*s,belt,cab.w+.14)
			link(p,p+Vector3.UP*.584,.071,RACK,STEEL)
			link(p+Vector3.UP*.584,p+Vector3.BACK*.73,.071,RACK,STEEL)

func _delivery()->void:
	# Two rear cargo doors and the rail of the sliding side door.
	block(Vector3(0,1.635,hz-.071),Vector3(hx*1.72,1.527,.144),PAINT)
	block(Vector3(0,1.62,hz+.014),Vector3(.016,1.5,.018),TRIM,SILL)
	if detailed:
		for s:float in [-1.,1.]:
			for y:float in [1.035,2.214]:
				block(Vector3(s*hx*.838,y,hz+.018),Vector3(.137,.049,.043),METAL,STEEL)
			block(Vector3(s*hx*.94,1.142,.763),Vector3(.121,.041,3.225),TRIM,SILL)
		block(Vector3(.121,1.14,hz+.018),Vector3(.184,.047,.053),TRIM,RUB)
		_light(Vector3(-.425,1.741,hz+.011),Vector2(.70,.206),1.,BADGE)
	for s:float in [-1.,1.]:
		var a:=_cab_corner(s,0)
		var b:=_cab_corner(s,1)
		var c:=_cab_corner(s,2)
		var d:=_cab_corner(s,3)
		var low1:=a.lerp(d,.39).lerp(b.lerp(c,.39),.282)+Vector3.RIGHT*s*.018
		var low2:=a.lerp(d,.915).lerp(b.lerp(c,.915),.282)+Vector3.RIGHT*s*.018
		var top1:=a.lerp(d,.39).lerp(b.lerp(c,.39),.756)+Vector3.RIGHT*s*.018
		var top2:=a.lerp(d,.915).lerp(b.lerp(c,.915),.756)+Vector3.RIGHT*s*.018
		if s<0.:quad(low1,low2,top2,top1,Vector3.LEFT,BADGE)
		else:quad(low2,low1,top1,top2,Vector3.RIGHT,BADGE)

func _freight()->void:
	var span:=hz-cab.w-.138
	var mid:=hz-span*.5
	var w:=hx-.022
	# Chassis, rear tandem, leaf packs, side guards and rolled wheel aprons.
	for s:float in [-1.,1.]:
		block(Vector3(.523*s,.84,.712),Vector3(.15,.303,6.821),METAL,SILL)
		block(Vector3(.884*s,.741,-.443),Vector3(.375,.52,1.752),METAL,STEEL)
		for axle in [1.69,2.88]:
			var pos:=Vector3(0,radius,axle)
			block(pos,Vector3(1.95,.147,.165),METAL,RUB)
			if detailed:
				for i in 3:
					block(pos+Vector3(.643*s,.109+.031*i,0),Vector3(.114,.032,.984-.153*i),METAL,SILL)
				link(pos+Vector3(.729*s,0,-.174),pos+Vector3(.686*s,.44,.187),.066,METAL,STEEL)
				block(pos+Vector3(.992*s,.035,.571),Vector3(.42,.756,.04),RUBBER,RUB)
		for y:float in [.563,.78]:
			block(Vector3(s*(hx-.079),y,-.445),Vector3(.074,.10,2.578),METAL,CHROME)
		block(Vector3(s*(hx-.214),1.088,2.294),Vector3(.458,.082,2.443),RUBBER,SILL)
		if detailed:
			for z:float in [-1.416,.471]:
				block(Vector3(s*(hx-.154),.79,z),Vector3(.083,.65,.082),METAL,STEEL)
			for z:float in [-1.708,-.421,.866,2.153,3.44]:
				block(Vector3(s*(w+.014),1.174,z),Vector3(.038,.062,.157),MARKER)
	block(Vector3(-.002,2.251,mid),Vector3(2.*w,2.219,span),TRIM,Color("d9d9cf"))
	for s:float in [-1.,1.]:
		for y:float in [1.164,3.337]:
			block(Vector3(w*s,y,mid),Vector3(.047,.094,span),METAL,CHROME)
		for z in [mid-span*.5,hz]:block(Vector3(w*s,2.243,z),Vector3(.047,2.238,.057),METAL,CHROME)
		var a:=Vector3((w+.004)*s,1.67,mid+2.406*s)
		var b:=Vector3((w+.004)*s,1.67,mid-2.406*s)
		quad(a,b,b+Vector3.UP*1.179,a+Vector3.UP*1.179,Vector3.RIGHT*s,BADGE)
		block(Vector3(s*w,1.408,mid),Vector3(.018,.145,span),BELT)
		block(Vector3(s*w*.857,3.254,hz+.013),Vector3(.19,.084,.05),POSITION)
		if detailed:
			for x:float in [.134,.958]:
				block(Vector3(s*x,2.228,hz+.043),Vector3(.043,1.991,.044),METAL,STEEL)
				block(Vector3(s*x,1.596,hz+.083),Vector3(.127,.074,.037),METAL,CHROME)
			for y:float in [1.42,2.04,2.84]:
				block(Vector3(s*1.103,y,hz+.048),Vector3(.198,.083,.045),METAL,STEEL)
			_light(Vector3(s*.557,2.568,hz+.012),Vector2(.712,.212),1.,BADGE)
			for x:float in [.371,.852]:
				block(Vector3(x*s,2.847,-hz+.096),Vector3(.096,.069,.083),MARKER)
	block(Vector3(0,2.249,hz+.011),Vector3(.019,2.193,.018),RUBBER,RUB)
	block(Vector3(0,.447,hz-.064),Vector3(2.*hx,.135,.149),METAL,CHROME)
	for side:float in [-1.,1.]:
		block(Vector3(side*.664,.447,hz+.019),Vector3(.676,.091,.022),POSITION)


func _wheel(side:float,z:float)->void:
	var depth:=.338 if k==7 else .263 if k==5 else .21 if k<3 else .237
	var outer:=side*(hx-.023)
	var at:=Vector3(outer-side*depth*.5,radius,z)
	pivot=at
	var rim:=radius*(.718 if k==3 else .565 if k>=5 else .628)
	var n:=24 if close else 12 if detailed else 8
	var dir:=Vector3.RIGHT*side
	var face:=at+dir*depth*.5
	var back:=at-dir*depth*.5
	for i in n:
		var a:=TAU*i/n
		var b:=TAU*(i+1)/n
		var v:=Vector3(0,cos(a),sin(a))
		var w:=Vector3(0,cos(b),sin(b))
		if not detailed:
			quad(back+v*radius,back+w*radius,face+w*radius,face+v*radius,v+w,RUBBER,RUB)
			quad(face+v*radius,face+w*radius,face+w*rim,face+v*rim,dir,RUBBER,RUB)
			quad(face+v*rim,face+w*rim,face+w*.01,face+v*.01,dir,ALLOY,STEEL)
			continue
		var lip:=face-dir*.024
		quad(back+v*radius,back+w*radius,lip+w*radius,lip+v*radius,v+w,RUBBER,Color("282829"))
		quad(lip+v*radius,lip+w*radius,face+w*radius*.921,face+v*radius*.921,v+w+dir,RUBBER,RUB)
		quad(face+v*radius*.921,face+w*radius*.921,face+w*rim,face+v*rim,dir,RUBBER,Color("1e2022"))
		var p:=face-dir*.022
		quad(face+v*rim,face+w*rim,p+w*rim*.862,p+v*rim*.862,dir,ALLOY,CHROME)
		if close:
			quad(face+v*radius*.873,face+w*radius*.873,face+w*radius*.845,face+v*radius*.845,
				dir,RUBBER,Color("34373a"))
		quad(p+v*rim,p+w*rim,p+w*rim*.136,p+v*rim*.136,dir,METAL,SILL)
		quad(back+v*radius,back+w*radius,back+w*radius*.05,back+v*radius*.05,-dir,RUBBER,GAP)
	if detailed:
		var spokes:=8 if k>=5 else 6 if k in [0,2,4] else 5
		for i in spokes:
			var a:=TAU*i/spokes
			var v:=Vector3(0,cos(a),sin(a))
			block(face-dir*.006+v*rim*.539,Vector3(.028,rim*.809,rim*(.25 if k<5 else .31)),ALLOY,CHROME,Basis(Vector3.RIGHT,a))
			if close:
				block(face+dir*.016+v*rim*.237,Vector3(.021,.017,.017),METAL,STEEL)
		block(face,Vector3(.047,rim*.478,rim*.478),ALLOY,STEEL,Basis(Vector3.RIGHT,.65))
	pivot=Vector3.ZERO

func _interior()->void:
	var wide:=k>=6
	var front:=cab.y+.515 if wide else cab.y+.32
	var seat:=hx*-.45
	var eye:=belt+.477 if wide else minf(belt+.432,h-.27)
	var wheel:=Vector3(seat,belt+(.112 if wide else .054),front-.395)
	var shirt:=Vector3(seat,eye-.296,front+.029)
	var face:=Vector3(seat,eye,front+.044)
	var skin:=Color("c58560")
	# Seats and dash sit below the sill. The head and shoulders, not a
	# silhouette decal on the glass, are visible from either direction.
	block(Vector3(0,belt-.133,cab.x+.239),Vector3(hx*1.83,.226,.452),TRIM,SILL)
	block(Vector3(0,belt-.126,(cab.x+cab.w)*.5),Vector3(hx*1.79,.138,cab.w-cab.x),TRIM,RUB)
	for s:float in [-1.,1.]:
		var rest:=Vector3(s*absf(seat),eye-.314,front+.276)
		block(rest,Vector3(.459,.491,.174),TRIM,SILL,Basis(Vector3.RIGHT,.18))
		block(rest+Vector3(0,.333,.053),Vector3(.239,.206,.149),TRIM,RUB)
		if k<5 and k!=3:
			block(Vector3(rest.x,belt+.106,cab.w-.317),Vector3(.293,.238,.126),TRIM,SILL)
	oval(shirt,Vector3(.208,.226,.147),CLOTH,Color("485a68"))
	oval(face,Vector3(.104,.139,.118),TRIM,skin)
	oval(face+Vector3(0,.069,.021),Vector3(.113,.097,.126),TRIM,Color("302721"))
	block(face+Vector3(0,.011,-.103),Vector3(.184,.036,.034),TRIM,GAP)
	block(face+Vector3(0,-.021,-.116),Vector3(.036,.039,.037),TRIM,skin)
	link(face,shirt,.124,TRIM,skin)
	var ring:=Basis(Vector3.RIGHT,-.368)
	for i in 12:
		var a:=TAU*i/12.
		var b:=TAU*(i+1)/12.
		link(wheel+ring*Vector3(cos(a),sin(a),0)*.171,wheel+ring*Vector3(cos(b),sin(b),0)*.171,.029,TRIM,RUB)
	for s:float in [-1.,1.]:
		var shoulder:=shirt+Vector3(.173*s,.035,0)
		var elbow:=Vector3(seat+s*.234,belt-.039,front-.145)
		var hand:=wheel+ring*Vector3(s*.152,.074,0)
		link(shoulder,elbow,.086,CLOTH,Color("475d72"))
		link(elbow,hand,.067,TRIM,skin)
		oval(hand,Vector3(.041,.045,.054),TRIM,skin,6)
	# Two short wipers at the actual windscreen rake.
	for s:float in [-1.,1.]:
		var a:=_cab_corner(s,0)
		var b:=_cab_corner(s,1)
		link(a.lerp(b,.083)+Vector3.FORWARD*.023,a.lerp(b,.014)*Vector3(.16,1,1)+Vector3.FORWARD*.057,.018,TRIM,RUB)
