extends SceneTree
# Mesh assertions run against authored resources. No draw needed.
const Assets=preload("res://assets/native_assets.gd")
const Coach=preload("res://scripts/presentation/coachwork.gd")
const Lens=preload("res://scripts/presentation/race_camera_motion.gd")
const Marks=preload("res://scripts/presentation/contact_finish.gd")
const Race=preload("res://scripts/driving/native_race.gd")
var checks:=0
var failed:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		failed+=1

func _initialize():
	call_deferred("_test")

func _test():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec in catalog.cars:
		var id:String=spec.id
		for small in [false,true]:
			var file:=Coach.path(id,small)
			var panel:=load(file) as ArrayMesh
			if not panel:
				check(false,file+" unavailable")
				continue
			var arrays:=panel.surface_get_arrays(0)
			var pos:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var paint:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			var faces:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var rolled:=0
			var clear:=0
			var invalid:=0
			var locks:={}
			for i in pos.size():
				var mask:=paint[i]
				if not pos[i].is_finite() or not normals[i].is_normalized():invalid+=1
				if mask.b>0.:
					rolled+=1
					if mask.r>0.:invalid+=1
				if mask.r>.25:clear+=1
				if mask.g==0. and mask.r!=0.:invalid+=1
				if i<pos.size()-int(panel.get_meta(&"folded_edges",0)):
					var key:=Vector3i((pos[i]*4000.).round())
					if locks.has(key) and absf(locks[key]-mask.r)>.005:invalid+=1
					locks[key]=mask.r
			check(rolled>30 and clear>32 and clear<pos.size()-rolled,file+" locked, flexible and rolled edges")
			check(invalid==0,file+" mismatched normals or masks "+str(invalid))
			check(faces.size()%3==0 and faces.size()>=panel.get_meta(&"source_indices",0),file+" retained source faces")
			check(panel.get_aabb().encloses(panel.get_meta(&"source_box",AABB()).grow(-.0001)),file+" retained silhouette")
			var node:=MeshInstance3D.new()
			node.mesh=BoxMesh.new()
			check(not Coach.mount(node,id,small),file+" never replace a foreign mesh")
			node.free()
		for version in ["player","race","low"]:
			var variant:="race" if version=="race" else "player"
			var car_node:Node3D=load("res://assets/cars/"+id+"-"+variant+".glb").instantiate()
			root.add_child(car_node)
			Assets.apply_source_visibility(car_node)
			Coach.fit(car_node,id,false,version!="race","low" if version=="low" else "cinematic")
			var skins:=0
			for mesh:MeshInstance3D in car_node.find_children("*","MeshInstance3D",true,false):
				if Coach.mount(mesh,id,version!="player"):skins+=1
			check(skins==1,id+" single stamped panel "+version+" found "+str(skins))
			car_node.free()
		var car=Race.create(spec,catalog.tracks[0],{"mode":"practice","skip_countdown":true}).player
		var m:=Marks.new()
		var e:={"local":Vector3(.88,.52,.25),"b":1,"surface":"metal","closing_mps":10.,"tangent_mps":0.}
		m._mark(car,e,.95,.016)
		check(m.press_count==0,id+" sliding only")
		m._mark(car,e,1.,0.)
		m._mark(car,e,.9,0.)
		check(m.press_count==1 and is_equal_approx(m.pressed[0].w,.031),id+" local impulse")
		for i in 12:m._indent(Vector3(0.,.50,float(i)-6.),false,.85)
		check(m.press_count==4 and Marks.new().press_count==0,id+" bounded and isolated")
		m.clear()
		check(m.count==0 and m.press_count==0 and m.pressed[0]==Vector4.ZERO,id+" fully cleared")
		for ratio in [4./3.,16./9.,21./9.]:
			var lens:=Lens.new()
			lens.aspect=ratio
			lens.head_room=Lens.TRAVEL[id]
			var pose:=Transform3D.IDENTITY
			var origin:=Vector3(.23,1.,.04)
			lens.sample("cockpit",pose,pose,origin,Vector3.ZERO,0.,.016,true)
			lens.impact(Vector3(5.,-4.,-7.),1.)
			var valid:=true
			for i in 80:
				var f:=lens.sample("cockpit",pose,pose,origin,Vector3.ZERO,0.,1./60.)
				var drift:Vector3=f.position-origin
				var cap:=lens.head_room
				if drift.abs().x>cap.x+.0001 or absf(drift.y)>cap.y+.0061 or absf(drift.z)>cap.z+.0031:valid=false
			check(valid,id+" seat limits "+str(ratio))
	print("FORMED PANELS ",checks," checks, ",failed," failures")
	quit(1 if failed>0 else 0)
