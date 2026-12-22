extends RefCounted
## Port Aurora scenery only. The authored road, kerbs, barriers and collision stay intact.

const HarborArt = preload("res://scripts/presentation/port_aurora_harbor_remaster.gd")
const BrakingBoards = preload("res://scripts/presentation/track_braking_boards.gd")
const CELL := 180.0
const PORT_ASPHALT_AGGREGATE = preload("res://assets/tracks/port-aurora-asphalt-aggregate.png")
const PORT_ASPHALT_NORMAL = preload("res://assets/tracks/port-aurora-asphalt-normal.png")
const PORT_WATER_NORMAL = preload("res://assets/tracks/port-aurora-water-normal.png")
const INK := Color("23313a")
const STEEL := Color("566771")
const CONCRETE := Color("929b9a")
const SAFETY := Color("e6ad43")
# Distance references for the two high-speed approaches into the dockside
# complexes. The braking points themselves remain up to the driver.
const BRAKING_ZONES := [Vector2(878.0, 1.0), Vector2(2080.0, 1.0)]
const BOARD_DISTANCES := [150, 100, 50]
const HERO_BERTH := 555.0
const CONTROL_STATION := 2118.0
const CONTROL_OFFSET := 40.0
const WORKSITE_OFFSETS := [Vector2(792.0, 60.0), Vector2(1640.0, 40.0), Vector2(2520.0, 45.0)]
const QUAY_SURFACE = preload("res://scripts/presentation/port_aurora_quay.gdshader")
const HARBOR_WATER := """
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform sampler2D water_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D estuary : filter_linear_mipmap, repeat_disable;
uniform bool fine_ripple = false;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	vec2 flow = vec2(.005,-.002)*TIME;
	vec2 chart = p/3072.+.5;
	float gust = texture(estuary,chart).b;
	vec2 wind = mat2(vec2(.927,.375),vec2(-.375,.927))*p;
	vec2 chop = texture(water_normal,wind*vec2(.019,.059)+flow+gust*.61).xy*2.-1.;
	vec2 swell = texture(water_normal,p.yx*.0069-flow*.31+gust).yx*2.-1.;
	if (fine_ripple) {
		chop += .45*(texture(water_normal,wind*vec2(.031,.153)-flow).xy*2.-1.);
	}
	vec3 ray = normalize(vec3(p.x,-2.2,p.y)-CAMERA_POSITION_WORLD);
	float depth = length(p-CAMERA_POSITION_WORLD.xz);
	float fresnel = pow(1.-clamp(-ray.y,0.,1.),3.);
	float wave = dot(chop,vec2(.51,.78));
	float band = clamp(.42+.12*swell.x+.11*swell.y+.19*wave+.82*(gust-.5),0.,1.);
	vec3 sea = mix(vec3(.083,.218,.268),vec3(.255,.472,.479),band);
	sea = mix(sea,vec3(.63,.679,.675),fresnel*.58);
	// The precomputed shore footprint anchors hulls to the water.
	vec2 shadow = textureLod(estuary,chart+chop*.0017,1.).rg;
	float nearby = textureLod(estuary,chart+chop*.0025,3.).g;
	sea *= 1.-.29*shadow.r-.30*nearby;
	sea += vec3(.095,.115,.107)*shadow.g*max(0.,wave);
	float wall = abs(p.y-276.62);
	float shoal = (1.-smoothstep(0.,47.,wall))*(1.-smoothstep(788.,814.,abs(p.x)));
	sea += vec3(.064,.118,.089)*shoal;
	sea += vec3(.24,.22,.17)*shoal*(1.-smoothstep(.25,1.9,abs(wall-2.6-wave)));
	float sun = pow(max(0.,dot(normalize(ray.xz+vec2(.0001)),vec2(-.809,.588))),16.);
	float glitter = smoothstep(.12,.58,wave+.25*swell.x);
	sea += vec3(.48,.295,.13)*sun*(.23+glitter)*(.32+.68*fresnel);
	sea = mix(sea,vec3(.84,.765,.682),smoothstep(880.,2460.,depth));
	ALBEDO = OUTPUT_IS_SRGB ? sea : pow(sea,vec3(2.2));
}
"""

static func _dress_water(circuit: Node3D, detailed: bool) -> bool:
	var water: MeshInstance3D
	for child: MeshInstance3D in circuit.find_children("*", "MeshInstance3D", true, false):
		if str(child.get_meta("source_name", child.name)) == "port-open-sea":
			water = child
			break
	if not water:
		return false
	var shader := Shader.new()
	shader.code = HARBOR_WATER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("water_normal", PORT_WATER_NORMAL)
	material.set_shader_parameter("estuary",preload("res://assets/tracks/port-aurora-estuary.png"))
	material.set_shader_parameter("fine_ripple", detailed)
	# Continue the same waterline behind the quay and into all side channels.
	var sea := PlaneMesh.new()
	sea.size = Vector2(6200.,6200.)
	water.mesh = sea
	water.transform = Transform3D(Basis.IDENTITY, Vector3(0.,-2.2,0.))
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.material_override = material
	var wall := circuit.find_child("port-seawall",true,false) as MeshInstance3D
	if wall:
		# End the old 3.5 km wall at the two ends of the 1608 m quay.
		wall.scale.x = 1608. / 3500.
	return true

static func _dress_quays(circuit: Node3D, detailed: bool) -> bool:
	var quay := circuit.find_child("port-concrete-quays", true, false) as MeshInstance3D
	if quay == null:
		return false
	var finish := ShaderMaterial.new()
	finish.shader = QUAY_SURFACE
	finish.set_shader_parameter("fine_grain", detailed)
	quay.material_override = finish
	return true


static func _dress_runoff(circuit: Node3D, detailed: bool) -> int:
	# Finish the original continuous strips, including the space beside the kerbs.
	# There is no second surface or visibility transition over the concrete.
	var edited := 0
	var shoulder := ShaderMaterial.new()
	shoulder.shader = preload("res://scripts/presentation/port_aurora_shoulder.gdshader")
	shoulder.set_shader_parameter("grain_map", HarborArt.GRAIN)
	shoulder.set_shader_parameter("detailed", detailed)
	var apron := ShaderMaterial.new()
	apron.shader = preload("res://scripts/presentation/port_aurora_apron_paint.gdshader")
	apron.set_shader_parameter("grain_map", HarborArt.GRAIN)
	apron.set_shader_parameter("across_start", 1.463636399)
	apron.set_shader_parameter("detailed", detailed)
	for title in ["Mesh_006", "Mesh_007", "Mesh_008", "Mesh_009"]:
		var item := circuit.find_child(title, true, false) as MeshInstance3D
		if not item: continue
		item.set_surface_override_material(0, shoulder if title in ["Mesh_006","Mesh_007"] else apron)
		edited += 1
	for title in ["Mesh_010", "Mesh_012"]:
		var item := circuit.find_child(title, true, false) as MeshInstance3D
		if not item or not item.mesh: continue
		var source := item.mesh.surface_get_material(0) as StandardMaterial3D
		if not source: continue
		var coating := source.duplicate() as StandardMaterial3D
		coating.roughness = .95
		coating.metallic_specular = .14
		coating.normal_enabled = false
		coating.texture_repeat = true
		coating.detail_enabled = true
		coating.detail_albedo = preload("res://assets/tracks/port-aurora-seawall.png")
		coating.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		item.set_surface_override_material(0, coating)
		edited += 1
	return edited


static func _cargo_yard(venue: Node3D) -> void:
	# Batches have local origins for frustum culling and imported mesh LODs.
	# Keep them visible from the high overview, including the rear of the yard.
	var source := load("res://assets/tracks/port-aurora-harbor-yard.glb") as PackedScene
	var yard := source.instantiate() as Node3D
	yard.name = "CargoYard"
	var coating := ShaderMaterial.new()
	coating.shader = preload("res://scripts/presentation/port_aurora_yard.gdshader")
	coating.set_shader_parameter("grain_map", HarborArt.GRAIN)
	coating.set_shader_parameter("shade_map", load("res://assets/tracks/port-aurora-harbor-yard-shade.png"))
	for section: MeshInstance3D in yard.find_children("*", "MeshInstance3D", true, false):
		section.material_override = coating
		section.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	venue.add_child(yard)


static func attach(circuit: Node3D, track, quality: String) -> Dictionary:
	var venue := Node3D.new()
	venue.name = "PortAuroraVenue"
	circuit.add_child(venue)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.78
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var authored_containers := HarborArt._meshes("works")
	var containers: Array[Mesh] = []
	var distant_containers: Array[Mesh] = []
	var container_names := ["HarborContainerBlue", "HarborContainerOxide", "HarborContainerOchre", "HarborContainerTeal"]
	var distant_container_names := ["HarborContainerBlueLOD", "HarborContainerOxideLOD", "HarborContainerOchreLOD", "HarborContainerTealLOD"]
	var fallback_colors := [Color("47768a"), Color("b46e50"), Color("c4a354"), Color("657d70")]
	for i in container_names.size():
		var authored := authored_containers.get(container_names[i]) as Mesh
		var fallback := _container(fallback_colors[i], material)
		containers.append(authored if authored else fallback)
		var far := authored_containers.get(distant_container_names[i]) as Mesh
		distant_containers.append(far if far else fallback)
	var detailed := quality in ["high", "cinematic"]
	_cargo_yard(venue)
	# Retire the two original box hoists and the three instanced ones behind
	# the replacement rail cranes. These meshes contain only hoist parts.
	for index in range(23,35):
		var hoist := circuit.find_child("Mesh_%03d" % index,true,false) as MeshInstance3D
		if hoist: hoist.hide()
	# Transit 01–04 occupy the four original warehouse footprints.
	for batch in circuit.find_children("*","MultiMeshInstance3D",true,false):
		var source := str(batch.get_meta("source_name",""))
		if source.begins_with("venue-architecture") or source.begins_with("port-industrial-skyline") or source.begins_with("port-waterfront-warehouses"):
			batch.hide()
	var textured_water := _dress_water(circuit, detailed)
	var textured_quay := _dress_quays(circuit, detailed)
	var runoff_surfaces := _dress_runoff(circuit, detailed)
	var harbor := HarborArt.attach(venue,track,quality)
	var batches := {}
	# The near side of the opening straight is a working cargo yard. The sea
	# side remains open between the cranes so the waterfront is still visible.
	# Authored boxes have their pivot at the floor. Align every tier with its
	# supporting box, including when the simplified container mesh is selected.
	const FLOOR := -.12
	const TIER := 2.55
	const ROWS := [-30., -33.4, -48., -51.4]
	for start in [92, 161, 231, 345, 415, 505, 564, 653, 729, 786]:
		for bay in 3:
			var s := float(start + bay * 13)
			for lane in 4:
				var off: float = ROWS[lane]
				if HarborArt.reserves_plot(s, off): continue
				if lane >= 2 and (absf(s-320.) < 31. or absf(s-620.) < 31.): continue
				var pose := _roadside(track, s, off)
				if not track.clear_of_samples(pose.origin.x, pose.origin.z, 23.): continue
				var kind := posmod(start + bay + lane, 4)
				var tiers := 1 + posmod(start + bay*2 + lane, 2 if lane == 0 else 3)
				for tier in tiers:
					pose.origin.y = FLOOR + TIER * tier
					_queue(batches, "Container%d" % posmod(kind + tier, 4), pose)
	# Axis-aligned reservations for the hairpins. Following each road tangent
	# here used to fold the stacks together or put them inside the light poles.
	# Each entry gives the first slot, number of bays, rows and stack height.
	var slots := [
		[376, 87, 4, 3, 3], [383, 111, 4, 2, 2], [393, 136, 3, 1, 3],
		[387, 17, 3, 2, 2], [389, -21, 2, 3, 3],
		[218, -178, 5, 1, 2], [20, -178, 3, 1, 2], [-85, -180, 4, 1, 2],
		[-377, -60, 1, 1, 2], [-520, -42, 3, 3, 2], [-550, 63, 2, 2, 2],
	]
	for plot: Array in slots:
		for bay in int(plot[2]):
			for lane in int(plot[3]):
				var x := float(plot[0]) + bay * 13.1
				var z := float(plot[1]) + lane * 3.4
				if not track.clear_of_samples(x, z, 27.0): continue
				var tiers := maxi(1, int(plot[4]) - posmod(bay + lane, 2))
				for tier in tiers:
					var at := Vector3(x, FLOOR + tier * TIER, z)
					var kind := posmod(int(plot[0]) + bay + tier + lane, 4)
					_queue(batches, "Container%d" % kind, Transform3D(Basis(Vector3.UP, PI*.5), at))
	var total := 0
	# Match the paint depth of the new gantries without tinting other props
	# that use the same material in the imported equipment library.
	var enamel := material.duplicate() as StandardMaterial3D
	enamel.vertex_color_is_srgb = false
	enamel.albedo_color = Color(.76,.77,.78)
	var container_draw_batches := 0
	for key in batches:
		var entry: Dictionary = batches[key]
		var kind := int(entry.kind)
		if detailed:
			_batch_instances(venue, entry.poses, containers[kind], key + "_Near", 105.0, entry.center).material_override = enamel
			var far_node := _batch_instances(venue, entry.poses, distant_containers[kind], key + "_Far", 470.0, entry.center)
			far_node.material_override = enamel
			far_node.visibility_range_begin = 105.0
			preload("res://scripts/presentation/render_profile.gd").soften_scenery(far_node)
			container_draw_batches += 2
		else:
			_batch_instances(venue, entry.poses, distant_containers[kind], key + "_Far", 360.0, entry.center).material_override = enamel
			container_draw_batches += 1
		total += entry.poses.size()
	var crane := authored_containers.get("HarborRailCraneDetail") as Mesh
	var detailed_crane_available := crane != null
	if not crane:
		crane = _crane(material)
	var crane_silhouette := authored_containers.get("HarborRailCraneLOD") as Mesh
	if not crane_silhouette: crane_silhouette = _crane(material)
	var pier := _pier(material)
	var crane_count := 0
	for station in [35.0, 190.0, 460.0, 735.0]:
		var pose := _roadside(track, station, 43.0)
		_add(venue, pier, pose, "CargoPier_%d" % int(station), 700.0)
		crane_count += 1
		if detailed and detailed_crane_available:
			_add(venue, crane, pose, "QuaysideCraneDetail_%d" % int(station), 225.0)
			var far_crane := _add(venue, crane_silhouette, pose, "QuaysideCrane_%d" % int(station), 900.0)
			far_crane.visibility_range_begin = 225.0
			preload("res://scripts/presentation/render_profile.gd").soften_scenery(far_crane)
		else:
			_add(venue, crane_silhouette, pose, "QuaysideCrane_%d" % int(station), 900.0)
	for station in [1090.0, 1700.0, 2230.0]:
		var pose := _roadside(track, station, -59.0)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 35.0):
			crane_count += 1
			if detailed and detailed_crane_available:
				_add(venue, crane, pose, "YardCraneDetail_%d" % int(station), 225.0)
				var far_crane := _add(venue, crane_silhouette, pose, "YardCrane_%d" % int(station), 850.0)
				far_crane.visibility_range_begin = 225.0
				preload("res://scripts/presentation/render_profile.gd").soften_scenery(far_crane)
			else:
				_add(venue, crane_silhouette, pose, "YardCrane_%d" % int(station), 850.0)
	# Long facades face the road. Near and background warehouses are separate kits.
	var warehouses := [
		[320.0, -51.0, "HarborCargoTransit", 0], [620.0, -51.0, "HarborColdStore", 1],
		[1270.0, 52.0, "HarborRailTransfer", 2], [1910.0, 52.0, "HarborFuelDispatch", 3],
		[2420.0, 52.0, "HarborInspectionHall", 4], [939.0, 42.0, "HarborRailTransfer", 2],
	]
	var warehouse_meshes := HarborArt._meshes("buildings")
	var warehouse_count := 0
	for entry: Array in warehouses:
		var pose := _roadside(track,entry[0],entry[1])
		if not track.clear_of_samples(pose.origin.x,pose.origin.z,28.0): continue
		var art_pose := pose
		art_pose.basis=pose.basis.rotated(Vector3.UP,-signf(entry[1])*PI*.51)
		var hall := warehouse_meshes.get(entry[2]) as Mesh
		if hall and HarborArt.clears(track,art_pose,hall.get_aabb(),3.0):
			_add(venue,hall,art_pose,"%s_%d"%[entry[2],int(entry[0])],690.0)
		else:
			_add(venue,_warehouse(material,int(entry[3]),detailed),pose,"HarborHall_%d"%entry[0],690.0)
		warehouse_count+=1
	var tanks := _tank_cluster(material)
	for station in [1040.0, 1510.0, 2060.0, 2510.0]:
		var pose := _roadside(track, station, 58.0)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 31.0):
			_add(venue, tanks, pose, "FuelDepot", 760.0)
	_park_freight(venue, track, authored_containers, detailed)
	var lamp := authored_containers.get("QuayLightBank") as Mesh
	if not lamp: lamp = _floodlight(material)
	var lamp_batches := {}
	for station in range(55, 2660, 105 if detailed else 145):
		for side in [-1.0, 1.0]:
			if HarborArt.reserves_plot(float(station),side*21.5): continue
			var pose := _roadside(track, float(station), side * 21.5)
			pose.basis = pose.basis.rotated(Vector3.UP, -side * PI * .5)
			if track.clear_of_samples(pose.origin.x, pose.origin.z, 12.0):
				_queue(lamp_batches, "Floodlight", pose)
	var lamp_count := 0
	for key in lamp_batches:
		var entry: Dictionary = lamp_batches[key]
		var batch_node := _batch_instances(venue, entry.poses, lamp, key, 300.0, entry.center)
		lamp_count += batch_node.multimesh.instance_count
	# Three coupled but separately culled scenery draws: the quay texture/depth,
	# the loading silhouette, and the ship. The racing side stays unchanged.
	_add(venue, _working_berth(material, detailed), _roadside(track, HERO_BERTH, 65.0), "WorkingBerth", 760.0)
	_add(venue, _loading_crane(material, detailed), _roadside(track, HERO_BERTH - 32.0, 54.0), "ShipToShoreCrane", 1050.0)
	var berth_pose := _roadside(track, HERO_BERTH, 96.0)
	var fleet := HarborArt._meshes("watercraft")
	var imported := fleet.get("AuroraContainerFreighter") as Mesh
	var far_ship := fleet.get("AuroraContainerFreighterLOD") as Mesh
	if imported and far_ship and HarborArt.clears(track,berth_pose,imported.get_aabb(),3.0):
		if detailed:
			_add(venue, imported, berth_pose, "AuroraContainerFreighterNear", 185.0)
		_add(venue, far_ship, berth_pose, "AuroraContainerFreighter", 925.0)
		var hull := venue.get_node("AuroraContainerFreighter") as MeshInstance3D
		hull.visibility_range_begin=185.0 if detailed else 0.0
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(hull)
	else:
		_add(venue, _freighter(material,detailed), berth_pose, "ContainerFreighter", 1100.0)
	# The far side of the loop gets a different silhouette from the cranes.
	var control_pose := _roadside(track, CONTROL_STATION, CONTROL_OFFSET)
	var control_finish := material.duplicate() as StandardMaterial3D
	control_finish.roughness = .88
	control_finish.metallic_specular = .20
	var control_room := _harbor_control(control_finish, detailed)
	_add(venue, control_room, control_pose, "HarborControl", 650.0)
	# Landmarks carry the working-port story between the big existing cranes
	# and tower. Every piece sits behind the barrier and uses a single draw.
	var landmarks := [
		["BreakwaterBeacon", _breakwater_beacon(material)],
		["FuelPipeRack", _fuel_pipe_rack(material)],
		["CustomsRailSiding", _rail_siding(material, detailed)],
	]
	var worksites := 0
	for index in WORKSITE_OFFSETS.size():
		var entry: Vector2 = WORKSITE_OFFSETS[index]
		var pose := _roadside(track, entry.x, entry.y)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, 36.0):
			_add(venue, landmarks[index][1], pose, landmarks[index][0], 780.0)
			worksites += 1
	var boards := BrakingBoards.attach(venue, track, BRAKING_ZONES, BOARD_DISTANCES, {
		"plate": Color("e8e8df"), "ink": Color("101b21"), "stripe": SAFETY, "post": INK,
	})
	return {"containers": total, "container_batches": container_draw_batches, "container_cells": batches.size(), "cranes": crane_count, "floodlights": lamp_count, "floodlight_batches": lamp_batches.size(), "warehouses": warehouse_count, "braking_boards": boards, "textured_water": textured_water, "textured_quay": textured_quay, "worksites": worksites, "runoff_surfaces": runoff_surfaces,"whole_lap":harbor}

static func _park_freight(venue: Node3D, track, equipment: Dictionary, detailed: bool) -> void:
	# Leave the viewing gaps between cranes and the passenger shelters open.
	# Bays are offset from both the quay bollards and the floodlight foundations.
	var layouts := {
		"QuayReefer": [130,-210,-440,-620,820,-950,1060,-1150,-2010,-2550],
		"QuayTanker": [290,1380,-1510,1680,1890,-2330],
	}
	for kind: String in layouts:
		var mesh := equipment.get(kind) as Mesh
		if not mesh: continue
		var batches := {}
		for bay: int in layouts[kind]:
			var pose := _roadside(track, absi(bay), signi(bay)*24.4)
			if bay < 0: pose.basis = pose.basis.rotated(Vector3.UP, PI)
			pose.origin.y = -.116
			if HarborArt.clears(track, pose, mesh.get_aabb(), 1.1):
				_queue(batches, kind, pose)
		for key: String in batches:
			var entry: Dictionary = batches[key]
			var batch := _batch_instances(venue, entry.poses, mesh, key, 250.0 if detailed else 166.0, entry.center)
			batch.visibility_range_end_margin = 18.0
			preload("res://scripts/presentation/render_profile.gd").soften_distance(batch)


static func _roadside(track, station: float, offset: float) -> Transform3D:
	var frame: Dictionary = track.at(station)
	return Transform3D(Basis(Vector3.UP, atan2(float(frame.tx), float(frame.tz))), Vector3(frame.x + frame.rx * offset, frame.y, frame.z + frame.rz * offset))

static func _queue(batches: Dictionary, kind: String, pose: Transform3D) -> void:
	var cell_x := floori(pose.origin.x / CELL)
	var cell_z := floori(pose.origin.z / CELL)
	var key := "%s_%d_%d" % [kind, cell_x, cell_z]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"kind": kind.trim_prefix("Container").to_int(), "poses": poses, "center": Vector3((cell_x + 0.5) * CELL, 0.0, (cell_z + 0.5) * CELL)}
	batches[key].poses.append(pose)


static func _batch_local_bounds(mesh: Mesh, poses: Array, origin: Vector3) -> AABB:
	var bounds := AABB()
	var seeded := false
	var source := mesh.get_aabb()
	for pose: Transform3D in poses:
		var local_pose := pose
		local_pose.origin -= origin
		for x: float in [source.position.x, source.end.x]:
			for y: float in [source.position.y, source.end.y]:
				for z: float in [source.position.z, source.end.z]:
					var point := local_pose * Vector3(x,y,z)
					if not seeded:
						bounds = AABB(point, Vector3.ZERO)
						seeded = true
					else:
						bounds = bounds.expand(point)
	return bounds.grow(0.12) if seeded else AABB(Vector3.ZERO, Vector3.ONE)


static func _batch_instances(parent: Node3D, poses: Array, mesh: Mesh, name: String, distance: float, origin: Vector3) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for index in poses.size():
		var pose: Transform3D = poses[index]
		pose.origin -= origin
		multi.set_instance_transform(index, pose)
	multi.custom_aabb = _batch_local_bounds(mesh, poses, origin)
	var node := MultiMeshInstance3D.new()
	node.name = name
	node.multimesh = multi
	node.position = origin
	node.visibility_range_end = distance
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preload("res://scripts/presentation/render_profile.gd").soften_scenery(node)
	parent.add_child(node)
	return node

static func _add(parent: Node3D, mesh: Mesh, pose: Transform3D, title: String, distance: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.transform = pose
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = distance
	preload("res://scripts/presentation/render_profile.gd").soften_scenery(node)
	parent.add_child(node)
	return node

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _finish(tool: SurfaceTool, material: Material) -> Mesh:
	tool.generate_normals()
	tool.index()
	tool.set_material(material)
	return tool.commit()

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for quad in [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]:
		_face(tool, p[quad[0]], p[quad[1]], p[quad[2]], color)
		_face(tool, p[quad[0]], p[quad[2]], p[quad[3]], color)

static func _container(color: Color, material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3.ZERO, Vector3(2.85, 2.55, 11.6), color)
	for z in range(-5, 6):
		for side in [-1.0, 1.0]:
			_box(tool, Vector3(side * 1.46, 0.0, z * 0.96), Vector3(0.075, 2.27, 0.14), color.darkened(0.17))
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(0.0, 0.0, side * 5.84), Vector3(2.65, 2.24, 0.07), color.darkened(0.2))
		for x in [-1.1, 0.0, 1.1]:
			_box(tool, Vector3(x, 0.0, side * 5.89), Vector3(0.065, 2.12, 0.08), Color("d2d1bc"))
	for x in [-1.25, 1.25]:
		for y in [-1.1, 1.1]:
			_box(tool, Vector3(x, y, 0.0), Vector3(0.16, 0.16, 11.85), INK)
	return _finish(tool, material)

static func _pier(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, -0.85, 0), Vector3(44, 1.8, 41), CONCRETE)
	for x in [-21.5, 21.5]:
		_box(tool, Vector3(x, 0.22, 0), Vector3(0.7, 0.55, 41), Color("d6c08d"))
	for z in [-17.0, -7.0, 7.0, 17.0]:
		for x in [-20.5, 20.5]:
			_box(tool, Vector3(x, 0.72, z), Vector3(0.8, 1.5, 0.8), INK)
	return _finish(tool, material)

static func _crane(material: Material) -> Mesh:
	var tool := _tool()
	for x in [-15.0, 15.0]:
		for z in [-8.0, 8.0]:
			_box(tool, Vector3(x, 16.0, z), Vector3(1.25, 32.0, 1.25), STEEL)
			_box(tool, Vector3(x, 0.55, z), Vector3(3.2, 1.1, 3.2), INK)
		for y in [9.0, 18.0, 27.0]:
			_box(tool, Vector3(x, y, 0), Vector3(0.45, 0.45, 17.0), SAFETY)
	_box(tool, Vector3(0, 32.2, 0), Vector3(36.0, 2.4, 3.3), SAFETY)
	_box(tool, Vector3(0, 34.0, 0), Vector3(37.0, 0.35, 4.0), INK)
	_box(tool, Vector3(0, 31.0, 0), Vector3(8.0, 2.8, 4.0), STEEL)
	_box(tool, Vector3(0, 28.9, 0), Vector3(5.0, 1.0, 3.0), INK)
	for x in [-2.1, 2.1]:
		_box(tool, Vector3(x, 22.3, 0), Vector3(0.14, 13.0, 0.14), Color("c3c1a7"))
	_box(tool, Vector3(0, 15.9, 0), Vector3(9.0, 0.75, 3.6), SAFETY)
	for x in [-17.5, 17.5]:
		_box(tool, Vector3(x, 32.0, 0), Vector3(0.8, 4.0, 4.8), INK)
	return _finish(tool, material)

static func _warehouse(material: Material, typ: int, detailed: bool) -> Mesh:
	var tool := _tool()
	# One batch each, with different rooflines and loading conditions rather
	# than the same warehouse pasted along the entire circuit.
	var shell := [Color("747c73"), Color("69868a"), Color("885b4b"), Color("647780"), Color("6c7776")]
	var stripe := [SAFETY, Color("7fb6af"), Color("c58860"), Color("adc3bf"), Color("5e9bb1")]
	var height := [17.0, 19.0, 12.8, 10.5, 14.0][typ] as float
	_box(tool, Vector3(0, height*.5, 0), Vector3(16, height, 42), shell[typ])
	_box(tool, Vector3(0, height+.34, 0), Vector3(18, .8, 44), INK)
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side*8.15, height-.8, 0), Vector3(.35,.68,42), stripe[typ])
		for z in [-16.0, -5.5, 5.5, 16.0]:
			_box(tool, Vector3(side*8.2, 3.95, z), Vector3(.23,6.3,7.6), Color("314852"))
			if detailed:
				for y in [2.2, 4.2, 6.2]:
					_box(tool, Vector3(side*8.35, y, z), Vector3(.17,.14,7.6), Color("849690"))
			_box(tool, Vector3(side*9.7, 7.72, z), Vector3(3.7,.35,8.7), STEEL)
		for z in range(-19, 20, 3 if detailed else 6):
			var panel_height := maxf(.45, height-9.2)
			_box(tool, Vector3(side*8.3, 8.6+panel_height*.5, float(z)), Vector3(.13,panel_height,.23), Color("95aaa5"))
	match typ:
		1: # Air circulation modules give the cold stores a lower blue silhouette.
			for z in [-13.0,-4.5,4.5,13.0]:
				_box(tool, Vector3(0,height+1.55,z), Vector3(8.7,2.1,5.1), Color("a0afaa"))
				_box(tool, Vector3(0,height+2.6,z), Vector3(8.2,.17,4.6), INK)
		2: # Stepped clerestories along the rail transfer shop.
			for z in [-13.5,0.0,13.5]:
				_box(tool, Vector3(0,height+1.24,z), Vector3(15,1.8,6.1), shell[typ])
				_box(tool, Vector3(0,height+1.85,z+3.1), Vector3(14.1,1.18,.15), Color("83a6a6"))
				_box(tool, Vector3(0,height+2.35,z), Vector3(16,.34,6.6), INK)
		3: # A low-sided dispatch office with three enclosed service lines.
			for x in [-4.6,0.0,4.6]:
				_box(tool, Vector3(x,height+1.4,0), Vector3(.74,2.8,29), STEEL)
				_box(tool, Vector3(x,height+2.84,0), Vector3(.94,.28,30.5), stripe[typ])
		4: # Translucent-looking awning over the inspection bays, only scenery.
			_box(tool, Vector3(-12.2,7.77,0), Vector3(8.6,.37,40), Color("507782"))
			for z in [-18.0,-6.0,6.0,18.0]:
				_box(tool, Vector3(-16.1,3.8,z), Vector3(.37,7.6,.37), STEEL)
	return _finish(tool, material)


static func _harbor_control(material: Material, detailed: bool) -> Mesh:
	var tool := _tool()
	# Stacked quay offices, an overhung observation room and an antenna.
	# Strong silhouettes remain on Low; no added lights or collision.
	var wall := Color("768886")
	var glass := Color("367680")
	var frame := Color("254852")
	_box(tool, Vector3(0, .30, 0), Vector3(23, .6, 21), CONCRETE)
	_box(tool, Vector3(1, 2.85, 1), Vector3(17, 5.2, 17), wall)
	_box(tool, Vector3(1, 5.7, 1), Vector3(19, .65, 19), frame)
	_box(tool, Vector3(2, 11.6, 2), Vector3(9.2, 11.4, 8.7), wall)
	_box(tool, Vector3(1.0, 9.1, -2.54), Vector3(6.6, .68, .25), SAFETY)
	_box(tool, Vector3(-2.66, 12.1, -.2), Vector3(.21, 8.5, 1.12), frame)
	_box(tool, Vector3(-2.80, 12.1, -.2), Vector3(.08, 7.7, .69), Color("49878d"))
	for level in [9.6, 12.0, 14.4]:
		_box(tool, Vector3(2.0, level, -2.44), Vector3(3.2, .10, .19), Color("9da9a3"))
	_box(tool, Vector3(1.3, 17.7, 1.5), Vector3(14.5, 1.6, 13.5), frame)
	_box(tool, Vector3(1.3, 20.25, 1.5), Vector3(13.55, 3.65, 12.35), glass)
	_box(tool, Vector3(1.3, 22.28, 1.5), Vector3(14.75, .53, 13.45), frame)
	_box(tool, Vector3(1.3, 22.57, 1.5), Vector3(13.9, .16, 12.9), SAFETY)
	_box(tool, Vector3(2.5, 25.65, 3.0), Vector3(.3, 6.1, .3), STEEL)
	_box(tool, Vector3(2.5, 27.3, 3.0), Vector3(4.3, .16, .22), STEEL)
	_box(tool, Vector3(2.5, 28.75, 3.0), Vector3(.52, .31, .52), SAFETY)
	for i in range(-2, 3):
		_box(tool, Vector3(1.3 + i * 2.65, 20.24, -4.72), Vector3(.17, 3.66, .16), frame)
		_box(tool, Vector3(-5.53, 20.24, 1.5 + i * 2.40), Vector3(.17, 3.66, .16), frame)
		if detailed:
			_box(tool, Vector3(1.3 + i * 2.65, 2.95, -7.54), Vector3(1.8, 1.6, .13), Color("678e91"))
			_box(tool, Vector3(-7.54, 2.95, 1.0 + i * 2.65), Vector3(.13, 1.6, 1.8), Color("678e91"))
	for z: float in [-5.0, 7.0]:
		_beam(tool, Vector3(-.2, 14.2, z), Vector3(-5.5, 17.0, z), .36, STEEL)
	_box(tool, Vector3(-5.08, 20.18, 1.5), Vector3(1.17, .50, 11.4), Color("b1c6b8"))
	return _finish(tool, material)


static func _breakwater_beacon(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, -2.95, 0), Vector3(12.8, 6.15, 21.3), Color("626d70"))
	_box(tool, Vector3(0, .33, 0), Vector3(13.1,.55,22), Color("939995"))
	_box(tool, Vector3(0, 3.75, 0), Vector3(5.4,6.6,5.4), Color("788587"))
	_box(tool, Vector3(0, 8.6, 0), Vector3(4.5,4.0,4.5), Color("96a49f"))
	var oxide := Color("bd6347")
	_box(tool, Vector3(0, 10.1, 0), Vector3(4.65,.98,4.65), oxide)
	_box(tool, Vector3(0, 11.1, 0), Vector3(5.3,.33,5.3), INK)
	_box(tool, Vector3(0, 12.15, 0), Vector3(3.55,1.8,3.55), Color("dcbf87"))
	_box(tool, Vector3(0, 13.15, 0), Vector3(4.4,.33,4.4), oxide)
	_box(tool, Vector3(0, 13.75, 0), Vector3(.3,1.0,.3), STEEL)
	for x in [-1.76, 1.76]:
		for z in [-1.76, 1.76]:
			_box(tool, Vector3(x,12.25,z), Vector3(.22,2.1,.22), INK)
	return _finish(tool, material)


static func _fuel_pipe_rack(material: Material) -> Mesh:
	var tool := _tool()
	var pipe := Color("83a6a4")
	for z in [-27.0,-13.5,0.0,13.5,27.0]:
		for x in [-3.6,3.6]:
			_box(tool, Vector3(x,.23,z), Vector3(1.7,.46,1.7), CONCRETE)
			_box(tool, Vector3(x,2.65,z), Vector3(.43,5.3,.41), INK)
		_box(tool, Vector3(0,5.12,z), Vector3(7.5,.38,.48), STEEL)
		_beam(tool, Vector3(-3.55,3.4,z), Vector3(-1.9,5.04,z), .22, STEEL)
		_beam(tool, Vector3(3.55,3.4,z), Vector3(1.9,5.04,z), .22, STEEL)
	for x in [-2.18, 0.0, 2.18]:
		_box(tool, Vector3(x, 5.57, 0), Vector3(.63,.62,57.7), pipe)
		for z in [-29.0, 29.0]:
			_box(tool, Vector3(x,3.0,z), Vector3(.63,5.71,.68), pipe)
			_box(tool, Vector3(x,5.56,z), Vector3(.87,.86,1.1), SAFETY)
	return _finish(tool, material)


static func _rail_siding(material: Material, detailed: bool) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0,.15,0), Vector3(4.2,.3,48), Color("626d71"))
	for x in [-.81,.81]:
		_box(tool, Vector3(x,.36,0), Vector3(.12,.17,46.6), STEEL)
	for z in range(-23, 24, 2 if not detailed else 1):
		_box(tool, Vector3(0,.28,z), Vector3(2.5,.16,.39), INK)
	for z in [-12.0, 6.0]:
		_box(tool, Vector3(0,1.1,z), Vector3(2.9,.65,14.4), INK)
		for axle in [-4.85,4.85]:
			_box(tool, Vector3(0,.65,z+axle), Vector3(1.94,.56,.67), STEEL)
		_box(tool, Vector3(0,2.82,z), Vector3(2.63,2.71,12.2), Color("507783") if z > 0 else Color("895949"))
		for dx in [-1.33,1.33]:
			_box(tool, Vector3(dx,2.85,z), Vector3(.09,.31,12.1), CONCRETE)
			for dz in range(-5, 6, 2 if not detailed else 1):
				_box(tool, Vector3(dx,2.82,z+dz), Vector3(.09,2.55,.13), STEEL)
	_box(tool, Vector3(0,1.07,21.8), Vector3(3.3,1.78,1.3), STEEL)
	_box(tool, Vector3(0,1.91,21.2), Vector3(3.6,.27,.25), SAFETY)
	return _finish(tool, material)


static func _tank_cluster(material: Material) -> Mesh:
	var tool := _tool()
	for z in [-12.0, 0.0, 12.0]:
		var radius := 4.1 if z == 0.0 else 3.3
		var height := 17.0 if z == 0.0 else 12.5
		for index in range(12):
			var a := TAU * index / 12.0
			var b := TAU * (index + 1) / 12.0
			var p := Vector3(cos(a) * radius, 0, sin(a) * radius + z)
			var q := Vector3(cos(b) * radius, 0, sin(b) * radius + z)
			var color := Color("9eb2b3") if index % 3 else Color("748c91")
			_face(tool, p, q, q + Vector3.UP * height, color)
			_face(tool, p, q + Vector3.UP * height, p + Vector3.UP * height, color)
			_face(tool, Vector3(0, height, z), p + Vector3.UP * height, q + Vector3.UP * height, Color("c5c9bd"))
		_box(tool, Vector3(0, height - 1.0, z), Vector3(radius * 2.2, 0.23, 0.22), SAFETY)
	_box(tool, Vector3(-5.0, 2.5, 0), Vector3(0.55, 0.55, 33.0), STEEL)
	return _finish(tool, material)

static func _floodlight(material: Material) -> Mesh:
	var tool := _tool()
	_box(tool, Vector3(0, 0.35, 0), Vector3(1.7, 0.7, 1.7), CONCRETE)
	_box(tool, Vector3(0, 10.5, 0), Vector3(0.42, 20.5, 0.42), STEEL)
	_box(tool, Vector3(0, 20.7, 0), Vector3(6.5, 0.27, 0.45), INK)
	for x in [-2.5, -0.8, 0.8, 2.5]:
		_box(tool, Vector3(x, 20.4, -0.46), Vector3(1.1, 0.48, 0.25), Color("f9e3ad"))
	return _finish(tool, material)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_face(tool, a, b, c, color)
	_face(tool, a, c, d, color)

static func _beam(tool: SurfaceTool, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	if a.is_equal_approx(b):
		return
	var z := (b - a).normalized()
	var x := Vector3.UP.cross(z).normalized() if absf(z.y) < 0.99 else Vector3.RIGHT
	var y := z.cross(x).normalized()
	var pose := Transform3D(Basis(x, y, z), (a + b) * 0.5)
	var p: Array[Vector3] = []
	for corner in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),
			Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
		p.append(pose * Vector3(corner.x * width * 0.5, corner.y * width * 0.5, corner.z * a.distance_to(b) * 0.5))
	for q in [[0,3,2,1],[4,5,6,7],[0,4,7,3],[1,2,6,5],[3,7,6,2],[0,1,5,4]]:
		_quad(tool, p[q[0]], p[q[1]], p[q[2]], p[q[3]], color)

static func _working_berth(material: Material, detailed: bool) -> Mesh:
	var tool := _tool()
	# Narrow seawall extension, weathered concrete panels, rail slots and rubber
	# fenders make the low foreground readable without covering the real water.
	_box(tool, Vector3(0, -1.02, 0), Vector3(35, 2.15, 126), Color("767d7b"))
	for bay in range(-5, 6):
		var z := bay * 11.4
		var concrete: Color = [Color("adb0a0"), Color("a1a798"), Color("969f94")][posmod(bay, 3)]
		_box(tool, Vector3(0, 0.075, z), Vector3(34.85, 0.065, 11.33), concrete)
		_box(tool, Vector3(-17.54, -0.5, z), Vector3(0.7, 1.2, 1.5), INK)
		_box(tool, Vector3(-16.65, 0.25, z + 1.5), Vector3(0.56, 0.5, 0.56), STEEL)
		_box(tool, Vector3(-16.65, 0.54, z + 1.5), Vector3(0.92, 0.15, 0.65), INK)
		if detailed:
			for mark in [-2.7, -1.8, -0.9]:
				_beam(tool, Vector3(-15.9,0.12,z+mark), Vector3(-14.65,0.12,z+mark+0.72), 0.10, SAFETY)
	for x in [-15.95, -14.5, -4.55, 11.0]:
		_box(tool, Vector3(x, 0.118, 0.0), Vector3(0.12, 0.03, 125.8), SAFETY if x < -10.0 else INK)
	return _finish(tool, material)

static func _loading_crane(material: Material, detailed: bool) -> Mesh:
	var tool := _tool()
	var teal := Color("369794")
	var light_teal := Color("73b9b2")
	# Four feet on the quay; the long boom cantilevers seaward over the deck.
	for x in [-12.0, 10.0]:
		_box(tool, Vector3(x, 33.25, 0), Vector3(3.0, 1.8, 11.6), teal)
		for z in [-9.0, 9.0]:
			_box(tool, Vector3(x, 0.75, z), Vector3(3.1, 1.45, 3.4), INK)
			_beam(tool, Vector3(x, 1, z), Vector3(x, 34, z * 0.52), 1.65, teal)
			_beam(tool, Vector3(x, 9.5, z * .876), Vector3(x, 28, -z * .607), 0.67, light_teal)
		_box(tool, Vector3(x, 14.5, 0), Vector3(1.7, 0.8, 15.0), teal)
	_box(tool, Vector3(-6, 34, 0), Vector3(65, 2.8, 4.4), teal)
	_box(tool, Vector3(-6, 35.6, 0), Vector3(65, 0.55, 4.5), light_teal)
	_box(tool, Vector3(8.0, 38.0, 0), Vector3(3.0, 14.0, 2.2), teal)
	_beam(tool, Vector3(8, 45, 0), Vector3(-38, 35.8, 0), 0.34, INK)
	_beam(tool, Vector3(8, 45, 0), Vector3(25, 35.8, 0), 0.34, INK)
	_box(tool, Vector3(-33.8, 31.7, 0), Vector3(5.4, 2.4, 5.2), SAFETY)
	_box(tool, Vector3(-34.2, 31.9, -2.63), Vector3(4.0, 0.9, 0.08), INK)
	for z in [-1.6, 1.6]:
		_box(tool, Vector3(-36.0, 23.2, z), Vector3(0.11, 14.5, 0.11), INK)
	_box(tool, Vector3(-36, 15.65, 0), Vector3(3.0, 0.55, 5.3), SAFETY)
	# A hoisted container gives the silhouette an immediately readable purpose.
	_box(tool, Vector3(-36, 14.36, 0), Vector3(2.85, 2.52, 4.9), Color("db7149"))
	for z in [-1.7, -0.6, 0.6, 1.7]:
		_box(tool, Vector3(-34.55, 14.36, z), Vector3(0.075, 2.13, 0.17), Color("eb966b"))
	if detailed:
		for i in range(12):
			var x := -37.9 + i * 5.1
			for z in [-2.25, 2.25]:
				_beam(tool, Vector3(x, 33.05, z), Vector3(x+2.55, 35.12, z), 0.24, light_teal)
				_beam(tool, Vector3(x+2.55,35.12,z), Vector3(x+5.1,33.05,z), .19, STEEL)
	return _finish(tool, material)

static func _freighter(material: Material, detailed: bool) -> Mesh:
	var tool := _tool()
	# Transverse sections flare out from the waterline and taper at bow/stern.
	# This is a true hull silhouette, not the rectangular placeholder barge.
	var sections := [Vector2(-67, 1.4),Vector2(-60, 7.8),Vector2(-50, 11.2),
		Vector2(41, 11.2),Vector2(53, 8.8),Vector2(64, 2.6),Vector2(69, 0.18)]
	var tiers := [Vector2(-3.0, 0.76),Vector2(-0.2, 0.92),Vector2(0.35, 0.95),Vector2(4.7, 1.0)]
	var bands := [Color("a64e43"),Color("e5c4a0"),Color("28525f")]
	for i in sections.size()-1:
		var a: Vector2 = sections[i]
		var b: Vector2 = sections[i+1]
		for side in [-1.0, 1.0]:
			for j in tiers.size()-1:
				var lower: Vector2 = tiers[j]
				var upper: Vector2 = tiers[j+1]
				var p := Vector3(side*a.y*lower.y,lower.x,a.x)
				var q := Vector3(side*b.y*lower.y,lower.x,b.x)
				var r := Vector3(side*b.y*upper.y,upper.x,b.x)
				var t := Vector3(side*a.y*upper.y,upper.x,a.x)
				if side > 0.0: _quad(tool,p,t,r,q,bands[j])
				else: _quad(tool,p,q,r,t,bands[j])
		_quad(tool, Vector3(-a.y,4.7,a.x), Vector3(-b.y,4.7,b.x), Vector3(b.y,4.7,b.x), Vector3(a.y,4.7,a.x), Color("906e5b"))
	for section in [sections.front(), sections.back()]:
		_quad(tool, Vector3(-section.y*.76,-3,section.x), Vector3(section.y*.76,-3,section.x),
			Vector3(section.y,4.7,section.x), Vector3(-section.y,4.7,section.x), Color("28525f"))
	var palette := [Color("d57554"),Color("5cabb1"),Color("dcb768"),Color("8da18d"),Color("d1cec0")]
	for row in range(7):
		for stack in range(3):
			var z := -31.0 + row * 11.4
			var x := (stack - 1) * 6.15
			var levels := 1 + int((row+stack) % 4 != 0) + int((row*2+stack) % 4 == 2)
			for level in levels:
				var color: Color = palette[posmod(row * 2 + stack + level, palette.size())]
				var y := 6.0 + level * 2.48
				_box(tool, Vector3(x,y,z), Vector3(5.8,2.38,11.0), color)
				_box(tool, Vector3(x,y-1.11,z), Vector3(5.86,0.16,11.04), color.darkened(0.26))
				if detailed and stack != 1:
					var side := -1.0 if stack == 0 else 1.0
					for rib in range(-3,4):
						_box(tool, Vector3(x+side*2.94,y,z+rib*1.35), Vector3(0.09,2.0,0.14), color.lightened(0.17))
	# Raised aft bridge: stepped accommodation decks, wraparound glazing and
	# a painted funnel, lantern mast and lifeboat recognizable at chase distance.
	for deck in range(4):
		var y := 6.1+deck*2.56
		var width := 17.1-deck*1.25
		_box(tool, Vector3(0,y,-49.0), Vector3(width,2.54,11.8), Color("e6dac4"))
		_box(tool, Vector3(0,y+1.16,-49.0), Vector3(width+0.68,0.22,12.25), Color("bfc8bf"))
		for side in [-1.0, 1.0]:
			_box(tool, Vector3(side*(width*0.5+0.06),y+0.43,-49.0), Vector3(0.16,0.83,10.6), Color("29535d"))
			if detailed:
				for z in [-53.4,-51.2,-49.0,-46.8,-44.6]:
					_box(tool, Vector3(side*(width*0.5+0.15),y+0.43,z), Vector3(0.13,0.95,0.18), Color("e6dac4"))
	_box(tool, Vector3(0,15.95,-49.0), Vector3(14.5,2.65,8.35), Color("e6dac4"))
	_box(tool, Vector3(0,16.3,-44.79), Vector3(12.7,1.14,0.14), Color("29535d"))
	_box(tool, Vector3(0,17.4,-49.0), Vector3(15.1,0.34,8.85), INK)
	_box(tool, Vector3(0,12.1,-58.1), Vector3(5.1,12.5,5.0), Color("d7774c"))
	_box(tool, Vector3(0,18.55,-58.1), Vector3(5.2,1.0,5.1), INK)
	_box(tool, Vector3(0,20.0,-48.0), Vector3(0.24,5.0,0.24), STEEL)
	_box(tool, Vector3(0,21.0,-48.0), Vector3(4.55,0.24,0.45), STEEL)
	_box(tool, Vector3(0,22.64,-48.0), Vector3(2.55,0.2,0.63), Color("ebe5cc"))
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side*8.15,9.5,-50.5), Vector3(2.1,1.6,6.65), Color("e98a4f"))
		_box(tool, Vector3(side*8.15,10.37,-50.5), Vector3(2.2,0.17,6.85), Color("f1c098"))
		_box(tool, Vector3(side*6.8,5.16,48.2), Vector3(0.37,0.65,12.0), Color("ded6bd"))
		_box(tool, Vector3(side*3.1,5.16,59.15), Vector3(0.37,0.65,8.0), Color("ded6bd"))
	return _finish(tool, material)
