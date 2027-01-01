extends SceneTree

const Polish = preload("res://scripts/presentation/track_visual_polish.gd")
const Assets = preload("res://assets/native_assets.gd")
const ParkVenue = preload("res://scripts/presentation/apex_park_venue.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var failures := 0
	var park_scene := load("res://assets/tracks/apex-park.glb") as PackedScene
	var park := park_scene.instantiate() as Node3D
	root.add_child(park)
	var track := NativeTrack.new(JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park.json")))
	var asphalt := park.find_child("Mesh", true, false) as MeshInstance3D
	var outfield_base := park.find_child("Mesh_006", true, false) as MeshInstance3D
	var outfield := park.find_child("Mesh_008", true, false) as MeshInstance3D
	var rubber := park.find_child("racing-line-rubber-deposits", true, false) as MeshInstance3D
	var hill := park.find_child("Mesh_057", true, false) as MeshInstance3D
	if asphalt == null or asphalt.mesh == null:
		push_error("APEX Park asphalt mesh is missing")
		quit(1)
		return
	var source_mesh := asphalt.mesh
	var source_vertices: PackedVector3Array = source_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var root_children := park.find_children("*", "CollisionObject3D", true, false).size()
	var result: Dictionary = Polish.apply(park, "apex-park", "high", track)
	var material := asphalt.get_surface_override_material(0) as ShaderMaterial
	var other_verge := park.find_child("Mesh_007",true,false) as MeshInstance3D
	var verge_material := outfield_base.get_surface_override_material(0) as ShaderMaterial if outfield_base else null
	var other_verge_material := other_verge.get_surface_override_material(0) as ShaderMaterial if other_verge else null
	if not result.get("applied", false) or material == null:
		push_error("APEX Park visual polish did not override its asphalt material")
		failures += 1
	if verge_material == null or other_verge_material == null or verge_material.shader != Polish.VERGE_SHADER or other_verge_material.shader != Polish.VERGE_SHADER or Polish.VERGE_SHADER.code.contains("soil_patches") or Polish.VERGE_SHADER.code.contains("vec3 earth") or not Polish.VERGE_SHADER.code.contains("broad_uv"):
		push_error("Both original APEX Park verge meshes need continuous green-only grass")
		failures += 1
	if material != null and (material.shader != Polish.PAVEMENT_SHADER or material.get_shader_parameter("aggregate_map") != Polish.PAVING or material.get_shader_parameter("normal_map") != Polish.PAVING_NORMAL or not material.get_shader_parameter("use_bump")):
		push_error("High quality asphalt must use the longitudinal wear shader and authored maps")
		failures += 1
	if material != null:
		var racing_line := material.get_shader_parameter("line_map") as Texture2D
		var baked := racing_line.get_image() if racing_line else null
		var station := 773
		var expected := clampf(.5 + track.line_offset[station] / (track.half_width*2), 0, 1)
		if baked == null or baked.get_width() != track.n or absf(baked.get_pixel(station, 0).r-expected) > .005:
			push_error("The pavement wear must follow the original APEX Park racing line")
			failures += 1
	var kerb := park.find_child("Mesh_004", true, false) as MeshInstance3D
	var wall := park.find_child("Mesh_010", true, false) as MeshInstance3D
	var perimeter := park.get_node_or_null("APEXParkPerimeterKerbs")
	if kerb == null or kerb.visible or not _check_perimeter(perimeter, track) or not _check_rail_texture(wall):
		push_error("Kerbs must form correct unbroken loops and the barrier must preserve its rail atlas")
		failures += 1
	if outfield_base == null or verge_material == null or outfield == null or outfield.visible:
		push_error("The authored meadow must preserve and re-surface both intermediate grass verges")
		failures += 1
	if rubber == null or rubber.visible or park.get_node_or_null("BrakingRubber0") != null:
		push_error("The circuit should leave individual skid marks to live tyre contact")
		failures += 1
	var terrain := park.get_node_or_null("APEXParkTerrain")
	if hill == null or hill.visible or terrain == null or terrain.get_child_count() != 51 or not _check_terrain(track):
		push_error("The continuous terrain must replace the old rings and clear the full course")
		failures += 1
	if Polish.sky_material().get_shader_parameter("cloud_map") != Polish.CLOUD:
		push_error("APEX Park sky must have its authored cloud field")
		failures += 1
	if asphalt.mesh != source_mesh or asphalt.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != source_vertices or park.find_children("*", "CollisionObject3D", true, false).size() != root_children:
		push_error("Visual polish changed the physical/render road mesh geometry")
		failures += 1
	var venue := park.get_node_or_null("APEXParkVenue")
	var gantry := park.get_node_or_null("APEXParkVenue/Gantry") as MeshInstance3D
	if venue == null or gantry == null or not (gantry.get_active_material(0) as StandardMaterial3D).vertex_color_use_as_albedo or (gantry.get_active_material(0) as StandardMaterial3D).albedo_texture == null or venue.get_node_or_null("PitNumberRail") == null or result.venue.get("props", 0) < 400:
		push_error("APEX Park must load its painted Blender modules and populated venue")
		failures += 1
	var turf_runoff := park.get_node_or_null("TurfSafetyAprons") as MeshInstance3D
	var turf_runoff_material := turf_runoff.get_active_material(0) as ShaderMaterial if turf_runoff else null
	if park.get_node_or_null("StartingGridPaint") == null or turf_runoff_material == null or turf_runoff_material.shader != Polish.RUNOFF_SHADER or park.get_node_or_null("PaintedSafetyAprons") == null:
		push_error("APEX Park grid and green turf runoffs are missing")
		failures += 1
	var old_roof := park.find_child("Mesh_027", true, false) as Node3D
	if venue == null or old_roof == null or old_roof.is_visible_in_tree() or result.venue.get("stand_bays", 0) != 20 or venue.find_children("VergeSward*", "MultiMeshInstance3D", true, false).size() < 20 or venue.find_children("VergeTuft*", "MultiMeshInstance3D", true, false).size() > 0 or venue.find_children("WallSponsor*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("The new verge atlas must use shared full-lap batches alongside the existing trackside detail")
		failures += 1
	if venue == null or venue.get_node_or_null("APEXParkTechnicalV2/WoodlandCrossingV2") == null or result.venue.get("near_trees", 0) < 280 or result.venue.get("arena_v2_modules",0) < 14 or result.venue.get("biomes_v2_batches",0) < 36 or result.venue.get("landmarks", 0) < 18 or venue.find_children("Birch*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("The circuit needs its varied woodland and distinct visitor areas around the full lap")
		failures += 1
	if not _check_tree_swaps(venue):
		push_error("Each Park tree needs independent detail in both driving and mirror cameras")
		failures += 1
	if not _check_woodland_fascia(venue):
		push_error("The Blender crossing and lettering must have two faces, safe clearance and no collision objects")
		failures += 1
	var equipment: Dictionary = result.venue.get("equipment", {})
	if equipment.get("district_signs") != 4 or not _check_lap_districts(venue, track):
		push_error("Four district signs must face their approaches, clear the course and share one atlas batch")
		failures += 1
	if equipment.get("turns") != 8 or equipment.get("distance_boards") != 32 or equipment.get("floodlights") != 9 or not Polish.replaces_instance("Mesh_055"):
		push_error("Roadside equipment must provide a complete replacement for the legacy distance boards and masts")
		failures += 1
	var cues := park.get_node_or_null("APEXParkVenue/BlindCornerCues")
	if equipment.get("turn_cues") != 2 or not _check_turn_cues(cues, track):
		push_error("Two direction cues must face the approaches and stay outside the driving lane")
		failures += 1
	var old_control := park.find_child("Mesh_046", true, false) as Node3D
	if old_control == null or old_control.visible or venue.get_node_or_null("ControlSuite") == null or venue.find_children("PitGallery*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("The new control centre and glazed pit frontage need to share the original paddock")
		failures += 1
	var seen_building_meshes := {}
	for station: int in ParkVenue.START_BUILDING_NAMES:
		var name: String = ParkVenue.START_BUILDING_NAMES[station]
		var building := venue.get_node_or_null(name) as MeshInstance3D
		if building == null or building.get_meta("station_m", -1) != station or building.mesh.get_surface_count() != 1 or seen_building_meshes.has(building.mesh) or not ParkVenue._safe_start_building(track,building.transform,building.get_aabb()):
			push_error("Each starting building must be its own model, at its own station, off the apron: " + name)
			failures += 1
			continue
		seen_building_meshes[building.mesh] = true
	if not venue.find_children("Hospitality_*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("The three old hospitality tents must not remain under the new start models")
		failures += 1
	var tower := venue.get_node_or_null("ControlSuite") as MeshInstance3D
	var pennants := venue.get_node_or_null("PitNumberRail") as MeshInstance3D
	if tower == null or tower.mesh.get_surface_count() != 1 or tower.get_aabb().end.y < 26.0 or pennants == null or pennants.get_aabb().end.y < 15.0:
		push_error("The timing crown and roof pennants must be baked into the existing venue surfaces")
		failures += 1
	var aggregate_img := Polish.PARK_AGGREGATE.get_image()
	var vinyl_img := Polish.ARENA_RAIL.get_image()
	if aggregate_img == null or not aggregate_img.has_mipmaps() or vinyl_img == null or not vinyl_img.has_mipmaps():
		push_error("The trackside art must ship with filterable mip levels")
		failures += 1
	var terrace := venue.get_node_or_null("WoodlandTerrace") as MeshInstance3D
	var terrace_far := venue.get_node_or_null("WoodlandTerraceFar") as MeshInstance3D
	if terrace == null or terrace_far == null or terrace.visibility_range_end != terrace_far.visibility_range_begin or terrace_far.mesh.surface_get_array_index_len(0) >= terrace.mesh.surface_get_array_index_len(0)*.55:
		push_error("The woodland terrace must switch to a materially simpler distance mesh")
		failures += 1
	var net := park.find_child("catch-fence-net-1",true,false) as MeshInstance3D
	var wire := net.get_active_material(0) as ShaderMaterial if net else null
	var meadow := terrain.get_child(0) as MeshInstance3D if terrain else null
	var cover_shader := meadow.get_active_material(0) as ShaderMaterial if meadow else null
	if wire == null or wire.shader != Polish.FENCE_SHADER or cover_shader == null or cover_shader.get_shader_parameter("terrain_cover") != Polish.GROUND_COVER or result.venue.get("meadow_patches", 0) < 150:
		push_error("The meadow cover and wire panels need their authored rendering and planted verges")
		failures += 1
	if cover_shader == null or cover_shader.get_shader_parameter("biome_map") != Polish.BIOMES:
		push_error("The APEX Park hillside must load the authored woodland and rocky upland zones")
		failures += 1
	# A second race can reuse geometry, but must bind its own hillside material.
	var second_root := Node3D.new()
	var second_material := StandardMaterial3D.new()
	var second_terrain := Polish.TERRAIN.new().mount(second_root,track,second_material)
	var second_meadow := second_terrain.get_child(0) as MeshInstance3D
	if not meadow or not second_meadow or second_meadow.mesh != meadow.mesh or second_meadow.get_active_material(0) != second_material or meadow.get_active_material(0) != cover_shader:
		push_error("Meadow geometry should be shared without leaking materials across races")
		failures += 1
	second_root.free()
	var new_forest := venue.get_node_or_null("ParkV2Biomes") if venue else null
	var new_tree_count := int(new_forest.get_meta("trees",0)) if new_forest else 0
	# New authored trees replace overlapping legacy belts instead of duplicating
	# them. Check the combined visible forest, not just the old population.
	if int(result.venue.get("forest_trees",0))+new_tree_count < 1500 or new_tree_count < 320 or result.venue.get("landmarks", 0) < 25 or venue.find_children("ForestLookout*", "MultiMeshInstance3D", true, false).is_empty() or venue.find_children("WoodlandEscarpment*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("The rebuilt landscape must place full forest belts and visible larger visitor landmarks")
		failures += 1
	if not _check_woodland_cover(new_forest,track):
		push_error("Woodland gaps must use an inexpensive Blender canopy outside the racing apron")
		failures += 1
	var whole := venue.get_node_or_null("WholeLapArt")
	var coverage: Dictionary = result.venue.get("whole_lap_art",{})
	if whole == null or coverage.get("count",0) != 15 or coverage.get("built_landmarks",0) != 11 or coverage.get("districts") != PackedInt32Array([2,2,2,2,3]):
		push_error("The whole lap needs distinct visible layers in all five districts")
		failures += 1
	elif not whole.find_children("*","CollisionObject3D",true,false).is_empty():
		push_error("Whole-lap art must never add colliders")
		failures += 1
	else:
		var whole_lap := preload("res://scripts/presentation/apex_park_whole_lap.gd")
		for entry: Array in whole_lap.LANDMARKS + whole_lap.TREES:
			var model := whole.get_node_or_null("%s_%d" % [entry[0],entry[1]]) as MeshInstance3D
			if model == null or model.mesh.get_surface_count() != 1 or model.get_meta("whole_lap_district",-1) != entry[3] or not whole_lap.clears_apron(track,model.global_transform,model.get_aabb()):
				push_error("District model invalid or inside the apron: " + entry[0])
				failures += 1
	var instance_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park-instances.json"))
	var original_batches: Array = instance_data.get("batches", [])
	var merged_batches: Array = Assets.coalesce_track_batches(original_batches, 512.0)
	var original_instances := 0
	var merged_instances := 0
	var original_transform_sum := 0.0
	var merged_transform_sum := 0.0
	var original_color_sum := 0.0
	var merged_color_sum := 0.0
	var original_color_values := 0
	var merged_color_values := 0
	for batch in original_batches:
		var transforms: Array = batch.get("transforms", [])
		original_instances += int(transforms.size() / 16)
		for value in transforms:
			original_transform_sum += float(value)
		var colors = batch.get("colors")
		if colors is Array:
			original_color_values += colors.size()
			for value in colors:
				original_color_sum += float(value)
	for batch in merged_batches:
		var transforms: Array = batch.get("transforms", [])
		merged_instances += int(transforms.size() / 16)
		for value in transforms:
			merged_transform_sum += float(value)
		var colors = batch.get("colors")
		if colors is Array:
			merged_color_values += colors.size()
			for value in colors:
				merged_color_sum += float(value)
		for offset in range(0, transforms.size(), 16):
			var cell_size: float = batch.cell_size
			if floori(float(transforms[offset + 12]) / cell_size) != int(batch.cell_x) or floori(float(transforms[offset + 14]) / cell_size) != int(batch.cell_z):
				push_error("Coalesced APEX Park instances should remain within their spatial sector")
				failures += 1
				break
	if merged_batches.size() > int(original_batches.size() * 0.38):
		push_error("APEX Park instance batching must preserve both large sectors and local grass/leaf bounds")
		failures += 1
	if merged_instances != original_instances or absf(merged_transform_sum - original_transform_sum) > 0.1 or merged_color_values != original_color_values or absf(merged_color_sum - original_color_sum) > 0.1:
		push_error("Spatial batching should preserve all APEX Park transforms and instance colors")
		failures += 1
	var sierra := (load("res://assets/tracks/sierra-alta.glb") as PackedScene).instantiate() as Node3D
	var sierra_asphalt := sierra.find_child("Mesh", true, false) as MeshInstance3D
	Polish.apply(sierra, "sierra-alta", "high")
	if sierra_asphalt == null or sierra_asphalt.get_surface_override_material(0) != null:
		push_error("APEX Park polish must not alter another track")
		failures += 1
	for quality: String in ["low", "medium"]:
		var alternate := park_scene.instantiate() as Node3D
		root.add_child(alternate)
		var layers := Polish.apply(alternate, "apex-park", quality, track)
		var alternate_verge := alternate.find_child("Mesh_006",true,false) as MeshInstance3D
		var alternate_material := alternate_verge.get_surface_override_material(0) as ShaderMaterial if alternate_verge else null
		if layers.venue.get("stand_bays", 0) != 20 or not _check_perimeter(alternate.get_node_or_null("APEXParkPerimeterKerbs"), track) or not _check_woodland_fascia(alternate.get_node_or_null("APEXParkVenue")) or not _check_lap_districts(alternate.get_node_or_null("APEXParkVenue"), track):
			push_error("APEX Park lost the stands, kerbs or venue graphics at quality " + quality)
			failures += 1
		if alternate_material == null or alternate_material.shader != Polish.VERGE_SHADER or int(layers.venue.get("verge_patches",0)) == 0:
			push_error("The textured verge and instanced vegetation must remain enabled at quality " + quality)
			failures += 1
		alternate.free()
	var retained := Assets.attach_track_instances(park, "apex-park", null, instance_data, Polish.replaces_instance)
	var retained_names := retained.get_children().map(func(node: Node) -> String: return node.get_meta("source_name", ""))
	if not retained_names.has("catch-fence-supports") or retained_names.any(Polish.replaces_instance) or retained.get_child_count() >= merged_batches.size():
		push_error("The new venue should skip replaced scenery batches and still load the original fence supports")
		failures += 1
	var atlas := load("res://assets/tracks/apex-park-verge-plants.glb") as PackedScene
	var imported_plants := atlas.instantiate() as Node3D if atlas else null
	var atlas_meshes := imported_plants.find_children("VergePatch*","MeshInstance3D",true,false) if imported_plants else []
	var atlas_valid := atlas_meshes.size() == 6
	for plant: MeshInstance3D in atlas_meshes:
		var plant_mesh := plant.mesh as ArrayMesh
		if plant_mesh == null or plant_mesh.get_surface_count() != 1: atlas_valid = false; continue
		var plant_arrays: Array = plant_mesh.surface_get_arrays(0)
		var plant_colors: PackedColorArray = plant_arrays[Mesh.ARRAY_COLOR]
		var plant_uv: PackedVector2Array = plant_arrays[Mesh.ARRAY_TEX_UV]
		if plant_colors.is_empty() or plant_uv.is_empty() or plant_mesh.get_aabb().size.x > 2.5 or plant_mesh.get_aabb().size.z > 1.4 or plant_mesh.get_aabb().size.y > .25:
			atlas_valid = false
	if not atlas_valid:
		push_error("The Blender atlas must import six distinct vertex-coloured, low-profile plant clumps")
		failures += 1
	if imported_plants: imported_plants.free()
	var tile_mesh: ArrayMesh = preload("res://scripts/presentation/apex_park_sward.gd").mesh("high")
	var tile_bounds := tile_mesh.get_aabb()
	var ecology_batches: Dictionary = {}
	var high_count := ParkVenue._dress_verge_coverage(track,ecology_batches,"high",tile_bounds)
	var medium_batches: Dictionary = {}
	var medium_count := ParkVenue._dress_verge_coverage(track,medium_batches,"medium",tile_bounds)
	var low_batches: Dictionary = {}
	var low_count := ParkVenue._dress_verge_coverage(track,low_batches,"low",tile_bounds)
	if high_count < track.length*.40 or medium_count >= high_count or low_count >= medium_count or low_count < track.length*.15:
		push_error("Seeded plant islands must span the full lap with density scaled for each quality tier")
		failures += 1
	if int(result.venue.get("verge_patches",0)) != high_count:
		push_error("The live high-quality circuit must report its complete verge patch count")
		failures += 1
	var safe := true
	var variant_counts := [0,0,0,0,0,0]
	var stations_by_side: Array = [[],[]]
	var max_station_gap := 0.0
	var kerb_encroachments := 0
	var apron_escapes := 0
	for batch: Dictionary in ecology_batches.values():
		if batch.poses.size() != batch.custom_data.size(): safe = false
		for instance in batch.poses.size():
			var pose: Transform3D = batch.poses[instance]
			var custom: Color = batch.custom_data[instance]
			var projected := track.project(pose.origin.x,pose.origin.z)
			var variant := clampi(floori(custom.r*6.0),0,5)
			variant_counts[variant] += 1
			stations_by_side[1 if projected.lateral > 0.0 else 0].append(projected.s)
			var min_bank := INF
			var max_bank := -INF
			for x in [tile_bounds.position.x,tile_bounds.end.x]:
				for z in [tile_bounds.position.z,tile_bounds.end.z]:
					var corner := pose*Vector3(x,0,z)
					var edge := track.project(corner.x,corner.z)
					min_bank = minf(min_bank,absf(edge.lateral))
					max_bank = maxf(max_bank,absf(edge.lateral))
			if min_bank < track.half_width+track.kerb_width+.08:
				kerb_encroachments += 1
				safe = false
			if max_bank > track.apron-.04:
				apron_escapes += 1
				safe = false
	for side_stations: Array in stations_by_side:
		side_stations.sort()
		for index in side_stations.size():
			var next := float(side_stations[(index+1)%side_stations.size()]) + (track.length if index == side_stations.size()-1 else 0.0)
			max_station_gap = maxf(max_station_gap,next-float(side_stations[index]))
			if next-float(side_stations[index]) > 18.0: safe = false
	var repeat_batches: Dictionary = {}
	var repeat_count := ParkVenue._dress_verge_coverage(track,repeat_batches,"high",tile_bounds)
	var deterministic := repeat_count == high_count and repeat_batches.size() == ecology_batches.size()
	if deterministic:
		for key: String in ecology_batches:
			var original: Dictionary = ecology_batches[key]
			var repeated: Dictionary = repeat_batches.get(key,{})
			if original.poses != repeated.get("poses",[]) or original.custom_data != repeated.get("custom_data",[]):
				deterministic = false
				break
	if not safe or variant_counts.min() < 20 or int(result.venue.get("verge_patches",0)) != high_count or max_station_gap > 18.0 or not deterministic or stations_by_side[0].size() < track.length*.15 or stations_by_side[1].size() < track.length*.15:
		push_error("Seeded islands invalid: kerb=%d apron=%d variants=%s deterministic=%s banks=%d/%d max_gap=%.1fm counts=%d/%d/%d" % [kerb_encroachments,apron_escapes,str(variant_counts),str(deterministic),stations_by_side[0].size(),stations_by_side[1].size(),max_station_gap,high_count,medium_count,low_count])
		failures += 1
	var sward_batches := venue.find_children("VergeSward*","MultiMeshInstance3D",true,false)
	for draw: MultiMeshInstance3D in sward_batches:
		if not draw.multimesh.use_custom_data or not draw.multimesh.use_colors or draw.multimesh.mesh.get_surface_count() != 1:
			push_error("Each verge cell should draw one combined shader-driven plant atlas")
			failures += 1
			break
	print("TRACK_VISUAL_POLISH_TEST ", "verge ecology + existing checks, ", failures, " failures; active legacy batches ", retained.get_child_count(), " / ", merged_batches.size(), "; infill=", (new_forest.get_meta("infill_candidates",0) if new_forest else 0), "; ", JSON.stringify(result))
	park.free()
	sierra.free()
	quit(failures)


func _check_tree_swaps(venue: Node) -> bool:
	var paired := 0
	for batch: MultiMeshInstance3D in venue.find_children("*_far","MultiMeshInstance3D",false,false):
		if not String(batch.name).get_slice("_",0) in ParkVenue.TREE_SPECIES: continue
		var near := venue.get_node_or_null(String(batch.name).trim_suffix("_far")) as MultiMeshInstance3D
		if not near or not near.multimesh.use_custom_data or not batch.multimesh.use_custom_data: return false
		if near.multimesh.instance_count != batch.multimesh.instance_count or near.layers != batch.layers: return false
		if near.visibility_range_end < 180.0 or batch.visibility_range_begin > 147.0: return false
		if near.visibility_range_end_margin != 0.0 or batch.visibility_range_begin_margin != 0.0: return false
		paired += 1
	if paired < 20: return false
	# Place two trees at the opposite ends of a 288 m cell. The old
	# batch-centre cutoff could show a flat tree beside either camera.
	var grove := Node3D.new()
	var poses: Array[Transform3D] = [Transform3D.IDENTITY,Transform3D(Basis.IDENTITY,Vector3(286,0,0))]
	var mesh := BoxMesh.new()
	var ok := true
	for distance_m: float in [128.0,164.0]:
		var near := ParkVenue._add_instances(grove,"NearTree",mesh,poses,0.0,distance_m,[],true)
		var far := ParkVenue._add_instances(grove,"FarTree",mesh,poses,distance_m,0.0,[],true)
		var first := ParkVenue.WIND.tree_interval(poses[0].origin,distance_m)
		var second := ParkVenue.WIND.tree_interval(poses[1].origin,distance_m)
		ok = ok and first != second and first.y-first.x > 40.0
		ok = ok and near.visibility_range_end > 143.0 + maxf(first.y,second.y)
		ok = ok and far.visibility_range_begin <= maxf(0.0,minf(first.x,second.x)-143.0)
		near.free()
		far.free()
	var low := ParkVenue._add_instances(grove,"OnlyProfile",mesh,poses,0.0,0.0)
	ok = ok and not low.multimesh.use_custom_data and low.visibility_range_begin == 0.0 and low.visibility_range_end == 0.0
	grove.free()
	return ok


func _check_woodland_fascia(venue: Node) -> bool:
	var sector := venue.get_node_or_null("APEXParkTechnicalV2") as Node3D if venue else null
	var bridge := sector.get_node_or_null("WoodlandCrossingV2") as MeshInstance3D if sector else null
	if bridge == null or not sector.find_children("*","CollisionObject3D",true,false).is_empty(): return false
	var plate := sector.find_child("WoodlandCrossingTitle",true,false) as MeshInstance3D
	if plate == null or plate.mesh == null: return false
	var front := false
	var back := false
	for i in plate.mesh.get_surface_count():
		var a := plate.mesh.surface_get_arrays(i)
		for point: Vector3 in a[Mesh.ARRAY_VERTEX]:
			front = front or point.z > 0.4
			back = back or point.z < -0.4
	for i in bridge.mesh.get_surface_count():
		var a := bridge.mesh.surface_get_arrays(i)
		for point: Vector3 in a[Mesh.ARRAY_VERTEX]:
			if point.y < 6.7 and absf(point.x) < 13.4: return false
	return front and back


func _check_rail_texture(mesh: MeshInstance3D) -> bool:
	var material := mesh.get_surface_override_material(0) as ShaderMaterial if mesh else null
	return material != null and material.shader == Polish.RAIL_SHADER and material.get_shader_parameter("rail_atlas") == Polish.RAIL

func _check_turn_cues(cues: Node, track: NativeTrack) -> bool:
	if cues == null or cues.get_child_count() != 2 or not cues.find_children("*", "CollisionObject3D", true, false).is_empty():
		return false
	for station: int in [1479,1824]:
		var board := cues.get_node_or_null("CornerCue%d" % station) as Node3D
		var arrows := board.get_node_or_null("Chevrons") as MeshInstance3D if board else null
		if not arrows or arrows.mesh.get_surface_count() != 1 or not track.clear_of_samples(board.position.x,board.position.z,track.half_width+1.5):
			return false
		var upstream := track.at(station-42.0)
		var toward := Vector3(upstream.x-board.position.x,0,upstream.z-board.position.z).normalized()
		if board.basis.z.dot(toward) < 0.99:
			return false
	return true


func _check_perimeter(perimeter: Node, track: NativeTrack) -> bool:
	if perimeter == null or perimeter.get_child_count() != 2:
		return false
	for side: Node in perimeter.get_children():
		var first := PackedVector3Array()
		var previous := PackedVector3Array()
		var previous_uv := 0.0
		var visited := 0
		var direction := -1.0 if side.name == &"Left" else 1.0
		for section: MeshInstance3D in side.get_children():
			var arrays := section.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var material := section.get_active_material(0) as ShaderMaterial
			if material == null or material.get_shader_parameter("finish_map") != Polish.KERB or indices.size() != ((vertices.size()-4)/4)*18:
				return false
			var begin := vertices.slice(0, 4)
			if first.is_empty():
				first = begin
			elif previous != begin or not is_equal_approx(previous_uv, uv[0].y):
				return false
			for row in range(0, vertices.size()-4, 4):
				var frame: Dictionary = track.at(visited*track.ds*2.0)
				var center := Vector3(frame.x, vertices[row].y, frame.z)
				var lateral := (vertices[row]-center).dot(Vector3(frame.rx, 0, frame.rz))
				var width := vertices[row+3].distance_to(vertices[row])
				if absf(lateral-direction*(track.half_width-.08)) > .06 or absf(width-1.67) > .06:
					return false
				visited += 1
			previous = vertices.slice(vertices.size()-4)
			previous_uv = uv[-1].y
		if previous != first or visited != ceili(track.n/2.0) or not is_equal_approx(previous_uv, roundf(previous_uv)):
			return false
	return true


func _check_terrain(track: NativeTrack) -> bool:
	var terrain := Polish.TERRAIN.new()
	for i in track.n:
		var frame: Dictionary = track.at(i*track.ds)
		for lateral: float in [-track.half_width-1.59, -track.half_width, 0.0, track.half_width, track.half_width+1.59]:
			if terrain.height_at(frame.x+frame.rx*lateral, frame.z+frame.rz*lateral) >= float(frame.y)-.025:
				push_error("Meadow intersects the original course at station %d" % i)
				return false
	return terrain.height_at(942, -591) > 35.0

func _check_lap_districts(venue: Node, track: NativeTrack) -> bool:
	if venue == null:
		return false
	var signs := venue.get_node_or_null("LapDistrictSigns") as MeshInstance3D
	var frames := venue.get_node_or_null("LapDistrictSupports") as MeshInstance3D
	if signs == null or frames == null or signs.mesh.get_surface_count() != 1 or frames.mesh.get_surface_count() != 1:
		return false
	if signs.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or frames.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	var mat := signs.get_active_material(0) as StandardMaterial3D
	if mat == null or mat.albedo_texture != ParkVenue.LAP_SIGNS:
		return false
	var surface := signs.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV]
	if positions.size() != 24:
		return false
	for i in ParkVenue.DISTRICT_ENTRIES.size():
		var entry: Vector2 = ParkVenue.DISTRICT_ENTRIES[i]
		var approach: Dictionary = track.at(entry.x - 56.0)
		for j in range(i*6, i*6+6):
			var vertex := positions[j]
			if not track.clear_of_samples(vertex.x, vertex.z, track.apron+1.6):
				return false
			if norms[j].dot(Vector3(approach.x-vertex.x, 0, approach.z-vertex.z).normalized()) < .93:
				return false
			if uv[j].y <= float(i)*.25 or uv[j].y >= float(i+1)*.25:
				return false
	return true

func _check_woodland_cover(forest: Node, track: NativeTrack) -> bool:
	if forest == null or int(forest.get_meta("infill_candidates",0)) < 45:
		return false
	var count := 0
	for batch in forest.get_children():
		if not String(batch.name).begins_with("WoodlandCanopy_"): continue
		var draw := batch as MultiMeshInstance3D
		if draw == null or draw.multimesh.mesh.get_surface_count() != 1:
			return false
		if draw.multimesh.mesh.surface_get_array_index_len(0) > 540:
			return false
		if draw.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			return false
		count += draw.multimesh.instance_count
		for i in draw.multimesh.instance_count:
			var p := draw.global_transform * draw.multimesh.get_instance_transform(i).origin
			if not track.clear_of_samples(p.x,p.z,track.apron+1.4):
				return false
	return count >= 150
