extends SceneTree
## Four local poses use the same path as interpolated convoy members.
## No test writes to a vehicle, a channel or a map during the brush update.
const Motion=preload("res://scripts/roam/brush_pressure.gd")
const Wake=preload("res://scripts/presentation/wake_field.gd")
const Bounds=preload("res://scripts/roam/obstacles.gd")
const Forest=preload("res://scripts/roam/forest.gd")
var checks:=0
var errors:=0

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		push_error(note)
		errors+=1

func body(pos:Vector3,angle:float)->Wake.Body:
	var b:=Wake.Body.new()
	b.pos=pos
	b.nose=Vector3(sin(angle),0.,cos(angle))
	b.width=.87
	b.length=2.2
	b.height=1.38
	b.last=1.
	return b

func sample(hz:int,reverse:bool)->float:
	var field:=Motion.new()
	field.begin(Vector2.ZERO,true)
	field.retain(51,Vector2.ZERO,1.43,0.,1)
	field.finish()
	var root=field.plants[51]
	var air:=Wake.new()
	var a:=body(Vector3(-2.51,0.,0.),PI*.5)
	var b:=body(Vector3(2.51,0.,0.),-PI*.5)
	var c:=body(Vector3(0.,3.8,0.),0.)
	var d:=body(Vector3(5.,0.,0.),0.)
	if reverse:air.live.assign([d,c,b,a])
	else:air.live.assign([a,b,c,d])
	var home=a.pos
	for i in hz*5:
		air.time+=1./hz
		field.step(air)
	check(a.pos==home,"No impulse or pose write")
	check(root.angles[8].x<-.45 and root.angles[12].x>.45,"Opposite wings")
	check(root.angles[10].length()<.02,"Height rejection and gaps")
	var held:PackedVector2Array=root.angles.duplicate()
	for i in 12:field.step(air)
	check(root.angles==held,"Pause retains elastic state")
	field.begin(Vector2.ONE,false)
	field.retain(51,Vector2.ZERO,1.43,0.,1)
	field.finish()
	check(field.plants[51]==root and root.angles==held,"No reset on cell refresh")
	air.live.clear()
	for i in hz/2:
		air.time+=1./hz
		field.step(air)
	var half:float=root.angles[8].length()
	check(half>.07 and half<.46,"Damped recovery, no snap")
	for i in hz*3:
		air.time+=1./hz
		field.step(air)
	check(root.quiet and root.angles[8]==Vector2.ZERO,"No endless updates")
	field.begin(Vector2.ZERO,true)
	field.finish()
	check(field.plants.is_empty() and field.available.size()==Motion.SLOTS,"Release on reset")
	return half

func _initialize():
	var base:=sample(60,false)
	for hz in [30,60,120]:
		check(absf(sample(hz,true)-base)<.002,"Analytic time step and pose order")
	var field:=Motion.new()
	field.begin(Vector2.ZERO,true)
	var wake:=Wake.new()
	for i in 150:field.retain(i,Vector2(i*.03,.0),1.2,0.,2)
	field.finish()
	check(field.plants.size()==128,"Fixed texture capacity")
	var car:=body(Vector3(-1.9,0.,0.),0.)
	wake.live.append(car)
	wake.time=.01
	field.step(wake)
	car.pos.x=1.9
	wake.time=.09
	field.step(wake)
	check(field.peak>.45,"Swept sideways pass")
	# Two competing vertical bounds: sloping ground below the bumper and
	# the opening above it up to the windscreen. The roof must not extend
	# for the entire length of the car.
	var hull:=body(Vector3(0.,-.11,0.),0.)
	hull.height=.56
	hull.bonnet=.77
	hull.roof=1.42
	hull.cabin_half=.95
	check(field._obstacle(Vector2(0.,1.98),.63,hull,Vector2.ZERO).length()>.9,"Downhill front contact")
	check(field._obstacle(Vector2(0.,1.98),1.11,hull,Vector2.ZERO)==Vector2.ZERO,"No invisible roof over bonnet")
	check(field._obstacle(Vector2(.60,0.),1.11,hull,Vector2.ZERO).length()>.9,"Upper foliage against cabin")
	var geo:=Forest.read_models(Bounds.bytes("brush_models"),108)
	check(geo.size()==108,"18 forms x three LODs x two surfaces")
	var hashes:Dictionary={}
	for i in 18:
		var positions:PackedVector3Array=geo[i*2][Mesh.ARRAY_VERTEX]
		hashes[hash(positions)]=true
		var top:float=-10.
		var low:float=10.
		for v in positions:low=minf(low,v.y)
		for v in geo[i*2+1][Mesh.ARRAY_VERTEX]:top=maxf(top,v.y)
		check(low<0. and absf(top-1.)<.003,"Root and stature")
		for level in [1,2]:
			var curr:Array=geo[i*2+level*36+1]
			var prev:Array=geo[i*2+(level-1)*36+1]
			check(curr[Mesh.ARRAY_INDEX].size()<prev[Mesh.ARRAY_INDEX].size(),"Leaves get cheaper")
	check(hashes.size()==18,"Independent woody skeletons")
	for i in range(18,54):
		var stems:Array=geo[2*i]
		var blades:Array=geo[2*i+1]
		var a:int=stems[Mesh.ARRAY_VERTEX].size()
		var b:int=blades[Mesh.ARRAY_VERTEX].size()
		var joined:=preload("res://scripts/roam/brush.gd").joint_surface(stems,blades)
		var tags:PackedVector2Array=joined[Mesh.ARRAY_TEX_UV2]
		var ids:PackedInt32Array=joined[Mesh.ARRAY_INDEX]
		check(tags.size()==a+b and tags[a-1].x>=8. and tags[a].x<8. and stems[Mesh.ARRAY_TEX_UV2][0].x<8.,"Preserve leaf and bark shading")
		check(ids.size()==stems[Mesh.ARRAY_INDEX].size()+blades[Mesh.ARRAY_INDEX].size() and ids[-1]==a+blades[Mesh.ARRAY_INDEX][-1],"Both sets of indices survive batching")
	var bank:=Bounds.bytes("brush_bank")
	var groups:=bank.decode_u32(0)
	var offset:=4+groups*8
	var shapes:Dictionary={}
	var locations:Dictionary={}
	var unique:=true
	for i in groups:
		var id:=bank.decode_u32(4+8*i)%18
		var count:=bank.decode_u32(8+8*i)
		shapes[id]=true
		for j in count:
			var q:=Vector2(bank.decode_float(offset+12),bank.decode_float(offset+44))
			if locations.has(q):unique=false
			locations[q]=true
			offset+=64
	check(shapes.size()==18 and offset==bank.size() and unique,"All forms, one root per position")
	print("BRUSH 04B checks ",checks," errors ",errors," locations ",locations.size()," release at 0.5s ",base)
	quit(0 if not errors else 1)
