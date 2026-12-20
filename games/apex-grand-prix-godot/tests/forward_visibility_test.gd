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
	forest.free()

func _test():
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
