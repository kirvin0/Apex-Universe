extends SceneTree
## The sliding lattice may change submission order, never occupied world cells.
const Verge=preload("res://scripts/roam/verge.gd")
const Ground=preload("res://scripts/roam/terrain.gd")
var errors:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		if errors<6:push_error(what)
		errors+=1

func _initialize():
	call_deferred("_test")

func _volumes():
	var source=preload("res://scripts/roam/volume_atlas.gd")
	var scene=source.Volumes.instantiate()
	var points:=PackedVector4Array()
	var half:=PackedVector4Array()
	for probe:ReflectionProbe in scene.get_children():
		var p:=probe.position
		var b:=probe.size*.5
		points.append(Vector4(p.x,p.y,p.z,0.))
		half.append(Vector4(b.x,b.y,b.z,0.))
	scene.free()
	var cells:PackedVector4Array=source.index_volumes(points,half)
	var touched:=0
	var max_span:=0
	for z in 16:
		for x in 16:
			var code:=int(cells[z*4+x/4][x%4])
			var cell:=Rect2(Vector2(x*256-2048,z*256-2048),Vector2.ONE*256.)
			var active:=false
			for i in points.size():
				var p:=Vector2(points[i].x,points[i].z)
				var e:=Vector2(half[i].x,half[i].z)
				if cell.intersects(Rect2(p-e,e*2.),true):
					active=true
					check(code/32<=i and i<code%32,"Reflection volume lost at cell boundary")
			check(active==(code!=0),"Incorrect empty cell")
			if code>0:touched+=1
			max_span=maxi(max_span,code%32-code/32)
	check(points.size()==16 and touched>0 and touched<128,"Invalid volume distribution")
	print("Valley reflection grid ",touched," of 256 occupied, largest range ",max_span)

func _streaming():
	var profile=preload("res://scripts/presentation/render_profile.gd")
	var item:=MeshInstance3D.new()
	profile.soften_distance(item,12.)
	check(item.visibility_range_end==0.,"No distance limit on landmarks")
	item.visibility_range_end=140.
	profile.soften_distance(item,12.)
	profile.soften_distance(item,12.)
	check(item.visibility_range_end-item.visibility_range_end_margin==140.,"No early fade or cumulative range change")
	check((item.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF)==profile.forward(),"Renderer supports fading")
	var proxy:=MeshInstance3D.new()
	item.visibility_range_end=155.
	item.visibility_range_end_margin=0.
	proxy.visibility_range_begin=155.
	proxy.visibility_range_end=670.
	for pass_index in 2:
		profile.soften_scenery(item)
		profile.soften_scenery(proxy)
	check(item.visibility_range_end==155. and proxy.visibility_range_begin==155. and proxy.visibility_range_end==670.,"Keep authored swap distances when reapplied")
	check(item.visibility_range_end_margin==proxy.visibility_range_begin_margin,"Paired LOD bands match")
	check((proxy.visibility_range_begin_margin>0.)==profile.forward(),"No unsupported visibility fade on Compatibility")
	check((proxy.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF)==profile.forward(),"Incoming and outgoing scenery share the supported fade")
	proxy.free()
	item.free()
	var forest:=preload("res://scripts/roam/forest.gd").new()
	forest.configure("high")

	for k in 130:
		var pos:=Vector3(k*.95,0.,cos(k*.38)*6.)
		if k>95:pos.x+=900.
		forest.last_fine=Vector2(pos.x,pos.z)
		forest.follow(pos)
		for family in range(1,5):
			check(forest._centres[family].distance_to(Vector2(pos.x,pos.z))<=14.001,"No stale plots even after teleport")
	forest.verge.free()
	forest.brush.free()
	forest.free()

func _scans():
	# One real plot size, three mesh slots. Move in both directions across
	# each blend ring, including motion since the last streamed position.
	var forest:=preload("res://scripts/roam/forest.gd").new()
	forest.bins[3][Vector2i(16,16)]=[Vector3i(32,0,1)]
	forest.payload=PackedFloat32Array([1.,0.,0.,12., 0.,1.,0.,0., 0.,0.,1.,64., 1.,1.,1.,1.]).to_byte_array()
	for i in 24:forest.scans.append(ArrayMesh.new())
	for quality in ["low","medium","high","cinematic"]:
		forest.configure(quality)
		var b:=forest.rock_bands
		for distance in range(0,320,8):
			forest._refresh(Vector2(-distance,64.),3)
			var active:Dictionary=forest._resident[3]
			for offset in [-14.,14.]:
				var d:float=absf(distance+12.+offset)
				check(d>=b.y or active.has(Vector3i(16,3,16)),"High rock must remain during handoff")
				check(d<=b.x or d>=b.w or active.has(Vector3i(16,4,16)),"Middle rock must span both bands")
				check(d<=b.z or active.has(Vector3i(16,5,16)),"Low rock must already be resident")
		check(not forest._resident[3].has(Vector3i(16,3,16)),"Retire expensive scans beyond the band")
	forest.verge.free()
	forest.brush.free()
	forest.free()

func _triangles(ids:PackedInt32Array)->PackedInt64Array:
	var keys:=PackedInt64Array()
	for i in range(0,ids.size(),3):
		keys.append((ids[i]<<32)|(ids[i+1]<<16)|ids[i+2])
	keys.sort()
	return keys

func _trees():
	const Forest=preload("res://scripts/roam/forest.gd")
	var forest:=Forest.new()
	var models:=Forest.read_models(Forest.Bounds.bytes("plants"),33)
	for species in 8:
		var model:Array=models[species]
		var layers:=Forest._canopy_layers(model,species)
		var merged:=PackedInt32Array()
		var original:PackedInt32Array=model[Mesh.ARRAY_INDEX]
		for part:Array in layers:
			var ids:PackedInt32Array=part[Mesh.ARRAY_INDEX]
			check(ids.size()>0 and ids.size()%6==0,"Invalid tree layer")
			merged.append_array(ids)
		check(_triangles(merged)==_triangles(original),"A close tree must keep every authored triangle exactly once")
		var tags:PackedVector2Array=model[Mesh.ARRAY_TEX_UV2]
		var stem_ok:=true
		for i in layers[1][Mesh.ARRAY_INDEX]:
			if tags[i].x>=1. and is_equal_approx(tags[i].x,floorf(tags[i].x)):stem_ok=false
		check(stem_ok,"The trunk must never switch with the fine branches")
	# Ring of stems. Reusing the previous draw for a small turn must be as
	# safe as a complete refresh on a reverse view or a fast camera cut.
	root.add_child(forest)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	for i in 33:forest.types.append(ArrayMesh.new())
	forest._bind_trunks()
	var positions:=PackedVector3Array()
	for i in 72:
		var p:=Vector3(0.,0.,-50.).rotated(Vector3.UP,i*TAU/72.)
		var key:=Vector2i(((Vector2(p.x,p.z)+Vector2.ONE*2048.)/64.).floor())
		if not forest.bins[0].has(key):forest.bins[0][key]=[]
		forest.bins[0][key].append(Vector3i(0,forest.payload.size(),1))
		forest.payload.append_array(PackedFloat32Array([1.,0.,0.,p.x,0.,1.,0.,0.,0.,0.,1.,p.z,1.,1.,1.,0.]).to_byte_array())
		positions.append(p)
	forest.configure("high")
	for angle in [0.,.07,1.43,PI,PI-.07,-1.7]:
		camera.rotation=Vector3(-.14,angle,.0)
		camera.position=Vector3(sin(angle)*2.,2.,cos(angle)*2.)
		forest.cull_driver(Vector3.ZERO,camera)
		var submitted:=forest._trunk_rows[0].to_float32_array()
		check(submitted.size()<positions.size()*16,"Back of forest should be culled")
		for p in positions:
			var drawn:=false
			for i in range(0,submitted.size(),16):
				if Vector2(submitted[i+3],submitted[i+11]).distance_to(Vector2(p.x,p.z))<.001:drawn=true
			if drawn:continue
			for side in [-12.,0.,12.]:
				var tip:Vector3=p+camera.basis.x*side
				check(not camera.is_position_in_frustum(tip+Vector3.UP*9.),"Crown missing at edge of view")
	camera.rotation=Vector3(-1.54,0.,0.)
	forest.cull_driver(Vector3.ZERO,camera)
	check(forest.tree_count==positions.size(),"Overhead view restores 360 degree coverage")
	camera.free()
	forest.verge.free()
	forest.brush.free()
	forest.free()

func _test():
	_trees()
	_scans()
	_streaming()
	_volumes()
	var verge:=Verge.new()
	root.add_child(verge)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	for i in 4:
		var obj:=MultiMeshInstance3D.new()
		obj.multimesh=MultiMesh.new()
		obj.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		obj.multimesh.mesh=QuadMesh.new()
		verge.add_child(obj)
		verge.fields.append(obj)
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://scripts/roam/verge.gdshader")
		verge.paints.append(mat)
	var reductions:=0
	for quality in ["cinematic","low","medium","high"]:
		verge.configure(quality)
		for heading in [0.,1.4,1.411,2.7,3.8,5.1]:
			var p:=Vector2(-1260.03+heading*.5,482.50-heading)
			verge.follow(p)
			camera.fov=65. if heading<2. else 82.
			camera.rotation=Vector3(-.11,heading,.04)
			camera.position=verge.position+Vector3.UP*2.+camera.basis.z*5.
			verge.cull_driver(camera)
			check(not verge.paints[1].get_shader_parameter("tiled"),"Mirror field cropped")
			for i in [0,2,3]:
				var mm:MultiMesh=verge.fields[i].multimesh
				if mm.visible_instance_count==-1 or not mm.instance_count:continue
				reductions+=1
				var n:=verge._flanks[i]
				var pitch:float=Verge.PITCH[i]
				var pitch_origin:=(p/pitch).floor()-Vector2.ONE*float(n/2)
				var kept:={}
				var list:PackedVector2Array=verge.paints[i].get_shader_parameter("origins")
				var area:=Verge.BLOCK*Verge.BLOCK
				check(mm.visible_instance_count%area==0 and mm.visible_instance_count<mm.instance_count,"Partial block")
				for k in range(mm.visible_instance_count/area):
					kept[Vector2i(list[k])]=true
				check(kept.size()*area==mm.visible_instance_count,"Duplicated tile")
				var misses:=0
				for z in range(0,n,3):
					for x in range(0,n,3):
						if kept.has(Vector2i(x/Verge.BLOCK,z/Verge.BLOCK)*Verge.BLOCK):continue
						var cell:=(pitch_origin+Vector2(x+.5,z+.5))*pitch
						if cell.distance_to(p)>n*pitch*.49:continue
						for h in [-2.,.5,2.,5.]:
							if camera.is_position_in_frustum(Vector3(cell.x,h,cell.y)):misses+=1
				check(misses==0,"Missing visible terrain cells %d"%misses)
		camera.rotation=Vector3(-1.51,0.,0.)
		verge.cull_driver(camera)
		for i in [0,2,3]:check(verge.fields[i].multimesh.visible_instance_count==-1,"Steep view keeps the complete grid")
	check(reductions>10,"Driver must exercise actual compact draws")
	for n:int in Ground.RADII:
		for hole in [0,n/2]:
			var mesh:=Ground._mesh(Rect2i(-n,-n,n*2,n*2),hole)
			var arrays:=mesh.surface_get_arrays(0)
			var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var stride:=2*n+1
			var kept:={}
			var intact:=true
			for i in range(0,ids.size(),6):
				var k:=ids[i]
				var x:=k%stride-n
				var z:=k/stride-n
				if kept.has(k) or (x>=-hole and x<hole and z>=-hole and z<hole):intact=false
				if ids[i+1]!=k+1 or ids[i+2]!=k+stride or ids[i+3]!=k+1 or ids[i+4]!=k+stride+1 or ids[i+5]!=k+stride:intact=false
				kept[k]=true
			check(intact and kept.size()==4*(n*n-hole*hole),"Changed terrain diagonals or ring coverage")
	print("Forward visibility ",checks," checks, ",reductions," reduced fields, ",errors," errors")
	quit(1 if errors else 0)
