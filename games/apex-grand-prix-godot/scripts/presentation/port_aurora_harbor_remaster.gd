extends RefCounted
## Site art only. Original course, gates, runoff collision and sea geometry stay intact.
const PACK := "res://assets/tracks/port-aurora-harbor-"
const GROUND = preload("res://scripts/presentation/port_aurora_harbor_ground.gdshader")
const SHOULDER = preload("res://scripts/presentation/port_aurora_shoulder.gdshader")
const PAVEMENT = preload("res://scripts/presentation/port_aurora_harbor_pavement.gdshader")
const GRAIN = preload("res://assets/tracks/port-aurora-concrete-grain.png")
const ASPHALT_AGGREGATE = preload("res://assets/tracks/port-aurora-asphalt-aggregate.png")
const ASPHALT_NORMAL = preload("res://assets/tracks/port-aurora-asphalt-normal.png")
const BUILDINGS := [
	["HarborCustomsHQ",128.0,-29.0,0],
	["HarborWaterfrontOps",405.0,29.3,1],
	["HarborLoadingTerminal",1173.0,-27.5,2],
	["HarborLoadingTerminal",1275.0,35.0,2],
	["HarborLogisticsDepot",1662.0,-30.0,3],
	["HarborWaterfrontOps",1936.0,24.8,3],
	["HarborLogisticsDepot",2422.0,-31.0,4],
	["HarborCustomsHQ",2621.0,33.0,0],
]
const SKYLINE := [
	["HarborRailCrane",313.0,59.0,.95],
	["EastBreakwaterBeacon",741.0,56.0,1.05],
	["ContainerTransferShed",1113.0,54.0,1.05],
	["HarborShipToShore",1385.0,80.0,1.04],
	["BulkTransferSilos",1555.0,67.0,1.12],
	["BulkTransferSilos",1762.0,65.0,.84],
	["BulkTransferSilos",2007.0,-69.0,1.03],
	["ContainerTransferShed",2521.0,-60.0,1.04],
]
const WORKS := [
	["HarborMarshalDeck",222.0,20.8],
	["HarborWeighStation",487.0,-23.3],
	["HarborMarshalDeck",618.0,22.0],
	["HarborInspectionLight",884.0,-22.9],
	["HarborBarrier",877.0,21.1],
	["HarborBarrier",886.0,21.1],
	["HarborWeighStation",1165.0,24.0],
	["HarborMarshalDeck",1346.0,-21.5],
	["HarborInspectionLight",1434.0,19.5],
	["HarborMarshalDeck",1568.0,22.6],
	["HarborInspectionLight",1818.0,-19.8],
	["HarborBarrier",2046.0,19.8],
	["HarborBarrier",2054.0,19.8],
	["HarborMarshalDeck",2136.0,-25.1],
	["HarborWeighStation",2333.0,23.9],
	["HarborMarshalDeck",2583.0,-20.3],
]
const PUBLIC_FRONTAGE := [
	["HarborCustomsPortico",72.0,-29.8],
	["HarborFerryShelter",555.0,28.0],
	["HarborFerryShelter",694.0,27.0],
	["HarborCustomsPortico",2538.0,26.8],
]
# Trees are concentrated on the publicly accessible waterfront, not in loading yards.
const QUAY_TREES := [
	[56.0,-24.3,0], [91.0,-22.6,1], [103.0,-24.7,0],
	[426.0,23.2,0], [443.0,25.1,1], [459.0,23.8,0],
	[529.0,23.4,1], [540.0,24.8,0], [574.0,25.1,0],
	[654.0,24.2,1], [670.0,21.8,0], [712.0,25.7,1],
	[2492.0,23.0,1], [2514.0,24.0,0], [2553.0,24.5,0],
	[2567.0,23.9,1], [2642.0,25.9,1], [2658.0,23.6,0],
]
static var libraries: Dictionary = {}


static func district(station: float) -> int:
	if station < 300.0 or station >= 2600.0: return 0
	if station < 845.0: return 1
	if station < 1460.0: return 2
	if station < 2080.0: return 3
	return 4


static func reserves_plot(station: float, off: float) -> bool:
	for item: Array in BUILDINGS:
		if absf(station-item[1])<20.0 and absf(off-item[2])<13.0: return true
	for item: Array in WORKS:
		if absf(station-item[1])<7.7 and absf(off-item[2])<7.0: return true
	if absf(station-374.0)<20.0 and absf(off)<26.0: return true
	return false


static func road_finish(track, quality: String, factory: Script) -> ShaderMaterial:
	var src: ShaderMaterial = factory._pavement(track,quality)
	var dst := ShaderMaterial.new()
	dst.shader = PAVEMENT
	for key: String in ["aggregate_map","normal_map","line_map","lap_length","half_width","use_bump"]:
		dst.set_shader_parameter(key,src.get_shader_parameter(key))
	dst.set_shader_parameter("aggregate_map",ASPHALT_AGGREGATE)
	dst.set_shader_parameter("normal_map",ASPHALT_NORMAL)
	return dst


static func _meshes(package: String) -> Dictionary:
	if libraries.has(package): return libraries[package]
	var path := PACK+package+".glb"
	if not ResourceLoader.exists(path): return {}
	var packed := load(path) as PackedScene
	if not packed: return {}
	var temporary := packed.instantiate()
	var data := {}
	var materials := {}
	for item: MeshInstance3D in temporary.find_children("*","MeshInstance3D",true,false):
		var mesh := item.mesh as ArrayMesh
		if not mesh or mesh.get_surface_count()!=1: continue
		var m := mesh.surface_get_material(0) as StandardMaterial3D
		if m:
			var id := m.get_instance_id()
			if not materials.has(id):
				var painted := m.duplicate() as StandardMaterial3D
				painted.vertex_color_use_as_albedo=true
				painted.vertex_color_is_srgb=false
				painted.albedo_color=Color.WHITE
				materials[id]=painted
			mesh=mesh.duplicate() as ArrayMesh
			mesh.surface_set_material(0,materials[id])
		data[String(item.name)]=mesh
	temporary.free()
	libraries[package]=data
	return data


static func clears(track, pose: Transform3D, bounds: AABB, margin := 1.15) -> bool:
	for x: float in [bounds.position.x,bounds.get_center().x,bounds.end.x]:
		for z: float in [bounds.position.z,bounds.get_center().z,bounds.end.z]:
			var p := pose*Vector3(x,0,z)
			if not track.clear_of_samples(p.x,p.z,track.apron+margin): return false
	return true


static func _pose(track, station: float, off: float, twist: float, grade := -.13) -> Transform3D:
	var fr: Dictionary=track.at(station)
	return Transform3D(Basis(Vector3.UP,atan2(float(fr.tx),float(fr.tz))+twist),Vector3(fr.x+fr.rx*off,grade,fr.z+fr.rz*off))


static func _add(parent: Node3D, mesh: Mesh, name: String, pose: Transform3D, distance: float, shadow := false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.name=name
	node.transform=pose
	node.visibility_range_end=distance
	node.visibility_range_end_margin=14.0
	preload("res://scripts/presentation/render_profile.gd").soften_distance(node)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func attach(venue: Node3D, track, quality: String) -> Dictionary:
	var root := Node3D.new()
	root.name="HarborWholeLap"
	venue.add_child(root)
	var detailed:=quality in ["high","cinematic"]
	var counts:=PackedInt32Array([0,0,0,0,0])
	var shoulders := _shoulders(root,track,detailed)
	var apron := _apron(root,track,detailed)
	var buildings:=_meshes("buildings")
	var building_count:=0
	for entry: Array in BUILDINGS:
		var mesh:=buildings.get(entry[0]) as Mesh
		if not mesh: continue
		var s: float=entry[1]
		var side:=signf(entry[2])
		var pose:=_pose(track,s,entry[2],-side*PI*.60,-.04)
		if not clears(track,pose,mesh.get_aabb()): continue
		var node:=_add(root,mesh,"%s_%d"%[entry[0],s],pose,395.0,detailed)
		node.set_meta("station_m",s)
		node.set_meta("sector",entry[3])
		building_count+=1
		counts[entry[3]]+=1
	var skyline:=_meshes("skyline")
	var panorama:=0
	for entry: Array in SKYLINE:
		var mesh:=skyline.get(entry[0]) as Mesh
		if not mesh: continue
		var s:float=entry[1]
		var pose:=_pose(track,s,entry[2],signf(entry[2])*PI*.47,-.15)
		pose.basis=pose.basis.scaled_local(Vector3.ONE*float(entry[3]))
		if not clears(track,pose,mesh.get_aabb(),3.0): continue
		var node:=_add(root,mesh,"%s_%d"%[entry[0],s],pose,760.0)
		node.set_meta("station_m",s)
		panorama+=1
		counts[district(s)]+=1
	var works:=_meshes("works")
	var fixtures:=0
	for entry: Array in WORKS:
		var mesh:=works.get(entry[0]) as Mesh
		if not mesh: continue
		var s:float=entry[1]
		var pose:=_pose(track,s,entry[2],signf(entry[2])*PI*.48,-.10)
		if not clears(track,pose,mesh.get_aabb(),.68): continue
		var node:=_add(root,mesh,"%s_%d"%[entry[0],s],pose,220.0)
		node.set_meta("station_m",s)
		fixtures+=1
		counts[district(s)]+=1
	var gantry:=works.get("HarborRaceGantry") as Mesh
	var span:=false
	if gantry:
		var pose:=_pose(track,374.0,0.0,0.0,0.0)
		pose.basis=pose.basis.scaled_local(Vector3(1.25,1.0,1.0))
		var allowed:=true
		var headroom:=INF
		var vertices:PackedVector3Array=gantry.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in vertices:
			var w:=pose*v
			if not track.clear_of_samples(w.x,w.z,track.apron+.26):
				headroom=minf(headroom,w.y)
				if w.y<7.35:
					allowed=false
					break
		if allowed and is_finite(headroom):
			var node:=_add(root,gantry,"HarborRaceGantry",pose,410.0,detailed)
			node.set_meta("headroom_m",headroom)
			span=true
			counts[1]+=1
	var public_assets := _public_frontage(root,track,counts,detailed)
	var watercraft := _waterside(root, _meshes("watercraft"))
	var bollards:=_bollards(root,track,works.get("HarborDockBollard") as Mesh,quality)
	root.set_meta("sector_counts",counts)
	return {"sectors":counts,"shoulder_tiles":shoulders,"apron_tiles":apron,"buildings":building_count,"skyline":panorama,"fixtures":fixtures,"gantry":span,"bollards":bollards,"watercraft":watercraft,"public_assets":public_assets}


static func _public_frontage(root: Node3D, track, counts: PackedInt32Array, detailed: bool) -> Vector2i:
	var meshes := _meshes("coastal-public")
	var buildings := 0
	var trees := 0
	for entry: Array in PUBLIC_FRONTAGE:
		var s: float = entry[1]
		var offset: float = entry[2]
		var mesh := meshes.get(entry[0]) as Mesh
		if not mesh: continue
		var pose := _pose(track,s,offset,-signf(offset)*PI*.57,-.11)
		if not clears(track,pose,mesh.get_aabb(),1.1): continue
		var node := _add(root,mesh,"%s_%d"%[entry[0],s],pose,285.0)
		node.set_meta("station_m",s)
		node.set_meta("sector",district(s))
		counts[district(s)]+=1
		buildings+=1
	for entry: Array in QUAY_TREES:
		var s: float = entry[0]
		var offset: float = entry[1]
		var species := "HarborTamarisk" if entry[2]==0 else "HarborHolmOak"
		var far := meshes.get(species+"LOD") as Mesh
		var near := meshes.get(species) as Mesh
		if not far or not near: continue
		var pose := _pose(track,s,offset,1.3+sin(s*.107)*.23,-.11)
		if not clears(track,pose,near.get_aabb(),1.1) or not clears(track,pose,far.get_aabb(),1.1): continue
		if detailed:
			var node := _add(root,near,"%s_%d"%[species,s],pose,84.0)
			node.visibility_range_end_margin=0.0
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			node.set_meta("station_m",s)
		var node := _add(root,far,"%sFar_%d"%[species,s],pose,199.0)
		node.visibility_range_begin=84.0 if detailed else 0.0
		node.set_meta("station_m",s)
		counts[district(s)]+=1
		trees+=1
	return Vector2i(buildings,trees)


static func _apron(root: Node3D,track,detailed: bool) -> int:
	var mat:=ShaderMaterial.new()
	mat.shader=GROUND
	mat.set_shader_parameter("grain_map",GRAIN)
	mat.set_shader_parameter("detailed",detailed)
	mat.set_shader_parameter("span",track.length)
	var tiles:=0
	for start: int in range(0,roundi(track.length),150):
		var strip:=SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		var total:=0
		for s: int in range(start,mini(start+150,roundi(track.length)),6):
			var next:=minf(float(s+6),track.length)
			for side: float in [-1.0,1.0]:
				for lane: int in range(5):
					var near:=16.66+float(lane)*8.55
					var far:=near+8.55
					var a:=_pose(track,s,side*near,0.0,-.116).origin
					var b:=_pose(track,next,side*near,0.0,-.116).origin
					var c:=_pose(track,next,side*far,0.0,-.116).origin
					var d:=_pose(track,s,side*far,0.0,-.116).origin
					var skip:=false
					for q: Vector3 in [a,b,c,d,(a+b+c+d)*.25]:
						if not track.clear_of_samples(q.x,q.z,track.apron+.32):
							skip=true
							break
					if skip: continue
					var left:=float(lane)*8.55
					var right:=left+8.55
					for idx: int in ([0,1,2,0,2,3] if side>0.0 else [0,2,1,0,3,2]):
						strip.set_uv([Vector2(left,s),Vector2(left,next),Vector2(right,next),Vector2(right,s)][idx])
						strip.set_normal(Vector3.UP)
						strip.add_vertex([a,b,c,d][idx])
					total+=6
		if total==0: continue
		strip.set_material(mat)
		var mesh:=strip.commit()
		_add(root,mesh,"HarborApron_%04d"%start,Transform3D.IDENTITY,385.0)
		tiles+=1
	return tiles


static func _shoulders(root: Node3D,track,detailed: bool) -> int:
	var near := maxf(float(track.half_width)+float(track.kerb_width)+.15,9.65)
	var far := minf(float(track.apron)-.18,15.82)
	if far<=near: return 0
	var mat:=ShaderMaterial.new()
	mat.shader=SHOULDER
	mat.set_shader_parameter("grain_map",GRAIN)
	mat.set_shader_parameter("detailed",detailed)
	var tiles:=0
	var length:=roundi(track.length)
	for start: int in range(0,length,150):
		var end:=mini(start+150,length)
		var strip:=SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		var total:=0
		for station: int in range(start,end,3):
			var next:=minf(float(station+3),float(end))
			if next<=float(station): continue
			for side: float in [-1.0,1.0]:
				var a:=_pose(track,station,side*near,0.0,-.012).origin
				var b:=_pose(track,next,side*near,0.0,-.012).origin
				var c:=_pose(track,next,side*far,0.0,-.012).origin
				var d:=_pose(track,station,side*far,0.0,-.012).origin
				var uv: Array[Vector2]=[Vector2(0.0,float(station)),Vector2(0.0,next),Vector2(far-near,next),Vector2(far-near,float(station))]
				var points: Array[Vector3]=[a,b,c,d]
				var order := [0,1,2,0,2,3] if side>0.0 else [0,2,1,0,3,2]
				for index: int in order:
					strip.set_uv(uv[index])
					strip.set_normal(Vector3.UP)
					strip.add_vertex(points[index])
				total+=6
		if total==0: continue
		strip.set_material(mat)
		var node:=_add(root,strip.commit(),"HarborShoulder_%04d"%start,Transform3D.IDENTITY,420.0)
		node.set_meta("station_start_m",start)
		node.set_meta("station_end_m",end)
		node.set_meta("inner_edge_m",near)
		node.set_meta("outer_edge_m",far)
		tiles+=1
	return tiles


static func _bollards(root: Node3D,track,mesh: Mesh,quality: String) -> int:
	if not mesh: return 0
	var count:=0
	var step:=18 if quality in ["high","cinematic"] else 31
	for start: int in range(0,roundi(track.length),150):
		var poses: Array[Transform3D]=[]
		for station: int in range(start,mini(start+150,roundi(track.length)),step):
			var offset:=19.9 if district(station) in [1,3] else -20.5
			if reserves_plot(station,offset): continue
			var pose:=_pose(track,station,offset,signf(offset)*PI*.5,-.13)
			if not clears(track,pose,mesh.get_aabb(),.55): continue
			poses.append(pose)
		if poses.is_empty(): continue
		var origin:=poses[0].origin
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.mesh=mesh
		multi.instance_count=poses.size()
		for i: int in poses.size():
			var tr:=poses[i]
			tr.origin-=origin
			multi.set_instance_transform(i,tr)
		var node:=MultiMeshInstance3D.new()
		node.name="HarborDockPosts_%d"%start
		node.multimesh=multi
		node.position=origin
		node.visibility_range_end=133.0
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		count+=poses.size()
	return count

static func _waterside(root: Node3D, meshes: Dictionary) -> int:
	# The original sea begins at z=276.62 and y=-2.2. These are pierside
	# silhouettes, not physical objects and not placed in the drivable scene.
	var placement := [
		["AuroraHarborTug",Vector3(26.0,-2.16,302.0), -1.32, 1.0],
		["AuroraHarborTug",Vector3(372.0,-2.16,329.0), 1.47, .83],
		["HarborPontoon",Vector3(-192.0,-2.16,292.0), .02, 1.0],
		["HarborPontoon",Vector3(331.0,-2.16,286.0), .15, .95],
		["OuterChannelBuoy",Vector3(-271.0,-2.16,315.0), 0.0, 1.0],
		["OuterChannelBuoy",Vector3(253.0,-2.16,357.0), .79, .88],
		["OuterChannelBuoy",Vector3(438.0,-2.16,361.0), 1.13, 1.0],
	]
	var count:=0
	for e: Array in placement:
		var mesh:=meshes.get(e[0]) as Mesh
		if not mesh: continue
		var pose:=Transform3D(Basis(Vector3.UP,e[2]).scaled_local(Vector3.ONE*float(e[3])),e[1])
		var b:=mesh.get_aabb()
		var at_sea:=true
		for x: float in [b.position.x,b.end.x]:
			for z: float in [b.position.z,b.end.z]:
				var w:=pose*Vector3(x,0,z)
				if w.z<276.8: at_sea=false
		if not at_sea: continue
		_add(root,mesh,"%s_%d"%[e[0],count],pose,695.0)
		count+=1
	return count
