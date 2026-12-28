extends Node3D
## Shared district and premises meshes use one PBR program. Group by local draw cluster so the
## airfield hangars do not draw an identical hall in an unseen district.
const Territory=preload("res://scripts/roam/terrain.gd")
const SITES="res://data/blackstone_sites.json"
const SOURCE="res://assets/blackstone/works.glb"
const PRECINCT="res://assets/blackstone/precinct.glb"
var courts := preload("res://scripts/roam/court_view.gd").new()
var library:Dictionary={}
var lots:Dictionary={}
var paint:=ShaderMaterial.new()
var volumes:RefCounted
var reach:Array[float]=[]
var tiles:Array[MultiMeshInstance3D]=[]
var instances:=0

static func stamp(v:Array)->Transform3D:
	return Transform3D(Basis(Vector3.UP,-v[3]),Vector3(v[0],v[1],v[2]))

# Outriggers and landing gear in each Blender module's original axes.
# The static tyres meet a fitted plane rather than the median of the roof
# footprint. Non-contact points never enter this least-squares fit.
const GEAR:={
	"Trainer":[Vector2(-1.47,-.39),Vector2(1.47,-.39),Vector2(0.,3.12)],
	"Hauler":[Vector2(-2.17,-2.47),Vector2(2.17,-2.47),Vector2(-2.17,2.68),Vector2(2.17,2.68)],
	"Marshal":[Vector2(-.88,-1.55),Vector2(.88,-1.55),Vector2(-.88,1.48),Vector2(.88,1.48)],
	"Forklift":[Vector2(-.562,-.768),Vector2(.562,-.768),Vector2(-.619,.627),Vector2(.619,.627)],
	"Tractor":[Vector2(-1.06,3.91),Vector2(1.06,3.91),Vector2(-1.06,.411),Vector2(1.06,.411),
		Vector2(-1.06,-.853),Vector2(1.06,-.853),Vector2(-1.06,-8.708),Vector2(1.06,-8.708),
		Vector2(-1.06,-7.489),Vector2(1.06,-7.489)]
}
static func seated(label:String,record:Array,grid)->Transform3D:
	var transform:=stamp(record)
	# Flush the 20 cm cooler base with the apron between the steel stays.
	if label=="Cooling":transform.origin.y-=.20
	if label=="Tanker":label="Tractor"
	if not GEAR.has(label):return transform
	var points:Array=GEAR[label]
	var heights:=PackedFloat32Array()
	var centre:=Vector2.ZERO
	for wheel:Vector2 in points:
		var p:=transform*Vector3(wheel.x,0.,wheel.y)
		var y:float=grid.field_height(Vector2(p.x,p.z))
		centre+=Vector2(wheel.y,y)
		heights.append(y)
	centre/=float(points.size())
	var rise:=Vector2.ZERO
	var length2:=Vector2.ZERO
	for i in points.size():
		var axis:Vector2=points[i]-Vector2(0.,centre.x)
		rise+=axis*(heights[i]-centre.y)
		length2+=axis*axis
	var slope:=rise/length2
	transform.basis*=Basis(Quaternion(Vector3.UP,Vector3(-slope.x,1.,-slope.y).normalized()))
	transform.origin.y=centre.y-slope.y*centre.x
	var clearance:=0.
	for i in points.size():
		var t:=transform*Vector3(points[i].x,0.,points[i].y)
		clearance=maxf(clearance,t.y-heights[i])
	transform.origin.y-=maxf(0.,clearance-.008)
	return transform

func build(terrain:Territory,quality:String)->bool:
	name="Districts"
	var template:PackedScene=load(SOURCE)
	if not template:return false
	var yard=template.instantiate()
	for instance:MeshInstance3D in yard.find_children("*","MeshInstance3D"):
		library[String(instance.name)]=instance.mesh
	yard.free()
	paint.shader=preload("res://scripts/roam/finishes.gdshader")
	volumes=terrain.volumes
	terrain.library.bind(paint)
	paint.set_shader_parameter("vista",terrain.water.get_shader_parameter("vista"))
	paint.set_shader_parameter("sundome",terrain.library.daylight())
	paint.set_shader_parameter("earth_tint",terrain._textures.colour_map)
	for slot in ["folds","grains","relief_map","grid_uv"]:
		paint.set_shader_parameter(slot,terrain._textures[slot])
	terrain.bind_bounce(paint)
	lots=JSON.parse_string(FileAccess.get_file_as_string(SITES))
	if lots.size()!=library.size():return false
	var precinct:PackedScene=load(PRECINCT)
	if not precinct:return false
	var modules:=precinct.instantiate()
	for instance:MeshInstance3D in modules.find_children("*","MeshInstance3D"):
		library[String(instance.name)]=instance.mesh
	modules.free()
	lots.merge(terrain.field.yards.premises.lots)
	for label in terrain.field.yards.props:lots[label].append_array(terrain.field.yards.props[label])
	var facades: Dictionary = terrain.field.yards.premises.authored
	for label:String in lots:
		if not library.has(label):return false
		var m:Mesh=library[label]
		var bins:Dictionary={}
		var trim:=label.begins_with("Trim")
		var small_prop:=(label.begins_with("Block") and m.get_aabb().size.x<6.) or label in ["Drums","Pallet","Bundle","Cable","Woodpile"]
		var small:=small_prop or label in ["SkidTrailer","Flatbed","Scrap","Sections","GarageTent","Hauler","Digger","Shack","Trainer","Forklift","Tanker","Tractor","Marshal","Boat","Pier","Pylon"] or label.begins_with("Freight")
		var cell:=174. if small_prop or trim else 295. if small else 465.
		for v:Array in lots[label]:
			var base_label:=label.trim_prefix("TrimOld")
			if terrain.field.yards.courts.rebuilt(base_label,v):continue
			var k:=Vector2i((Vector2(v[0],v[2])/cell).floor())
			if not bins.has(k):bins[k]=[]
			bins[k].append(v)
		for group:Array in bins.values():
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_custom_data=true
			# On Windows GL instance custom data without a colour buffer can
			# multiply the authored vertex colours by zero. Bind a unit tint.
			mm.use_colors=true
			mm.mesh=m
			mm.instance_count=group.size()
			for i in group.size():
				var v:Array=group[i]
				mm.set_instance_transform(i,seated(label,v,terrain.field))
				mm.set_instance_color(i,Color.WHITE)
				# Keep the finish identical across near and far batches, without
				# deriving paint from the local tile order.
				var unit:=label.begins_with("Block") or (trim and not label.begins_with("TrimOld"))
				var seed:float=(v[4]-.55)/.826 if unit else float(i%13)/13.
				mm.set_instance_custom_data(i,Color(v[4]-.5,seed,0. if unit and not facades.has(label) else 1.,1.))
			var block:=MultiMeshInstance3D.new()
			block.name=label+str(tiles.size())
			block.multimesh=mm
			block.material_override=paint
			if label=="BlockAnemometer":block.extra_cull_margin=3.
			block.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if trim else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			add_child(block)
			tiles.append(block)
			instances+=group.size()
			reach.append(236. if trim else 378. if small_prop else 1375. if small else 0. if m.get_aabb().size.y>24. else 2750.)
	configure(quality)
	return true

func configure(quality:String):
	if courts.is_inside_tree():courts.configure(quality)
	var grade:=maxi(0,["low","medium","high","cinematic"].find(quality))
	paint.set_shader_parameter("grade",grade)
	if volumes:volumes.bind(paint,quality)
	for i in tiles.size():
		var tile:=tiles[i]
		var requested:float=reach[i]*[.45,.65,.83,1.][grade]
		# Include the distance to the outermost instance in this batch.
		tile.visibility_range_end=maxf(requested,tile.multimesh.get_aabb().size.length()*.5+74.) if requested>0. else 0.
		tile.visibility_range_end_margin=42.
		preload("res://scripts/presentation/render_profile.gd").soften_distance(tile)
		tile.lod_bias=[.37,.6,.84,1.1][grade]
