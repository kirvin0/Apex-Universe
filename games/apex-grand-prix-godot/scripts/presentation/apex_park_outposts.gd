extends RefCounted
## Reuse the valley's original modules and wheel contact points, with the
## circuit's own terrain, lighting and clearances. Distances are lap metres.
const DISTRICTS = preload("res://scripts/roam/settlements.gd")
const FINISH = preload("res://scripts/presentation/apex_park_works.gdshader")
const SITES := [
	# Station, signed offset, extra yaw from facing the course, exclusion radius.
	["Shack",529.,29.,0.,12.], ["Woodpile",540.,30.,88.,6.],
	["Marshal",624.,-20.5,79.,5.], ["Beacon",692.,-24.,0.,5.],
	["Shack",931.,-27.,0.,11.], ["Woodpile",921.,-27.,90.,6.],
	["Marshal",956.,-21.,-72.,5.],
	["GarageTent",1070.,25.,0.,11.], ["Marshal",1070.,24.,12.,4.],
	["Pallet",1074.,24.,0.,3.], ["Beacon",1154.,22.,0.,5.],
	["SkidTrailer",1377.,-27.,90.,10.], ["Drums",1372.,-22.,0.,3.],
	["Forklift",1384.,-23.,-49.,4.], ["Marshal",1634.,22.,-78.,5.],
	["Shack",1791.,28.,0.,12.], ["Woodpile",1802.,29.,90.,6.],
	["GarageTent",1891.,-25.,0.,11.], ["Forklift",1893.,-23.,18.,4.],
	["Pallet",1887.,-24.,0.,3.], ["Drums",1887.,-27.,0.,3.],
	["Shack",2084.,27.,0.,12.], ["Woodpile",2073.,28.,90.,6.],
	["Beacon",2302.,24.,0.,5.], ["Marshal",2406.,-24.,74.,5.],
	["GarageTent",2458.,-24.,0.,11.], ["Marshal",2456.,-23.,-12.,4.],
	["Drums",2462.,-26.,0.,3.], ["Pallet",2462.,-23.,0.,3.],
	["FreightTeal",2474.,-24.,90.,9.], ["Forklift",2485.,-23.,-68.,4.],
]
static var _models := {}

static func reserved(s: float, offset: float) -> bool:
	for site: Array in SITES:
		if absf(s-site[1]) < site[4] and absf(offset-site[2]) < site[4]:
			return true
	return false

static func _load_models() -> void:
	var scene := (load(DISTRICTS.SOURCE) as PackedScene).instantiate()
	for item: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		for site: Array in SITES:
			if str(item.name) == site[0]:
				_models[site[0]] = item.mesh
				break
	scene.free()

static func attach(venue: Node3D, track, terrain, quality: String) -> int:
	if _models.is_empty(): _load_models()
	var root := Node3D.new()
	root.name = "BlackstoneOutposts"
	venue.add_child(root)
	var paint := ShaderMaterial.new()
	paint.shader = FINISH
	for site: Array in SITES:
		var id: String = site[0]
		var small := id in ["Drums","Pallet","Woodpile"]
		if small and quality == "low": continue
		var frame: Dictionary = track.at(site[1])
		var offset: float = site[2]
		var x: float = frame.x+frame.rx*offset
		var z: float = frame.z+frame.rz*offset
		var yaw := atan2(frame.tx,frame.tz)+signf(offset)*PI*.5+deg_to_rad(site[3])
		var pose := DISTRICTS.seated(id,[x,terrain.height_at(x,z),z,-yaw],terrain)
		var model: Mesh = _models[id]
		var box := model.get_aabb()
		var safe := true
		var low := pose.origin.y
		var high := low
		for dx: float in [box.position.x,box.get_center().x,box.end.x]:
			for dz: float in [box.position.z,box.get_center().z,box.end.z]:
				var foot := pose*Vector3(dx,0,dz)
				if not track.clear_of_samples(foot.x,foot.z,track.apron+1.4): safe = false
				var y: float = terrain.height_at(foot.x,foot.z)
				low = minf(low,y)
				high = maxf(high,y)
		if not safe: continue
		if not DISTRICTS.GEAR.has(id):
			# Fixed buildings stay upright. Temporary tents and cargo follow the bank.
			if id in ["FreightTeal","Pallet","Drums","Woodpile","SkidTrailer","GarageTent"]:
				var across := pose.basis.x*box.size.x*.44
				var along := pose.basis.z*box.size.z*.44
				var tilt := Vector3(_slope(terrain,pose.origin,across),1.,_slope(terrain,pose.origin,along))
				pose.basis *= Basis(Quaternion(Vector3.UP,tilt.normalized()))
				pose.origin.y -= .16 if id == "FreightTeal" else .06
			else:
				pose.origin.y = minf(low-box.position.y-.08,lerpf(low,high,.74 if id == "Shack" else .4))
		var prop := MeshInstance3D.new()
		prop.name = "%s_%d" % [id,site[1]]
		prop.mesh = model
		prop.material_override = paint
		prop.transform = pose
		prop.visibility_range_end = 145. if small else 235. if DISTRICTS.GEAR.has(id) else 420.
		prop.visibility_range_end_margin = 12.
		preload("res://scripts/presentation/render_profile.gd").soften_distance(prop)
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality in ["high","cinematic"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(prop)
		terrain.shade_ground(pose.origin,maxf(box.size.x,box.size.z)*.68)
		if id in ["GarageTent","SkidTrailer","FreightTeal","Marshal","Forklift","Drums","Pallet"]:
			terrain.service_pad(pose,box.size)
	return root.get_child_count()

static func _slope(terrain, centre: Vector3, axis: Vector3) -> float:
	var a := centre-axis
	var b := centre+axis
	return (terrain.height_at(a.x,a.z)-terrain.height_at(b.x,b.z))/(2.*axis.length())
