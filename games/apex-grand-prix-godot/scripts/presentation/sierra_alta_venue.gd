extends RefCounted
## Alpine scenery is presentation only. All placements follow the existing road.

const ALPINE = preload("res://scripts/presentation/sierra_alta_alpine_remaster.gd")
const CELL := 220.0
const VERGE = preload("res://scripts/presentation/sierra_alta_verge.gdshader")
const VERGE_GRAIN = preload("res://assets/tracks/apex-park-paving-rough.png")
const MOUNTAIN_GRAIN = preload("res://assets/tracks/sierra-alta-stone-grain.png")
const LOOKOUTS := [Vector2(510.0,-24.0), Vector2(1090.0,-26.0), Vector2(1750.0,-25.5), Vector2(2470.0,-24.0)]
const RIDGELINE = preload("res://scripts/presentation/sierra_alta_ridgeline.gdshader")
const SUMMIT_STATION := 1480.0
const LODGE_OFFSET := 39.0
const BrakingBoards = preload("res://scripts/presentation/track_braking_boards.gd")
# A single countdown for each major approach, not two overlapping sets for
# consecutive bends in the same complex.
const HEAVY_APPROACHES := [Vector2(704.0, 1.0), Vector2(1274.0, 1.0), Vector2(1806.0, 1.0)]
const LEGACY_BRAKING_BOARDS := ["Mesh_023", "Mesh_024", "Mesh_025", "Mesh_026", "Mesh_027"]

static func attach(circuit: Node3D, track, quality: String) -> Dictionary:
	var venue := Node3D.new()
	venue.name = "SierraAltaVenue"
	circuit.add_child(venue)
	var detailed := quality in ["high", "cinematic"]
	var dressed_ridges := _apply_ridgeline(circuit, detailed)
	var scree_shoulders := _dress_scree_shoulders(circuit, detailed)
	for tile: MeshInstance3D in circuit.find_children("infield-terrain-tile*", "MeshInstance3D", true, false):
		if tile.mesh:
			var original := tile.mesh.surface_get_material(0) as StandardMaterial3D
			if original:
				var meadow := original.duplicate() as StandardMaterial3D
				meadow.albedo_color = Color("657966")
				tile.set_surface_override_material(0, meadow)
	_add_grass_verges(venue, track, detailed)
	ALPINE.trackside_finishes(circuit,detailed)
	var alpine := ALPINE.attach(venue,track,quality)
	if alpine.get("massifs",0)>=6:
		for old_id: String in ["Mesh_031","Mesh_032"]:
			var old_outer := circuit.find_child(old_id,true,false) as GeometryInstance3D
			if old_outer: old_outer.hide()
	var redesigned: bool = alpine.get("forest",{}).get("trees",0)>0
	_tone_legacy_cliffs(circuit,detailed)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.albedo_color = Color("5e7063")
	finish.roughness = 0.88
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	var winter_finish := finish.duplicate() as StandardMaterial3D
	winter_finish.albedo_color = Color("b0c1ba")
	var pines := [
		_pine(Color("315e48"), Color("568665"), finish, 0),
		_pine(Color("365a63"), Color("60848a"), finish, 1),
		_pine(Color("23443b"), Color("477565"), winter_finish, 2),
		_pine(Color("2c4a4e"), Color("4e767b"), winter_finish, 3),
	]
	var stone_finish := finish.duplicate() as StandardMaterial3D
	stone_finish.albedo_color = Color("c2b9a6")
	var rock := _rock(stone_finish)
	var scrub := _shrub(finish)
	var grass_finish := finish.duplicate() as StandardMaterial3D
	grass_finish.albedo_color = Color("708860")
	var grass := _grass(grass_finish)
	var bank_finish := winter_finish.duplicate() as StandardMaterial3D
	bank_finish.albedo_color = Color("d9e5df")
	var snow := _snow(bank_finish)
	var batches := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 427911
	var spacing := 9.0 if detailed else 14.0 if quality == "medium" else 25.0
	var station := 0.0
	while station < track.n * track.ds:
		for side in [-1.0, 1.0]:
			for band in range(3 if detailed else 2):
				var distance := 18.0 + band * 17.0 + rng.randf_range(-4.0, 6.0)
				var pose := _roadside(track, station + rng.randf_range(-3.0, 3.0), side * distance)
				if not track.clear_of_samples(pose.origin.x, pose.origin.z, 14.0):
					continue
				pose.origin.y -= distance * 0.055
				pose.basis = pose.basis.scaled(Vector3(rng.randf_range(0.85, 1.45), rng.randf_range(0.9, 1.65), rng.randf_range(0.85, 1.45)))
				var winter_chance := smoothstep(33.0, 91.0, pose.origin.y) * .79
				var treeline := smoothstep(75.0, 96.0, pose.origin.y)
				pose.basis = pose.basis.scaled_local(Vector3(1.0, 1.0-treeline*.38, 1.0))
				var species := 2 + rng.randi_range(0, 1) if rng.randf() < winter_chance else rng.randi_range(0, 1)
				# Keep a short window through the trees toward the summit refuge.
				var lodge_window: bool = side == signf(LODGE_OFFSET) and band < 2 and station >= SUMMIT_STATION - 49.0 and station <= SUMMIT_STATION + 7.0
				var exposed_gap: bool = band < 2 and treeline > .62 and floori(station/spacing) % 4 == 2
				var shelter_window := false
				for point: Vector2 in LOOKOUTS:
					if side == signf(point.y) and band < 2 and station > point.x-43.0 and station < point.x+10.0:
						shelter_window = true
						break
				if not redesigned and not lodge_window and not exposed_gap and not shelter_window:
					_queue(batches, "Pine%d" % species, pose)
				if band == 0 and rng.randf() < 0.68:
					var stone := _roadside(track, station + 3.0, side * (distance + rng.randf_range(2.0, 10.0)))
					stone.origin.y -= distance * 0.055 + 0.5
					stone.basis = stone.basis.scaled(Vector3(rng.randf_range(2.3, 5.4), rng.randf_range(1.5, 4.2), rng.randf_range(1.6, 3.6)))
					if not redesigned: _queue(batches, "Rock", stone)
				if band == 0 and rng.randf() < 0.76:
					var bush_offset: float = side * (13.0 + rng.randf_range(0.0, 4.0))
					var bush := _roadside(track, station + 4.0, bush_offset)
					bush.origin.y = ALPINE.grade(track,station+4.0,bush_offset)-.13
					bush.basis = bush.basis.scaled(Vector3.ONE * rng.randf_range(0.65, 1.35))
					_queue(batches, "Shrub", bush)
		for side in [-1.0, 1.0]:
			for clump in range(2 if detailed else 1):
				var verge := _roadside(track, station + rng.randf_range(-spacing * .18, spacing * .18), side * rng.randf_range(9.6, 11.9))
				if track.clear_of_samples(verge.origin.x, verge.origin.z, 7.0):
					var altitude := clampf((verge.origin.y - 18.0) / 88.0, 0.0, 1.0)
					if rng.randf() < 0.92 - altitude * 0.26:
						verge.basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rng.randf_range(.82, 1.28), rng.randf_range(.82, 1.12), rng.randf_range(.82, 1.28)))
						_queue(batches, "Grass", verge)
			var altitude := clampf((track.at(station).y - 18.0) / 88.0, 0.0, 1.0)
			if rng.randf() < smoothstep(.24, .83, altitude) * .64:
				var drift := _roadside(track, station + rng.randf_range(1.0, 6.0), side * rng.randf_range(13.4, 16.0))
				drift.origin.y -= 0.08
				drift.basis = drift.basis.scaled(Vector3(rng.randf_range(1.2, 1.9), 1.0, rng.randf_range(1.8, 2.7)))
				if track.clear_of_samples(drift.origin.x,drift.origin.z,track.half_width+track.kerb_width+1.0):
					_queue(batches, "Snow", drift)
		station += spacing
	var meshes := {"Pine0": pines[0], "Pine1": pines[1], "Pine2": pines[2], "Pine3": pines[3], "Rock": rock, "Shrub": scrub, "Grass": grass, "Snow": snow}
	var count := 0
	for key in batches:
		var entry: Dictionary = batches[key]
		var poses: Array = entry.poses
		var center := Vector3.ZERO
		for pose: Transform3D in poses: center += pose.origin
		center /= maxf(float(poses.size()),1.0)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[entry.name]
		multi.instance_count = poses.size()
		for index in poses.size():
			var pose: Transform3D = poses[index]
			pose.origin -= center
			multi.set_instance_transform(index, pose)
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = multi
		node.position = center
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tier_range := 620.0 if quality in ["high","cinematic"] else (480.0 if quality=="medium" else 340.0)
		var kind := "tree" if entry.name.begins_with("Pine") else ("rock" if entry.name == "Rock" else "groundcover")
		var range_end := tier_range
		if kind == "rock": range_end = 245.0 if quality in ["high","cinematic"] else (190.0 if quality=="medium" else 140.0)
		elif kind == "groundcover": range_end = 109.0 if quality in ["high","cinematic"] else (76.0 if quality=="medium" else 48.0)
		node.visibility_range_end = range_end
		node.visibility_range_end_margin = 18.0
		node.set_meta("sierra_base_visibility_begin",0.0)
		node.set_meta("sierra_base_visibility_end",range_end)
		node.set_meta("sierra_visibility_kind",kind)
		venue.add_child(node)
		count += multi.instance_count
	# A few recognisable mountain-pass landmarks beside the original course.
	var refuges := 0
	for s: float in [240.0, 820.0, SUMMIT_STATION, 2180.0, 2770.0]:
		var anchor := _roadside(track, s, LODGE_OFFSET)
		if not track.clear_of_samples(anchor.origin.x, anchor.origin.z, 29.0):
			continue
		anchor.origin.y = ALPINE.grade(track,s,LODGE_OFFSET)
		var approach: Dictionary = track.at(s - 20.0)
		var facing := Vector3(approach.x - anchor.origin.x, 0, approach.z - anchor.origin.z)
		anchor.basis = Basis.looking_at(facing, Vector3.UP, true)
		_add_refuge(venue, anchor, s == SUMMIT_STATION, quality)
		refuges += 1
	var lookouts := 0
	for i in LOOKOUTS.size():
		var entry: Vector2 = LOOKOUTS[i]
		var pose := _roadside(track, entry.x, entry.y)
		if track.clear_of_samples(pose.origin.x, pose.origin.z, track.apron+7.0):
			pose.origin.y = ALPINE.grade(track,entry.x,entry.y)
			_add_lookout(venue, pose, i, detailed)
			lookouts += 1
	for s in [384.0, 660.0, 1035.0, 1320.0, 1690.0, 2050.0, 2410.0, 2690.0]:
		_add_warning(venue, _roadside(track, s, -17.5))
	var boards := BrakingBoards.attach(venue, track, HEAVY_APPROACHES, [200,150,100,50], {
		"plate": Color("142c36"), "ink": Color("f5f8ee"), "stripe": Color("e6ad43"), "post": Color("434f51"),
	})
	return {"instances": count, "batches": batches.size(), "landmarks": 8 + lookouts + refuges, "refuges": refuges, "braking_boards": boards, "dressed_ridges": dressed_ridges, "lookouts": lookouts, "scree_shoulders": scree_shoulders,"alpine":alpine}

static func apply_frame_budget(venue: Node, quality: String, level: int) -> void:
	ALPINE.apply_visibility_budget(venue,quality,level)

static func _apply_ridgeline(circuit: Node3D, detailed: bool) -> int:
	# Two visual-only mountain shells keep the original scene nodes, world
	# origins and existing shader. The drivable road is a separate resource.
	var sculpted: Dictionary = {}
	var atlas := load("res://assets/tracks/sierra-alta-sculpted-skyline.glb") as PackedScene
	if atlas:
		var temporary := atlas.instantiate()
		for item: MeshInstance3D in temporary.find_children("*","MeshInstance3D",true,false):
			if item.mesh and item.mesh.get_surface_count() == 1:
				sculpted[str(item.name)] = item.mesh
		temporary.free()
	var count := 0
	for entry in [["Mesh_031", 202.0], ["Mesh_032", 232.0]]:
		var mountain := circuit.find_child(entry[0], true, false) as MeshInstance3D
		if mountain == null or mountain.mesh == null:
			continue
		var material := ShaderMaterial.new()
		material.shader = RIDGELINE
		material.set_shader_parameter("alpine_grain",MOUNTAIN_GRAIN)
		material.set_shader_parameter("snowline", entry[1])
		material.set_shader_parameter("close_strata", detailed and entry[0] == "Mesh_031")
		material.set_shader_parameter("shale",Color("526168"))
		material.set_shader_parameter("limestone",Color("718087"))
		material.set_shader_parameter("alpine_snow",Color("899a9f"))
		mountain.set_surface_override_material(0, material)
		if sculpted.has(entry[0]):
			var art := MeshInstance3D.new()
			art.name = "Sculpted_"+str(entry[0])
			art.mesh = sculpted[entry[0]]
			art.cast_shadow = mountain.cast_shadow
			art.layers = mountain.layers
			art.transform = mountain.transform
			art.set_surface_override_material(0,material)
			mountain.get_parent().add_child(art)
			mountain.hide()
		count += 1
	return count


static func _dress_scree_shoulders(circuit: Node3D, detailed: bool) -> int:
	# Two original broad banks between the catch fence and mountain mesh.
	# Treat the slate here differently from the bare massifs further away.
	var finish := ShaderMaterial.new()
	finish.shader = RIDGELINE
	finish.set_shader_parameter("alpine_grain",MOUNTAIN_GRAIN)
	finish.set_shader_parameter("shale", Color("596451"))
	finish.set_shader_parameter("limestone", Color("838474"))
	finish.set_shader_parameter("alpine_snow", Color("9eafae"))
	finish.set_shader_parameter("snowline", 97.0)
	finish.set_shader_parameter("close_strata", detailed)
	var count := 0
	for title in ["Mesh_008", "Mesh_009"]:
		var bank := circuit.find_child(title, true, false) as MeshInstance3D
		if bank and bank.mesh:
			bank.set_surface_override_material(0, finish)
			count += 1
	return count


static func replaces_instance(source: String) -> bool:
	if source in LEGACY_BRAKING_BOARDS or source.begins_with("verge-grass-detail") or source.begins_with("sierra-alta-rock-spires") or source=="sierra-roadside-cliffs":
		return true
	if source.begins_with("Mesh_") and source.trim_prefix("Mesh_").is_valid_int():
		var index := source.trim_prefix("Mesh_").to_int()
		if index >= 33 and index <= 73:
			return true
	for prefix in ["distant-pine-canopies", "distant-oak-canopies", "distant-forest-trunks", "oak-leaf-detail"]:
		if source.begins_with(prefix):
			return true
	return false

static func _roadside(track, s: float, offset: float) -> Transform3D:
	var frame: Dictionary = track.at(s)
	var point := Vector3(frame.x + frame.rx * offset, frame.y, frame.z + frame.rz * offset)
	return Transform3D(Basis(Vector3.UP, atan2(float(frame.tx), float(frame.tz))), point)

static func _add_grass_verges(parent: Node3D, track, detailed: bool) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, track.n, 4):
		var next_index: int = mini(index + 4, track.n)
		var start: Dictionary = track.at(index * track.ds)
		var finish: Dictionary = track.at(next_index * track.ds)
		for side in [-1.0, 1.0]:
			var near_a := Vector3(start.x + start.rx * side * 7.8, start.y + 0.035, start.z + start.rz * side * 7.8)
			var far_a := Vector3(start.x + start.rx * side * 12.3, start.y + 0.035, start.z + start.rz * side * 12.3)
			var near_b := Vector3(finish.x + finish.rx * side * 7.8, finish.y + 0.035, finish.z + finish.rz * side * 7.8)
			var far_b := Vector3(finish.x + finish.rx * side * 12.3, finish.y + 0.035, finish.z + finish.rz * side * 12.3)
			for vertex: Vector3 in [near_a, near_b, far_a, far_a, near_b, far_b]:
				var station_ratio: float = float(index if vertex == near_a or vertex == far_a else next_index)/track.n
				tool.set_uv(Vector2(0 if vertex == near_a or vertex == near_b else 1,station_ratio))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(vertex)
	var material := ShaderMaterial.new()
	material.shader = VERGE
	material.set_shader_parameter("gravel_grain", VERGE_GRAIN)
	material.set_shader_parameter("fine_grain", detailed)
	material.set_shader_parameter("moraine", MOUNTAIN_GRAIN)
	var shoulder := material.duplicate(false) as ShaderMaterial
	shoulder.set_shader_parameter("gravel_strip",true)
	for id in ["Mesh_006","Mesh_007"]:
		var bank := parent.get_parent().find_child(id,true,false) as MeshInstance3D
		if bank and bank.mesh: bank.set_surface_override_material(0,shoulder)
	tool.set_material(material)
	var strip := MeshInstance3D.new()
	strip.name = "AlpineGrassVerge"
	strip.mesh = tool.commit()
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strip)


static func _queue(batches: Dictionary, name: String, pose: Transform3D) -> void:
	var key := "%s_%d_%d" % [name, floori(pose.origin.x / CELL), floori(pose.origin.z / CELL)]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"name": name, "poses": poses}
	batches[key].poses.append(pose)

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func _ring(tool: SurfaceTool, low: float, high: float, radius: float, color: Color) -> void:
	for i in range(9):
		var a := TAU * i / 9.0
		var b := TAU * (i + 1) / 9.0
		var left := Vector3(cos(a) * radius * (0.86 if i % 3 == 0 else 1.08), low + (i % 3) * 0.18, sin(a) * radius * (0.86 if i % 3 == 0 else 1.08))
		var right := Vector3(cos(b) * radius * (0.86 if (i+1) % 3 == 0 else 1.08), low + ((i+1) % 3) * 0.18, sin(b) * radius * (0.86 if (i+1) % 3 == 0 else 1.08))
		_face(tool, left, right, Vector3(0.16, high, -0.12), color.lightened(0.07) if i % 2 == 0 else color)

static func _pine(dark: Color, light: Color, material: Material, shape: int) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(5):
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		var v0 := Vector3(cos(a) * 0.27, 0, sin(a) * 0.27)
		var v1 := Vector3(cos(b) * 0.27, 0, sin(b) * 0.27)
		_face(tool, v0, v1, v1 + Vector3.UP * 4.0, Color("5f5347"))
		_face(tool, v0, v1 + Vector3.UP * 4.0, v0 + Vector3.UP * 4.0, Color("5f5347"))
	var spread: float = [1.0, 0.73, 1.24, 0.88][shape]
	var height: float = [1.0, 1.18, 0.84, 1.13][shape]
	_ring(tool, 1.3, 7.0 * height, 2.8 * spread, dark)
	_ring(tool, 3.6 * height, 9.5 * height, 2.25 * spread, light)
	_ring(tool, 6.1 * height, 12.1 * height, 1.55 * spread, dark.lightened(0.08))
	if shape >= 2:
		var powder := Color("b3c9c6")
		_ring(tool, 1.45 * height, 2.75 * height, 2.82 * spread, powder)
		_ring(tool, 3.78 * height, 4.85 * height, 2.27 * spread, Color("a9c5c6"))
		_ring(tool, 6.25 * height, 7.35 * height, 1.57 * spread, Color("c2d5d2"))
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _shrub(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(tool, 0.0, 1.5, 0.95, Color("719253"))
	_ring(tool, 0.35, 2.0, 0.65, Color("779b64"))
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _grass(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(9):
		var angle := TAU * i / 9.0
		var tangent := Vector3(cos(angle), 0.0, sin(angle))
		var center := tangent * 0.12
		var tip := tangent * (0.27 + 0.08 * (i % 2)) + Vector3.UP * (0.28 + 0.08 * (i % 3))
		var color := Color("56845c") if i % 2 == 0 else Color("79a06a")
		_face(tool, center - tangent.cross(Vector3.UP) * 0.048, center + tangent.cross(Vector3.UP) * 0.048, tip, color)
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _snow(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(9):
		var a := TAU * i / 9.0
		var b := TAU * (i + 1) / 9.0
		var edge_a := Vector3(cos(a) * (1.1 if i % 3 else 0.75), 0.015, sin(a) * (1.1 if i % 3 else 0.75))
		var edge_b := Vector3(cos(b) * (1.1 if (i + 1) % 3 else 0.75), 0.015, sin(b) * (1.1 if (i + 1) % 3 else 0.75))
		_face(tool, edge_a, edge_b, Vector3(0.0, 0.16, 0.0), Color("e3eef0") if i % 2 == 0 else Color("bdd2d8"))
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _rock(material: Material) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom := [Vector3(-1,-0.2,-0.75), Vector3(0.8,-0.15,-0.9), Vector3(1.1,-0.25,0.6), Vector3(-0.7,-0.2,0.9)]
	var top := Vector3(-0.1, 1.0, 0.08)
	var colors := [Color("858176"), Color("b3aa96"), Color("646b66"), Color("958b7e")]
	for i in range(4):
		_face(tool, bottom[i], bottom[(i+1)%4], top, colors[i])
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()

static func _block(parent: Node3D, name: String, pose: Transform3D, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.transform = pose
	parent.add_child(node)

# One shadow-free mesh per building, with the original location/terrain anchoring.
# Gable, planks and masonry are authored geometry: no extra texture or sampler.
static func _add_refuge(parent: Node3D, pose: Transform3D, hero: bool, quality: String) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var scale := 1.18 if hero else 1.0
	var stone := Color("928376")
	var planks := Color("805f49")
	var red_roof := Color("853f36") if hero else Color("4d5757")
	var fascia := Color("614439")
	var warm_glass := Color("f5bb64")
	_refuge_box(tool, Vector3(0, -0.5, 0), Vector3(13.5, 2.4, 8.6), stone)
	_refuge_box(tool, Vector3(0, 2.30, 0), Vector3(13.0, 3.2, 8.0), planks)
	var west := Vector3(-6.5, 3.9, 4)
	var east := Vector3(6.5, 3.9, 4)
	var peak := Vector3(0, 6.8, 4)
	_face(tool, west, peak, east, planks.lightened(.12))
	_face(tool, west - Vector3.BACK*8, east - Vector3.BACK*8, peak - Vector3.BACK*8, planks)
	var run := Vector2(7.4, 3.3)
	for side: float in [-1.0, 1.0]:
		var slope := Basis(Vector3.BACK, -side * atan2(run.y, run.x))
		_refuge_box(tool, Vector3(side*run.x*.5,5.25,0), Vector3(run.length(),.27,9.6), red_roof, slope)
		_refuge_box(tool, Vector3(side*run.x*.5,5.25,4.84), Vector3(run.length(),.34,.18), fascia, slope)
		if hero:
			for z: float in [-3.6, -2.2, -.8, .6, 2.0, 3.4]:
				_refuge_box(tool, Vector3(side*run.x*.5,5.43,z), Vector3(run.length(),.09,.07), red_roof.lightened(.12), slope)
	_refuge_box(tool, Vector3(0,6.94,0), Vector3(.35,.25,9.7), red_roof.darkened(.2))
	_refuge_box(tool, Vector3(3.0,6.18,-1.7), Vector3(.74,2.1,.8), stone)
	_refuge_box(tool, Vector3(3.0,7.27,-1.7), Vector3(1.0,.22,1.05), fascia)
	for x: float in [-4.7, -2.35, 2.35, 4.7]:
		_refuge_box(tool, Vector3(x,2.45,4.05),Vector3(1.56,1.36,.15),fascia)
		_refuge_box(tool, Vector3(x,2.47,4.14),Vector3(1.25,1.03,.07),warm_glass if hero or absf(x)<4 else Color("80968c"))
		_refuge_box(tool, Vector3(x,2.47,4.20),Vector3(.09,1.03,.05),fascia)
	_refuge_box(tool, Vector3(0,1.71,4.08), Vector3(1.28,2.0,.17), fascia)
	_refuge_box(tool, Vector3(0,.64,4.55), Vector3(3.4,.28,1.2), stone.lightened(.2))
	_refuge_box(tool, Vector3(0,4.34,4.10), Vector3(4.3,.80,.20), Color("453b33"))
	if hero:
		_refuge_box(tool, Vector3(0,.17,5.3), Vector3(12.8,.33,2.35), stone.lightened(.15))
		for y: float in [.76, 1.09, 1.42, 1.75, 2.08, 2.41, 2.74, 3.07, 3.40, 3.73]:
			_refuge_box(tool, Vector3(0,y,4.02), Vector3(12.97,.048,.045), planks.darkened(.25))
		if quality != "low":
			for row in 4:
				for brick in 13:
					var x := -6.0 + brick + (.23 if row % 2 else -.06)
					var tint := stone.lerp(Color("b4a28b"), float((brick*5+row*11)%8)/10.0)
					_refuge_box(tool, Vector3(x,-.61+row*.36,4.28), Vector3(.90,.27,.11), tint)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.generate_normals()
	tool.index()
	tool.set_material(mat)
	var lodge := MeshInstance3D.new()
	lodge.name = "SummitRefuge" if hero else "AlpineRefuge"
	lodge.mesh = tool.commit()
	pose.origin.y -= .35
	lodge.transform = pose.scaled_local(Vector3.ONE * scale)
	lodge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lodge.visibility_range_end = 370.0
	parent.add_child(lodge)
	var sign := Label3D.new()
	sign.name = "SummitName" if hero else "RefugeName"
	sign.text = "SIERRA ALTA" if hero else "REFUGIO"
	sign.modulate = Color("fff0d6")
	sign.font_size = 73 if hero else 63
	sign.pixel_size = .0085
	sign.outline_size = 0
	sign.position = Vector3(0,4.36,4.24)
	sign.visibility_range_end = 180.0
	lodge.add_child(sign)

static func _refuge_box(tool: SurfaceTool, center: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	var corners := PackedVector3Array()
	for z: float in [-.5,.5]:
		for y: float in [-.5,.5]:
			for x: float in [-.5,.5]:
				corners.append(center + basis * (Vector3(x,y,z) * size))
	var faces := [Vector4i(0,1,3,2),Vector4i(4,6,7,5),Vector4i(0,2,6,4),Vector4i(1,5,7,3),Vector4i(2,3,7,6),Vector4i(0,4,5,1)]
	for face: Vector4i in faces:
		_face(tool, corners[face.x], corners[face.y], corners[face.z], col)
		_face(tool, corners[face.x], corners[face.z], corners[face.w], col)

static func _add_lookout(parent: Node3D, pose: Transform3D, kind: int, detailed: bool) -> void:
	# Same low footprint, different practical uses on the ascent, summit
	# and descent. Merge the former little boxes into one draw per stop.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := Color("7a6852")
	var support := Color("425457")
	var stone := Color("8c9090")
	var roof := [Color("594b45"), Color("3c5664"), Color("a05845"), Color("526565")]
	_refuge_box(tool, Vector3(0,.35,0), Vector3(10.3,1.5,5.9), stone)
	_refuge_box(tool, Vector3(0,1.26,0), Vector3(10.2,.35,5.9), timber)
	for x in [-4.47, 4.47]:
		for z in [-2.4, 2.4]:
			_refuge_box(tool, Vector3(x,3.37,z), Vector3(.26,4.0,.26), support)
	if kind == 2: # Summit weather station with an anemometer and drift screen.
		_refuge_box(tool, Vector3(0,3.36,-1.34), Vector3(7.0,3.8,2.4), Color("697f83"))
		_refuge_box(tool, Vector3(0,3.92,-.10), Vector3(6.7,1.48,.24), Color("3e666f"))
		_refuge_box(tool, Vector3(-3.2,6.6,-1.1), Vector3(.19,3.6,.19), support)
		_refuge_box(tool, Vector3(-3.2,8.48,-1.1), Vector3(2.0,.16,.17), Color("d7b16b"))
	elif kind == 1: # Snow-shed style viewpoint with dark stone windbreak.
		for x in [-4.45,4.45]:
			_refuge_box(tool, Vector3(x,2.37,0), Vector3(.51,2.33,4.95), stone)
		_refuge_box(tool, Vector3(0,3.25,-2.61), Vector3(9.3,4.35,.47), stone)
	else:
		_refuge_box(tool, Vector3(0,2.04,-1.98), Vector3(5.1,.38,.76), timber)
		for x in [-4.58,4.58]:
			_refuge_box(tool, Vector3(x,2.25,0), Vector3(.19,.21,4.8), support)
	var slope := Basis(Vector3.RIGHT, -.13 if kind == 0 or kind == 3 else .10)
	_refuge_box(tool, Vector3(0,5.38,0), Vector3(11.25,.48,6.5), roof[kind], slope)
	if detailed:
		for x in [-4.38,-2.19,0.0,2.19,4.38]:
			_refuge_box(tool, Vector3(x,5.64,0), Vector3(.07,.08,6.46), support, slope)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .91
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.generate_normals()
	tool.index()
	tool.set_material(material)
	var lookout := MeshInstance3D.new()
	lookout.name = ["ValleyTerrace", "StoneWindbreak", "SummitWeatherStation", "DescentShelter"][kind]
	lookout.mesh = tool.commit()
	pose.origin.y -= .9
	lookout.transform = pose
	lookout.visibility_range_end = 330.0
	lookout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lookout)


static func _add_warning(parent: Node3D, pose: Transform3D) -> void:
	_block(parent, "PassMarkerPost", pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0)), Vector3(0.2, 3.8, 0.2), Color("7d8480"))
	_block(parent, "PassMarkerBoard", pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.55, 0)), Vector3(3.1, 1.25, 0.16), Color("273337"))
	_block(parent, "PassMarkerAccent", pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.9, 0.11)), Vector3(2.65, 0.18, 0.04), Color("f0b844"))

static func _tone_legacy_cliffs(circuit: Node3D, detailed: bool) -> void:
	var stone := ShaderMaterial.new()
	stone.shader=RIDGELINE
	stone.set_shader_parameter("alpine_grain",MOUNTAIN_GRAIN)
	stone.set_shader_parameter("shale",Color("556162"))
	stone.set_shader_parameter("limestone",Color("898c82"))
	stone.set_shader_parameter("alpine_snow",Color("a5b2b4"))
	stone.set_shader_parameter("close_strata",detailed)
	stone.set_shader_parameter("snowline",145.0)
	var rock_cut := circuit.find_child("Mesh_028",true,false) as GeometryInstance3D
	if rock_cut: rock_cut.material_override=stone
	var batches := circuit.get_node_or_null("NativeTrackInstances")
	if batches:
		for node: Node in batches.get_children():
			if node is MultiMeshInstance3D and str(node.get_meta("source_name","")).begins_with("sierra-roadside-cliffs"):
				node.material_override=stone
