extends RefCounted
## KT06 trim in the same millimetre chassis frame as kerbside_interior.py.
## Two cached surfaces. The steering insert follows the actual steering pivot.
static var trim: ArrayMesh
static var hub: ArrayMesh
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
var surface:=SurfaceTool.new()

static func fit(part:MeshInstance3D,steering:bool)->void:
	var insert:=MeshInstance3D.new()
	if steering:
		if not hub:hub=new().build(true)
		insert.mesh=hub
	else:
		if not trim:trim=new().build(false)
		insert.mesh=trim
	insert.name="KT06HubInlay" if steering else "KT06Navigator"
	insert.material_override=part.material_override
	insert.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	insert.layers=part.layers
	part.add_child(insert)

# A right-handed frame with clockwise faces. UV2 zero selects vertex
# irradiance instead of sampling another component's baked light atlas.
func _block(p:Vector3,w:float,h:float,d:float,finish:int,x:=X,y:=Y)->void:
	var axes:=[x*w*.5,y*h*.5,x.cross(y)*d*.5]
	for i in 3:
		var u:Vector3=axes[(i+1)%3]
		var v:Vector3=axes[(i+2)%3]
		var uv:=Vector2(u.length(),v.length())*.016
		for side:float in [-1.,1.]:
			var n:Vector3=axes[i].normalized()*side
			var centre:Vector3=p+axes[i]*side
			var sky:=clampf(.50+.23*n.y+.20*(p.y*.001-.8),.19,.84)
			surface.set_color(Color(.86,sky*.64,sky*.52,finish/255.))
			surface.set_normal(n)
			for q in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
				surface.set_uv(uv*q)
				surface.add_vertex((centre+u*q.x*side+v*q.y)*.001)

func _wheel()->void:
	var up:=Y*cos(.29)+Z*sin(.29)
	var n:=X.cross(up)
	var p:=Vector3(344,979,207)
	# Seam follows the inside radius, with two gaps at the spoke grips.
	for i in 96:
		var angle:=TAU*i/96.
		if absf(cos(angle))>.979 or sin(angle)<-.986:continue
		var r:=X*cos(angle)+up*sin(angle)
		_block(p+r*144.-n*12.7,5.7,1.35,1.3,12,n.cross(r),r)
	for i in 36:
		var a:=TAU*i/36.
		var r:=X*cos(a)+up*sin(a)
		_block(p+r*24.-n*27.,4.4,1.6,1.6,10,n.cross(r),r)
	for i in 3:
		_block(p+X*(8*i-8)-n*30.7,4.2,17.-4.*i,1.4,3 if i==0 else 7,X*.866025+up*.5,up*.866025-X*.5)

func _fascia()->void:
	# Two shaded instruments with folded lips and anti-glare seals.
	for display in [Vector3(344,1255,389),Vector3(-91,1187,468)]:
		var width:=344 if display.x>0. else 304
		_block(display+Z*14.,width,7,72,4)
		_block(display-Z*22.,width-6,1.8,2,10)
		for s:float in [-1.,1.]:
			_block(display+X*s*(width*.5-3.)-Y*10.,5,16,36,4)
			for k in 3:
				_block(display+X*s*(width*.5-6.)-Y*(51+24*k)-Z*4.,8,1.4,1,7)
	# Recessed navigation panel, raised frame, air outlets and lower trim.
	_block(Vector3(-352,988,476),191,77,11,4)
	_block(Vector3(-352,988,471),178,67,4,5)
	for s:float in [-1.,1.]:
		var vent:=Vector3(s*519,989,478)
		_block(vent,131,75,12,10)
		_block(vent-Z*6.,123,67,6,19)
		for i in 5:
			_block(vent+Y*(i-2)*12.-Z*11.,115,3.8,11,4,X,Y*.94+Z*.34117)
		_block(vent-Z*18.,31,6,6,7)
		_block(Vector3(s*451,938,486),434,7,20,10)
		_block(Vector3(s*451,938,475),426,2,2,12)
		for k in 38:
			_block(Vector3(s*(239+10*k),1055,480),6.2,1.7,2,12)
		# Heel pad, ribs in the footwells and reinforced console edging.
		_block(Vector3(s*359,409,539),380,394,5,4,X,Z)
		for k in 15:
			_block(Vector3(s*359,412,363+25*k),365,6,3,14,X,Z)
		_block(Vector3(s*81,632,172),9,410,6,10,X,Z)
		_block(Vector3(s*74,634,172),2,406,2,12,X,Z)
		for i in 5:
			_block(Vector3(s*81,636,i*94-16),5,5,3,7,X,Z)
		# Ribbed grab pockets and door cappings.
		for i in 6:
			_block(Vector3(s*617,783,242+24*i),8,55,3,10)
		_block(Vector3(s*616,906,102),10,23,840,5)
		for i in 45:
			_block(Vector3(s*610,904,i*15-239),2,1.7,9,12)
	# Individual switch guards, dial ticks and a rolled edge on the hand rest.
	for i in 5:
		for s:float in [-1.,1.]:
			_block(Vector3(24-i*57+s*20,1016,432),3.7,34,25,11 if i==4 else 10)
	for i in 3:
		for k in 13:
			var a:=-2.3+4.6*k/12.
			var dir:=X*sin(a)+Y*cos(a)
			_block(Vector3(-237-i*67,906,460)+dir*31.,1.8,5 if k%3==0 else 2,4,12 if k==6 else 7,dir.cross(Z),dir)
	for i in 13:
		_block(Vector3(0,632,303+i*12),122,6,4,4,X,Z)
	# Braced co-driver foot plate.
	var incline:=(Y+Z*.4).normalized()
	var rest:=Vector3(-356,513,698)
	_block(rest,363,207,14,10,X,incline)
	for i in 9:
		_block(rest+X*(i-4)*36.-X.cross(incline)*8.,18,179,4,4,X,incline)

func build(steering:bool)->ArrayMesh:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if steering:_wheel()
	else:_fascia()
	surface.index()
	surface.generate_tangents()
	return surface.commit()
