extends RefCounted
## Decorative Blender prototypes. The route/apron, circuit physics and terrain
## triangles are never altered by these groups.

const PACK := "res://assets/tracks/apex-park-v2-biomes.glb"
const Terrain = preload("res://scripts/presentation/apex_park_terrain.gd")
const WholeLap = preload("res://scripts/presentation/apex_park_whole_lap.gd")
const ZONES := [
	# start, end, lateral sign, density; opposite sides are intentional openings
	[382.0, 675.0, 1.0, 1.0],
	[674.0, 836.0, -1.0, 0.78],
	[849.0, 1018.0, 1.0, 0.62],
	[1112.0, 1408.0, -1.0, 0.48],
	[1420.0, 1550.0, -1.0, 0.38],
	[1758.0, 1927.0, 1.0, 0.86],
	[1870.0, 2232.0, 1.0, 1.0],
	[1942.0, 2095.0, -1.0, 0.74],
	[2324.0, 2508.0, -1.0, 0.71],
]
const CUTS := [
	# s, side, extent, depth; a broken mineral face beneath the right forest shelf
	[480.0, 1.0, 96.0, 29.0], [650.0, 1.0, 54.0, 35.0],
	[774.0, -1.0, 51.0, 34.0], [1000.0, 1.0, 41.0, 26.0],
	[1239.0, -1.0, 89.0, 34.0], [1375.0, -1.0, 60.0, 30.0],
	[1810.0, 1.0, 74.0, 31.0], [1949.0, 1.0, 76.0, 34.0],
	[2090.0, 1.0, 80.0, 31.0], [2164.0, 1.0, 51.0, 24.0],
	[2390.0, -1.0, 64.0, 36.0],
]
const MEADOWS := [
	[317.0, 386.0, -1.0], [577.0, 695.0, -1.0], [792.0, 913.0, 1.0],
	[1132.0, 1326.0, 1.0], [1380.0, 1600.0, 1.0], [1750.0, 1925.0, -1.0],
	[2280.0, 2450.0, 1.0], [2478.0, 2554.0, -1.0],
]

# The old verge and distant cover remain. Replace the old near trees only
# in deliberately composed v2 bands; otherwise preserve the complete artwork.
static func replaces_near_trees(station: float, offset: float) -> bool:
	if absf(offset) < 18.0 or absf(offset) > 102.0: return false
	for zone: Array in ZONES:
		if station >= zone[0] and station <= zone[1] and signf(offset) == zone[2]:
			return true
	for zone: Array in MEADOWS:
		if station >= zone[0] and station <= zone[1] and signf(offset) == zone[2] and absf(offset) <= 43.0:
			return true
	return false


static func attach(root: Node3D, track, quality: String, terrain = null) -> void:
	var pack := load(PACK) as PackedScene
	if pack == null: return
	var catalog := pack.instantiate()
	var meshes := {}
	# GLTF preserves the paint attribute but Godot's imported shared material
	# doesn't automatically treat Blender's shader node as vertex albedo.
	var finish := StandardMaterial3D.new()
	finish.resource_name = "Park v2 / painted ecological palette"
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = false
	finish.roughness = .88
	finish.metallic_specular = .23
	# One shared layer of cool skylight separates the outer ridge from the foothills.
	var outer_ridge := finish.duplicate() as StandardMaterial3D
	outer_ridge.albedo_color = Color("e1edf6")
	outer_ridge.emission_enabled = true
	outer_ridge.emission = Color("829eb6")
	outer_ridge.emission_energy_multiplier = .14
	var foliage := finish.duplicate() as StandardMaterial3D
	foliage.resource_name = "Park v2 / shaded foliage"
	foliage.emission_enabled = true
	foliage.emission = Color("566e5d")
	foliage.emission_energy_multiplier = .13
	for item: Node in catalog.get_children():
		if item is MeshInstance3D:
			var model := item.mesh as ArrayMesh
			var green := str(item.name) in ["SilverFir","RidgePine","BlueSpruce","SunAspen","PineBelt","WoodlandCanopy","JuniperBed","HeatherBed"]
			var surface := foliage if green else finish
			if str(item.name) in ["FarRidge", "WestRidge", "EastRidge"]:
				surface = outer_ridge
			model.surface_set_material(0, surface)
			meshes[str(item.name)] = model
	preload("res://scripts/presentation/apex_park_botanic.gd").replace_trees(meshes)
	if meshes.size() < 17 or not meshes.has("WoodlandCanopy"):
		push_warning("APEX Park v2 biome atlas is incomplete")
		catalog.free()
		return
	catalog.free()
	if terrain == null: terrain = Terrain.new()
	var palette := Node3D.new()
	palette.name = "ParkV2Biomes"
	root.add_child(palette)
	var groups := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 6112395
	var low := quality == "low"
	var detailed := quality in ["high","cinematic"]
	_forests(groups,track,terrain,rng,low,detailed)
	_rock_faces(groups,track,terrain,rng,low,detailed)
	var infill := _woodland_infill(groups,track,terrain,low,detailed)
	_meadows(groups,track,terrain,rng,low,detailed)
	_horizon(palette,meshes,terrain)
	var total := 0
	var trees := 0
	var rocks := 0
	var ground_cover := 0
	for key: String in groups:
		var batch: Dictionary = groups[key]
		var mesh: Mesh = meshes[batch.prototype]
		var poses: Array[Transform3D] = batch.poses
		var is_rock: bool = batch.prototype in ["SlateCut","GraniteTor","GlacialErratic"]
		var is_tree: bool = batch.prototype in ["SilverFir","RidgePine","BlueSpruce","SunAspen","PineBelt","WoodlandCanopy"]
		if is_rock or is_tree:
			var bounds := mesh.get_aabb()
			var checked: Array[Transform3D] = []
			for pose in poses:
				if _clear_footprint(track,bounds,pose): checked.append(pose)
			poses = checked
		var count := poses.size()
		if count == 0: continue
		total += count
		if is_tree: trees += count
		elif is_rock: rocks += count
		else: ground_cover += count
		var draw := MultiMesh.new()
		draw.transform_format = MultiMesh.TRANSFORM_3D
		draw.mesh = mesh
		draw.instance_count = count
		for i in count:
			draw.set_instance_transform(i,poses[i])
		var layer := MultiMeshInstance3D.new()
		layer.name = key
		layer.multimesh = draw
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if batch.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.visibility_range_end = batch.range
		if is_tree and batch.prototype != "WoodlandCanopy": layer.lod_bias = .82
		palette.add_child(layer)
	palette.set_meta("prototypes",meshes.size())
	palette.set_meta("instances",total)
	palette.set_meta("trees",trees)
	palette.set_meta("infill_candidates",infill)
	palette.set_meta("rocks",rocks)
	palette.set_meta("ground_cover",ground_cover)
	palette.set_meta("ridge_meshes",10)
	palette.set_meta("decorative_only",true)


static func _clear_footprint(track,bounds: AABB,pose: Transform3D) -> bool:
	# Test actual transformed horizontal bounds rather than just the pivot.
	# Tiny plants are authored separately with enough margin for their AABBs.
	for x in [bounds.position.x,bounds.get_center().x,bounds.end.x]:
		for z in [bounds.position.z,bounds.get_center().z,bounds.end.z]:
			var p := pose*Vector3(x,0,z)
			if not track.clear_of_samples(p.x,p.z,track.apron+1.4): return false
	return true


static func _position(track, terrain, station: float, lateral: float) -> Vector3:
	var t: Dictionary = track.at(station)
	var x: float = t.x+t.rx*lateral
	var z: float = t.z+t.rz*lateral
	return Vector3(x,terrain.height_at(x,z),z)


static func _pose(position: Vector3, yaw: float, size: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),position)


static func _queue(groups: Dictionary, proto: String, pose: Transform3D, radius: float, max_range: float, shadow := false) -> void:
	var p := pose.origin
	var key := "%s_%d_%d%s" % [proto,floori(p.x/radius),floori(p.z/radius),"_s" if shadow else ""]
	if not groups.has(key):
		var poses: Array[Transform3D] = []
		groups[key] = {"prototype":proto,"poses":poses,"range":max_range,"shadow":shadow}
	groups[key].poses.append(pose)


static func _forests(groups: Dictionary, track, terrain, rng: RandomNumberGenerator, low: bool, detailed: bool) -> void:
	for zone: Array in ZONES:
		var count := int((float(zone[1])-float(zone[0]))/(13.0 if low else 8.6 if detailed else 10.5))
		for row in (3 if low else 4):
			for i in count:
				var station := float(zone[0])+float(i)*(float(zone[1])-float(zone[0]))/maxi(1,count-1)+rng.randf_range(-4.3,4.3)
				var grove := clampf(0.52+.31*sin(.089*station+row*.65)+.39*sin(.028*station+1.6),.14,1.0)
				if rng.randf() > float(zone[3]) * grove + (0.25 if row > 0 else .19): continue
				var offset: float = float(zone[2]) * (28.0+row*18.0+rng.randf_range(-5.0,10.0))
				var ground := _position(track,terrain,station,offset)
				if not track.clear_of_samples(ground.x,ground.z,21.5): continue
				ground.y -= .33
				var pick := rng.randf()
				var proto := "WoodlandCanopy" if row >= 2 else "SilverFir" if pick < .40 else "RidgePine" if pick < .68 else "BlueSpruce" if pick < .94 else "SunAspen"
				var scale := rng.randf_range(.72,1.29)*(1.12 if row == 0 else 1.0)
				if low and row == 0 and pick < .33: proto = "PineBelt"
				var near := row == 0 and detailed and i%5 == 0
				# Change species by district without shifting the placement RNG.
				if row < 2 and proto != "PineBelt":
					if station < 850.0 and pick > .67: proto = "SunAspen"
					elif station > 1740.0 and station < 2250.0 and pick < .53: proto = "BlueSpruce"
				var tree_pose := _pose(ground,rng.randf_range(0,TAU),Vector3(scale*.99,scale*rng.randf_range(.90,1.10),scale))
				if WholeLap.reserves_plot(station,offset):
					continue
				# Vary the aspect at the root before validating the full canopy footprint.
				var aspect := sin(station*.39+offset*.23)
				tree_pose.basis = tree_pose.basis.scaled_local(Vector3(1.05+.14*aspect,.94-.12*aspect,1.05+.12*aspect))
				_queue(groups,proto,tree_pose,232.0,640.0 if proto == "WoodlandCanopy" else 350.0,near)
				if row == 0 and i%3 == 0:
					_queue(groups,"JuniperBed",_pose(ground+Vector3(1.7,.28,1.3),rng.randf_range(0,TAU),Vector3.ONE*rng.randf_range(1.3,2.1)),160.0,210.0)


static func _woodland_infill(groups: Dictionary, track, terrain, low: bool, detailed: bool) -> int:
	# Plant gaps between the authored near and far belts, not a second row
	# superimposed on the existing forest. Individual seed and placement
	# thresholds keep the rock and meadow generations unchanged.
	var rng := RandomNumberGenerator.new()
	rng.seed = 318612
	var occupied: Array[Vector2] = []
	var scree: Array[Vector2] = []
	for batch: Dictionary in groups.values():
		var rock: bool = batch.prototype in ["SlateCut","GraniteTor"]
		if not rock and batch.prototype not in ["SilverFir","RidgePine","BlueSpruce","SunAspen","PineBelt","WoodlandCanopy"]: continue
		for pose: Transform3D in batch.poses:
			var p := Vector2(pose.origin.x,pose.origin.z)
			if rock: scree.append(p)
			else: occupied.append(p)
	var count := 0
	var spacing := 14.0 if low else 7.6 if detailed else 10.0
	for zone: Array in ZONES:
		if zone[3] < .65: continue # leave open approaches and panoramas open
		var extent: float = zone[1]-zone[0]
		for row in (1 if low else 2):
			for i in floori(extent/spacing):
				var station: float = zone[0]+(float(i)+(.58 if row else .19))*spacing+rng.randf_range(-2.2,2.2)
				var offset: float = zone[2]*(35.0+row*20.0+rng.randf_range(-6.0,6.0))
				var ground := _position(track,terrain,station,offset)
				if WholeLap.reserves_plot(station,offset): continue
				var plan := Vector2(ground.x,ground.z)
				if not track.clear_of_samples(ground.x,ground.z,24.0): continue
				if _within(occupied,plan,49.0) or _within(scree,plan,67.24): continue
				occupied.append(plan)
				ground.y -= .40
				var scale := rng.randf_range(.78,1.27)
				var aspect := Vector3(scale*rng.randf_range(.86,1.15),scale*rng.randf_range(.90,1.14),scale)
				_queue(groups,"WoodlandCanopy",_pose(ground,rng.randf_range(0,TAU),aspect),232.0,640.0)
				count += 1
	return count


static func _within(points: Array[Vector2], position: Vector2, squared_limit: float) -> bool:
	for p in points:
		if p.distance_squared_to(position) < squared_limit: return true
	return false


static func _rock_faces(groups: Dictionary, track, terrain, rng: RandomNumberGenerator, low: bool, detailed: bool) -> void:
	for cut: Array in CUTS:
		var n := maxi(2,roundi(cut[2]/(14.0 if low else 10.0)))
		for i in n:
			var station := float(cut[0])+i*float(cut[2])/maxi(n-1,1)+rng.randf_range(-1.1,1.8)
			var cut_offset: float = float(cut[1])*(float(cut[3])+rng.randf_range(-3.0,6.0))
			if WholeLap.reserves_plot(station,cut_offset): continue
			var ground := _position(track,terrain,station,cut_offset)
			if not track.clear_of_samples(ground.x,ground.z,24.0): continue
			var turn: Dictionary = track.at(station)
			var theta := atan2(float(turn.tx),float(turn.tz))
			var peak := sin(PI*(i+.58)/float(n))
			var size := Vector3(rng.randf_range(.62,1.04),(.46+.57*peak)*rng.randf_range(.79,1.18),rng.randf_range(.72,1.22))
			ground.y -= 1.13
			var model := "SlateCut" if i%4 != 0 else "GraniteTor"
			_queue(groups,model,_pose(ground,theta+rng.randf_range(-.27,.23),size),196.0,435.0,detailed and i%3 == 1)
			if not low or i%2 == 0:
				var prefix := _position(track,terrain,station+3.1,float(cut[1])*(float(cut[3])-6.9))
				if track.clear_of_samples(prefix.x,prefix.z,21.0):
					prefix.y -= .66
					_queue(groups,"GlacialErratic",_pose(prefix,rng.randf_range(0,TAU),Vector3.ONE*rng.randf_range(.46,1.36)),154.0,256.0)
					_queue(groups,"JuniperBed",_pose(prefix+Vector3(2.4,.42,1.1),rng.randf_range(0,TAU),Vector3.ONE*rng.randf_range(1,2.1)),160.0,210.0)


static func _meadows(groups: Dictionary, track, terrain, rng: RandomNumberGenerator, low: bool, detailed: bool) -> void:
	for zone: Array in MEADOWS:
		var stride := 10.0 if low else 6.6 if detailed else 8.3
		var n := int((float(zone[1])-float(zone[0]))/stride)
		for index in n:
			var s := float(zone[0])+float(index)*stride
			var wave := .5+.5*sin(s*.048)
			for j in (2 if low else 3):
				var station := s+rng.randf_range(-2.8,2.8)
				var offset := float(zone[2])*(16.9+float(j)*4.8+rng.randf_range(-.4,2.9)+2.5*wave)
				if WholeLap.reserves_plot(station,offset): continue
				var ground := _position(track,terrain,station,offset)
				if not track.clear_of_samples(ground.x,ground.z,15.2): continue
				ground.y -= .03
				var chance := rng.randf()
				var proto := "AlpineGold" if chance < .29 else "WhiteYarrow" if chance < .57 else "HeatherBed" if chance < .84 else "JuniperBed"
				var scale := rng.randf_range(.65,1.26) * (.8 if j==0 else 1.1)
				if proto.ends_with("Bed") and j==0: scale *= .68
				_queue(groups,proto,_pose(ground,rng.randf_range(0,TAU),Vector3(scale*1.65,scale,scale*1.28)),136.0,148.0)
				if j==2 and chance > .79 and track.clear_of_samples(ground.x,ground.z,20.0):
					_queue(groups,"GlacialErratic",_pose(ground-Vector3(0,.35,0),rng.randf_range(0,TAU),Vector3.ONE*rng.randf_range(.34,.66)),154.0,256.0)


static func _horizon(parent: Node3D, meshes: Dictionary, terrain) -> void:
	# Two connected ridges offset in depth. Broad overlapping skirts conceal
	# seams below the crest without a ring of identical isolated pyramids.
	var landmarks := [
		["NearRidge",420,-934,4.35,1.30,2.1,0.12],
		["NearRidge",-427,-974,4.16,1.26,2.5,-0.28],
		["FarRidge",405,-1480,4.93,2.95,2.8,0.08],
		["WestRidge",-540,-1475,5.08,3.01,2.8,-0.24],
		["EastRidge",1333,-490,5.30,2.71,2.98,-1.19],
		["EastRidge",1362,523,4.99,2.52,2.3,-1.66],
		["WestRidge",-1340,-397,5.40,2.40,2.9,1.25],
		["WestRidge",-1235,577,4.81,2.32,2.5,1.71],
		["NearRidge",-482,1163,4.45,1.16,2.36,2.83],
		["FarRidge",452,1450,4.83,2.29,2.5,2.95],
	]
	for e: Array in landmarks:
		var node := MeshInstance3D.new()
		node.name = e[0]
		node.mesh = meshes[e[0]]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ground: float = terrain.height_at(e[1],e[2])
		node.transform = _pose(Vector3(e[1],ground-14.0,e[2]),e[6],Vector3(e[3],e[4],e[5]))
		parent.add_child(node,true)