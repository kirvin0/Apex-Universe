extends RefCounted
## Presentation only: source route, collision, imported fences and gates remain unchanged.

const BLACKSTONE = preload("res://scripts/presentation/sierra_alta_blackstone.gd")
const TREES := ["AlpineSpruce", "SilverFir", "RidgePine", "YoungConifer"]
const WORKS = preload("res://scripts/roam/settlements.gd")
const WORKS_FINISH = preload("res://scripts/presentation/apex_park_works.gdshader")
# Lap station, signed offset, rotation relative to the circuit and clearing radius.
const SITES := [
	["GarageTent", 74., -24., 0., 12.], ["Pallet", 84., -21., 12., 4.],
	["Marshal", 159., 19., 78., 6.],
	["Shack", 849., -25., 0., 12.], ["Woodpile", 861., -23., 90., 6.],
	["Beacon", 1125., 21., 0., 7.],
	["Shack", 1386., -24., 0., 12.], ["Woodpile", 1374., -24., 90., 6.],
	["Marshal", 1871., 20., -72., 6.],
	["Beacon", 1884., 23., 0., 7.],
	["GarageTent", 2828., 24., 0., 12.], ["Drums", 2840., 22., 14., 4.],
	["Marshal", 2814., 21., 68., 6.],
]
const ROCKS := ["RoadCutSlate", "TalusBoulder", "LongShelf", "AlpineNeedles", "SnowCrown", "ScreeCluster"]
const LIB := "res://assets/tracks/sierra-alta-alpine-"
const TERRACE_SHADER = preload("res://scripts/presentation/sierra_alta_alpine_ground.gdshader")
const ROAD_SHADER = preload("res://scripts/presentation/sierra_alta_alpine_pavement.gdshader")
const GRAIN = preload("res://assets/tracks/sierra-alta-stone-grain.png")
const ROAD_GRAIN = preload("res://assets/tracks/apex-park-paving-rough.png")
const DISTANT = preload("res://scripts/presentation/sierra_alta_distant_backdrop.gd")
const LOD_END := 155.0
const BUILDINGS := [
	["AlpineRaceHouse", 118.0, -26.0, "RACE CONTROL"],
	["AlpineSpectatorShelter", 411.0, 27.0, "BOSQUE ESTE"],
	["AlpineRidgeRetreat", 992.0, -24.0, "PASO DE PIEDRA"],
	["AlpineRidgeRetreat", 1587.0, -22.0, "MIRADOR"],
	["AlpineSpectatorShelter", 2222.0, -27.0, "VALLE BAJO"],
	["AlpineRaceHouse", 2755.0, 27.0, "MOTERRAIN SERVICE"],
]
const ANCHOR_ROCKS := [
	["LongShelf",285.0,22.0,1.1],
	["TalusBoulder",574.0,-20.4,1.45],
	["RoadCutSlate",658.0,21.5,1.35],
	["RoadCutSlate",756.0,-21.5,1.25],
	["AlpineNeedles",878.0,25.0,1.04],
	["LongShelf",1140.0,21.2,1.35],
	["RoadCutSlate",1248.0,24.0,1.55],
	["AlpineNeedles",1335.0,-27.5,1.18],
	["SnowCrown",1462.0,26.5,1.45],
	["LongShelf",1665.0,-25.5,1.28],
	["AlpineNeedles",1817.0,26.0,1.24],
	["SnowCrown",1904.0,-24.5,1.07],
	["LongShelf",2110.0,25.3,1.15],
	["ScreeCluster",2317.0,20.0,1.66],
	["RoadCutSlate",2458.0,-25.8,1.10],
	["TalusBoulder",2713.0,-19.8,1.62],
]
static var cached_grades: Dictionary = {}


static func district(s: float) -> int:
	if s < 340.0 or s >= 2640.0: return 0
	if s < 855.0: return 1
	if s < 1355.0: return 2
	if s < 1915.0: return 3
	return 4


static func grade(track, s: float, off: float) -> float:
	if cached_grades.is_empty():
		var raw = JSON.parse_string(FileAccess.get_file_as_string(LIB+"grades.json"))
		if raw is Dictionary: cached_grades = raw
	var d := absf(off)
	if d < 13.45 or cached_grades.is_empty():
		return float(track.at(s).y)
	var widths: Array = cached_grades.offsets
	var rows: Array = cached_grades.heights[0 if off<0.0 else 1]
	var station := fposmod(s,track.length)/float(cached_grades.step)
	var prev := mini(floori(station),rows.size()-1)
	var next := (prev+1)%rows.size()
	for i in range(1,widths.size()):
		if d <= float(widths[i]):
			var t := inverse_lerp(widths[i-1],widths[i],d)
			return lerpf(lerpf(rows[prev][i-1],rows[prev][i],t),lerpf(rows[next][i-1],rows[next][i],t),station-prev)
	return lerpf(rows[prev][-1],rows[next][-1],station-prev)


static func road_finish(track, quality: String, factory: Script) -> ShaderMaterial:
	var source: ShaderMaterial = factory._pavement(track,quality)
	var material := ShaderMaterial.new()
	material.shader = ROAD_SHADER
	for key in ["aggregate_map","normal_map","line_map","lap_length","half_width","use_bump"]:
		material.set_shader_parameter(key,source.get_shader_parameter(key))
	return material


static func _meshes(package: String) -> Dictionary:
	var path := LIB+package+".glb"
	if not ResourceLoader.exists(path): return {}
	var packed := load(path) as PackedScene
	if not packed: return {}
	var holder := packed.instantiate()
	var data := {}
	var materials := {}
	for node: MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
		var mesh := node.mesh as ArrayMesh
		if not mesh or mesh.get_surface_count()!=1: continue
		var m := mesh.surface_get_material(0) as StandardMaterial3D
		if m:
			mesh=mesh.duplicate() as ArrayMesh
			if package=="rocks" and node.name != "SnowCrown":
				mesh.surface_set_material(0,BLACKSTONE.stone())
			else:
				var id := m.get_instance_id()
				if not materials.has(id):
					var painted := m.duplicate() as StandardMaterial3D
					painted.vertex_color_use_as_albedo=true
					painted.vertex_color_is_srgb=false
					painted.albedo_color=Color(.73,.77,.78) if package=="rocks" else Color.WHITE
					materials[id]=painted
				mesh.surface_set_material(0,materials[id])
		data[String(node.name)]=mesh
	holder.free()
	return data


static func _frame(track, s: float, off: float, heading: float) -> Transform3D:
	var fr: Dictionary = track.at(s)
	return Transform3D(Basis(Vector3.UP,heading),Vector3(fr.x+fr.rx*off,grade(track,s,off),fr.z+fr.rz*off))


static func _track_yaw(track, s: float) -> float:
	var f: Dictionary = track.at(s)
	return atan2(float(f.tx),float(f.tz))


static func _clear(track, pose: Transform3D, box: AABB, margin: float) -> bool:
	for x: float in [box.position.x,box.get_center().x,box.end.x]:
		for z: float in [box.position.z,box.get_center().z,box.end.z]:
			var p := pose*Vector3(x,0,z)
			if not track.clear_of_samples(p.x,p.z,track.apron+margin): return false
	return true


static func _reserved(s: float, off: float) -> bool:
	for site: Array in SITES:
		if absf(s-site[1]) < site[4] and absf(off-site[2]) < site[4]: return true
	for entry: Array in BUILDINGS:
		if absf(s-entry[1])<27.0 and absf(off-entry[2])<11.0: return true
	for entry: float in [240.0,820.0,1480.0,2180.0,2770.0]:
		if absf(s-entry)<16.0 and off>27.0 and off<49.0: return true
	for entry: float in [510.0,1090.0,1750.0,2470.0]:
		if absf(s-entry)<18.0 and off<-15.0 and off>-37.0: return true
	if absf(s-1052.0)<21.0 and absf(off)<27.0: return true
	for entry: Array in ANCHOR_ROCKS:
		if absf(s-entry[1])<10.0 and absf(off-entry[2])<9.0: return true
	return false


static func _object(root: Node3D, mesh: Mesh, name: String, tr: Transform3D, distance: float, shadows: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name=name
	node.mesh=mesh
	node.transform=tr
	node.visibility_range_end=distance
	node.visibility_range_end_margin=12.0
	preload("res://scripts/presentation/render_profile.gd").soften_distance(node)
	node.set_meta("sierra_base_visibility_begin",node.visibility_range_begin)
	node.set_meta("sierra_base_visibility_end",distance)
	var kind := "landmark"
	if name.begins_with("AlpineRaceHouse") or name.begins_with("AlpineSpectatorShelter") or name.begins_with("AlpineRidgeRetreat"):
		kind = "building"
	elif name == "AlpineTrailSpan":
		kind = "structure"
	elif name.begins_with("RoadCutSlate") or name.begins_with("TalusBoulder") or name.begins_with("LongShelf") or name.begins_with("AlpineNeedles") or name.begins_with("SnowCrown") or name.begins_with("ScreeCluster"):
		kind = "rock"
	elif name.begins_with("AlpineTyreProtection") or name.begins_with("AlpineMarshalBooth"):
		kind = "safety"
	node.set_meta("sierra_visibility_kind",kind)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node


static func apply_visibility_budget(root: Node, quality: String, level: int) -> void:
	if not is_instance_valid(root): return
	var factors := {
		"tree": [1.0,.78,.56,.40],
		"rock": [1.0,.84,.68,.52],
		"groundcover": [1.0,.70,.48,.32],
		"building": [1.0,.86,.72,.58],
		"structure": [1.0,.90,.80,.68],
		"safety": [1.0,.90,.78,.66],
		"landmark": [1.0,.96,.90,.82],
		"near_tree": [1.0,1.0,1.0,1.0],
	}
	var idx := clampi(level,0,3)
	for geometry: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false):
		if not geometry.has_meta("sierra_base_visibility_end"): continue
		var base_end := float(geometry.get_meta("sierra_base_visibility_end"))
		if base_end <= 0.0: continue
		var kind := str(geometry.get_meta("sierra_visibility_kind","landmark"))
		var range_factor: float = factors.get(kind,[1.0,1.0,1.0,1.0])[idx]
		var quality_scale := 1.0
		if quality == "medium": quality_scale = .92
		elif quality == "low": quality_scale = .82
		var target := base_end if kind == "near_tree" else base_end * range_factor * quality_scale
		# The furthest member of a paired batch must finish its own handoff
		# before the terminal fade starts, even at the lowest frame budget.
		var minimum := 12.0
		if geometry.has_meta("sierra_tree_band_end"):
			minimum += float(geometry.get_meta("sierra_tree_band_end")) + geometry.visibility_range_end_margin
		geometry.visibility_range_end=maxf(target,minimum)


static func attach(root: Node3D, track, quality: String) -> Dictionary:
	var district_counts := PackedInt32Array([0,0,0,0,0])
	var detailed := quality in ["high","cinematic"]
	var building_range := 360.0 if detailed else (300.0 if quality=="medium" else 220.0)
	var terrain := _meshes("terraces")
	var terrain_finish := ShaderMaterial.new()
	terrain_finish.shader=TERRACE_SHADER
	terrain_finish.set_shader_parameter("grain_map",GRAIN)
	terrain_finish.set_shader_parameter("detailed",detailed)
	terrain_finish.set_shader_parameter("meadow_map",BLACKSTONE.texture("grass_ground-c"))
	terrain_finish.set_shader_parameter("floor_map",BLACKSTONE.texture("forest_ground_04-c"))
	terrain_finish.set_shader_parameter("stone_map",BLACKSTONE.texture("rock_face_03-c"))
	for name: String in terrain:
		var tile := _object(root,terrain[name],name,Transform3D.IDENTITY,0.0)
		tile.material_override=terrain_finish
	var distant := DISTANT.attach(root,track,quality)
	var massifs: int = distant.massifs
	var venues := _meshes("venue")
	var buildings := 0
	for entry: Array in BUILDINGS:
		var mesh := venues.get(entry[0]) as Mesh
		if not mesh: continue
		var s: float=entry[1]
		var side := signf(entry[2])
		var off: float=entry[2]
		var pose := _frame(track,s,off,_track_yaw(track,s)+side*PI*.57)
		var bounds := mesh.get_aabb()
		if not _clear(track,pose,bounds,1.4): continue
		pose.origin.y+=1.24
		var build := _object(root,mesh,"%s_%d"%[entry[0],s],pose,building_range,detailed)
		var foundation := BoxMesh.new()
		foundation.size=Vector3(bounds.size.x*.87,3.8,bounds.size.z*.85)
		var masonry := StandardMaterial3D.new()
		masonry.albedo_color=Color("65716b")
		masonry.roughness=.91
		foundation.material=masonry
		var footing := MeshInstance3D.new()
		footing.name="StoneFooting"
		footing.mesh=foundation
		footing.position=Vector3(bounds.get_center().x,-1.89,bounds.get_center().z)
		footing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		build.add_child(footing)
		build.set_meta("station_m",s)
		build.set_meta("district",district(s))
		district_counts[district(s)]+=1
		buildings+=1
	var span := venues.get("AlpineTrailSpan") as Mesh
	var span_clear := false
	if span:
		var center: float = 1052.0
		var tr := _frame(track,center,0.0,_track_yaw(track,center))
		var front := span.get_aabb()
		span_clear = true
		for side: float in [-1.0,1.0]:
			for z: float in [front.position.z,0.0,front.end.z]:
				var foot := tr*Vector3(13.45*side,0,z)
				span_clear=span_clear and track.clear_of_samples(foot.x,foot.z,track.apron+.28)
		if span_clear:
			var gateway := _object(root,span,"AlpineTrailSpan",tr,building_range,detailed)
			gateway.set_meta("road_clearance_m",7.5)
			district_counts[2]+=1
	var plants := BLACKSTONE.models()
	var rock_meshes := _meshes("rocks")
	if plants.has("TalusBoulder"): rock_meshes.TalusBoulder = plants.TalusBoulder
	var hero_rocks := 0
	for entry: Array in ANCHOR_ROCKS:
		var mesh := rock_meshes.get(entry[0]) as Mesh
		if not mesh: continue
		var s: float=entry[1]
		var tr := _frame(track,s,entry[2],_track_yaw(track,s)+signf(entry[2])*PI*.47)
		tr.basis=tr.basis.scaled_local(Vector3.ONE*float(entry[3]))
		if not _clear(track,tr,mesh.get_aabb(),.85): continue
		var rock_range := 310.0 if detailed else (245.0 if quality=="medium" else 190.0)
		_object(root,mesh,"%s_%d"%[entry[0],s],tr,rock_range,detailed)
		district_counts[district(s)]+=1
		hero_rocks+=1
	var sites := _outposts(root,track,quality)
	var trees := _trees(root,track,quality,plants,rock_meshes,terrain_finish)
	root.set_meta("district_counts",district_counts)
	var cover := _meshes("groundcover")
	for key in ["AlpineJuniper","AlpineTussock"]:
		if plants.has(key): cover[key] = plants[key]
	var groundcover := _groundcover(root,track,quality,cover)
	var equipment := _equipment(root,track,quality,_meshes("safety"))
	return {"outposts":sites,"terraces":terrain.size(),"massifs":massifs,"distant_forest":distant.forest,"buildings":buildings,"arch":span_clear,"rocks":hero_rocks,"forest":trees,"groundcover":groundcover,"equipment":equipment,"districts":district_counts}


static func _outposts(root: Node3D, track, quality: String) -> int:
	var source := load(WORKS.SOURCE) as PackedScene
	if not source: return 0
	var library := source.instantiate()
	var finish := ShaderMaterial.new()
	finish.shader = WORKS_FINISH
	var count := 0
	for site: Array in SITES:
		var id: String = site[0]
		var small := id in ["Woodpile","Pallet","Drums"]
		if small and quality == "low": continue
		var item := library.find_child(id,true,false) as MeshInstance3D
		if not item or not item.mesh: continue
		var s: float = site[1]
		var off: float = site[2]
		var yaw := _track_yaw(track,s) + signf(off)*PI*.5 + deg_to_rad(site[3])
		var pose := _frame(track,s,off,yaw)
		var box := item.mesh.get_aabb()
		if not _clear(track,pose,box,1.4): continue
		# Follow the terrace grade under parked vehicles and equipment.
		# The lodge and beacon have buried foundations and stay upright.
		if id not in ["Shack","Beacon"]:
			var along := (grade(track,s+2.,off)-grade(track,s-2.,off))*.25
			var across := (grade(track,s,off+1.)-grade(track,s,off-1.))*.5
			var frame: Dictionary = track.at(s)
			var up := Vector3(-frame.tx*along-frame.rx*across,1.,-frame.tz*along-frame.rz*across)
			pose.basis = Basis(Quaternion(Vector3.UP,up.normalized())) * pose.basis
		var distance := 145. if small else (215. if id=="Marshal" else 360.)
		var prop := _object(root,item.mesh,"Blackstone%s_%d" % [id,s],pose,distance)
		prop.material_override = finish
		prop.set_meta("station_m",s)
		count += 1
	library.free()
	return count


static func _trees(root: Node3D, track, quality: String, meshes: Dictionary, stone: Dictionary, terrain_finish: ShaderMaterial) -> Dictionary:
	if meshes.is_empty(): return {}
	var detailed := quality in ["high","cinematic"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 72917
	var batches := {}
	var count := 0
	var rock_count := 0
	var tree_range := 620.0 if detailed else (500.0 if quality=="medium" else 360.0)
	var rock_range := 245.0 if detailed else (190.0 if quality=="medium" else 140.0)
	var stride := 8 if detailed else (12 if quality=="medium" else 19)
	for meter: int in range(0,roundi(track.length),stride):
		var sector := district(meter)
		for side: float in [-1.0,1.0]:
			for band: int in range(3 if detailed else 2):
				var s := float(meter)+rng.randf_range(-4.3,4.3)
				var density: float = [.70,.94,.70,.48,.84][sector]
				var clustered := .52+.48*sin(s*.053+side*2.7)+.30*sin(s*.102+band*.8)
				if rng.randf() > clampf(density + clustered*.74-.28, .08, .98): continue
				var off := side * (21.5+band*14.5+rng.randf_range(-3.1,7.8))
				if _reserved(s,off): continue
				var tree := rng.randi_range(0,3)
				if sector==1 and tree>1 and rng.randf()<.61: tree=rng.randi_range(0,1)
				if sector==3 and tree<2: tree=2 if rng.randf()<.76 else 3
				var scale := rng.randf_range(.74,1.15) if sector!=3 else rng.randf_range(.59,.87)
				var tr := _frame(track,s,off,rng.randf_range(0.0,TAU))
				tr.basis=tr.basis.scaled_local(Vector3(scale*rng.randf_range(.84,1.15),scale,scale*rng.randf_range(.84,1.15)))
				var key: String = TREES[tree]
				# Bright deciduous groups on the lower slopes only.
				if tree == 2 and sector in [0,4] and sin(s*.055 + side) > -.15:
					key = "ValleyAspen"
				var near := detailed or (quality == "medium" and band == 0)
				var mesh := meshes.get(key+"Far") as Mesh
				if not mesh or not _clear(track,tr,mesh.get_aabb(),1.1): continue
				tr.origin.y-=.16
				_enqueue(batches,key,tr,near,meter)
				count+=1
			if meter%(stride*2)==0 and quality!="low":
				var s := float(meter)+rng.randf_range(-4.0,6.0)
				var off := side*rng.randf_range(17.5,40.5)
				var kind := "ScreeCluster" if rng.randf()<.26 else "TalusBoulder"
				var mesh := stone.get(kind) as Mesh
				if not mesh or _reserved(s,off): continue
				var tr := _frame(track,s,off,rng.randf_range(0.0,TAU))
				tr.basis=tr.basis.scaled(Vector3.ONE*rng.randf_range(.47,1.05))
				if not _clear(track,tr,mesh.get_aabb(),.9): continue
				_enqueue(batches,kind,tr,false,meter)
				rock_count+=1
	BLACKSTONE.shade_terraces(terrain_finish,batches)
	var lod_batches := 0
	for name: String in batches:
		var batch: Dictionary = batches[name]
		var key: String=batch.name
		var poses: Array = batch.poses
		var far := meshes.get(key+"Far") as Mesh
		var is_tree := far != null
		if not far: far=stone.get(key) as Mesh
		if not far: continue
		if batch.near and meshes.has(key+"Near"):
			_instances(root,name+"_High",meshes[key+"Near"],poses,0.0,LOD_END,"near_tree")
			_instances(root,name,far,poses,LOD_END,tree_range,"tree")
			lod_batches+=1
		else:
			_instances(root,name,far,poses,0.0,tree_range if is_tree else rock_range,"tree" if is_tree else "rock")
	return {"trees":count,"scree":rock_count,"batches":batches.size(),"lod_pairs":lod_batches}


static func _enqueue(batches: Dictionary,key: String, tr: Transform3D, near: bool, meter: int) -> void:
	var id := "%s_%d_%d" % [key,floori(float(meter)/140.0),int(near)]
	if not batches.has(id):
		batches[id]={"name":key,"near":near,"poses":[]}
	batches[id].poses.append(tr)


static func _instances(root: Node3D,name: String,mesh: Mesh,poses: Array,from_m: float,to_m: float,kind: String="tree") -> void:
	# Use a local batch origin, so distance and frustum checks are per forest
	# group, not measured from the entire circuit's coordinate origin.
	var center := Vector3.ZERO
	for tr: Transform3D in poses: center+=tr.origin
	center/=poses.size()
	var instance := MultiMesh.new()
	instance.transform_format=MultiMesh.TRANSFORM_3D
	instance.use_custom_data = kind == "near_tree" or (kind == "tree" and from_m > 0.0)
	instance.mesh=mesh
	instance.instance_count=poses.size()
	for i in poses.size():
		var tr: Transform3D=poses[i]
		tr.origin-=center
		instance.set_instance_transform(i,tr)
	var node := MultiMeshInstance3D.new()
	node.name=name
	node.multimesh=instance
	node.position=center
	if kind != "near_tree":
		node.visibility_range_end=to_m
		node.visibility_range_end_margin=18.0
		preload("res://scripts/presentation/render_profile.gd").soften_distance(node)
	if instance.use_custom_data:
		var band_end := BLACKSTONE.WIND.tree_band(node,poses,LOD_END,kind == "near_tree")
		if kind == "tree": node.set_meta("sierra_tree_band_end",band_end)
	node.set_meta("sierra_base_visibility_begin",node.visibility_range_begin)
	node.set_meta("sierra_base_visibility_end",node.visibility_range_end)
	node.set_meta("sierra_visibility_kind",kind)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)

static func trackside_finishes(circuit: Node3D, detailed: bool) -> void:
	var shader := preload("res://scripts/presentation/sierra_alta_safety_trim.gdshader")
	for id: String in ["Mesh_002","Mesh_003","Mesh_004","Mesh_005","Mesh_010","Mesh_012"]:
		var mesh := circuit.find_child(id,true,false) as MeshInstance3D
		if not mesh: continue
		var m := mesh.get_active_material(0) as BaseMaterial3D
		if not m or not m.albedo_texture: continue
		var finish := ShaderMaterial.new()
		finish.shader=shader
		finish.set_shader_parameter("paint_map",m.albedo_texture)
		finish.set_shader_parameter("grain_map",ROAD_GRAIN)
		finish.set_shader_parameter("detailed",detailed)
		finish.set_shader_parameter("kerb",id in ["Mesh_004","Mesh_005"])
		mesh.set_surface_override_material(0,finish)
	# Keep the original finish line and signal lights; change only the
	# presentation materials on the structural parts of the existing gantry.
	for id: String in ["Mesh_015","Mesh_016","Mesh_017","Mesh_018","Mesh_019"]:
		var mesh := circuit.find_child(id,true,false) as MeshInstance3D
		if not mesh: continue
		var finish := StandardMaterial3D.new()
		finish.albedo_color=Color("4f5c63") if id in ["Mesh_015","Mesh_016"] else (Color("95ab65") if id=="Mesh_018" else Color("27333d"))
		finish.roughness=.65
		finish.metallic=.18
		mesh.set_surface_override_material(0,finish)

static func _groundcover(root: Node3D,track,quality: String,meshes: Dictionary) -> int:
	if meshes.is_empty(): return 0
	var rng:=RandomNumberGenerator.new()
	rng.seed=69331
	var banks:={}
	var n:=0
	var detailed := quality in ["high","cinematic"]
	var stride:=13 if detailed else (27 if quality=="medium" else 38)
	for meter: int in range(0,roundi(track.length),stride):
		var sector:=district(meter)
		for side: float in [-1.0,1.0]:
			# Small clumps fill the existing verge without changing its shape or
			# colliders. Wider offsets keep low flowers clear of the white line.
			for clump: int in range(2 if detailed else 1):
				var s:=float(meter)+rng.randf_range(-5.0,5.5)
				var off:=side*rng.randf_range(16.6,25.0)
				if _reserved(s,off): continue
				var flower_roll:=rng.randf()
				var key: String = "AlpineTussock" if flower_roll<.46 else ("AlpineJuniper" if flower_roll<.77 else ("AlpineMauveFlowers" if flower_roll<.93 else "AlpineGoldFlowers"))
				if sector==3 and key.ends_with("Flowers"): key="AlpineTussock"
				var mesh:=meshes.get(key) as Mesh
				if not mesh: continue
				var tr:=_frame(track,s,off,rng.randf_range(0.0,TAU))
				tr.basis=tr.basis.scaled(Vector3.ONE*rng.randf_range(.72,1.23))
				if not _clear(track,tr,mesh.get_aabb(),.85): continue
				_enqueue(banks,key,tr,false,meter)
				n+=1
	var cover_range := 109.0 if detailed else (76.0 if quality=="medium" else 48.0)
	for group: String in banks:
		_instances(root,group,meshes[banks[group].name],banks[group].poses,0.0,cover_range,"groundcover")
	return n


static func _equipment(root: Node3D,track,quality: String,meshes: Dictionary) -> int:
	var n:=0
	var placements: Array = [
		["AlpineCameraMast",66.,20.2],["AlpineMarshalBooth",313.,-17.8],
		["AlpineTyreProtection",665.,-17.5],["AlpineTyreProtection",671.,-17.8],
		["AlpineMarshalBooth",809.,21.2],["AlpineCameraMast",1196.,-18.5],
		["AlpineTyreProtection",1295.,18.7],["AlpineTyreProtection",1301.,18.7],
		["AlpineMarshalBooth",1571.,19.5],["AlpineCameraMast",1744.,18.3],
		["AlpineTyreProtection",1834.,18.5],["AlpineTyreProtection",1840.,18.5],
		["AlpineMarshalBooth",2138.,-18.2],["AlpineCameraMast",2420.,-18.9],
		["AlpineMarshalBooth",2656.,17.9],["AlpineTyreProtection",2886.,-18.7],
	]
	for e: Array in placements:
		var mesh:=meshes.get(e[0]) as Mesh
		if not mesh: continue
		var s: float=e[1]
		var off: float=e[2]
		var tr:=_frame(track,s,off,_track_yaw(track,s)+signf(off)*PI*.47)
		if not _clear(track,tr,mesh.get_aabb(),1.15): continue
		var higher: float=.25 if e[0]!="AlpineTyreProtection" else -.04
		tr.origin.y+=higher
		var node:=_object(root,mesh,"%s_%d"%[e[0],s],tr,120.0 if e[0]=="AlpineTyreProtection" else 218.0,quality in ["high","cinematic"] and e[0]=="AlpineMarshalBooth")
		node.set_meta("station_m",s)
		n+=1
	return n
