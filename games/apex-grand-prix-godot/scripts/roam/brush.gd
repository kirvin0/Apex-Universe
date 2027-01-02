extends Node3D
## Spatially indexed, soft vegetation. No collision shapes and no scene logic
## per plant. Old and new banks use the same metre grid. The placement bake
## owns woody roots, Meadow owns wheel impressions, WakeField owns air.
const Bounds=preload("res://scripts/roam/obstacles.gd")
const Wake=preload("res://scripts/presentation/wake_field.gd")
const Forms=preload("res://scripts/roam/brush_pressure.gd")
const FORMS:=18
const PAGE:=32.
const SCALE:=[.66,.79,.91,1.]
const RANGES:=[67.,88.,106.,128.]
const REFRESH_M:=2.8
const TALL:=1.5
const EDGES:=Vector4(7.1,3.1,18.,8.6)
const FADE_M:=Vector2(4.5,7.5)
var foliage:=ShaderMaterial.new()
var wood:=ShaderMaterial.new()
var brushes:Array[ArrayMesh]=[]
var bank:PackedByteArray
var bins:Dictionary={}
var ground
var pressure:=Forms.new()
var last:=Vector2.INF
var active:Dictionary={}
var spare:Array[MultiMeshInstance3D]=[]
var levels:Dictionary={}
var quality:=3
var live_count:=0
var refresh_us:=0
var motion_us:=0
var span:=128.
var previous_batch:Dictionary={}
var uploads:=0

# Middle and distant surfaces share one draw per family in every camera.
# The high bit of the species tag marks wood. Material response, branch UVs
# and normals are unchanged; close-ups keep two independent materials.
static func joint_surface(stems:Array,leaves:Array)->Array:
	var surface:=stems.duplicate(true)
	var tag:PackedVector2Array=surface[Mesh.ARRAY_TEX_UV2]
	for i in tag.size():tag[i].x+=8.
	surface[Mesh.ARRAY_TEX_UV2]=tag
	var start:int=stems[Mesh.ARRAY_VERTEX].size()
	for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		surface[channel].append_array(leaves[channel])
	var indices:PackedInt32Array=leaves[Mesh.ARRAY_INDEX].duplicate()
	for i in indices.size():indices[i]+=start
	surface[Mesh.ARRAY_INDEX].append_array(indices)
	return surface

func build(terrain,models:Array[Array],clearings:Dictionary)->bool:
	name="Shrubland"
	if models.size()!=108:return false
	ground=terrain.field
	var raw:=Bounds.bytes("brush_sprays")
	if raw.size()!=11184812:return false
	var sheet:=ImageTexture.create_from_image(Image.create_from_data(1024,2048,true,Image.FORMAT_RGBA8,raw))
	for mat in [wood,foliage]:
		mat.shader=preload("res://scripts/roam/brush.gdshader")
		mat.set_shader_parameter("bark",mat==wood)
		mat.set_shader_parameter("sprays",sheet)
		mat.set_shader_parameter("canes",pressure.texture)
		for slot in ["habitat","history_map","grid_uv","relief_map","massif"]:
			mat.set_shader_parameter(slot,terrain._textures[slot])
	for i in 54:
		var mesh:=ArrayMesh.new()
		if i<FORMS:
			for j in 2:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,models[2*i+j])
				mesh.surface_set_material(j,wood if j==0 else foliage)
		else:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,joint_surface(models[2*i],models[2*i+1]))
			mesh.surface_set_material(0,foliage)
		brushes.append(mesh)
	bank=Bounds.bytes("brush_bank")
	if bank.size()<4:return false
	var count:=bank.decode_u32(0)
	var offset:=4+count*8
	if offset>bank.size():return false
	for i in count:
		var key:=bank.decode_u32(4+i*8)
		var n:=bank.decode_u32(8+i*8)
		var tile:=key/FORMS
		if tile>=128*128 or offset+n*64>bank.size():return false
		var cell:=Vector2i((tile%128)>>1,tile>>8)
		var kept:=0
		if clearings.has(cell):
			for j in n:
				var pos:=offset+j*64
				var p:=Vector2(bank.decode_float(pos+12),bank.decode_float(pos+44))
				var valid:=true
				for site:Dictionary in clearings[cell]:
					var q:Vector2=(p-Vector2(site.at)).rotated(site.yaw).abs()
					if q.x<site.extent.x+.4 and q.y<site.extent.y+.4:
						valid=false
						break
				if not valid:continue
				if kept<j:
					for k in range(0,64,4):bank.encode_u32(offset+64*kept+k,bank.decode_u32(pos+k))
				kept+=1
		else:kept=n
		if kept:
			# One bilinear sample of the final field per admitted site, never
			# again during high speed streaming or camera changes.
			for b in range(offset,offset+kept*64,64):
				var root:=Vector2(bank.decode_float(b+12),bank.decode_float(b+44))
				bank.encode_float(b+28,ground.field_height(root)-.022)
			if not bins.has(tile):bins[tile]=[]
			bins[tile].append(Vector3i(key%FORMS,offset,kept))
		offset+=n*64
	return bank.size()==offset

func configure(tier:int,limit:float):
	quality=tier
	span=RANGES[tier]
	var scale:float=SCALE[tier]
	for mat in [wood,foliage]:
		mat.set_shader_parameter("span",limit)
		mat.set_shader_parameter("end_m",span)
		mat.set_shader_parameter("lod_edges",EDGES*scale)
		mat.set_shader_parameter("lod_fade",Vector3(TALL,FADE_M.x*scale,FADE_M.y*scale))
	last=Vector2.INF
	previous_batch.clear()

func _batch(id:int,data:PackedByteArray,temporal:bool)->void:
	var obj:MultiMeshInstance3D=active.get(id)
	if not obj:
		if spare.is_empty():
			obj=MultiMeshInstance3D.new()
			obj.multimesh=MultiMesh.new()
			obj.multimesh.transform_format=MultiMesh.TRANSFORM_3D
			obj.multimesh.use_custom_data=true
			obj.extra_cull_margin=2.65
			add_child(obj)
		else:obj=spare.pop_back()
		active[id]=obj
	if previous_batch.has(id) and previous_batch[id]==data:return
	previous_batch[id]=data
	uploads+=1
	var slot:=id%54
	var mm:=obj.multimesh
	var count:=data.size()>>6
	# Submit an exact buffer. Changing visible_instance_count after a full
	# upload produced 10-18 ms stalls on the RX 590 during cockpit updates.
	if mm.mesh!=brushes[slot]:
		mm.instance_count=0
		mm.mesh=brushes[slot]
	# A repack may replace an old plant with a different one in the same
	# row. Do not feed that unrelated pose to temporal reconstruction.
	if temporal and mm.instance_count==count:mm.instance_count=0
	if count and mm.instance_count!=count:mm.instance_count=count
	mm.buffer=data.to_float32_array()
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if quality>0 and slot<36 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.visible=true

func follow(p:Vector2,speed:float):
	if brushes.is_empty():return
	for m in [wood,foliage]:m.set_shader_parameter("focus",p)
	if p.distance_squared_to(last)<REFRESH_M*REFRESH_M:return
	var begin:=Time.get_ticks_usec()
	var reach:=span+4.
	var lo:=Vector2i(((p+Vector2.ONE*(2048.-reach))/PAGE).floor()).max(Vector2i.ZERO)
	var hi:=Vector2i(((p+Vector2.ONE*(2048.+reach))/PAGE).floor()).min(Vector2i(127,127))
	var groups:Dictionary={}
	var next:Dictionary={}
	var scale:float=SCALE[quality]
	var ahead:=clampf(speed*.072,0.,3.1)
	live_count=0
	pressure.begin(p,p.distance_squared_to(last)>400.)
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var tile:=x+z*128
			if not bins.has(tile):continue
			var delta:Vector2=((Vector2(x,z)+Vector2(.5,.5))*PAGE-Vector2(2048.,2048.)-p).abs()
			var closest:float=(delta-Vector2(16.,16.)).max(Vector2.ZERO).length_squared()
			if closest>reach*reach:continue
			var whole:=closest>46.*46.
			for info:Vector3i in bins[tile]:
				if whole:
					var cluster:=info.x+36+54*(1+(x>>2)+(z>>2)*32)
					if not groups.has(cluster):groups[cluster]=PackedByteArray()
					groups[cluster].append_array(bank.slice(info.y,info.y+info.z*64))
					live_count+=info.z
					continue
				for b in range(info.y,info.y+info.z*64,64):
					var root:=Vector2(bank.decode_float(b+12),bank.decode_float(b+44))
					var d2:=root.distance_squared_to(p)
					if d2>reach*reach:continue
					var h:=bank.decode_float(b+20)
					var near:float=(EDGES.x+h*EDGES.y)*scale
					var mid:float=(EDGES.z+h*EDGES.w)*scale
					var first:int
					var final:int
					if h>=TALL:
						# Let the shader switch each shoot continuously. Include
						# both meshes only where the next 2.8 m can touch a fade.
						var d:=sqrt(d2)
						first=0 if d<near+REFRESH_M else (1 if d<mid+REFRESH_M else 2)
						final=2 if d>mid-FADE_M.y*scale-REFRESH_M else (1 if d>near-FADE_M.x*scale-REFRESH_M else 0)
					else:
						var old:int=levels.get(b,-1)
						near+=ahead+(2.6 if old==0 else .0)
						mid+=ahead+(5. if old==1 else .0)
						first=0 if d2<near*near else (1 if d2<mid*mid else 2)
						final=first
						next[b]=first
					var row:=bank.slice(b,b+64)
					var y:=row.decode_float(28)+.022
					if d2<225.:
						var index:=pressure.retain(b,root,h,y,info.x/3)
						row.encode_float(60,(index+.5)/128. if index>=0 else 0.)
					for tier in range(first,final+1):
						# Preserve the distant 128 m regions and the same pressure
						# slot across both draws, including the driver's mirrors.
						var id:=info.x+tier*FORMS
						if tier==2:id+=54*(1+(x>>2)+(z>>2)*32)
						if not groups.has(id):groups[id]=PackedByteArray()
						groups[id].append_array(row)
					live_count+=1
	pressure.finish()
	for id in active.keys():
		if not groups.has(id):
			active[id].visible=false
			spare.append(active[id])
			active.erase(id)
			previous_batch.erase(id)
	var view:=get_viewport() if is_inside_tree() else null
	var temporal:=view!=null and preload("res://scripts/presentation/render_profile.gd").temporal(view)
	for id in groups:_batch(id,groups[id],temporal)
	levels=next
	last=p
	refresh_us=Time.get_ticks_usec()-begin

func present(air:Wake):
	if not air or brushes.is_empty():return
	var start:=Time.get_ticks_usec()
	pressure.step(air)
	motion_us=Time.get_ticks_usec()-start
