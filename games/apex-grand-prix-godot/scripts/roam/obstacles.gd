extends RefCounted
## Compact 2.5D swept contacts for buildings, bridge supports, rocks, trees
## and guardrails. Independent of visibility, LOD, frame time and physics FPS.
const CELLS:=256
const SIZE:=16.
const HALF:=2048.
const BOX:=0
const TREE:=1
const ROCK:=2
const RAIL:=3
const MASONRY:=4
const PIER:=5
var shapes:PackedFloat32Array
var spans:PackedInt32Array
var offsets:PackedInt32Array
var landscape:RefCounted
var last_kind:=-1
var last_normal:=Vector2.ZERO

static func bytes(id:String)->PackedByteArray:
	var file:=FileAccess.open("res://assets/blackstone/"+id+".bsv",FileAccess.READ)
	if not file or file.get_length()<5:return PackedByteArray()
	var n:=file.get_32()
	if n<=0 or n>384*1024*1024:return PackedByteArray()
	var block:=file.get_buffer(file.get_length()-4).decompress(n,FileAccess.COMPRESSION_ZSTD)
	if block.size()!=n:return PackedByteArray()
	return block

func load_data(id:="barriers")->bool:
	var raw:=bytes(id)
	if raw.size()<8:return false
	var count:=raw.decode_u32(0)
	var items:=raw.decode_u32(4)
	var j:=8+count*36
	var k:=j+(CELLS*CELLS+1)*4
	if raw.size()!=k+items*4:return false
	shapes=raw.slice(8,j).to_float32_array()
	spans=raw.slice(j,k).to_int32_array()
	offsets=raw.slice(k).to_int32_array()
	return spans[-1]==items

static func cell(p:Vector2)->int:
	return clampi(int((p.y+HALF)/SIZE),0,CELLS-1)*CELLS+clampi(int((p.x+HALF)/SIZE),0,CELLS-1)

func correction(p:Vector2,axis:Vector2,half:float,radius:float,low:float,top:float) -> Vector2:
	# A capsule fills the footprint. Five contact discs keep the corners round
	# while allowing a long car to pivot off a glancing strike.
	if spans.is_empty():return Vector2.ZERO
	var i:=cell(p)
	var deepest:=0.
	var move:=Vector2.ZERO
	for j in range(spans[i],spans[i+1]):
		var a:=offsets[j]
		if shapes[a+4]>=top or shapes[a+5]<=low:continue
		var d:=p-Vector2(shapes[a],shapes[a+1])
		var w:=shapes[a+2]
		var l:=shapes[a+3]
		var bound:=radius+half
		if d.length_squared()>pow(maxf(w,l)*1.415+bound,2):continue
		var kind:=int(shapes[a+8])
		if kind==TREE or kind==ROCK:
			var offset:=d-axis*clampf(d.dot(axis),-half,half)
			var q:=offset.length()
			var depth:=w+radius-q
			if depth>deepest:
				deepest=depth
				move=(offset/q if q>.0001 else Vector2.RIGHT)*depth
				last_kind=kind
			continue
		var x:=Vector2(shapes[a+6],shapes[a+7])
		var z:=Vector2(-x.y,x.x)
		var t:=Vector2(d.dot(x),d.dot(z))
		if absf(t.x)>w+bound or absf(t.y)>l+bound:continue
		var line:=Vector2(axis.dot(x),axis.dot(z))*half*.5
		if absf(t.x)>w+absf(line.x)*2.+radius or absf(t.y)>l+absf(line.y)*2.+radius:continue
		for step in range(-2 if half>0. else 0,3 if half>0. else 1):
			var q:=t+line*step
			var sep:=q-q.clamp(Vector2(-w,-l),Vector2(w,l))
			var distance:=sep.length()
			if distance>=radius-deepest:continue
			var shift:=Vector2.ZERO
			if distance<.00001:
				if w-absf(q.x)<l-absf(q.y):
					shift.x=1. if q.x>=0 else -1.
					distance=absf(q.x)-w
				else:
					shift.y=1. if q.y>=0 else -1.
					distance=absf(q.y)-l
			else:shift=sep/distance
			if radius-distance<=deepest:continue
			deepest=radius-distance
			last_kind=kind
			move=(x*shift.x+z*shift.y)*deepest
	if landscape:
		var other:Vector2=landscape.correction(p,axis,half,radius,low,top)
		if other.length_squared()>deepest*deepest:
			last_kind=landscape.last_kind
			last_normal=landscape.last_normal
			return other
	if deepest>0.:last_normal=move/deepest
	return move

func available(p:Vector2,height:float,radius:=3.1)->bool:
	return correction(p,Vector2.ZERO,0.,radius,height+.06,height+1.6).is_zero_approx()

func solve(car,dt:float)->void:
	var axis:=Vector2(car.forward.x,car.forward.z)
	var radius:=float(car.spec.body.W)*.49
	var half:=maxf(.1,float(car.spec.body.L)*.5-radius-.035)
	var v:=Vector2(car.vx,car.vz)
	var sweep:=v*dt
	var steps:=maxi(1,ceili(sweep.length()/(radius*.56)))
	var target:=Vector2(car.pos.x,car.pos.z)
	for k in range(1,steps+1):
		var place:=target-sweep*(1.-float(k)/steps)
		var shift:=correction(place,axis,half,radius,car.ride_y+.075,car.ride_y+1.22)
		if shift.is_zero_approx():continue
		# Return to the time of first impact, slide parallel to the barrier
		# and retain only the small normal rebound.
		var side:=shift.normalized()
		var rest:=sweep*(1.-float(k)/steps)
		place+=shift+rest-side*minf(0.,rest.dot(side))
		car.pos.x=place.x-shift.x
		car.pos.z=place.y-shift.y
		var inward:=maxf(0.,-side.dot(v))
		car.track.push_out(car,shift)
		car.omega+=clampf(axis.cross(side)*axis.dot(-side)*inward*.057,-.59,.59)
		for _pass in 2:
			var extra:=correction(place,axis,half,radius,car.ride_y+.075,car.ride_y+1.22)
			if extra.is_zero_approx():break
			car.track.push_out(car,extra)
			place+=extra
		break
