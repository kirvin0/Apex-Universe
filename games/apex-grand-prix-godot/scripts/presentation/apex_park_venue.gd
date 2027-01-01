extends RefCounted
## Presentation only. Trackside furniture follows the road frame; woodland
## and stands are grounded on the rendered landscape.

const MODULES := "res://assets/tracks/apex-park-venue.glb"
const ARENA_V2 := "res://assets/tracks/apex-park-v2-arena.glb"
const START_BUILDINGS := "res://assets/tracks/apex-park-start-buildings.glb"
const START_BUILDING_NAMES := {18: "StartRaceServices", 29: "StartTimingAnnex", 43: "StartPaddockClub", 59: "StartScrutineering", 68: "StartMarshalOffice", 80: "StartSafetyGarage"}
const TECH_V2 = preload("res://scripts/presentation/apex_park_v2_technical.gd")
const BIOMES_V2 = preload("res://scripts/presentation/apex_park_v2_biomes.gd")
const WIND = preload("res://scripts/presentation/apex_park_wind.gd")
const WHOLE_LAP = preload("res://scripts/presentation/apex_park_whole_lap.gd")
const LAP_SIGNS = preload("res://assets/tracks/apex-park-lap-signs.svg")
const DISTRICT_ENTRIES := [Vector2(374.0, -1.0), Vector2(1102.0, 1.0), Vector2(1769.0, 1.0), Vector2(2471.0, 1.0)]
const BRIDGE_SIGN = preload("res://assets/tracks/apex-park-woodland-sign.svg")
const BANK_OFFSETS := [12.7, 19.0, 30.0, 46.0, 68.0, 100.0]
const BANK_DROP := [0.002, 0.035, 0.11, 0.30, 0.63, 1.0]
const CELL_METRES := 180.0
const FOREST_CELL_METRES := 288.0
const DISTANT_FOREST_CELL_METRES := 416.0
const VERGE_CELL_METRES := 62.0
const BRIDGE_STATION := 1970.0
const TERRACE_STATION := 755.0
const TREE_SPECIES := ["Oak", "OakAmber", "Birch", "Fir", "FirBlue", "DwarfFir", "PineTall", "SpruceTall", "Aspen"]
const LANDMARKS := [
	[357.0, -24.0, "FanSquare"],
	[681.0, -31.0, "MeadowBanks"],
	[853.0, -30.0, "MeadowBanks"], [1204.0, -28.0, "MeadowBanks"],
	[1260.0, 25.0, "ForestDeck"],
	[1487.0, 27.0, "MeadowBanks"], [1541.0, -24.0, "FanSquare"],
	[1702.0, 26.0, "MeadowBanks"],
	[2224.0, -23.5, "FanSquare"], [2351.0, 25.0, "MeadowBanks"],
	[2572.0, 23.5, "ForestDeck"],
]
const VENUES := [
	# Track station, lateral position, module and span along the road.
	[18, 23, "Hospitality", 8], [29, 24, "Hospitality", 8], [43, 25, "Hospitality", 8],
	[2599, -17, "SectorBoard", 7], [314, 18, "MarshalPost", 5],
	[585, -17, "SectorBoard", 7], [611, -17, "MarshalPost", 5],
	[735, -19, "MarshalPost", 5], [811, -18, "SectorBoard", 7],
	[945, -18, "MarshalPost", 5], [1055, 20, "SectorBoard", 7],
	[1200, 17, "MarshalPost", 5], [1266, -22, "SectorBoard", 7],
	[1408, -19, "MarshalPost", 5], [1444, 17, "SectorBoard", 7],
	[1610, 18, "MarshalPost", 5], [1760, -19, "SectorBoard", 7],
	[1910, 18, "MarshalPost", 5], [2050, -20, "SectorBoard", 7],
	[2220, 18, "MarshalPost", 5], [2368, -18, "SectorBoard", 7],
	[2378, -18, "MarshalPost", 5], [2515, 19, "MarshalPost", 5],
]


static func attach(circuit: Node3D, track, quality: String, terrain) -> Dictionary:
	var source := load(MODULES) as PackedScene
	if source == null:
		push_error("APEX Park venue modules are unavailable")
		return {}
	var prototypes := source.instantiate()
	var meshes: Dictionary = {}
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = false
	finish.roughness = .79
	finish.metallic_specular = .25
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	var foliage_finish := preload("res://scripts/presentation/apex_park_wind.gd").grass()
	for prototype: MeshInstance3D in prototypes.find_children("*", "MeshInstance3D", true, false):
		var mesh := prototype.mesh as ArrayMesh
		var material: Material = finish
		if str(prototype.name).begins_with("Verge") or str(prototype.name).begins_with("Flower"):
			material = foliage_finish
		mesh.surface_set_material(0, material)
		meshes[str(prototype.name)] = mesh
	prototypes.free()
	var remaster_count := 0
	var arena := load(ARENA_V2) as PackedScene
	if arena:
		var upgraded := arena.instantiate()
		for prototype: MeshInstance3D in upgraded.find_children("*","MeshInstance3D",true,false):
			var mesh := prototype.mesh as ArrayMesh
			if mesh == null or mesh.get_surface_count() != 1: continue
			var authored := mesh.surface_get_material(0) as StandardMaterial3D
			if authored and authored.albedo_texture:
				authored.vertex_color_use_as_albedo = true
				authored.vertex_color_is_srgb = false
				authored.cull_mode = BaseMaterial3D.CULL_DISABLED
				authored.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			else:
				mesh.surface_set_material(0,finish)
			meshes[str(prototype.name)] = mesh
			remaster_count += 1
		upgraded.free()
	var architecture := preload("res://scripts/presentation/apex_park_venue_finish.gd").architecture()
	WHOLE_LAP.replace_architecture(meshes,architecture)
	var summit := preload("res://assets/tracks/apex-park-summit.glb").instantiate()
	for part: MeshInstance3D in summit.find_children("*","MeshInstance3D",true,false):
		var model := part.mesh as ArrayMesh
		var natural := part.name in [&"FirShelf", &"SpruceShelf", &"SawtoothRange"]
		model.surface_set_material(0, finish if natural else architecture)
		meshes[str(part.name)] = model
	summit.free()
	preload("res://scripts/presentation/apex_park_botanic.gd").replace_trees(meshes,quality)
	var venue := Node3D.new()
	venue.name = "APEXParkVenue"
	circuit.add_child(venue)
	var old_leg := circuit.find_child("Mesh_015", true, false) as MeshInstance3D
	if old_leg and meshes.has("Gantry"):
		var old_arch := old_leg.get_parent() as Node3D
		var arch_pose := venue.global_transform.affine_inverse() * old_arch.global_transform
		_add_mesh(venue, "Gantry", meshes.Gantry, arch_pose)
		_install_start_lights(venue, arch_pose)
		old_arch.hide()

	var roof := circuit.find_child("Mesh_036",true,false) as MeshInstance3D
	if roof:
		var panels := ShaderMaterial.new()
		panels.shader = preload("res://scripts/presentation/apex_park_roof.gdshader")
		panels.set_shader_parameter("coating",preload("res://assets/tracks/apex-park-sward.png"))
		roof.material_override = panels
		var gallery_roof := circuit.find_child("Mesh_038",true,false) as MeshInstance3D
		if gallery_roof: gallery_roof.material_override = panels

	var fair := _roadside(track, 282.0, 55.0)
	fair.origin.y = terrain.height_at(fair.origin.x, fair.origin.z)
	if _clear_of_course(track,fair.origin,track.apron+26.0):
		fair.basis = Basis(Vector3.UP,.92)
		# Seat the boarding deck above the highest corner of the bank.
		for dx in [-14.0,14.0]:
			for dz in [-8.6,8.6]:
				var foot := fair * Vector3(dx,0,dz)
				fair.origin.y = maxf(fair.origin.y,terrain.height_at(foot.x,foot.z))
		var wheel := _add_mesh(venue,"ParkWheel",meshes.ParkWheel,fair)
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality in ["high","cinematic"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wheel.visibility_range_end = 690.0
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(wheel)
	var batches: Dictionary = {}
	if quality != "low":
		_plant_shelves(track, terrain, batches)
	_install_paddock(venue, circuit, meshes, batches)
	var fans := preload("res://scripts/presentation/drag_spectators.gd").new()
	var stands := _install_grandstands(venue, circuit, meshes, terrain, quality, fans)
	circuit.set_meta("spectator_motion",fans.motion)
	TECH_V2.attach(venue,track,quality,terrain)
	var technical := venue.get_node_or_null("APEXParkTechnicalV2")
	BIOMES_V2.attach(venue,track,quality,terrain)
	var biomes := venue.get_node_or_null("ParkV2Biomes")
	var start_building_meshes := _load_start_buildings(architecture)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21357
	for entry in VENUES:
		if technical and entry[2] == "MarshalPost" and technical.has_node("MarshalShelter_%d" % int(entry[0])):
			continue
		var pose := _roadside(track, entry[0], entry[1], true)
		if _install_start_building(venue, track, terrain, start_building_meshes, int(entry[0]), pose): continue
		if _clear_of_course(track, pose.origin, 16.0):
			_queue(batches, entry[2], pose)
	# Group banners at the spectator banks, outside the clear apron.
	for s in [340, 438, 568, 687, 906, 1106, 1167, 1320, 1499, 1675, 1818, 2016, 2118, 2336, 2428, 2550]:
		var lateral := -17.8 if s%3 == 0 else 17.8
		if _near_landmark(s,lateral) or WHOLE_LAP.reserves_plot(s,lateral): continue
		var mast := _roadside(track,s,lateral)
		if not _clear_of_course(track,mast.origin,track.apron+5.0): continue
		mast.origin.y = terrain.height_at(mast.origin.x,mast.origin.z)
		_queue(batches,"RacePennants",mast)
	# Flag groups punctuate the spectator areas and individual corner approaches.
	for station: float in [3.0, 45.0, 306.0, 614.0, 740.0, 955.0, 1230.0, 1413.0, 1608.0, 1905.0, 2210.0, 2362.0, 2540.0]:
		for i in range(3):
			var side := 1.0 if int(station) % 2 != 0 else -1.0
			var transform := _roadside(track, station + i*8.0, side*(15.6+i*.4), true)
			transform.basis = transform.basis.rotated(Vector3.UP, rng.randf_range(-.32, .32))
			if _clear_of_course(track, transform.origin, 14.4):
				_queue(batches, "Banner", transform)
	for station in range(0, track.n, 18):
		for side: float in [-1.0, 1.0]:
			var brace := _roadside(track, float(station), side*track.apron, true)
			brace.origin.y = track.py[station]+1.20
			_queue(batches, "FenceBracket", brace)
	var lap_art := WHOLE_LAP.attach(venue, track, terrain, quality, finish, architecture)
	var landscape_props := _dress_landmarks(venue, track, batches, meshes, terrain)
	landscape_props += preload("res://scripts/presentation/apex_park_outposts.gd").attach(venue,track,terrain,quality)
	_install_woodland_terrace(venue, track, meshes, terrain, quality, fans)
	var near_trees := _scatter_landscape(track, batches, rng, terrain, quality, biomes != null)
	var forest_trees := _dress_forest_belts(track, batches, terrain, quality, biomes != null)
	if biomes == null:
		forest_trees += _dress_camera_groves(track, batches, terrain, quality)
	var facilities := _dress_racing_equipment(track, batches, terrain, quality)
	facilities.turn_cues = _install_turn_cues(venue, track)
	facilities.district_signs = _install_district_signs(venue, track, terrain)
	var garden_count := _dress_meadows(track, batches, terrain, quality)
	_dress_trackside(track, batches, quality, terrain, venue, start_building_meshes)
	var sward := preload("res://scripts/presentation/apex_park_sward.gd")
	meshes["VergeSward"] = sward.mesh(quality)
	var verge_patches := _dress_verge_coverage(track,batches,quality,meshes["VergeSward"].get_aabb())
	_dress_woodland(track, batches, quality, terrain)
	var count := 0
	for key: String in batches:
		var batch: Dictionary = batches[key]
		var name: String = batch.name
		var poses: Array[Transform3D] = batch.poses
		var landscape := meshes.has(name+"Far")
		if name.trim_suffix("Far") in TREE_SPECIES or name.ends_with("Shelf") or name == "WoodlandEscarpment":
			var radius: float = meshes[name].get_aabb().size.x*.77
			for pose in poses:
				terrain.shade_ground(pose.origin,radius*pose.basis.x.length())
		if landscape and quality == "low":
			_add_instances(venue, key, meshes[name+"Far"], poses, 0.0, 0.0)
		else:
			var lod_distance := 100.0 if name in ["Shrub", "Rock"] else 128.0 if quality == "medium" else 164.0
			var near_limit := lod_distance if landscape else 165.0 if name == "FenceBracket" else 0.0
			if name.ends_with("Shelf") or name == "RacePennants":
				near_limit = 220.0 if quality == "medium" else 330.0
			if name == "WoodlandFloor":
				near_limit = 127.0
			if name.begins_with("Verge"):
				near_limit = 100.0 if quality == "medium" else 134.0
			if name.begins_with("Flower"):
				near_limit = 82.0 if quality == "medium" else 121.0
			if name == "VergeSward":
				near_limit = 31.0 if quality == "low" else 50.0 if quality == "medium" else 71.0
			var tree_swap := landscape and name in TREE_SPECIES
			var near := _add_instances(venue,key,meshes[name],poses,0.0,near_limit,batch.get("custom_data",[]),tree_swap)
			if batch.casts and quality in ["high", "cinematic"]:
				near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if landscape:
				var reach := 580.0 if name in ["PineTall", "SpruceTall", "Aspen"] else 0.0 if name in TREE_SPECIES else 390.0
				_add_instances(venue,key+"_far",meshes[name+"Far"],poses,lod_distance,reach,[],tree_swap)
		count += poses.size()
	return {"props": count, "batches": venue.get_child_count(), "modules": meshes.size(),
		"stand_bays": stands, "near_trees": near_trees, "forest_trees": forest_trees, "landmarks": landscape_props, "whole_lap_art": lap_art,
		"equipment": facilities, "meadow_patches": garden_count, "verge_patches": verge_patches,
		"arena_v2_modules": remaster_count, "technical_v2_nodes": technical.get_child_count() if technical else 0,
		"biomes_v2_batches": biomes.get_child_count() if biomes else 0}


# Group saplings on stable banks behind the barriers. Test the entire
# cluster radius against all road samples including the next bend.
static func _plant_shelves(track, terrain, batches: Dictionary) -> void:
	for sector in [[390,655,-1], [700,970,1], [1020,1360,-1], [1430,1730,1], [1800,2300,-1], [2050,2460,1]]:
		for s in range(sector[0], sector[1], 29):
			var offset := float(sector[2]) * (28.0 + 8.0 * sin(s * .063))
			if _near_landmark(s,offset) or WHOLE_LAP.reserves_plot(s,offset): continue
			var pose := _roadside(track,s,offset,true)
			var p := pose.origin
			if not _clear_of_course(track,p,track.apron+9.0): continue
			p.y = terrain.height_at(p.x,p.z)
			var stable := true
			for dx in [-4.0,4.0]:
				for dz in [-4.0,4.0]:
					if absf(terrain.height_at(p.x+dx,p.z+dz)-p.y) > 1.15: stable = false
			if not stable: continue
			pose.origin = p - Vector3.UP*.18
			pose.basis = pose.basis.scaled_local(Vector3(1.0,.95+.24*sin(s*.39),1.0))
			_queue(batches,"FirShelf" if s%2 else "SpruceShelf",pose)


static func _install_district_signs(venue: Node3D, track, terrain) -> int:
	# Visitor wayfinding, not timing sectors or new brake markers. The face
	# points back up the approach, behind the existing safety fence.
	var atlas := StandardMaterial3D.new()
	atlas.albedo_texture = LAP_SIGNS
	atlas.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	atlas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("253137")
	steel.roughness = .83
	var post := BoxMesh.new()
	post.size = Vector3(.23, 1.0, .30)
	post.material = steel
	var back := BoxMesh.new()
	back.size = Vector3(8.15, 1.54, .21)
	back.material = steel
	var support := SurfaceTool.new()
	support.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for i in DISTRICT_ENTRIES.size():
		var entry: Vector2 = DISTRICT_ENTRIES[i]
		var approach: Dictionary = track.at(entry.x - 56.0)
		var frame: Dictionary = track.at(entry.x)
		var pose := _roadside(track, entry.x, entry.y * (track.apron + 6.7))
		var clear := false
		# At bends the inner tip can sit closer to the road than the base.
		for margin: float in [0.0, 1.8, 3.6]:
			pose = _roadside(track, entry.x, entry.y * (track.apron + 6.7 + margin))
			var facing := Vector3(approach.x - pose.origin.x, 0, approach.z - pose.origin.z)
			pose.basis = Basis(Vector3.UP, atan2(facing.x, facing.z))
			clear = true
			for lateral: float in [-4.18, 0.0, 4.18]:
				var edge := pose * Vector3(lateral, 0, 0)
				clear = clear and _clear_of_course(track, edge, track.apron + 1.85)
			if clear:
				break
		if not clear:
			continue
		pose.origin.y = float(frame.y) + 4.8
		for x: float in [-3.23, 3.23]:
			var foot := pose * Vector3(x, 0, -.12)
			var ground: float = terrain.height_at(foot.x, foot.z) - .12
			var length := maxf(.5, pose.origin.y - ground)
			var pole_basis := pose.basis.scaled_local(Vector3(1, length, 1))
			support.append_from(post, 0, Transform3D(pole_basis, Vector3(foot.x, pose.origin.y - length*.5, foot.z)))
		support.append_from(back, 0, pose)
		# Half-texel inset keeps adjacent district art from bleeding into the face.
		var top := (i * 192.0 + 1.0) / 768.0
		var bottom := ((i + 1) * 192.0 - 1.0) / 768.0
		var corners := [Vector3(-4.06, .76, .108), Vector3(4.06, .76, .108),
			Vector3(4.06, -.76, .108), Vector3(-4.06, -.76, .108)]
		var uv := [Vector2(0,top), Vector2(1,top), Vector2(1,bottom), Vector2(0,bottom)]
		for j in [0, 1, 2, 0, 2, 3]:
			faces.set_uv(uv[j])
			faces.set_normal(pose.basis.z)
			faces.add_vertex(pose * corners[j])
		count += 1
	if count > 0:
		support.set_material(steel)
		faces.set_material(atlas)
		for batch in [["LapDistrictSupports", support], ["LapDistrictSigns", faces]]:
			var node := _add_mesh(venue, batch[0], batch[1].commit(), Transform3D.IDENTITY)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return count


static func _install_turn_cues(venue: Node3D, track) -> int:
	# These two tight corners crest into their apexes. The normal low barrier
	# arrows are hard to pick out against the rail when viewed from the cockpit.
	var cues := Node3D.new()
	cues.name = "BlindCornerCues"
	venue.add_child(cues)
	var backing := BoxMesh.new()
	backing.size = Vector3(3.35, 1.04, 0.12)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("172129")
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	backing.material = dark
	var mounting := BoxMesh.new()
	mounting.size = Vector3(0.13, 1.42, 0.13)
	mounting.material = dark
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("ffd25c")
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var count := 0
	for entry: Vector2 in [Vector2(1479.0, -1.0), Vector2(1824.0, 1.0)]:
		var station := entry.x
		var pose := _roadside(track, station, entry.y * (track.apron-1.6))
		if not _clear_of_course(track, pose.origin, track.half_width+1.5):
			continue
		var approach: Dictionary = track.at(station-42.0)
		var facing := Vector3(approach.x-pose.origin.x, 0, approach.z-pose.origin.z)
		pose.basis = Basis(Vector3.UP, atan2(facing.x, facing.z))
		var board := Node3D.new()
		board.name = "CornerCue%d" % int(station)
		board.transform = pose
		cues.add_child(board)
		var height := 1.6
		var plate := _add_mesh(board, "Face", backing, Transform3D(Basis.IDENTITY, Vector3(0, height, 0)))
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plate.visibility_range_end = 210.0
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(plate)
		for x: float in [-1.25, 1.25]:
			var post := _add_mesh(board, "Post", mounting, Transform3D(Basis.IDENTITY, Vector3(x, 0.65, 0)))
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post.visibility_range_end = 210.0
			preload("res://scripts/presentation/render_profile.gd").soften_scenery(post)
		var arrows := _add_mesh(board, "Chevrons", _cue_arrows(-entry.y, paint), Transform3D(Basis.IDENTITY, Vector3(0, height, .075)))
		arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrows.visibility_range_end = 210.0
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(arrows)
		count += 1
	return count

static func _cue_arrows(direction: float, paint: Material) -> ArrayMesh:
	var outline := PackedVector2Array([Vector2(-.35,.34), Vector2(-.04,.34), Vector2(.35,0), Vector2(-.04,-.34), Vector2(-.35,-.34), Vector2(.04,0)])
	var vertices := Geometry2D.triangulate_polygon(outline)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(paint)
	for slot: float in [-1.0, 0.0, 1.0]:
		for index in vertices:
			var vertex := outline[index]
			surface.add_vertex(Vector3(slot+direction*vertex.x, vertex.y, 0))
	return surface.commit()

static func _load_start_buildings(finish: Material) -> Dictionary:
	var source := load(START_BUILDINGS) as PackedScene
	if source == null:
		push_warning("APEX Park start buildings could not load")
		return {}
	var root := source.instantiate()
	var meshes := {}
	for item: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not String(item.name) in START_BUILDING_NAMES.values(): continue
		var mesh := item.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1: continue
		mesh.surface_set_material(0, finish)
		meshes[String(item.name)] = mesh
	root.free()
	return meshes


static func _install_start_building(venue: Node3D, track, terrain, meshes: Dictionary, station: int, pose: Transform3D) -> bool:
	var name: String = START_BUILDING_NAMES.get(station, "")
	if name.is_empty() or not meshes.has(name):
		return false
	var mesh := meshes[name] as ArrayMesh
	pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)
	if not _safe_start_building(track, pose, mesh.get_aabb()):
		push_warning("APEX Park: start building exceeded its apron clearance at %d m" % station)
		return false
	var model := _add_mesh(venue, name, mesh, pose)
	model.set_meta("station_m", station)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return true


static func _safe_start_building(track, pose: Transform3D, footprint: AABB) -> bool:
	for x: float in [footprint.position.x, footprint.get_center().x, footprint.end.x]:
		for z: float in [footprint.position.z, footprint.get_center().z, footprint.end.z]:
			var p := pose * Vector3(x, 0.0, z)
			if not track.clear_of_samples(p.x, p.z, track.apron+1.4): return false
	return true


static func _install_paddock(venue: Node3D, circuit: Node3D, meshes: Dictionary, batches: Dictionary) -> void:
	var front := Basis(Vector3.UP, PI/2)
	var tower_base := circuit.find_child("Mesh_045", true, false) as MeshInstance3D
	if tower_base:
		var tower_pose := venue.global_transform.affine_inverse() * tower_base.global_transform
		_add_mesh(venue, "ControlSuite", meshes.ControlSuite, tower_pose*Transform3D(front, Vector3(0, -6.5, 0)))
		for name: String in ["Mesh_045", "Mesh_046", "Mesh_047"]:
			var old := circuit.find_child(name, true, false) as Node3D
			if old:
				old.hide()
	var paddock := circuit.find_child("Mesh_035", true, false) as MeshInstance3D
	if paddock:
		var building := paddock.get_parent() as Node3D
		var pose := venue.global_transform.affine_inverse() * building.global_transform
		for bay in 12:
			var offset := Vector3(-8.48, 0, -67.1+bay*12.20)
			_queue(batches,"PitCrown",pose*Transform3D(front,offset))
			_queue(batches, "PitBayMedia" if bay == 7 and meshes.has("PitBayMedia") else "PitBay", pose*Transform3D(front, offset))
		if meshes.has("PitNumberRail"):
			var numbering := _add_mesh(venue,"PitNumberRail",meshes.PitNumberRail,pose*Transform3D(front,Vector3(-8.48,0,-67.1+5.5*12.20)))
			numbering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gallery := circuit.find_child("Mesh_037", true, false) as MeshInstance3D
	if gallery:
		var pose := venue.global_transform.affine_inverse() * gallery.global_transform
		for bay in 7:
			_queue(batches, "PitGallery", pose*Transform3D(front, Vector3(-7.02, 0, (bay-3)*15.18)))


static func _install_grandstands(venue: Node3D, circuit: Node3D, meshes: Dictionary, terrain, quality: String, fans) -> int:
	var count := 0
	for entry in [["Mesh_027", "Club", 11], ["Mesh_033", "Ridge", 9]]:
		var roof := circuit.find_child(entry[0], true, false) as MeshInstance3D
		if roof == null:
			continue
		var old_stand := roof.get_parent() as Node3D
		var placement := venue.global_transform.affine_inverse() * old_stand.global_transform
		old_stand.hide()
		var cluster := Node3D.new()
		cluster.name = entry[1] + "Grandstands"
		venue.add_child(cluster)
		var tiers := int(entry[2])
		if entry[1] == "Club":
			var spars: Array[Transform3D] = []
			for i in tiers:
				spars.append(placement * Transform3D(Basis.IDENTITY, Vector3(0,0,(i-5)*12.0)))
			_add_instances(cluster,"RoofSpars",meshes.ClubSpar,spars,0.0,370.0)
			_add_instances(cluster,"ClubRoofCanvas",meshes.ClubSail,spars,0.0,430.0)
		var foundation: float = terrain.height_at(placement.origin.x, placement.origin.z)
		placement.origin.y = foundation-.15
		# Visibility and LOD are per four-bay section, not one draw per
		# repeating seat bay or one giant batch for the whole main straight.
		for start in range(0,tiers,4):
			var end := mini(start+4,tiers)
			var centre := (.5*float(start+end-1)-float(tiers-1)*.5)*12.0
			var section := Node3D.new()
			section.name = "StandSection%d" % start
			section.transform = placement * Transform3D(Basis.IDENTITY,Vector3(0,0,centre))
			cluster.add_child(section)
			var modules := {}
			for bay in range(start,end):
				var z := (float(bay)-float(tiers-1)*.5)*12.0-centre
				var module: String = entry[1] + ("Stairs" if bay % 4 == 1 or bay == tiers-1 else "Grandstand")
				if not modules.has(module):
					var poses: Array[Transform3D] = []
					modules[module] = poses
				modules[module].append(Transform3D(Basis.IDENTITY,Vector3(0,0,z)))
				count += 1
			for module: String in modules:
				var lod := 0.0 if quality == "low" else 119.0 if quality == "medium" else 166.0
				_add_instances(section,module+"Far",meshes[module+"Far"],modules[module],lod,0.0)
				if lod > 0.0:
					var near := _add_instances(section,module,meshes[module],modules[module],0.0,lod)
					near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fans.populate_park(cluster,entry[1],placement,tiers,quality)
		var fascia: String = entry[1] + "End"
		for end: float in [-1.0, 1.0]:
			var end_pose := Transform3D(Basis.from_scale(Vector3(1, 1, -end)), Vector3(0, 0, end*float(tiers)*6.0))
			_add_mesh(cluster, fascia, meshes[fascia], placement*end_pose)
	return count


static func _install_woodland_terrace(venue: Node3D, track, meshes: Dictionary, terrain, quality: String, fans) -> void:
	var pose := _roadside(track, TERRACE_STATION, 23.5)
	pose.basis = pose.basis.rotated(Vector3.UP, PI)
	pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)-.14
	fans.populate_park(venue,"Woodland",pose,3,quality)
	var far := _add_mesh(venue, "WoodlandTerraceFar", meshes.WoodlandTerraceFar, pose)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if quality != "low":
		var distance := 120.0 if quality == "medium" else 168.0
		var near := _add_mesh(venue, "WoodlandTerrace", meshes.WoodlandTerrace, pose)
		near.visibility_range_end = distance
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(near)
		far.visibility_range_begin = distance
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(far)


static func _dress_woodland(track, batches: Dictionary, quality: String, terrain) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 15309
	# Open slopes and compact forests alternate along the ridgelines.
	var groves := [
		Vector4(-155, 391, 106, 34), Vector4(40, 439, 92, 52), Vector4(247, 435, 171, 42),
		Vector4(531, 434, 110, 78), Vector4(608, 284, 123, 52), Vector4(711, 41, 67, 145),
		Vector4(547, -352, 69, 137), Vector4(234, -506, 116, 58), Vector4(-78, -559, 131, 48),
		Vector4(-397, -451, 113, 51), Vector4(-594, -248, 83, 121), Vector4(-681, 10, 63, 113),
		Vector4(-562, 231, 121, 45), Vector4(-439, 388, 120, 44), Vector4(-152, 113, 33, 34),
		Vector4(23, 22, 33, 51), Vector4(172, 128, 76, 34), Vector4(-119, -99, 58, 52),
		Vector4(725, 735, 156, 83), Vector4(89, 828, 228, 70), Vector4(-659, 741, 139, 77),
		Vector4(-312, 336, 175, 124), Vector4(-126, 293, 117, 87),
		Vector4(412, 379, 134, 82), Vector4(219, -356, 143, 82),
	]
	for grove: Vector4 in groves:
		for index in range(48 if quality == "low" else 96 if quality == "medium" else 122 if quality == "high" else 154):
			var yaw := rng.randf_range(0.0, TAU)
			var radius := sqrt(rng.randf())
			var ground := Vector3(grove.x+cos(yaw)*radius*grove.z, 0, grove.y+sin(yaw)*radius*grove.w)
			if not _clear_of_course(track, ground, 36.0):
				continue
			ground.y = terrain.height_at(ground.x, ground.z)-.24
			var scale := rng.randf_range(.77, 1.77)
			var tree := "AspenFar" if index%11 == 0 else "PineTallFar"
			_queue(batches, tree, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE*scale), ground))


static func _dress_forest_belts(track, batches: Dictionary, terrain, quality: String, remastered := false) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 68722
	var planted := 0
	var stride := 21.0 if quality == "low" else 15.0 if quality == "medium" else 11.0
	var rows := [34.0, 50.0, 68.0, 90.0, 117.0, 149.0, 188.0]
	var station := 0.0
	while station < track.length:
		var grove := .5+.5*sin(station*.0107+1.4)*sin(station*.0041-.5)
		for side: float in [-1.0, 1.0]:
			for row in rows.size():
				if quality == "low" and row%2 != 0:
					continue
				if quality == "medium" and row == 6:
					continue
				var density := .27 + grove*.48 + (.08 if row >= 2 else 0.0)
				if station < 280.0 or station > track.length-170.0:
					density *= .43 if row < 3 else .77
				if rng.randf() > density:
					continue
				var s := station + rng.randf_range(-stride*.47,stride*.47)
				var lateral: float = side*(rows[row]+rng.randf_range(-7.0,7.0))
				var pose := _roadside(track,s,lateral)
				if not _clear_of_course(track,pose.origin,track.apron+8.0):
					continue
				pose.origin.y = terrain.height_at(pose.origin.x,pose.origin.z)-.30
				var scale := rng.randf_range(.80,1.38)
				if row >= 4:
					scale *= rng.randf_range(.82,1.19)
				pose.basis = Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3(scale,scale*rng.randf_range(.91,1.12),scale))
				var pick := rng.randf()
				var species := "PineTall" if pick < .49 else "SpruceTall" if pick < .81 else "Aspen"
				var caster := quality in ["high","cinematic"] and row == 0 and int(station/stride)%6 == 0
				var model := species if row < 3 else "AspenFar" if species == "Aspen" and rng.randf() < .55 else "PineTallFar"
				if remastered and (BIOMES_V2.replaces_near_trees(s,lateral) or WHOLE_LAP.reserves_plot(s,lateral)):
					continue
				_queue(batches,model,pose,caster)
				planted += 1
		station += stride
	return planted


static func _dress_camera_groves(track, batches: Dictionary, terrain, quality: String) -> int:
	# Tall groups just beyond the catch fencing make the woodland readable from
	# the chase and cockpit cameras, rather than only from the aerial overview.
	var rng := RandomNumberGenerator.new()
	rng.seed = 86410
	var planted := 0
	for section: float in [454.0, 818.0]:
		for index in range(19):
			var station := section + index * 7.7 + rng.randf_range(-2.0, 2.0)
			for side: float in [-1.0, 1.0]:
				if rng.randf() > (.72 if quality in ["high", "cinematic"] else .54):
					continue
				var lateral := side * (28.5 + rng.randf_range(-3.0, 17.0))
				var pose := _roadside(track, station, lateral)
				if not _clear_of_course(track, pose.origin, track.apron + 8.0):
					continue
				pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z) - .30
				var scale := rng.randf_range(1.08, 1.54)
				pose.basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale * rng.randf_range(.94, 1.09), scale))
				var species := "Aspen" if index % 8 == 0 else "SpruceTall" if index % 3 == 0 else "PineTall"
				_queue(batches, species, pose)
				planted += 1
	return planted


static func _dress_trackside(track, batches: Dictionary, quality: String, terrain, venue: Node3D, start_building_meshes: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 474820
	for station: float in [2640.0, 73.0, 190.0, 367.0, 530.0, 656.0, 773.0, 903.0, 1102.0, 1248.0, 1460.0, 1633.0, 1770.0, 1918.0, 2058.0, 2230.0, 2350.0, 2485.0]:
		for side: float in [-1.0, 1.0]:
			var offset: float = side * (track.apron-.13)
			var distance := station + (8.0 if side > 0.0 else 0.0)
			var plaque := _roadside(track, distance, offset, true)
			plaque.origin.y = float(track.at(distance).y) + .63
			_queue(batches, "WallSponsor", plaque)
	var equipment := [
		[8.0, 18.0, "CameraMast"], [46.0, -16.3, "CameraMast"],
		[59.0, 19.0, "Sunshade"], [68.0, 20.0, "Sunshade"], [80.0, 21.4, "ServiceIsland"],
		[724.0, 15.8, "CameraMast"], [1138.0, 16.0, "CameraMast"],
		[1272.0, -33.0, "Limestone"], [1295.0, -36.0, "Limestone"],
		[1490.0, 37.0, "Limestone"], [1515.0, 39.0, "Limestone"],
		[1570.0, 19.8, "Sunshade"],
		[1880.0, -33.0, "Limestone"], [1970.0, 17.0, "CameraMast"],
		[2180.0, -16.0, "CameraMast"], [2385.0, -25.0, "Sunshade"],
		[2590.0, 19.6, "CameraMast"],
	]
	for entry in equipment:
		var placement := _roadside(track, entry[0], entry[1], true)
		if _install_start_building(venue, track, terrain, start_building_meshes, int(entry[0]), placement): continue
		if _clear_of_course(track, placement.origin, 15.2):
			_queue(batches, entry[2], placement)
	# Chevron panels appear only on corner entries, between sponsor plates.
	for station: float in [512.0, 683.0, 859.0, 978.0, 1284.0, 1518.0, 1727.0, 1892.0, 2070.0, 2267.0, 2460.0]:
		var frame: Dictionary = track.at(station)
		var right_shift := float(track.curv[frame.index])
		var side := -1.0 if right_shift > 0.0 else 1.0
		for i in range(2):
			var s := station + i * 5.8
			var plaque := _roadside(track, s, side*(track.apron-.13), true)
			plaque.origin.y = float(track.at(s).y) + .59
			if side > 0.0:
				plaque.basis = plaque.basis.scaled_local(Vector3(-1, 1, 1))
			_queue(batches, "DirectionPanel", plaque)
static func _dress_verge_coverage(track,batches: Dictionary,quality: String,patch_bounds: AABB) -> int:
	# Seeded groups follow the actual clear strip between kerb and apron. Variable
	# gaps, offsets and scales avoid the old two-metre planting grid while the
	# shared atlas still draws each spatial cell in a single MultiMesh call.
	var rng := RandomNumberGenerator.new()
	rng.seed = 397321
	var inner_edge: float = track.half_width+track.kerb_width+.38
	var outer_edge: float = track.apron-.12
	var shoulder_width := maxf(0.0,outer_edge-inner_edge)
	if shoulder_width < .28:
		return 0
	var quality_density := .57 if quality == "low" else .78 if quality == "medium" else 1.0
	var width_density := clampf(shoulder_width/3.34,.42,1.0)
	var half_x := maxf(absf(patch_bounds.position.x),absf(patch_bounds.end.x))
	var half_z := maxf(absf(patch_bounds.position.z),absf(patch_bounds.end.z))
	var count := 0
	for side: float in [-1.0,1.0]:
		var station := rng.randf_range(0.0,3.0)
		while station < track.length:
			var group_station := fposmod(station+rng.randf_range(-.4,.4),track.length)
			var frame: Dictionary = track.at(group_station)
			var curve := absf(float(track.curv[frame.index]))
			var inner_corner := side*float(track.curv[frame.index]) < 0.0
			var turn_density := .84 if inner_corner and curve > .035 else 1.0
			var local_density := quality_density*width_density*turn_density
			var gap_min := lerpf(7.6,2.4,local_density)
			var gap_max := lerpf(10.2,4.2,local_density)
			var roll := rng.randf()
			var group_size := 1 if roll < .38 else 2 if roll < .80 else 3
			var group_fraction := rng.randf()
			var group_lateral := lerpf(inner_edge,outer_edge,group_fraction)
			for member in group_size:
				var spacing := rng.randf_range(.62,1.12)
				var offset := (float(member)-float(group_size-1)*.5)*spacing+rng.randf_range(-.38,.38)
				var sample_station := fposmod(group_station+offset,track.length)
				var yaw := rng.randf_range(-.17,.17)
				var size_factor := clampf(sqrt(shoulder_width/3.34),.62,1.0)
				if inner_corner and curve > .035:
					size_factor *= .86
				var size := rng.randf_range(.72,.94)*size_factor
				# Fit the final asymmetric tile, including its rotated corners.
				var target := group_lateral+rng.randf_range(-.48,.48)
				var stretch := Vector3(1.,rng.randf_range(.78,.96),1.)
				stretch.x = rng.randf_range(.88,1.12)
				stretch.z = rng.randf_range(.84,1.14)
				var radius := absf(cos(yaw))*half_x*stretch.x+absf(sin(yaw))*half_z*stretch.z
				size = minf(size,(shoulder_width*.5-.035)/radius)
				var reach := radius*size+.025
				var lateral := clampf(target,inner_edge+reach,outer_edge-reach)
				var pose := _roadside(track,sample_station,side*lateral)
				if side > 0.0:
					pose.basis = pose.basis.rotated(Vector3.UP,PI)
				pose.basis = pose.basis.rotated(Vector3.UP,yaw)
				pose.basis = pose.basis.scaled_local(stretch*size)
				var variant_roll := rng.randf()
				var variant := 0 if variant_roll < .29 else 1 if variant_roll < .53 else 2 if variant_roll < .75 else 3 if variant_roll < .92 else 4 if variant_roll < .97 else 5
				var palette := rng.randf()
				var density := rng.randf_range(.62,.94)
				var phase := rng.randf()
				_queue(batches,"VergeSward",pose,false,Color((variant+.5)/6.0,palette,density,phase))
				count += 1
			station += rng.randf_range(gap_min,gap_max)
	return count


static func _dress_landmarks(venue: Node3D, track, batches: Dictionary, meshes: Dictionary, terrain) -> int:
	var bridge_pose := _roadside(track, BRIDGE_STATION, 0.0)
	_add_mesh(venue,"BridgePiers",meshes.BridgePiers,bridge_pose)
	if not venue.has_node("APEXParkTechnicalV2/WoodlandCrossingV2"):
		var bridge := _add_mesh(venue, "WoodlandBridge", meshes.WoodlandBridge, bridge_pose)
		_install_bridge_identity(bridge)
	var count := 1
	for entry in LANDMARKS:
		var pose := _roadside(track, entry[0], entry[1], true)
		if not _clear_of_course(track, pose.origin, track.apron+8.1):
			continue
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)
		_queue(batches, entry[2], pose)
		count += 1
	for entry in [[472.0,49.0,"WoodlandEscarpment"], [570.0,-43.0,"ForestLookout"],
		[840.0,56.0,"WoodlandEscarpment"], [1220.0,-49.0,"WoodlandEscarpment"],
		[1810.0,52.0,"ForestLookout"], [2334.0,53.0,"WoodlandEscarpment"]]:
		var pose := _roadside(track, entry[0], entry[1], true)
		if not _clear_of_course(track, pose.origin, track.apron+14.0):
			continue
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)-.23
		_queue(batches, entry[2], pose)
		count += 1
	return count


static func _install_bridge_identity(bridge: Node3D) -> void:
	# Two faces on the existing fascia, not a second gantry. The printed
	# panel stays readable against the shaded steel without adding a light.
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = BRIDGE_SIGN
	finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var panel := QuadMesh.new()
	panel.size = Vector2(18.6, 1.18)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var facing := Basis(Vector3.UP, PI) if side < 0.0 else Basis.IDENTITY
		surface.append_from(panel, 0, Transform3D(facing, Vector3(0, 8.28, side * 2.175)))
	surface.set_material(finish)
	var fascia := _add_mesh(bridge, "WoodlandCrossingFascia", surface.commit(), Transform3D.IDENTITY)
	fascia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _scatter_landscape(track, batches: Dictionary, rng: RandomNumberGenerator, terrain, quality: String, remastered := false) -> int:
	var trees := 0
	var stride := 9 if quality == "low" else 7
	var shadows := quality in ["high", "cinematic"]
	for station in range(18, track.n, stride):
		var woodland := .48 + .39*sin(station*.0094-2.0) + .11*sin(station*.027)
		for side: float in [-1.0, 1.0]:
			if (station < 322 and side < 0.0) or (station < 192 and side > 0.0):
				continue
			for row in 3:
				var offset := side*(18.8 + row*21.0 + rng.randf_range(0, 18.0))
				var chance := clampf(.42+woodland*.44+row*.06, .24, .89)
				if quality == "low" and row == 2:
					chance *= .66
				var s := float(station) + rng.randf_range(-3.0, 3.0)+row*2.4
				if rng.randf() > chance or _near_landmark(s, offset):
					continue
				var pose := _roadside(track, s, offset)
				if not _clear_of_course(track, pose.origin, track.apron+5.9):
					continue
				# Different stands of trees follow the circuit. Smaller foreground
				# specimens retain the sight line across open meadows and apexes.
				var pick := rng.randf()
				var name: String
				if row == 0 and pick > .76:
					name = "Shrub" if pick < .96 else "Rock"
				elif woodland > .58 or row == 2:
					name = "Fir" if pick < .49 else "FirBlue" if pick < .74 else "DwarfFir" if pick < .89 else "Birch"
				else:
					name = "Oak" if pick < .44 else "Birch" if pick < .78 else "OakAmber"
				# Give each landscape its own close silhouette without changing
				# planting positions, random sequence or the draw distance budget.
				var meadow := s >= 380.0 and s < 680.0
				var ridge := s >= 1120.0 and s < 1570.0
				var forest := s >= 1760.0 and s < 2295.0
				if name in TREE_SPECIES:
					if meadow and row < 2:
						name = "Oak" if pick < .47 else "Birch" if pick < .77 else "OakAmber"
					elif ridge and row == 0:
						name = "DwarfFir" if pick < .69 else "FirBlue"
					elif forest:
						name = "FirBlue" if pick < .28 else "Fir" if pick < .83 else "Birch"
				var size := rng.randf_range(.77, 1.60)
				if ridge and row == 0:
					size *= .84
				elif forest and row < 2:
					size *= 1.12
				if name.begins_with("Oak") and row == 0:
					size = minf(size, 1.37)
				pose.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(size, size*rng.randf_range(.84, 1.10), size))
				pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)-.12
				if remastered and (BIOMES_V2.replaces_near_trees(s,offset) or WHOLE_LAP.reserves_plot(s,offset)):
					continue
				var caster := shadows and row == 0 and name in TREE_SPECIES and absf(offset) < 24.0 and size > 1.07 and station%(stride*2) < stride
				_queue(batches, name+"Far" if row == 2 and name in TREE_SPECIES else name, pose, caster)
				trees += int(name in TREE_SPECIES)
				if row == 0 and quality != "low" and name in TREE_SPECIES and (station/stride)%3 == 0:
					var understory := _roadside(track, s+3.0, offset-side*2.2)
					understory.origin.y = terrain.height_at(understory.origin.x, understory.origin.z)-.14
					understory.basis = pose.basis
					_queue(batches, "WoodlandFloor", understory)
	# Large, different silhouettes on the approach to the grandstands.
	for entry in [[2617, -21, 1.42, "Oak"], [2636, -20, 1.26, "OakAmber"],
			[2648, -25, 1.22, "Birch"], [4, 35, 1.42, "Fir"], [45, 40, 1.37, "Birch"],
			[66, 46, 1.57, "Oak"], [248, 30, 1.26, "OakAmber"], [2602, 22, 1.26, "FirBlue"],
			[711, -19.1, 1.87, "Fir"], [722, -18.6, 1.75, "FirBlue"], [741, -25.0, 1.83, "Fir"],
			[748, 36.0, 1.82, "FirBlue"], [754, 41.0, 1.95, "Fir"],
			[761, 43.0, 1.50, "Birch"], [768, 38.0, 1.45, "FirBlue"]]:
		var pose := _roadside(track, entry[0], entry[1])
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)-.12
		pose.basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE*float(entry[2]))
		_queue(batches, entry[3], pose, shadows)
		trees += 1
	return trees


static func _dress_racing_equipment(track, batches: Dictionary, terrain, quality: String) -> Dictionary:
	var run := -1
	var corners: Array[int] = []
	for i in range(track.n+1):
		var hard: bool = i < track.n and track.radius[i] < 105.0
		if hard and run < 0:
			run = i
		elif not hard and run >= 0:
			if (i-run)*track.ds > 24.0:
				corners.append(roundi((run+i)*.5))
			run = -1
	var boards := 0
	for i in corners.size():
		var apex := corners[i]
		var side := -1.0 if track.curv[apex] >= 0.0 else 1.0
		for back: int in [200, 150, 100, 50]:
			var pose := _roadside(track, apex*track.ds-back, side*(track.apron+1.45))
			pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)+.4
			_queue(batches, "Distance%d" % back, pose)
			boards += 1
		var sign := _roadside(track, apex*track.ds-14.0, side*(track.apron+3.05))
		sign.origin.y = terrain.height_at(sign.origin.x, sign.origin.z)+.22
		_queue(batches, "Turn%02d" % mini(i+1,8), sign)
		for shift: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			var safety := _roadside(track, apex*track.ds+shift, side*(track.apron+2.45), true)
			safety.origin.y = terrain.height_at(safety.origin.x, safety.origin.z)+.23
			_queue(batches, "ConcreteShield" if absf(shift) > 5.0 else "RunoffTyres", safety)
	var masts := [[308,1.0],[518,-1.0],[773,-1.0],[1000,-1.0],[1259,1.0],[1517,-1.0],
		[1772,1.0],[2043,-1.0],[2318,1.0]]
	for entry in masts:
		var pose := _roadside(track, entry[0], entry[1]*18.9, true)
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)
		_queue(batches, "FloodlightMast", pose)
	for entry in [[35,19.0],[53,23.0],[83,23.0],[338,-36.0],[1552,-23.0]]:
		var pose := _roadside(track, entry[0], entry[1], true)
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)+.18
		_queue(batches, "TeamAwning", pose)
	for entry in [[324,21.0],[619,-21.0],[897,23.0],[1132,21.0],[1695,-23.0],[1930,22.0],[2398,-24.0]]:
		var pose := _roadside(track, entry[0], entry[1], true)
		pose.origin.y = terrain.height_at(pose.origin.x, pose.origin.z)+.13
		_queue(batches, "CircuitBoard", pose)
		if quality != "low":
			var utilities := _roadside(track, float(entry[0])+6.8, float(entry[1])*.82, true)
			utilities.origin.y = terrain.height_at(utilities.origin.x, utilities.origin.z)+.22
			_queue(batches, "TrackUtility", utilities)
	return {"distance_boards": boards, "turns": corners.size(), "floodlights": masts.size()}


static func _dress_meadows(track, batches: Dictionary, terrain, quality: String) -> int:
	if quality == "low":
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 279044
	var patches := 0
	for entry in [[2654,-1.0],[36,-1.0],[77,1.0],[263,-1.0],[332,-1.0],[478,1.0],
		[601,1.0],[681,1.0],[713,1.0],[726,-1.0],[752,1.0],[893,-1.0],[938,-1.0],[1086,1.0],[1240,1.0],
		[1319,-1.0],[1498,-1.0],[1718,1.0],[1850,1.0],[2045,-1.0],[2170,-1.0],[2330,1.0],[2498,1.0]]:
		for i in (6 if quality == "medium" else 9):
			var s := float(entry[0])+rng.randf_range(-11.0, 17.0)
			var side: float = entry[1]
			var distance := rng.randf_range(track.half_width+2.46, track.apron-1.04) if i < 6 else rng.randf_range(18.4, 24.0)
			var pose := _roadside(track, s, distance*side)
			var scale := rng.randf_range(1.25, 1.73) if i >= 6 else rng.randf_range(.95, 1.31)
			pose.basis = pose.basis.scaled_local(Vector3(scale, scale, scale))
			pose.origin.y = float(track.at(s).y)-.029 if i < 6 else terrain.height_at(pose.origin.x, pose.origin.z)
			_queue(batches, "FlowerLawn" if i < 6 else "FlowerSlope", pose)
			patches += 1
	return patches


static func _near_landmark(station: float, offset: float) -> bool:
	if absf(station-BRIDGE_STATION) < 15.0 and absf(offset) < 33.0:
		return true
	if absf(station-TERRACE_STATION) < 24.0 and offset > 16.0 and offset < 37.0:
		return true
	for entry in LANDMARKS:
		if absf(station-float(entry[0])) < 10.0 and absf(offset-float(entry[1])) < 13.0:
			return true
	return false


static func _roadside(track, station: float, offset: float, face_track: bool = false) -> Transform3D:
	var frame: Dictionary = track.at(station)
	var position := Vector3(frame.x+frame.rx*offset, frame.y, frame.z+frame.rz*offset)
	var distance := absf(offset)
	for i in range(1, BANK_OFFSETS.size()):
		if distance <= BANK_OFFSETS[i]:
			var blend := clampf(inverse_lerp(BANK_OFFSETS[i-1], BANK_OFFSETS[i], distance), 0, 1)
			position.y -= lerpf(BANK_DROP[i-1], BANK_DROP[i], blend)*(float(frame.y)+25.0)
			break
	var heading := atan2(float(frame.tx), float(frame.tz))
	if face_track:
		heading += -PI/2 if offset > 0 else PI/2
	return Transform3D(Basis(Vector3.UP, heading), position)


static func _clear_of_course(track, position: Vector3, clearance: float) -> bool:
	return track.clear_of_samples(position.x, position.z, clearance)


static func _queue(batches: Dictionary,name: String,pose: Transform3D,casts: bool = false,custom_data: Color = Color(0,0,0,0)) -> void:
	var close_detail := name.begins_with("Verge") or name.begins_with("Flower")
	var forest := name in TREE_SPECIES or (name.ends_with("Far") and name.trim_suffix("Far") in TREE_SPECIES)
	# Keep the wheel foundation and cabin sweep clear of decorative trees.
	if forest and absf(pose.origin.x-226.0)<34.0 and absf(pose.origin.z-314.0)<26.0: return
	var cell_size := VERGE_CELL_METRES if close_detail else DISTANT_FOREST_CELL_METRES if forest and name.ends_with("Far") else FOREST_CELL_METRES if forest else CELL_METRES
	if name == "VergeSward": cell_size = 34.0
	var key := "%s_%d_%d%s" % [name, floori(pose.origin.x/cell_size), floori(pose.origin.z/cell_size), "_shadow" if casts else ""]
	if not batches.has(key):
		var poses: Array[Transform3D] = []
		batches[key] = {"name":name,"poses":poses,"casts":casts}
		if name == "VergeSward": batches[key]["custom_data"] = []
	batches[key].poses.append(pose)
	if name == "VergeSward": batches[key].custom_data.append(custom_data)


static func _add_mesh(parent: Node3D, name: String, mesh: Mesh, pose: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.transform = pose
	parent.add_child(node, true)
	return node


static func _install_start_lights(parent: Node3D, pose: Transform3D) -> void:
	var lens := BoxMesh.new()
	lens.size = Vector3(.41, .21, .028)
	var lamp_surface := StandardMaterial3D.new()
	lamp_surface.albedo_color = Color("ff3239")
	lamp_surface.emission_enabled = true
	lamp_surface.emission = Color("ff181d")
	lamp_surface.emission_energy_multiplier = 1.3
	lens.material = lamp_surface
	var poses: Array[Transform3D] = []
	for index in range(5):
		var x := -1.6+index*.8
		for side: float in [-1.0, 1.0]:
			poses.append(pose * Transform3D(Basis.IDENTITY, Vector3(x, 9.34, side*.733)))
	var lamps := _add_instances(parent, "GantryStartLights", lens, poses, 0.0, 0.0)
	lamps.multimesh.visible_instance_count = 0


static func _add_instances(parent: Node3D,name: String,mesh: Mesh,poses: Array[Transform3D],begin: float,end: float,custom_data: Array = [],tree_swap := false) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = custom_data.size() == poses.size() and not custom_data.is_empty()
	multimesh.use_custom_data = tree_swap or multimesh.use_colors
	multimesh.mesh = mesh
	multimesh.instance_count = poses.size()
	for index in poses.size():
		multimesh.set_instance_transform(index, poses[index])
		if multimesh.use_colors:
			var tint: Color = custom_data[index]
			multimesh.set_instance_custom_data(index,tint)
			multimesh.set_instance_color(index,Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.name = name
	node.multimesh = multimesh
	if name.begins_with("VergeSward") or name.contains("Pine") or name.contains("Spruce") or name.contains("Aspen"):node.extra_cull_margin=1.1
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tree_swap:
		if begin > 0.0:
			node.visibility_range_end = end
			preload("res://scripts/presentation/render_profile.gd").soften_scenery(node)
		WIND.tree_band(node,poses,end if begin == 0.0 else begin,begin == 0.0)
	else:
		node.visibility_range_begin = begin
		node.visibility_range_end = end
		preload("res://scripts/presentation/render_profile.gd").soften_scenery(node)
	parent.add_child(node)
	return node
