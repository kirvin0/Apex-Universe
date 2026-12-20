extends RefCounted
## Blender-authored Technical/Final Approach sector, presentation only.
const ASSET := "res://assets/tracks/apex-park-v2-technical.glb"
const Terrain = preload("res://scripts/presentation/apex_park_terrain.gd")
const BRIDGE_STATION := 1970.0
const REPLACED_MARSHAL_STATIONS := [1408,1610,1910,2220,2378,2515]
const SHELTERS := [[1408.0,-17.9],[1610.0,18.3],[1910.0,18.8],[2220.0,18.2],[2378.0,-18.0],[2515.0,18.1]]
const CAMERAS := [[1462.0,22.0],[1839.0,-23.0],[2167.0,-23.5],[2443.0,23.0]]
const JERSEY_STATIONS := [[1440.0,18.1],[1938.0,18.3],[2482.0,-17.5]]
const TYRE_BANKS := [[1389.0,-16.3],[1629.0,17.0],[1938.0,-17.2],[2205.0,-16.3],[2364.0,16.3],[2502.0,-16.2]]

static func attach(root: Node3D, track, quality: String, terrain = null) -> void:
	var source := load(ASSET) as PackedScene
	if source == null:
		push_error("APEX Park technical art is missing")
		return
	if terrain == null: terrain = Terrain.new()
	var prototypes := source.instantiate()
	var meshes := {}
	for node: MeshInstance3D in prototypes.find_children("*","MeshInstance3D",true,false):
		meshes[str(node.name)] = node.mesh
	prototypes.free()
	if not (meshes.has("WoodlandCrossingV2") and meshes.has("WoodlandCrossingTitle") and meshes.has("MarshalShelterV2") and meshes.has("BroadcastTowerV2") and meshes.has("CameraJerseyStation") and meshes.has("TracksideTyreBank")):
		push_error("APEX Park technical art is incomplete")
		return
	var sector := Node3D.new()
	sector.name = "APEXParkTechnicalV2"
	root.add_child(sector)
	var bridge := _place(sector,"WoodlandCrossingV2",meshes.WoodlandCrossingV2,_pose(track,BRIDGE_STATION,0.0,false),750.0,true)
	_place(bridge,"WoodlandCrossingTitle",meshes.WoodlandCrossingTitle,Transform3D.IDENTITY,440.0,false)
	for index in SHELTERS.size():
		var entry: Array = SHELTERS[index]
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(3.82,2.27)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		var booth := _place(sector,"MarshalShelter_%d" % int(entry[0]),meshes.MarshalShelterV2,pose,240.0,quality in ["high","cinematic"])
		_station_number(booth,index+3)
	for index in CAMERAS.size():
		if quality == "low" and index % 2 == 1: continue
		var entry: Array = CAMERAS[index]
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(1.75,1.5)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		_place(sector,"BroadcastTower_%d" % int(entry[0]),meshes.BroadcastTowerV2,pose,265.0,false)
	_trackside_fitments(sector,track,meshes,terrain,quality)

static func _station_number(booth: Node3D, number: int) -> void:
	var badge := Label3D.new()
	badge.name = "TimingBoxNumber"
	badge.text = "T%d" % number
	badge.font_size = 100
	badge.pixel_size = .011
	badge.outline_size = 0
	badge.modulate = Color("edf0ec")
	badge.position = Vector3(-1.43,1.72,1.76)
	badge.shaded = false
	badge.visibility_range_end = 140.0
	booth.add_child(badge)

static func _trackside_fitments(sector: Node3D, track, meshes: Dictionary, terrain, quality: String) -> void:
	for index in JERSEY_STATIONS.size():
		if quality == "low" and index == 2: continue
		var entry: Array = JERSEY_STATIONS[index]
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(2.44,1.48)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		_place(sector,"CameraJersey_%d" % int(entry[0]),meshes.CameraJerseyStation,pose,208.0,false)
	for index in TYRE_BANKS.size():
		if quality == "low" and index % 2 == 1: continue
		var entry: Array = TYRE_BANKS[index]
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(3.54,.9)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		_place(sector,"TracksideTyres_%d" % int(entry[0]),meshes.TracksideTyreBank,pose,175.0,false)
static func _safe_base(track, pose: Transform3D, extents: Vector2) -> bool:
	for x: float in [-extents.x,0.0,extents.x]:
		for z: float in [-extents.y,0.0,extents.y]:
			var sample := pose * Vector3(x,0,z)
			if not track.clear_of_samples(sample.x,sample.z,track.apron+1.35): return false
	return true

static func _pose(track, station: float, offset: float, facing_road: bool) -> Transform3D:
	var frame: Dictionary = track.at(station)
	var yaw := atan2(float(frame.tx),float(frame.tz))
	if facing_road: yaw += -PI * .5 if offset > 0 else PI * .5
	return Transform3D(Basis(Vector3.UP,yaw),Vector3(frame.x+frame.rx*offset,frame.y,frame.z+frame.rz*offset))

static func _place(parent: Node3D,label: String,model: Mesh,pose: Transform3D,far: float,shadows: bool) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = model
	instance.transform = pose
	instance.visibility_range_end = far
	instance.visibility_range_end_margin = 18.0
	preload("res://scripts/presentation/render_profile.gd").soften_distance(instance)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
