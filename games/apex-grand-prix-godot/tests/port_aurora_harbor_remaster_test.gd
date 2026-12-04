extends SceneTree
const Venue = preload("res://scripts/presentation/port_aurora_venue.gd")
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
