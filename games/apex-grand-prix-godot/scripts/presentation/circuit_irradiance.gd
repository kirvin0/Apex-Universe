extends RefCounted
## Low-frequency light from the 16 car-height captures for this circuit.
## Same sector and blend as the glossy lobe. Upload once per paint, without
## texture readback, touching the physics step or changing the sky in mirrors.
const Profile=preload("res://scripts/presentation/render_profile.gd")
const CATALOG="res://assets/reflections/body-irradiance.json"
const SECTORS=16
const ORDER=9
static var _cache:Dictionary={}

static func _read() -> void:
	if not FileAccess.file_exists(CATALOG):return
	var source=JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not source is Dictionary:return
	for venue in source:
		var points=source[venue]
		if not points is Array or points.size()!=SECTORS:continue
		var sh:=PackedVector3Array()
		for cell in points:
			if not cell is Array or cell.size()!=3*ORDER:break
			for k in range(0,3*ORDER,3):
				sh.append(Vector3(cell[k],cell[k+1],cell[k+2]))
		if sh.size()==SECTORS*ORDER:_cache[venue]=sh

static func bind(paints:Array,id:String)->void:
	if not Profile.forward() or Profile.matched() or not Profile.enabled("bounce",true):return
	if _cache.is_empty():_read()
	if not _cache.has(id):return
	for paint:ShaderMaterial in paints:
		paint.set_shader_parameter("venue_light",_cache[id])
		paint.set_shader_parameter("use_venue_light",true)
