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
func _run() -> void:
	check(FileAccess.get_sha256(Route)=="4163a93db25011a52c930510958726e184619e1bc592a18da4c793c9f8e1a6a7","Protected route")
	check(FileAccess.get_sha256(Course)=="e4cf9b91080432521b3edfa24a38bfb5e442fea080926abc0f4a39ee3a50e0c1","Protected native road and collision")
	var track:=NativeTrack.new(JSON.parse_string(FileAccess.get_file_as_string(Route)))
	for preset: String in ["low","high"]:
		var circuit: Node3D=load(Course).instantiate()
		root.add_child(circuit)
		Assets.apply_source_visibility(circuit)
		Assets.attach_track_instances(circuit,"port-aurora")
		var info:=Venue.attach(circuit,track,preset)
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
			if near_tree:
				check(preset=="high" and item.visibility_range_end==84.0,"Near tree detail is distance and preset gated")
			elif far_tree:
				check(item.visibility_range_begin==(84.0 if preset=="high" else 0.0),"Distant tree has no detail gap at its transition")
		check(info.braking_boards==6 and info.textured_water and info.textured_quay,"Braking boards, water and quay surfaces remain active")
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),"No new physics bodies in art")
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
