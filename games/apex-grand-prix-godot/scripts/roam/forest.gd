extends Node3D
## Data-only cells are cheap to keep resident. Only the neighbourhood owns
## server objects; moving out of a cell returns its batches to a small pool.
const Bounds=preload("res://scripts/roam/obstacles.gd")
const Ground=preload("res://scripts/roam/terrain.gd")
const Grid=preload("res://scripts/roam/heightfield.gd")
# Layer 18 is the main view's individual branch and micro-cover pass.
# Rear glass keeps the same trunks and crowns via the three profiles.
const FINE_LEAVES:=Ground.DRIVER_MASK
const Stops=preload("res://scripts/roam/roadside.gd")
const STEPS:=[64,256,64,128,64]
const REACH:=[Vector4(33.,1280.,37.,392.),Vector4(43.,2180.,56.,558.),Vector4(56.,3530.,75.,899.),Vector4(67.,4850.,89.,1260.)]
var brush:=preload("res://scripts/roam/brush.gd").new()
var verge:=preload('res://scripts/roam/verge.gd').new()
var material:=ShaderMaterial.new()
var outcrop:=ShaderMaterial.new()
var silhouettes:=ShaderMaterial.new()
var occluders:=ShaderMaterial.new()
var types:Array[ArrayMesh]=[]
var scans:Array[ArrayMesh]=[]
var tree_line:=ArrayMesh.new()
var sun_bytes:PackedByteArray
var payload:PackedByteArray
var bins:=[{},{},{},{},{}]
var shadows:=true
# Keep each family independently resident. No whole-valley rebuild when
# the car has only crossed the next scrub or shadow refresh boundary.
var _resident:Array[Dictionary]=[{},{},{},{},{}]
var _centres:Array[Vector2]=[Vector2.INF,Vector2.INF,Vector2.INF,Vector2.INF,Vector2.INF]
var _next:=1
var spare:Array[MultiMeshInstance3D]=[]
var last:=Vector2.INF
var distances:Vector4
var rock_bands:Vector4
const STREAM_GUARD:=14.
var instances:=0
var live_count:=0

# Both circuits and free drive consume the same packed vertex streams.
# Keep materials, visibility and collision state local to each scene.
static func read_models(raw:PackedByteArray,count:int)->Array[Array]:
	var models:Array[Array]=[]
	if raw.size()<4 or raw.decode_u32(0)!=count:return []
	var i:=4
	for k in count:
		if i+8>raw.size():return []
		var n:=raw.decode_u32(i)
		var m:=raw.decode_u32(i+4)
		i+=8
		if i+n*40+m*4>raw.size() or not n or not m:return []
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=raw.slice(i,i+12*n).to_vector3_array()
		i+=12*n
		a[Mesh.ARRAY_NORMAL]=raw.slice(i,i+12*n).to_vector3_array()
		i+=12*n
		a[Mesh.ARRAY_TEX_UV]=raw.slice(i,i+8*n).to_vector2_array()
		i+=8*n
		a[Mesh.ARRAY_TEX_UV2]=raw.slice(i,i+8*n).to_vector2_array()
		i+=8*n
		a[Mesh.ARRAY_INDEX]=raw.slice(i,i+4*m).to_int32_array()
		i+=m*4
		models.append(a)
	if i!=raw.size():return []
	return models

# Keep a single skeleton from the trunk to the outermost sprays. Split the
# authored strips once at load time instead of cross-fading two differently
# curved copies of every branch. Together the two index lists reconstruct
# the original close tree exactly. The circuits still read the baked bank.
static func _canopy_layers(model:Array, species:int)->Array:
	var xyz:PackedVector3Array=model[Mesh.ARRAY_VERTEX]
	var tags:PackedVector2Array=model[Mesh.ARRAY_TEX_UV2]
	var indices:PackedInt32Array=model[Mesh.ARRAY_INDEX]
	var crown:=PackedInt32Array()
	var fine:=PackedInt32Array()
	var radius2:=0.
	var height:=0.
	for point in xyz:
		height=maxf(height,point.y)
		radius2=maxf(radius2,point.x*point.x+point.z*point.z)
	# nursery.py emits contiguous strips, with two triangles per quad.
	# Treat a whole folded fan or pipe as a unit, including its seam.
	var start:=0
	while start<indices.size():
		var vertex:=indices[start]
		var stride:=indices[start+2]-vertex
		var stop:=start+6
		while stop<indices.size() and indices[stop]==indices[stop-6]+2 and (indices[stop+2]-indices[stop])==stride:
			stop+=6
		var slot:=tags[vertex].x
		var detail:=false
		# Only folded fans have a four-vertex stride. Keep their framing
		# sprays, the crown top and the outermost tips at all ranges.
		if slot<1. and stride==4 and xyz[vertex].y<height*.84:
			var reach2:=0.
			for j in range(vertex,indices[stop-1]+1):
				var pt:=xyz[j]
				reach2=maxf(reach2,pt.x*pt.x+pt.z*pt.z)
			detail=reach2<radius2*(.49 if species<4 else .18)
		elif slot>=1. and not is_equal_approx(slot,floorf(slot)):
			# The stem and roots stay whole. Only fine twigs are optional.
			detail=xyz[vertex].distance_squared_to(xyz[vertex+2])<.0019
		if detail:fine.append_array(indices.slice(start,stop))
		else:crown.append_array(indices.slice(start,stop))
		start=stop
	var base:=model.duplicate()
	base[Mesh.ARRAY_INDEX]=crown
	var tips:=model.duplicate()
	tips[Mesh.ARRAY_INDEX]=fine
	return [base,tips]

func _meshes(raw:PackedByteArray,rock:=false)->bool:
	var models:=read_models(raw,24 if rock else 33)
	if models.is_empty():return false
	var bounds:=PackedVector2Array()
	for k in models.size():
		var mesh:=ArrayMesh.new()
		if not rock and k<8:
			var parts:=_canopy_layers(models[k],k)
			models[k]=parts[0]
			models[k+25]=parts[1]
		if rock:
			# The scan has three versions of each of eight shapes. UV2.x
			# selects the material, UV2.y is free for the geometry level.
			var tags:PackedVector2Array=models[k][Mesh.ARRAY_TEX_UV2]
			for v in tags.size():tags[v].y=float(k>>3)
			models[k][Mesh.ARRAY_TEX_UV2]=tags
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,models[k])
		if rock:
			mesh.surface_set_material(0,outcrop)
			scans.append(mesh)
			continue
		if k<8:
			var bb:=mesh.get_aabb()
			var radius:=maxf(maxf(absf(bb.position.x),absf(bb.position.z)),maxf(bb.end.x,bb.end.z))
			bounds.append(Vector2(radius+.248,bb.end.y+.19))
		if k==8:
			for mtl in [silhouettes,occluders]:mtl.set_shader_parameter("extent",bounds)
			mesh.custom_aabb=AABB(Vector3(-7.,-1.,-7.),Vector3(14.,25.,14.))
		mesh.surface_set_material(0,silhouettes if k==8 else material)
		types.append(mesh)
	return true

func _slender()->void:
	# Beyond 980 m the crossed mesh has already folded down to this
	# same two-triangle silhouette. Tile recycling is invisible.
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-1.,0.,0.),Vector3(1.,0.,0.),Vector3(1.,1.,0.),Vector3(-1.,1.,0.)])
	a[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	a[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	a[Mesh.ARRAY_TEX_UV2]=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	a[Mesh.ARRAY_INDEX]=PackedInt32Array([0,2,1,0,3,2])
	tree_line.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	tree_line.surface_set_material(0,silhouettes)
	tree_line.custom_aabb=AABB(Vector3(-7.,-24.,-7.),Vector3(14.,70.,14.))

# Cull baked low scrub on the new hardstanding once, before the first
# stream. Keep each block's starting offset and the original tree colliders.
func _clear_aprons(start:int,count:int,sites:Array)->int:
	var kept:=0
	for i in count:
		var b:=start+i*64
		var point:=Vector2(payload.decode_float(b+12),payload.decode_float(b+44))
		var hidden:=false
		for site:Dictionary in sites:
			var d:Vector2=point-site.at
			var extent:Vector2=site.extent
			if d.length_squared()>extent.length_squared():continue
			var local:=d.rotated(site.yaw).abs()
			if local.x<extent.x and local.y<extent.y:
				hidden=true
				break
		if hidden:continue
		if kept!=i:
			for k in range(0,64,4):payload.encode_u32(start+kept*64+k,payload.decode_u32(b+k))
		kept+=1
	return kept

# Retire only surveyed stems or individual stones under the new footings.
# The same X/Z cut retires the solid in the civil bake. Near, horizon,
# shadows and mirror crowns all use the same filtered transform blocks.
func _retire(start:int, count:int, removed:Dictionary)->int:
	var kept:=0
	for i in count:
		var b:=start+i*64
		var point:=Vector2(payload.decode_float(b+12),payload.decode_float(b+44))
		if removed.has(Vector2i((point*100.).round())):continue
		if kept!=i:
			for k in range(0,64,4):payload.encode_u32(start+kept*64+k,payload.decode_u32(b+k))
		kept+=1
	return kept

func _layout(aprons:Array,_terrain:Ground)->bool:
	var relocation:Dictionary={}
	for cut:Array in _terrain.field.yards.courts.plan.cut:
		if cut[0] not in ["stump","stone"]:continue
		var point:=Vector2(cut[1],cut[2])
		for step in [64,128,256]:
			var cell:=Vector2i(((point+Vector2.ONE*2048.)/step).floor())
			var index:=Vector3i(cell.x,step,cell.y)
			if not relocation.has(index):relocation[index]={}
			relocation[index][Vector2i((point*100.).round())]=true
	var clearings:Dictionary={}
	for site:Dictionary in Stops.clearings(aprons):
		var cell:=Vector2(site.at)+Vector2.ONE*Bounds.HALF
		var radius:=Vector2.ONE*Vector2(site.extent).length()
		var lo:=Vector2i(((cell-radius)/STEPS[2]).floor())
		var hi:=Vector2i(((cell+radius)/STEPS[2]).floor())
		for x in range(lo.x,hi.x+1):
			for z in range(lo.y,hi.y+1):
				var bin_id:=Vector2i(x,z)
				if not clearings.has(bin_id):clearings[bin_id]=[]
				clearings[bin_id].append(site)
	# Slots 22/23 in bank are replaced as one family. Reeds (19),
	# ground ferns (21), tree meshes and the hard collision bake are shared.
	add_child(brush)
	if not brush.build(_terrain,read_models(Bounds.bytes("brush_models"),108),clearings):return false
	if payload.size()<4:return false
	var count:=payload.decode_u32(0)
	var i:=4
	var b:=4+count*20
	if b>payload.size():return false
	for k in count:
		var species:=payload.decode_u32(i)
		var x:=payload.decode_float(i+4)
		var z:=payload.decode_float(i+8)
		var stride:=payload.decode_u32(i+12)
		var n:=payload.decode_u32(i+16)
		i+=20
		# Talus and small stones share the scrub's neighbourhood.
		var type_id:=2 if species>=28 and species<32 else mini(3,species/8)
		if species>=36 or (species>8 and species<16) or n<=0 or stride!=STEPS[type_id]:return false
		var set:Dictionary=bins[type_id]
		var key:=Vector2i(floori((x+2048.)/stride),floori((z+2048.)/stride))
		var keep:=n
		if b+64*n>payload.size():return false
		if type_id!=2:
			var group:=Vector3i(key.x,stride,key.y)
			if relocation.has(group):keep=_retire(b,n,relocation[group])
		if type_id==2 and clearings.has(key):
			keep=_clear_aprons(b,n,clearings[key])
		if species in [22,23]:keep=0
		if keep>0:
			if not set.has(key):set[key]=[]
			set[key].append(Vector3i(species,b,keep))
		b+=n*64
		instances+=keep
	if b!=payload.size():return false
	# Split shadow casters by 64 m plots. The 256 m profile tiles contain
	# thousands of unrelated trees in every near shadow cascade. Reuse
	# the exact near transforms and only provide a species in alpha.
	for key in bins[0]:
		var data:=PackedFloat32Array()
		for item:Vector3i in bins[0][key]:
			var block:=payload.slice(item.y,item.y+64*item.z).to_float32_array()
			for k in range(15,block.size(),16):block[k]=item.x/7.
			data.append_array(block)
		bins[4][key]=[Vector3i(36,sun_bytes.size(),data.size()>>4)]
		sun_bytes.append_array(data.to_byte_array())
	return true

func _grow(k:Vector3i,lod:int)->MultiMeshInstance3D:
	var plant:MultiMeshInstance3D
	if spare.is_empty():
		plant=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		plant.multimesh=mm
		plant.extra_cull_margin=1.1
		add_child(plant)
	else:plant=spare.pop_back()
	var asset:=plant.multimesh
	# RD recomputes bounds by synchronously reading the previous instance
	# buffer when a populated MultiMesh changes mesh. This slot was already
	# retired. Drop its instances before rebinding and upload the new cell
	# once, so only the incoming transforms contribute to its bounds.
	if asset.instance_count>0:asset.instance_count=0
	var rock:=(k.x>=32 and k.x<36) or (k.x>=24 and k.x<28)
	if k.x==36:asset.mesh=tree_line
	elif rock:
		asset.mesh=scans[(k.x-32 if k.x>=32 else k.x-20)+lod*8]
	elif k.x==8 and lod>2:asset.mesh=tree_line
	else:asset.mesh=types[k.x-7 if k.x>=16 else k.x]
	plant.extra_cull_margin=14. if rock else 1.1
	asset.instance_count=k.z
	asset.buffer=(sun_bytes if k.x==36 else payload).slice(k.y,k.y+k.z*64).to_float32_array()
	live_count+=k.z
	plant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if rock or k.x==19 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plant.layers=FINE_LEAVES if k.x<8 or (k.x>=28 and k.x<32) else 1
	plant.material_override=occluders if k.x==36 else null
	if k.x==36:plant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	plant.visible=true
	return plant

# Aggregate only trunks in the near circle. Sending every full branch
# from the square corner of a boundary cell cost more than a million
# triangles on the pass, even when the vertex shader collapsed them.
const UPDATE_M:=5.
var trunks:Array[MultiMeshInstance3D]=[]
var _trunk_rows:Array[PackedByteArray]=[]
var last_fine:=Vector2.INF
var tree_count:=0
var _low_clearance:Dictionary={}

# Only DRIVER_MASK sees these two layers. Reflections, skyline, collision
# and the shadow caster bank always keep the full circle. Cache the view
# wedge between repacks and check it *after* the camera has moved.
var _eye:=Vector2.INF
var _left:=Vector2.ZERO
var _right:=Vector2.ZERO
const TURN_GUARD:=.082
const EYE_GUARD:=4.
const CANOPY_RADIUS:=16. # Includes surveyed scale, leaning stems and wind.
const DETAIL_END:=38. # End of branch_mix at seed=1.

func cull_driver(world:Vector3, camera:Camera3D)->void:
	var p:=Vector2(world.x,world.z)
	var left:=Vector2.ZERO
	var right:=Vector2.ZERO
	var eye:=p
	if camera.is_current() and camera.projection==Camera3D.PROJECTION_PERSPECTIVE:
		var tr:=camera.get_camera_transform()
		eye=Vector2(tr.origin.x,tr.origin.z)
		var axis:=-Vector2(tr.basis.z.x,tr.basis.z.z).normalized()
		var side:=axis.orthogonal()
		var size:=camera.get_viewport().get_visible_rect().size
		var slope:=0.
		# Include every height, even the tops of trees rooted below a cliff.
		for corner in [Vector2.ZERO,Vector2(size.x,0.),size,Vector2(0.,size.y)]:
			var ray:=camera.project_ray_normal(corner)
			var v:=Vector2(ray.x,ray.z)
			if v.dot(axis)<=.01:
				slope=0.
				break
			slope=maxf(slope,absf(side.dot(v))/v.dot(axis))
		if slope>0.:
			left=(axis*slope+side).normalized()
			right=(axis*slope-side).normalized()
	if (p.distance_squared_to(last_fine)<=UPDATE_M*UPDATE_M
			and eye.distance_squared_to(_eye)<=EYE_GUARD*EYE_GUARD
			and left.distance_squared_to(_left)<=TURN_GUARD*TURN_GUARD
			and right.distance_squared_to(_right)<=TURN_GUARD*TURN_GUARD):
		return
	_trim(p,eye,left,right)

func _bind_trunks():
	_trunk_rows.resize(16)
	for i in 16:
		var obj:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=types[i if i<8 else i+17]
		obj.multimesh=mm
		obj.layers=FINE_LEAVES
		obj.extra_cull_margin=1.28
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trunks.append(obj)
		add_child(obj)

func _trim(p:Vector2,eye:=Vector2.ZERO,left:=Vector2.ZERO,right:=Vector2.ZERO):
	last_fine=p
	_eye=eye
	_left=left
	_right=right
	live_count-=tree_count
	tree_count=0
	var radius:=distances.x*1.073+UPDATE_M+.1
	var near2:=radius*radius
	var detail2:=pow(DETAIL_END+UPDATE_M+.1,2.)
	var guard:=CANOPY_RADIUS+EYE_GUARD+(radius+p.distance_to(eye))*TURN_GUARD
	var stride:float=STEPS[0]
	var cell:=(p+Vector2(2048.,2048.))/stride
	var pad:=Vector2.ONE*radius/stride
	var low:=Vector2i((cell-pad).floor())
	var high:=Vector2i((cell+pad).floor())
	var out:Array[PackedByteArray]=[]
	out.resize(16)
	var blocks:Dictionary=bins[0]
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var id:=Vector2i(x,z)
			if not blocks.has(id):continue
			for info:Vector3i in blocks[id]:
				for offset in range(info.y,info.y+info.z*64,64):
					var dx:=payload.decode_float(offset+12)-p.x
					var dz:=payload.decode_float(offset+44)-p.y
					var d2:=dx*dx+dz*dz
					if d2>near2:continue
					var delta:=Vector2(dx,dz)+p-eye
					if delta.dot(left)<-guard or delta.dot(right)<-guard:continue
					var row:=payload.slice(offset,offset+64)
					# A quarter-step tags overhanging boughs, never the trunk.
					var prune:=.25 if _low_clearance.has(Vector2i(roundi(dx+p.x),roundi(dz+p.y))) else 0.
					row.encode_float(60,prune)
					out[info.x].append_array(row)
					if d2<detail2:
						row.encode_float(60,1.-prune)
						out[info.x+8].append_array(row)
	var view:=get_viewport() if is_inside_tree() else null
	var temporal:=view!=null and preload("res://scripts/presentation/render_profile.gd").temporal(view)
	for i in 16:
		var obj:=trunks[i]
		var count:=out[i].size()>>6
		obj.visible=count>0
		if count==0:continue
		var mm:=obj.multimesh
		tree_count+=count
		if count==mm.visible_instance_count and out[i]==_trunk_rows[i]:continue
		# Every trim packs a different ordered set, not a series of moving
		# trees. In a temporal view a fresh allocation seeds both motion
		# buffers from this set. Reusing the old row as the previous pose
		# projects an unrelated tree (sometimes behind the camera).
		if temporal:
			if mm.instance_count==count:mm.instance_count=0
			mm.instance_count=count
		elif mm.instance_count<count:
			mm.instance_count=maxi(16,nearest_po2(count))
		_trunk_rows[i]=out[i]
		var padded:=out[i].to_float32_array()
		padded.resize(mm.instance_count*16)
		mm.buffer=padded
		mm.visible_instance_count=count
	live_count+=tree_count

var trace_stream:=preload("res://scripts/presentation/render_profile.gd").enabled("stream",false)
func _refresh(p:Vector2,family:int):
	var start:=Time.get_ticks_usec() if trace_stream else 0
	_centres[family]=p
	var active:Dictionary=_resident[family]
	var need:Dictionary={}
	var set:Dictionary={} if family==4 and not shadows else bins[family]
	var stride:float=STEPS[family]
	var radius:float=225. if family==4 else distances[family]+21.
	var cell:=(p+Vector2(2048.,2048.))/stride
	var pad:=5 if family==1 else 0
	var low:=Vector2i((cell-Vector2.ONE*radius/stride).floor()).max(-Vector2i.ONE*pad)
	var high:=Vector2i((cell+Vector2.ONE*radius/stride).floor()).min(Vector2i.ONE*(int(4096./stride)+pad))
	var limit:=radius*radius
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var tile:=Vector2i(x,z)
			if not set.has(tile):continue
			var d:=((cell-Vector2(tile)-Vector2(.5,.5)).abs()-Vector2(.5,.5)).max(Vector2.ZERO)*stride
			if d.length_squared()>limit:continue
			var band:=7 if family==4 else family
			# Hold finer meshes across reversals without delaying the upgrade.
			if family==1 and d.length_squared()>980.*980.:
				if d.length_squared()>1012.*1012. or not active.has(Vector3i(x,1,z)):band=6
			if family==3:
				# Keep both meshes only for plots intersecting a blend ring.
				# Include the maximum lag between two refreshes; the GPU
				# evaluates the actual rock, not the nearest plot corner.
				var closest:=d.length()-STREAM_GUARD
				var furthest:=((cell-Vector2(tile)-Vector2(.5,.5)).abs()+Vector2(.5,.5)).length()*stride+STREAM_GUARD
				if closest<rock_bands.y:need[Vector3i(x,3,z)]=set[tile]
				if closest<rock_bands.w and furthest>rock_bands.x:need[Vector3i(x,4,z)]=set[tile]
				if furthest>rock_bands.z:need[Vector3i(x,5,z)]=set[tile]
				continue
			need[Vector3i(x,band,z)]=set[tile]
	var collected:=Time.get_ticks_usec() if trace_stream else 0
	var old_n:=active.size()
	var spawned:=0
	var taken:=0
	for key:Vector3i in active.keys():
		if need.has(key):continue
		for plant:MultiMeshInstance3D in active[key]:
			live_count-=plant.multimesh.instance_count
			plant.hide()
			if spare.size()<96:spare.append(plant)
			else:plant.queue_free()
		active.erase(key)
		taken+=1
	var retired:=Time.get_ticks_usec() if trace_stream else 0
	for key:Vector3i in need:
		if active.has(key):continue
		var plants:Array[MultiMeshInstance3D]=[]
		for item:Vector3i in need[key]:
			var plant:=_grow(item,maxi(0,key.y-3))
			plants.append(plant)
		active[key]=plants
		spawned+=1
	if trace_stream:
		print("STREAM ",Vector2i(p)," old ",old_n," evict ",taken," add ",spawned," us ",collected-start," ",retired-collected," ",Time.get_ticks_usec()-retired)

var wind_targets:Array[ShaderMaterial]=[]
var bend_targets:Array[ShaderMaterial]=[]

func follow(world:Vector3,speed:=0.,defer_trunks:=false):
	var p:=Vector2(world.x,world.z)
	verge.follow(p)
	brush.follow(p,speed)
	for m in [material,silhouettes,occluders,outcrop]:m.set_shader_parameter("focus",p)
	# Stagger the four passes. Never let a centre lag by more than the
	# original 14 m, even on a long frame or when crossing several cells.
	var step2:=p.distance_squared_to(last)
	if step2>STREAM_GUARD*STREAM_GUARD:
		for family in range(1,5):_refresh(p,family)
		_next=1
		last=p
	else:
		if step2>=3.5*3.5:
			_refresh(p,_next)
			_next=1 if _next==4 else _next+1
			last=p
		for family in range(1,5):
			if p.distance_squared_to(_centres[family])>STREAM_GUARD*STREAM_GUARD:_refresh(p,family)
	if not defer_trunks and (_left!=Vector2.ZERO or p.distance_squared_to(last_fine)>UPDATE_M*UPDATE_M):_trim(p)

func configure(quality:String):
	var tier:=maxi(0,["low","medium","high","cinematic"].find(quality))
	verge.configure(quality)
	shadows=tier>0
	distances=REACH[tier]
	brush.configure(tier,float(Ground.RADII[tier]))
	rock_bands=Vector4(.85,1.27,2.77,3.55)*distances.x
	outcrop.set_shader_parameter("bands",rock_bands)
	for m in [material,silhouettes,occluders,outcrop]:
		m.set_shader_parameter("limits",distances)
		m.set_shader_parameter("grade",tier)
		m.set_shader_parameter("span",float(Ground.RADII[tier]))
	last=Vector2.INF
	last_fine=Vector2.INF

func build(ground:Ground,quality:String)->bool:
	name="Vegetation"
	material.shader=preload("res://scripts/roam/foliage.gdshader")
	ground.library.bind(material)
	ground.bind_tracks(material)
	material.set_shader_parameter("rut_width",Ground.EXTENT)
	outcrop.shader=preload("res://scripts/roam/outcrop.gdshader")
	ground.library.bind(outcrop)
	silhouettes.shader=preload("res://scripts/roam/crowns.gdshader")
	occluders.shader=preload("res://scripts/roam/tree_shadow.gdshader")
	for slot in ["habitat","history_map","grid_uv","relief_map","massif"]:
		for m in [material,silhouettes,occluders,outcrop]:m.set_shader_parameter(slot,ground._textures[slot])
	for label in ["needles","copse"]:
		var w:=3072 if label=="needles" else 2048
		var raw:=Grid.unpack(label,2048*w*4)
		if raw.size()!=2048*w*4:return false
		var tex:=Image.create_from_data(w,2048,false,Image.FORMAT_RGBA8,raw)
		tex.generate_mipmaps()
		var page:=ImageTexture.create_from_image(tex)
		if label=="copse":
			silhouettes.set_shader_parameter("profile",page)
		else:material.set_shader_parameter(label,page)
	var source:=Grid.unpack("silva",128*192*384)
	if source.size()!=128*192*384:return false
	var layers:Array[Image]=[]
	for i in 128:
		var frame:=Image.create_from_data(192,384,false,Image.FORMAT_R8,source.slice(192*384*i,192*384*(i+1)))
		frame.generate_mipmaps()
		layers.append(frame)
	var cast:=Texture2DArray.new()
	if cast.create_from_images(layers)!=OK:return false
	occluders.set_shader_parameter("silhouette",cast)
	add_child(verge)
	verge.build(ground,material.get_shader_parameter("needles"),quality)
	# Retain the taller stems in reflections. Only near grass filaments
	# and the pebble field fall below the secondary view's sampling rate.
	verge.fields[0].layers=FINE_LEAVES
	verge.fields[2].layers=FINE_LEAVES
	verge.fields[3].layers=FINE_LEAVES
	bend_targets=[material,verge.paints[0],verge.paints[1],verge.paints[3]]
	wind_targets=[material,silhouettes,occluders,verge.paints[0],verge.paints[1],verge.paints[3]]
	_slender()
	payload=Bounds.bytes("bank")
	if not _meshes(Bounds.bytes("plants")) or not _meshes(Bounds.bytes("schist"),true) or not _layout(ground.field.yards.premises.clearings,ground):return false
	for paint in [brush.wood,brush.foliage]:
		bend_targets.append(paint)
		wind_targets.append(paint)
	configure(quality)
	_low_clearance=ground.low_clearance
	_bind_trunks()
	return true
