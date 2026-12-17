extends "res://scripts/roam/world.gd"
## Baking and rendering share texel centres. One texel = one metre in the
## valley; the close-range plastic layer is independently resolved at 10 cm.
const ASSETS := "res://assets/blackstone/"
var size:=0
var spacing:=1.
var inv_spacing:=1.
var heights:=PackedFloat32Array()
var strata:=PackedByteArray()
var colour:=PackedByteArray()
var splat:=PackedByteArray()
var material_max:=0
var origin_offset:=Vector2.ZERO

static func unpack(id:String,length:int) -> PackedByteArray:
	var buffer:=FileAccess.get_file_as_bytes(ASSETS+id+".bsv")
	if buffer.is_empty():return PackedByteArray()
	var raw:=buffer.decompress(length,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=length:push_error("Invalid valley data "+id)
	return raw

func set_grid(res:int, pitch:float) -> void:
	size=res
	spacing=pitch
	inv_spacing=1./pitch
	material_max=size-2
	origin_offset=Vector2.ONE*float(size/2)

func visible_bed() -> PackedByteArray:
	return heights.to_byte_array()

func base_height(p:Vector2) -> float:
	return field_height(p)

func field_height(p:Vector2) -> float:
	var u:=clampf(p.x*inv_spacing+origin_offset.x,0.,size-1.001)
	var v:=clampf(p.y*inv_spacing+origin_offset.y,0.,size-1.001)
	var x:=int(u)
	var y:=int(v)
	var start:=x+size*y
	var far:=start+size
	return lerpf(lerpf(heights[start],heights[start+1],u-x),lerpf(heights[far],heights[far+1],u-x),v-y)

func base_material(p:Vector2, patch:Ground.Patch) -> void:
	var u:=clampf(p.x*inv_spacing+origin_offset.x,0.,size-1.001)
	var v:=clampf(p.y*inv_spacing+origin_offset.y,0.,size-1.001)
	var x:=int(u)
	var y:=int(v)
	var start:=(x+size*y)*4
	var far:=start+size*4
	var wx:=u-x
	var wy:=v-y
	var main:=start+(4 if wx>.5 else 0)+(size*4 if wy>.5 else 0)
	var a:=strata[main]&15
	var b:=strata[main]>>4
	# Smooth weights even where the order of the two dominant substrates
	# changes across a cell (e.g. tarmac to gravel verge or lake bottom).
	var blend:=0.
	if strata[start]==strata[start+4] and strata[start]==strata[far] and strata[start]==strata[far+4]:
		blend=lerpf(lerpf(strata[start+1],strata[start+5],wx),lerpf(strata[far+1],strata[far+5],wx),wy)/255.
	else:
		var shares:=PackedFloat32Array()
		shares.resize(13)
		for j in 2:
			for i in 2:
				var k:=(wy if j else 1.-wy)*(wx if i else 1.-wx)
				var idx:=(far if j else start)+i*4
				var part:=strata[idx+1]/255.
				shares[strata[idx]&15]+=k*(1.-part)
				shares[strata[idx]>>4]+=k*part
		a=0
		for i in range(1,13):
			if shares[i]>shares[a]:a=i
		var strongest:=shares[a]
		shares[a]=0.
		b=0
		for i in range(1,13):
			if shares[i]>shares[b]:b=i
		blend=shares[b]/maxf(.001,strongest+shares[b])
	var level:=lerpf(lerpf(strata[start+2],strata[start+6],wx),lerpf(strata[far+2],strata[far+6],wx),wy)/200.
	var loose:=lerpf(lerpf(strata[start+3],strata[start+7],wx),lerpf(strata[far+3],strata[far+7],wx),wy)/160.
	patch.material(a,b,blend,(loose-1.)*.22,loose,level)

# Sweep three cross-sections of the sill across the solid height field.
# A near-vertical cut is a wall contact, not a spring input. Test the
# approaching side only: rolling backwards or sliding down a bank stays free.
func _bank_contact(car,dt:float)->void:
	var v:=Vector2(car.vx,car.vz)
	var stride:=v*dt
	var radius:=float(car.spec.body.W)*.468
	var arm:=float(car.spec.body.L)*.455
	var head:=Vector2(car.forward.x,car.forward.z)
	var side:=Vector2(-head.y,head.x)
	var destination:=Vector2(car.pos.x,car.pos.z)
	var steps:=maxi(1,ceili(stride.length()/.614))
	var rise:float=car.ride_y+car.clearance+.122
	for stage in range(1,steps+1):
		var work:=stride*(1.-float(stage)/steps)
		var center:=destination-work
		var deep:=.0
		var best:=Vector2.ZERO
		for row in [-1,0,1]:
			var fore:float=row*arm
			var base:=center+head*fore
			var plane:float=rise-fore*car.g_pitch
			for i in [-1,0,1]:
				var lateral:float=radius*i
				var p:=base+side*lateral
				var z:=field_height(p)
				var amount:float=z-plane+lateral*car.g_roll
				if amount<=.0:continue
				var x:=Vector2(.23,0.)
				var y:=Vector2(0.,.23)
				var grad:=Vector2(field_height(p+x)-field_height(p-x),field_height(p+y)-field_height(p-y))/.46
				var steep:=grad.length()
				if steep<.88:continue
				var n:=-grad/steep
				# Use the steepest exposed patch at the first time of contact.
				var depth:=minf(.65,amount/steep)
				if depth<=deep or v.dot(n)>.06:continue
				best=n
				deep=depth
		if deep>0.:
			var remain:=work-best*minf(0.,work.dot(best))
			center+=remain
			car.pos.x=center.x
			car.pos.z=center.y
			push_out(car,best*deep)
			car.omega*=.91
			return

func collide(car,dt:float)->void:
	car.wall_impact=.0
	_bank_contact(car,dt)
	var contact:float=car.wall_impact
	super(car,dt)
	car.wall_impact=maxf(contact,car.wall_impact)
