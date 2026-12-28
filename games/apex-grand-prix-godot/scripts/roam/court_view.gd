extends Node3D
## Static draw packets, not nodes per bolt. Shells always retain the same
## aperture. Furnishings are requested well outside the visible fade band.
const Plan=preload("res://scripts/roam/courtyards.gd")
const Profile=preload("res://scripts/presentation/render_profile.gd")
const RANGE:=[2420.,352.,224.,67.,491.,137.,249.,248.,105.]
const DEPTH:=[0,0,0,0,1,2,3,2,4]
var stock:Array=[]
var courtyards:Plan
var plan:Dictionary={}
var pages:Dictionary={}
var shaders:Array[ShaderMaterial]=[]
var jobs:Dictionary={}
var pending:Array[int]=[]
var urgent:Array[int]=[]
var stream:FileAccess
var last:=Vector2(INF,INF)
var grade:=2
var indices:=PackedInt32Array()
var ink:ImageTexture
var late_pages:=0

# Only the owner seeks in the file. A task owns exactly one compressed
# page and builds an independent resource. Nodes, materials, transforms,
# visibility and disposal stay exclusively on the main thread.
class Packet:
	extends RefCounted
	var task:=-1
	var model:ArrayMesh

	func fetch(compressed:PackedByteArray,size:int,indices:PackedInt32Array):
		if size<164 or size>33554432:return
		var b:=compressed.decompress(size,FileAccess.COMPRESSION_ZSTD)
		if b.size()!=size:return
		var n:=b.decode_u32(0)
		if n<4 or n%4 or size!=n*40+4 or n*3/2>indices.size():return
		var data:=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=b.slice(4,4+12*n).to_vector3_array()
		data[Mesh.ARRAY_NORMAL]=b.slice(4+12*n,4+24*n).to_vector3_array()
		data[Mesh.ARRAY_TEX_UV]=b.slice(4+24*n,4+32*n).to_vector2_array()
		data[Mesh.ARRAY_TEX_UV2]=b.slice(4+32*n).to_vector2_array()
		data[Mesh.ARRAY_INDEX]=indices.slice(0,n*3/2)
		model=ArrayMesh.new()
		model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)

func _slice(spec:Array)->PackedByteArray:
	stream.seek(int(spec[0]))
	return stream.get_buffer(int(spec[1]))

func _schedule(index:int):
	var job:=Packet.new()
	var spec:Array=stock[index].packet
	job.task=WorkerThreadPool.add_task(job.fetch.bind(_slice(spec),int(spec[2]),indices),false,"Valley courtyard")
	jobs[index]=job

func _stitch(index:int)->bool:
	var job:Packet=jobs[index]
	WorkerThreadPool.wait_for_task_completion(job.task)
	jobs.erase(index)
	return _add(index,job.model)

func build(ground,quality:String,focus:Vector3)->bool:
	name="Courtyards"
	courtyards=ground.field.yards.courts
	var layout:Dictionary=courtyards.plan
	plan=layout
	stock=layout.cells
	stream=FileAccess.open(Plan.BLOCKS,FileAccess.READ)
	if not stream or stream.get_32()!=0x32435642:return false
	if int(layout.atlas[2])!=2048*2048*4:return false
	var pixels:=_slice(layout.atlas).decompress(2048*2048*4,FileAccess.COMPRESSION_ZSTD)
	if pixels.size()!=2048*2048*4:return false
	var sheet:=Image.create_from_data(2048,2048,false,Image.FORMAT_RGBA8,pixels)
	sheet.generate_mipmaps()
	ink=ImageTexture.create_from_image(sheet)
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://scripts/roam/sheds.gdshader")
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://scripts/roam/factory_glass.gdshader")
	var signs:=ShaderMaterial.new()
	signs.shader=preload("res://scripts/roam/works_signs.gdshader")
	signs.set_shader_parameter("enamel",ink)
	var floor_finish:=ShaderMaterial.new()
	floor_finish.shader=preload("res://scripts/roam/yard_floor.gdshader")
	var discharge:=ShaderMaterial.new()
	discharge.shader=preload("res://scripts/roam/outfall.gdshader")
	shaders.assign([paint,glass,signs,floor_finish,discharge])
	for surface in shaders:
		for slot in ["folds","grains","relief_map","grid_uv"]:
			surface.set_shader_parameter(slot,ground._textures[slot])
		ground.bind_bounce(surface)
	ground.bind_tracks(floor_finish)
	floor_finish.set_shader_parameter("rut_width",ground._textures.rut_width)
	ground.receivers.append(floor_finish)
	for surface in [paint,floor_finish]:ground.library.bind(surface)
	glass.set_shader_parameter("sundome",ground.library.daylight())
	glass.set_shader_parameter("vista",ground.water.get_shader_parameter("vista"))
	glass.set_shader_parameter("earth_tint",ground._textures.colour_map)
	ground.volumes.bind(glass,quality)
	configure(quality)
	# Geometry shares the same read-only triangle pattern.
	var count:=0
	for spec in stock:
		count=maxi(count,(int(spec.packet[2])-4)/160)
	if count<=0 or count>210000:return false
	indices.resize(count*6)
	for a in range(0,count*6,6):
		var first:=a/6*4
		indices[a]=first
		indices[a+1]=first+2
		indices[a+2]=first+1
		indices[a+3]=first
		indices[a+4]=first+3
		indices[a+5]=first+2
	var here:=Vector2(focus.x,focus.z)
	for i in stock.size():
		var rec:Dictionary=stock[i]
		var distance:=_distance(rec,here)
		if int(rec.kind)==0 or distance<_radius(rec)+80.:
			_schedule(i)
	for i in jobs.keys():
		if not _stitch(i):return false
	last=here
	return true

func rebuilt(id:String,record:Array)->bool:
	return courtyards.rebuilt(id,record)

func configure(quality:String):
	grade=maxi(0,["low","medium","high","cinematic"].find(quality))
	for surface in shaders:surface.set_shader_parameter("grade",grade)
	for i in pages:_reach(pages[i],stock[i])
	last=Vector2(INF,INF)

static func _distance(rec:Dictionary,here:Vector2)->float:
	return Vector2(rec.centre[0],rec.centre[2]).distance_to(here)-float(rec.radius)

func _radius(rec:Dictionary)->float:
	return RANGE[int(rec.kind)]*[.55,.72,.92,1.][grade]

func _reach(node:GeometryInstance3D,rec:Dictionary):
	node.visibility_range_end=_radius(rec)+float(rec.radius)
	node.visibility_range_end_margin=clampf(_radius(rec)*.118,10.,44.)
	Profile.soften_distance(node)

func _add(i:int,model:ArrayMesh)->bool:
	if not model:return false
	var rec:Dictionary=stock[i]
	var kind:=int(rec.kind)
	var node:GeometryInstance3D
	if rec.poses.is_empty():
		var piece:=MeshInstance3D.new()
		piece.mesh=model
		node=piece
		if kind==6:
			var bounds:=model.get_aabb()
			bounds.position.y=rec.low
			bounds.size.y=rec.high-rec.low
			piece.custom_aabb=bounds
	else:
		var repeated:=MultiMeshInstance3D.new()
		var group:=MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.mesh=model
		group.instance_count=rec.poses.size()
		for j in group.instance_count:
			var p:Array=rec.poses[j]
			var basis:=Basis(Vector3(p[3],p[4],p[5]),Vector3(p[6],p[7],p[8]),Vector3(p[9],p[10],p[11]))
			group.set_instance_transform(j,Transform3D(basis,Vector3(p[0],p[1],p[2])))
		repeated.multimesh=group
		node=repeated
	node.material_override=shaders[DEPTH[kind]]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if kind<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.name=str(rec.tag)+"_"+str(i)
	_reach(node,rec)
	add_child(node)
	pages[i]=node
	return true

func _retire_tasks()->void:
	for item:Packet in jobs.values():
		WorkerThreadPool.wait_for_task_completion(item.task)
	jobs.clear()
	urgent.clear()
	pending.clear()

func _exit_tree():
	_retire_tasks()

# Start loading before the terrain and trees move. A regular approach
# has 119 m of slack and never blocks. At a warp, visible bays finish
# in parallel with terrain preparation, before the first draw.
func prepare(p:Vector3):
	var here:=Vector2(p.x,p.z)
	var delta_sq:=here.distance_squared_to(last)
	if delta_sq<=196.:return
	var jumped:=delta_sq>140.*140.
	last=here
	pending.clear()
	for i in stock.size():
		var spec:Dictionary=stock[i]
		if int(spec.kind)==0:continue
		var edge:=_distance(spec,here)-_radius(spec)
		if pages.has(i):
			if edge>177.:
				pages[i].queue_free()
				pages.erase(i)
			continue
		if jumped and edge<44.:
			if not jobs.has(i):_schedule(i)
			urgent.append(i)
		elif edge<119. and not jobs.has(i):pending.append(i)
	if pending.size()>1:
		pending.sort_custom(func(a,b):
			return _distance(stock[a],here)-_radius(stock[a])>_distance(stock[b],here)-_radius(stock[b]))

func follow(p:Vector3):
	if not urgent.is_empty():
		for i in urgent:
			if not _stitch(i):push_error("Courtyard packet "+str(i))
		urgent.clear()
	if not jobs.is_empty():
		var here:=Vector2(p.x,p.z)
		for i in jobs.keys():
			var job:Packet=jobs[i]
			if not WorkerThreadPool.is_task_completed(job.task):continue
			var rec:Dictionary=stock[i]
			var distance:=_distance(rec,here)-_radius(rec)
			if distance<176.:
				if distance<0.:late_pages+=1
				if not _stitch(i):push_error("Courtyard packet "+str(i))
			else:
				WorkerThreadPool.wait_for_task_completion(job.task)
				jobs.erase(i)
			break
	while jobs.size()<3 and not pending.is_empty():
		_schedule(pending.pop_back())
