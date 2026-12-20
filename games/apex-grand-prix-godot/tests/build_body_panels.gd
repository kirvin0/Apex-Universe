extends SceneTree
## Offline. Run with godot --headless --path <game> --script res://tests/build_body_panels.gd
## Rebuild only after changing a shell. No vertex readbacks or topology work during play.
const Assets=preload("res://assets/native_assets.gd")
const Coach=preload("res://scripts/presentation/coachwork.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Hull=preload("res://scripts/driving/physics/shell.gd")
var v:PackedVector3Array
var n:PackedVector3Array
var uv:PackedVector2Array
var index:PackedInt32Array
var canonical:PackedInt32Array
var ids:Dictionary
var edge_counts:Dictionary
var mids:Dictionary
var dist:PackedFloat32Array
var limits:PackedFloat32Array
var frame:Transform3D
var shape:Array
var geometry:Dictionary
var pitch:float
var failed:=false
# Static lamp inserts and separate painted stripes share a rigid border with
# the stamping. Voxelise only the actual triangles, never their combined AABB.
var fixtures:Dictionary
var rims:Dictionary
const CELL:=.025
func map_fittings(model:Node3D):
	fixtures={}
	for item:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not item.mesh or not item.is_visible_in_tree():continue
		var m:=Geometry._relative(item,model)
		for j in item.mesh.get_surface_count():
			var mat:=item.get_active_material(j)
			if not mat:continue
			var title:=mat.resource_name.to_lower()
			var selected:=false
			for word in ["livery","pearl","ivory","chalk","lime","acid","decal","led","emitter","filament","indicator","badge","number","plate"]:
				if title.contains(word):
					selected=true
					break
			if not selected:continue
			var src:=item.mesh.surface_get_arrays(j)
			var points:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=src[Mesh.ARRAY_INDEX] if src[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			for k in range(0,indices.size(),3):
				var a:=m*points[indices[k]]
				var b:=m*points[indices[k+1]]
				var c:=m*points[indices[k+2]]
				if minf(a.y,minf(b.y,c.y))>.96:continue
				var steps:=maxi(1,ceili(maxf(a.distance_to(b),a.distance_to(c))/(CELL*.66)))
				for i in steps+1:
					var f:=i/float(steps)
					var left:=b.lerp(a,f)
					var right:=c.lerp(a,f)
					var length:=maxi(1,ceili(left.distance_to(right)/(CELL*.66)))
					for u in length+1:
						var point:=left.lerp(right,u/float(length))
						fixtures[Vector3i((point/CELL).round())]=true

func fixed_at(point:Vector3)->bool:
	var centre:=Vector3i((point/CELL).round())
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				if fixtures.has(centre+Vector3i(x,y,z)):return true
	return false

# Short inward returns close single-sided sheet edges without modifying the
# exterior silhouette. Average the inset at coincident corners of UV islands.
func hem(weights:PackedColorArray,compact:bool):
	var axes:Dictionary={}
	for i in v.size():
		var j:=canonical[i]
		if dist[j]==0.:axes[j]=axes.get(j,Vector3.ZERO)+n[i]
	var thickness:=clampf(float(shape[2])*.009,.0075,.011)
	for edge:Vector2i in rims.values():
		var a:=edge.x
		var b:=edge.y
		var along:=v[b]-v[a]
		if along.length_squared()<.000036:continue
		var top:Vector3=frame*((v[b]+v[a])*.5)
		if absf(top.x)<float(shape[2])*.56 and absf(top.z)<1.65:continue
		var na:Vector3=axes[canonical[a]].normalized()
		var nb:Vector3=axes[canonical[b]].normalized()
		if na.dot(n[a])<.15:na=n[a]
		if nb.dot(n[b])<.15:nb=n[b]
		var normal:=(na+nb).normalized()
		var wall:=along.cross(normal).normalized()
		if wall.length_squared()<.5:continue
		var cursor:=v.size()
		for level in ([0.,1.] if compact else [0.,.26,1.]):
			for point:int in [a,b]:
				var axis:=na if point==a else nb
				v.append(v[point]-axis*(thickness*float(level)))
				n.append((wall.lerp(axis,.58 if level==0. else .03)).normalized())
				if uv.size():uv.append(uv[point])
				weights.append(Color(0.,0.,float(level),1.))
			if level!=0.:
				index.append_array(PackedInt32Array([cursor+1,cursor,cursor+2,cursor+1,cursor+2,cursor+3]))
				cursor+=2


func _initialize():
	call_deferred("_build")

func _build():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/coachwork"))
	for spec in catalog.cars:
		if OS.get_cmdline_user_args().size() and not spec.id in OS.get_cmdline_user_args():continue
		for small in [false,true]:
			var id:String=spec.id
			var file:="res://assets/cars/"+id+("-race" if small else "-player")+".glb"
			var car:Node3D=load(file).instantiate()
			root.add_child(car)
			Assets.apply_source_visibility(car)
			Coach.fit(car,id,false,not small,"cinematic")
			var model:=Geometry._contract_node(car)
			if not model:model=car
			geometry=Geometry.resolve(model,spec)
			shape=Hull.HULLS[id]
			map_fittings(model)
			var found:=0
			for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
				if not Coach.is_skin(part):continue
				found+=1
				frame=Geometry._relative(part,model)
				prepare(part.mesh,Coach.path(id,small),small)
			if found!=1:
				push_error("Expected one main skin for "+file+" found "+str(found))
				failed=true
			car.free()
	quit(1 if failed else 0)

func id_for(pos:Vector3)->int:
	var loc:=Vector3i((pos*4000.).round())
	if not ids.has(loc):ids[loc]=ids.size()
	return ids[loc]

func edge_key(a:int,b:int)->int:
	return (mini(a,b)<<32)|maxi(a,b)

func count_edge(a:int,b:int):
	var key:=edge_key(canonical[a],canonical[b])
	edge_counts[key]=edge_counts.get(key,0)+1
	if edge_counts[key]==1:rims[key]=Vector2i(a,b)
	else:rims.erase(key)

func split(a:int,b:int)->int:
	var key:=edge_key(a,b)
	if mids.has(key):return mids[key]
	var result:=v.size()
	var p:=(v[a]+v[b])*.5
	var norm:=(n[a]+n[b]).normalized()
	v.append(p)
	n.append(norm if norm.length_squared()>.5 else n[a])
	if not uv.is_empty():uv.append((uv[a]+uv[b])*.5)
	canonical.append(id_for(p))
	mids[key]=result
	return result

# Longest-edge bisection. The same cut is made on both incident faces,
# including mirrored UV duplicates, without smoothing a stamped crease away.
func refine(a:int,b:int,c:int,depth:int):
	var ab:=v[a].distance_squared_to(v[b])
	var bc:=v[b].distance_squared_to(v[c])
	var ac:=v[c].distance_squared_to(v[a])
	if maxf(ab,maxf(bc,ac))<=pitch or depth>14:
		index.append(a)
		index.append(b)
		index.append(c)
		count_edge(a,b)
		count_edge(b,c)
		count_edge(a,c)
		return
	if bc>ab and bc>=ac:
		var old:=a
		a=b
		b=c
		c=old
	elif ac>ab:
		var old:=a
		a=c
		c=b
		b=old
	var mid:=split(a,b)
	refine(a,mid,c,depth+1)
	refine(mid,b,c,depth+1)

func clearance(pos:Vector3)->float:
	var x:=absf(pos.x)
	var end:float=shape[1] if pos.z>0 else shape[0]
	var outer:=maxf(x/float(shape[2]),absf(pos.z)/end)
	# Lock the cowl, lights above the belt, roof, structural sill and cabin.
	var h:=minf(float(shape[3])*.716,.93)
	var flex:=smoothstep(.72,.93,outer)*smoothstep(.13,.25,pos.y)*(1.-smoothstep(h-.115,h,pos.y))
	for z:float in geometry.axles_z:
		var radius:=float(geometry.wheel_radius)
		var d:=Vector2(pos.z-z,pos.y-radius).length()
		if x>float(shape[2])*.63:
			flex*=smoothstep(radius+.058,radius+.165,d)
	return flex

func relax(a:int,b:int):
	var x:=canonical[a]
	var y:=canonical[b]
	var length:=v[a].distance_to(v[b])
	dist[x]=minf(dist[x],dist[y]+length)
	dist[y]=minf(dist[y],dist[x]+length)

func prepare(mesh:Mesh,file:String,small:bool):
	var src:=mesh.surface_get_arrays(0)
	v=src[Mesh.ARRAY_VERTEX].duplicate()
	n=src[Mesh.ARRAY_NORMAL].duplicate()
	uv=src[Mesh.ARRAY_TEX_UV].duplicate() if src[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
	var idx:PackedInt32Array=src[Mesh.ARRAY_INDEX]
	index=PackedInt32Array()
	canonical=PackedInt32Array()
	mids={}
	ids={}
	edge_counts={}
	rims={}
	pitch=pow(.143 if small else .078,2)
	for pos in v:canonical.append(id_for(pos))
	for k in range(0,idx.size(),3):
		refine(idx[k],idx[k+1],idx[k+2],0)
	dist.resize(ids.size())
	dist.fill(.12)
	limits.resize(ids.size())
	limits.fill(1.)
	for key:int in edge_counts:
		if edge_counts[key]!=2:
			dist[key>>32]=0.
			dist[key&0xffffffff]=0.
	# Clamp both sides of any coincident UV split to the same displacement.
	for i in v.size():
		var j:=canonical[i]
		var coord:=frame*v[i]
		limits[j]=minf(limits[j],clearance(coord))
		if limits[j]>.001 and fixed_at(coord):dist[j]=0.
	for step in 3:
		for k in range(0,index.size(),3):
			relax(index[k],index[k+1])
			relax(index[k+1],index[k+2])
			relax(index[k],index[k+2])
	var weights:=PackedColorArray()
	var flexible:=0
	var pinned:=0
	for i in v.size():
		var j:=canonical[i]
		var flex:=limits[j]*smoothstep(.004,.071,dist[j])
		if flex>.25:flexible+=1
		if dist[j]<=0.:pinned+=1
		weights.append(Color(flex,smoothstep(0.,.036,dist[j]),0.,1.))
	if flexible<32 or index.is_empty():
		push_error("Not enough supported vertices "+file)
		failed=true
		return
	var face_count:=v.size()
	hem(weights,small)
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_COLOR]=weights
	if uv.size():arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=index
	var panel:=ArrayMesh.new()
	panel.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	panel.set_meta(&"folded_edges",v.size()-face_count)
	panel.set_meta(&"source_count",mesh.surface_get_array_len(0))
	panel.set_meta(&"source_box",mesh.get_aabb())
	panel.set_meta(&"source_indices",idx.size())
	var error:=ResourceSaver.save(panel,file,ResourceSaver.FLAG_COMPRESS)
	print(file," base ",src[0].size()," ready ",v.size()," flexible ",flexible," border ",pinned," indices ",index.size()," save ",error)
	if error!=OK:failed=true
