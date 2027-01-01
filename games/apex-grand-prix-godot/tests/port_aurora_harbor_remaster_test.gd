extends SceneTree
const Venue = preload("res://scripts/presentation/port_aurora_venue.gd")
const Art = preload("res://scripts/presentation/port_aurora_harbor_remaster.gd")
const Assets = preload("res://assets/native_assets.gd")
const Route := "res://assets/tracks/port-aurora.json"
const Course := "res://assets/tracks/port-aurora.glb"
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func check_cargo_yard(circuit: Node3D, track: NativeTrack) -> void:
	var yard := circuit.get_node_or_null("PortAuroraVenue/CargoYard") as Node3D
	check(yard != null, "The working cargo yard is loaded")
	if not yard: return
	check(yard.find_children("*","CollisionObject3D",true,false).is_empty(), "Yard is scenery only")
	for key in ["Transit01", "Wharf04", "GrainElevator", "WestCheck", "ChicaneLift", "RailSiding"]:
		check(yard.find_child(key,true,false) is MeshInstance3D, "Missing port section "+key)
	var coating: Material
	for section: MeshInstance3D in yard.find_children("*","MeshInstance3D",true,false):
		if not coating: coating = section.material_override
		check(section.is_visible_in_tree() and section.mesh.get_surface_count()==1
			and section.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and coating is ShaderMaterial and section.material_override==coating,
			"Yard shares one finish without dynamic shadows: "+String(section.name))
		# Compare the entire projected box (including long rail spans) with every
		# route sample. A corner-only check can miss the apex of a hairpin.
		var rect := section.global_transform * section.mesh.get_aabb()
		var safe := true
		for i in track.n:
			var dx := track.px[i] - clampf(track.px[i],rect.position.x,rect.end.x)
			var dz := track.pz[i] - clampf(track.pz[i],rect.position.z,rect.end.z)
			if dx*dx + dz*dz < (track.apron+1.) * (track.apron+1.):
				safe = false
				break
		check(safe, "Yard stays outside the racing apron: "+String(section.name))

func _run() -> void:
	check(FileAccess.get_file_as_string(Route).replace("\r\n", "\n").sha256_text()=="33cd4babe90762f6212192f3355bd2729a19449cfd97dfe367c5896c932a201a","Protected route")
	check(FileAccess.get_sha256(Course)=="e4cf9b91080432521b3edfa24a38bfb5e442fea080926abc0f4a39ee3a50e0c1","Protected native road and collision")
	var track:=NativeTrack.new(JSON.parse_string(FileAccess.get_file_as_string(Route)))
	for preset: String in ["low","high"]:
		var circuit: Node3D=load(Course).instantiate()
		root.add_child(circuit)
		Assets.apply_source_visibility(circuit)
		Assets.attach_track_instances(circuit,"port-aurora")
		var imported_batches := circuit.get_node("NativeTrackInstances").find_children("*", "MultiMeshInstance3D", false, false)
		var imported_instances := 0
		for batch_node: MultiMeshInstance3D in imported_batches:
			imported_instances += batch_node.multimesh.instance_count
			var source_name := str(batch_node.get_meta("source_name",""))
			var range_end := 0.0
			if source_name.begins_with("catch-fence-supports"): range_end=1050.0
			elif source_name.begins_with("port-aurora-container-yards"): range_end=900.0
			elif source_name.begins_with("port-waterfront-warehouses"): range_end=1500.0
			elif source_name.begins_with("port-industrial-skyline"): range_end=1950.0
			elif source_name.begins_with("venue-architecture"): range_end=1200.0
			elif source_name == "start-lights": range_end=420.0
			if range_end > 0.0:
				var cell_size := float(batch_node.get_meta("batch_cell_size",0.0))
				var cell_x := int(batch_node.get_meta("batch_cell_x",0))
				var cell_z := int(batch_node.get_meta("batch_cell_z",0))
				var expected_origin := Vector3((cell_x+.5)*cell_size,0.0,(cell_z+.5)*cell_size)
				var first := batch_node.to_global(batch_node.multimesh.get_instance_transform(0).origin)
				var last_index := batch_node.multimesh.instance_count-1
				var last := batch_node.to_global(batch_node.multimesh.get_instance_transform(last_index).origin)
				check(batch_node.position.is_equal_approx(expected_origin)
					and floori(first.x/cell_size)==cell_x and floori(first.z/cell_size)==cell_z
					and floori(last.x/cell_size)==cell_x and floori(last.z/cell_size)==cell_z,
					"Port batch transforms are centered in their correct world-space culling cell: "+String(batch_node.name))
				check(is_equal_approx(batch_node.visibility_range_end,range_end)
					and batch_node.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
					and batch_node.visibility_range_end_margin>0.0,
					"Port scenery uses a tested, softly faded visibility distance: "+source_name)
		check(imported_batches.size() == 26 and imported_instances == 981,
			"Port static scenery is submitted in 26 distance-aware spatial batches without losing any of its 981 instances")
		var info:=Venue.attach(circuit,track,preset)
		check_cargo_yard(circuit,track)
		var total: Dictionary=info.whole_lap
		var art:=circuit.get_node("PortAuroraVenue/HarborWholeLap") as Node3D
		check(total.sectors.size()==5 and Array(total.sectors).all(func(amount):return amount>=3),"Distinct assets are used around all five sectors")
		check(total.buildings>=7 and total.skyline>=6 and total.fixtures>=14 and total.bollards>=55,"Projected harbor set pieces are placed, including buildings, skyline and equipment")
		check(total.apron_tiles>=16,"All track-side loading zones are present")
		check(total.watercraft>=6,"Boat and floating dock placement above original waterline")
		check(total.gantry,"Safe arrival gantry has been integrated")
		for key: String in ["HarborCargoTransit_320","HarborColdStore_620","HarborRailTransfer_1270","HarborFuelDispatch_1910","HarborInspectionHall_2420","HarborRailTransfer_939"]:
			var hall := circuit.get_node_or_null("PortAuroraVenue/"+key) as MeshInstance3D
			check(hall is MeshInstance3D and Art.clears(track,hall.transform,hall.mesh.get_aabb(),3.0),
				"Blender hall is visible and clear of the race apron: "+key)
			if hall:
				var station := key.get_slice("_",1).to_float()
				var center: Dictionary = track.at(station)
				var toward := (Vector3(center.x,0,center.z)-hall.position).normalized()
				check((-hall.basis.z).dot(toward)>.9,"Signed warehouse facades face the driving line: "+key)
		check(total.public_assets==Vector2i(4,18),"All four canopy structures and eighteen coastal trees are placed")
		check(art.get_node_or_null("HarborShipToShore_1385") is MeshInstance3D,"The container zone has its own new crane silhouette")
		check(circuit.get_node_or_null("PortAuroraVenue/AuroraContainerFreighter") is MeshInstance3D,"The new Blender-authored freighter replaces the old mesh at the berth")
		var tree_stations := {}
		for item: MeshInstance3D in art.find_children("Harbor*","MeshInstance3D",false,false):
			var name_text := String(item.name)
			var near_tree := (name_text.begins_with("HarborTamarisk_") or name_text.begins_with("HarborHolmOak_"))
			var far_tree := (name_text.begins_with("HarborTamariskFar_") or name_text.begins_with("HarborHolmOakFar_"))
			if not far_tree and not near_tree and not name_text.begins_with("HarborCustomsPortico_") and not name_text.begins_with("HarborFerryShelter_"):
				continue
			check(Art.clears(track,item.transform,item.mesh.get_aabb(),1.1),"New mesh stays out of the apron: "+name_text)
			if not near_tree and not far_tree:
				var center: Dictionary = track.at(item.get_meta("station_m"))
				var toward := (Vector3(center.x,0,center.z)-item.position).normalized()
				check((-item.basis.z).dot(toward)>.9,"Promenade approach is readable from the car: "+name_text)
			if near_tree or far_tree:
				var station_m := float(item.get_meta("station_m"))
				check(not tree_stations.has(station_m) and near_tree==(preset=="high")
					and item.visibility_range_begin==0.0 and item.visibility_range_end==199.0,
					"Single waterfront silhouette for the whole range on "+preset+": "+name_text)
				tree_stations[station_m]=true
		check(tree_stations.size()==18,"Every waterfront tree has one continuous visible range")
		check(info.braking_boards==6 and info.textured_water and info.textured_quay,"Braking boards, water and quay surfaces remain active")
		var work_assets := Art._meshes("works")
		for title: String in ["HarborContainerBlue", "HarborContainerOxide", "HarborContainerOchre", "HarborContainerTeal"]:
			var authored_container := work_assets.get(title) as Mesh
			var far_container := work_assets.get(title+"LOD") as Mesh
			var dims := authored_container.get_aabb().size if authored_container else Vector3.ZERO
			var sorted_dims: Array = [dims.x,dims.y,dims.z]
			sorted_dims.sort()
			check(authored_container != null and authored_container.get_surface_count() == 1
				and far_container != null and far_container.get_surface_count() == 1
				and far_container.surface_get_array_len(0) < authored_container.surface_get_array_len(0)
				and sorted_dims[0] > 2.35 and sorted_dims[0] < 3.5
				and sorted_dims[1] > 2.35 and sorted_dims[1] < 3.5
				and sorted_dims[2] > 11.0 and sorted_dims[2] < 12.2,
				"Blender container is detailed, one-surface, and remains inside the freight envelope: "+title)
		var port_venue := circuit.get_node("PortAuroraVenue") as Node3D
		var container_batches := port_venue.find_children("Container*", "MultiMeshInstance3D", false, false)
		check(container_batches.size() == info.get("container_batches",0) and container_batches.size() < info.get("containers",0),
			"Container instances are split into spatial draw batches")
		for batch_node: MultiMeshInstance3D in container_batches:
			var bounds := batch_node.multimesh.custom_aabb
			var furthest := 0.0
			for instance in batch_node.multimesh.instance_count:
				var p: Vector3 = batch_node.multimesh.get_instance_transform(instance).origin
				furthest = maxf(furthest,Vector2(p.x,p.z).length())
			check(bounds.size.x < 220.0 and bounds.size.y < 12.0 and bounds.size.z < 220.0 and furthest < 130.0,
				"Container batch has a tight local culling bound: "+String(batch_node.name))
			if preset == "high" and batch_node.name.ends_with("_Near"):
				check(batch_node.visibility_range_end == 105.0,"Close container LOD uses the high-detail model only within 105 metres")
			elif batch_node.name.ends_with("_Far"):
				check(batch_node.visibility_range_begin == (105.0 if preset == "high" else 0.0),
					"Container LOD transition has no distance gap")
		var flood_batches := port_venue.find_children("Floodlight*", "MultiMeshInstance3D", false, false)
		check(flood_batches.size() == info.get("floodlight_batches",0)
			and flood_batches.size() < info.get("floodlights",0) and info.get("floodlights",0) > 10,
			"Repeated floodlights are spatially instanced and range-culled")
		for flood_batch: MultiMeshInstance3D in flood_batches:
			check(flood_batch.multimesh.custom_aabb.size.x < 220.0 and flood_batch.multimesh.custom_aabb.size.z < 220.0,
				"Floodlight batch uses a local cell bound")
		var crane_asset := Art._meshes("works").get("HarborRailCraneDetail") as Mesh
		var crane_dims := crane_asset.get_aabb().size if crane_asset else Vector3.ZERO
		check(crane_asset != null and crane_asset.get_surface_count() == 1 and crane_dims.y > 24.0
			and maxf(crane_dims.x,crane_dims.z) > 32.0,
			"Detailed luffing crane remains one draw with the full port-scale silhouette")
		var crane_nodes: Array[MeshInstance3D] = []
		for crane_node: MeshInstance3D in port_venue.find_children("*", "MeshInstance3D", false, false):
			if crane_node.name.begins_with("QuaysideCrane") or crane_node.name.begins_with("YardCrane"):
				crane_nodes.append(crane_node)
		var expected_cranes := int(info.get("cranes",0)) * (2 if preset == "high" else 1)
		check(crane_asset != null and info.get("cranes",0) == 7 and crane_nodes.size() == expected_cranes,
			"The port cranes use a close Blender asset plus a distant silhouette")
		for crane_node: MeshInstance3D in crane_nodes:
			var detail := crane_node.name.contains("Detail")
			check((crane_node.mesh == crane_asset if detail else crane_node.mesh != crane_asset)
				and crane_node.mesh.get_surface_count() == 1
				and crane_node.visibility_range_end == (225.0 if detail else (900.0 if crane_node.name.begins_with("Quayside") else 850.0))
				and crane_node.visibility_range_begin == (0.0 if detail or preset != "high" else 225.0)
				and Art.clears(track,crane_node.transform,crane_node.mesh.get_aabb(),1.1),
				"Detailed crane keeps one draw and stays outside the driveable apron: "+String(crane_node.name))
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),"No new physics bodies in art")
		var sea: MeshInstance3D
		for water_node: MeshInstance3D in circuit.find_children("*","MeshInstance3D",true,false):
			if String(water_node.get_meta("source_name",water_node.name)) == "port-open-sea":
				sea = water_node
				break
		var water_finish := sea.material_override as ShaderMaterial if sea else null
		check(water_finish != null and water_finish.get_shader_parameter("water_normal") is Texture2D,
			"Port sea uses the scrolling tiled water-normal surface")
		var gantry:=art.get_node_or_null("HarborRaceGantry") as MeshInstance3D
		if gantry:
			var allowed:=true
			var overhead:=0
			for v: Vector3 in gantry.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var w:=gantry.transform*v
				if not track.clear_of_samples(w.x,w.z,track.apron+.22):
					overhead+=1
					if w.y<7.35: allowed=false
			check(allowed and overhead>20,"The gantry keeps full usable road and apron clear")
		for tile: MeshInstance3D in art.find_children("HarborApron_*","MeshInstance3D",false,false):
			var safe:=true
			for v: Vector3 in tile.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if not track.clear_of_samples(v.x,v.z,track.apron+.30):
					safe=false
					break
			check(safe,"Painted service surface is outside the physical apron: "+String(tile.name))
		print("PORT AURORA HARBOR ",preset,": ",JSON.stringify(total))
		circuit.free()
	print("PORT AURORA HARBOR: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
