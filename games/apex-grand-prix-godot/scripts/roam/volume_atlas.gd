extends RefCounted
## ReflectionProbe transforms are shared with the offline six-face renderer.
## No second world or live probe survives loading. One array belongs to one
## valley instance, even when switching cars or adding online drivers.
const Bed=preload("res://scripts/roam/heightfield.gd")
const Volumes=preload("res://scripts/roam/light_volumes.tscn")
const COUNT=16
const STRIDE=512*256*3
var atlas:Texture2DArray
var centres:=PackedVector4Array()
var boxes:=PackedVector4Array()
var sectors:=PackedVector4Array()

# Conservative 256 m XZ bins. Each lane stores the first candidate and
# the exclusive end in the original capture order. Exact six-plane tests
# remain in the shader. No extra texture slot or per-frame CPU updates.
static func index_volumes(points:PackedVector4Array,bounds:PackedVector4Array)->PackedVector4Array:
	var result:=PackedVector4Array()
	result.resize(64)
	for i in points.size():
		var p:=Vector2(points[i].x,points[i].z)+Vector2.ONE*2048.
		var r:=Vector2(bounds[i].x,bounds[i].z)+Vector2.ONE*.01
		var lo:=Vector2i(((p-r)/256.).floor()).clampi(0,15)
		var hi:=Vector2i(((p+r)/256.).floor()).clampi(0,15)
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var k:=4*y+x/4
				var row:=result[k]
				var lane:=x%4
				var first:=int(row[lane])/32 if row[lane]>0. else i
				row[lane]=first*32+i+1
				result[k]=row
	return result

func load_layers()->bool:
	var bytes:=Bed.unpack("light_volumes",STRIDE*COUNT)
	if bytes.size()!=STRIDE*COUNT:return false
	var scene=Volumes.instantiate()
	var data:Array[Image]=[]
	for probe:ReflectionProbe in scene.get_children():
		var p:=probe.position
		var b:=probe.size*.5
		centres.append(Vector4(p.x,p.y,p.z,float(probe.interior)))
		boxes.append(Vector4(b.x,b.y,b.z,probe.intensity))
		var pos:=data.size()*STRIDE
		var layer:=Image.create_from_data(512,256,false,Image.FORMAT_RGB8,bytes.slice(pos,pos+STRIDE))
		layer.generate_mipmaps()
		data.append(layer)
	scene.free()
	if data.size()!=COUNT:return false
	sectors=index_volumes(centres,boxes)
	atlas=Texture2DArray.new()
	return atlas.create_from_images(data)==OK

func bind(mat:ShaderMaterial,quality:String):
	var active:=quality in ["high","cinematic"] and DisplayServer.get_name()!="headless"
	if active and atlas==null:active=load_layers()
	mat.set_shader_parameter("volume_weight",1. if active else .0)
	if active:
		mat.set_shader_parameter("venue_sectors",sectors)
		mat.set_shader_parameter("venue_atlas",atlas)
		mat.set_shader_parameter("venue_centres",centres)
		mat.set_shader_parameter("venue_bounds",boxes)
