extends RefCounted
## Blender-authored Technical/Final Approach sector, presentation only.
const ASSET := "res://assets/tracks/apex-park-v2-technical.glb"
const Terrain = preload("res://scripts/presentation/apex_park_terrain.gd")
const BRIDGE_STATION := 1970.0
const REPLACED_MARSHAL_STATIONS := [1408,1610,1910,2220,2378,2515]
const SHELTERS := [[1408.0,-20.4],[1610.0,20.4],[1910.0,21.5],[2220.0,20.8],[2378.0,-20.5],[2515.0,20.5]]
const CAMERAS := [[1462.0,22.0],[1839.0,-23.0],[2167.0,-23.5],[2443.0,23.0]]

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
	if not (meshes.has("WoodlandCrossingV2") and meshes.has("WoodlandCrossingTitle") and meshes.has("MarshalShelterV2") and meshes.has("BroadcastTowerV2")):
		push_error("APEX Park technical art is incomplete")
		return
	var sector := Node3D.new()
	sector.name = "APEXParkTechnicalV2"
	root.add_child(sector)
	var bridge := _place(sector,"WoodlandCrossingV2",meshes.WoodlandCrossingV2,_pose(track,BRIDGE_STATION,0.0,false),750.0,true)
	_place(bridge,"WoodlandCrossingTitle",meshes.WoodlandCrossingTitle,Transform3D.IDENTITY,440.0,false)
	for entry in SHELTERS:
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(3.4,2.1)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		_place(sector,"MarshalShelter_%d" % int(entry[0]),meshes.MarshalShelterV2,pose,285.0,quality in ["high","cinematic"])
	for index in CAMERAS.size():
		if quality == "low" and index % 2 == 1: continue
		var entry: Array = CAMERAS[index]
		var pose := _pose(track,entry[0],entry[1],true)
		if not _safe_base(track,pose,Vector2(1.75,1.5)): continue
		pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)
		_place(sector,"BroadcastTower_%d" % int(entry[0]),meshes.BroadcastTowerV2,pose,335.0,false)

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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
