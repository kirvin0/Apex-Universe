extends RefCounted
## Coherent full-lap art, installed without touching the imported physical road.
const PACKS := [
	"res://assets/tracks/apex-park-full-lap-arrival.glb",
	"res://assets/tracks/apex-park-full-lap-landscape.glb",
	"res://assets/tracks/apex-park-full-lap-works.glb",
	"res://assets/tracks/apex-park-full-lap-details.glb",
]
const ARCHITECTURE := "res://assets/tracks/apex-park-circuit-architecture.glb"

static func replace_architecture(meshes: Dictionary, finish: Material) -> void:
	var pack := load(ARCHITECTURE) as PackedScene
	if pack == null: return
	var graph := pack.instantiate()
	for node: MeshInstance3D in graph.find_children("*","MeshInstance3D",true,false):
		var id := str(node.name)
		if not meshes.has(id): continue
		var mesh := node.mesh as ArrayMesh
		if mesh and mesh.get_surface_count() == 1:
			mesh.surface_set_material(0,finish)
			meshes[id] = mesh
	graph.free()

# Model, station, lateral offset, distinct district, render range, casting.
const LANDMARKS := [
	["ArenaMediaCenter", 315.0, 23.8, 0, 340.0, true],
	["ArenaTimingDisplay", 350.0, 20.0, 0, 225.0, false],
	["WoodlandRangerStation", 665.0, -25.0, 1, 295.0, true],
	["WoodlandTrailBoard", 546.0, -23.0, 1, 160.0, false],
	["RidgeViewingGallery", 1110.0, 24.5, 2, 345.0, true],
	["PanoramaObservationDeck", 1080.0, -28.0, 2, 215.0, false],
	["ChicaneRaceControl", 1515.0, -23.8, 3, 295.0, true],
	["TechnicalCameraDeck", 1665.0, 25.0, 3, 205.0, false],
	["WoodlandBridgeApproach", 2010.0, -29.5, 4, 280.0, true],
	["FinishServicePavilion", 2453.0, 23.0, 4, 320.0, true],
	["ReturnFinishMonument", 2526.0, -22.0, 4, 205.0, false],
]
const TREES := [
	["WoodlandOldFir", 466.0, 26.0, 1, 245.0, true],
	["RidgeWindPine", 1124.0, -29.0, 2, 240.0, true],
	["WoodlandOldFir", 1850.0, 28.0, 4, 245.0, true],
	["RidgeWindPine", 2242.0, 27.0, 4, 240.0, true],
]


static func reserves_plot(station: float, offset: float) -> bool:
	if preload("res://scripts/presentation/apex_park_outposts.gd").reserved(station,offset):
		return true
	# The old procedural belt crossed two grandstand footprints and put
	# mature trees through seats and roofs. Keep the rear woodland behind them.
	if offset < -9.0 and offset > -59.0 and (absf(station-118.0) < 70.0 or absf(station-292.0) < 59.0):
		return true
	# Leave deliberately shaped grounds around new architecture. This filters
	# automatic visual planting only; it has no effect on the car or course.
	for item: Array in LANDMARKS:
		if absf(station-item[1]) < 12.0 and absf(offset-item[2]) < 8.0:
			return true
	for item: Array in TREES:
		if absf(station-item[1]) < 6.0 and absf(offset-item[2]) < 6.0:
			return true
	return false


static func attach(venue: Node3D, track, terrain, quality: String, finish: Material, architecture: Material) -> Dictionary:
	var meshes := {}
	for path: String in PACKS:
		var pack := load(path) as PackedScene
		if pack == null:
			push_warning("APEX Park whole-lap art missing: " + path)
			continue
		var temporary := pack.instantiate()
		for item: MeshInstance3D in temporary.find_children("*", "MeshInstance3D", true, false):
			var mesh := item.mesh as ArrayMesh
			if mesh == null or mesh.get_surface_count() != 1:
				continue
			var id := String(item.name)
			var structure := LANDMARKS.any(func(entry): return entry[0] == id)
			mesh.surface_set_material(0, architecture if structure else finish)
			meshes[id] = mesh
		temporary.free()
	replace_architecture(meshes,architecture)
	preload("res://scripts/presentation/apex_park_botanic.gd").replace_trees(meshes,quality)
	var cluster := Node3D.new()
	cluster.name = "WholeLapArt"
	venue.add_child(cluster)
	var district_count := PackedInt32Array([0,0,0,0,0])
	var visible_count := 0
	var buildings := 0
	for entry: Array in LANDMARKS + TREES:
		var mesh := meshes.get(entry[0]) as ArrayMesh
		if mesh == null:
			continue
		var frame: Dictionary = track.at(entry[1])
		var offset: float = entry[2]
		var point := Vector3(frame.x+frame.rx*offset, frame.y, frame.z+frame.rz*offset)
		var heading := atan2(float(frame.tx), float(frame.tz)) + (-PI/2.0 if offset>0 else PI/2.0)
		var tree: bool = entry in TREES
		if tree:
			heading += float(entry[1])*.031
		var pose := Transform3D(Basis(Vector3.UP, heading), point)
		var box := mesh.get_aabb()
		if not clears_apron(track,pose,box):
			push_warning("APEX Park whole-lap art outside clearance: " + entry[0])
			continue
		var ground: float = terrain.height_at(point.x,point.z)
		var low_foundation := ground
		for x: float in [box.position.x,box.end.x]:
			for z: float in [box.position.z,box.end.z]:
				var foot := pose * Vector3(x,0,z)
				low_foundation = minf(low_foundation,terrain.height_at(foot.x,foot.z))
		pose.origin.y = ground-.21 if tree else minf(ground-.12,low_foundation+.27)
		var node := MeshInstance3D.new()
		node.name = "%s_%d" % [entry[0],entry[1]]
		node.mesh = mesh
		node.transform = pose
		node.visibility_range_end = entry[4]
		node.visibility_range_end_margin = 18.0
		preload("res://scripts/presentation/render_profile.gd").soften_distance(node)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if entry[5] and quality in ["high","cinematic"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("whole_lap_district",entry[3])
		node.set_meta("station_m",entry[1])
		cluster.add_child(node)
		if not tree:
			buildings += 1
			district_count[entry[3]] += 1
		visible_count += 1
	cluster.set_meta("district_counts", district_count)
	return { "count": visible_count, "built_landmarks": buildings, "districts": district_count }


static func clears_apron(track, pose: Transform3D, footprint: AABB) -> bool:
	for x: float in [footprint.position.x,footprint.get_center().x,footprint.end.x]:
		for z: float in [footprint.position.z,footprint.get_center().z,footprint.end.z]:
			var p := pose * Vector3(x,0,z)
			if not track.clear_of_samples(p.x,p.z,track.apron+1.4):
				return false
	return true
