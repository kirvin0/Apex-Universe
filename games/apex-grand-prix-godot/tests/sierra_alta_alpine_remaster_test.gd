extends SceneTree
const Venue = preload("res://scripts/presentation/sierra_alta_venue.gd")
const Alpine = preload("res://scripts/presentation/sierra_alta_alpine_remaster.gd")
const TrackPath := "res://assets/tracks/sierra-alta.json"
const ScenePath := "res://assets/tracks/sierra-alta.glb"
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _run() -> void:
	check(FileAccess.get_sha256(TrackPath)=="6eb2f5229ac7fcc7c8b143da7732542551c27be3b6163c81936c29adff107630","Protected native route changed")
	check(FileAccess.get_sha256(ScenePath)=="af147dcce11c12749eb9204d8366dd210aef9df79fd778c87241bc32f36c47b5","Protected imported road and infrastructure changed")
	var course: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(TrackPath))
	var track:=NativeTrack.new(course)
	var scene:=load(ScenePath) as PackedScene
	for quality: String in ["low","high"]:
		var circuit:=scene.instantiate() as Node3D
		root.add_child(circuit)
		var info:=Venue.attach(circuit,track,quality)
		var art: Dictionary=info.alpine
		var place:=circuit.get_node("SierraAltaVenue")
		check(art.terraces==50 and art.massifs==11,"All terrain and eleven massif placements are required")
		check(art.buildings>=5 and art.rocks>=13 and art.arch,"Distinct course landmarks should not be silently rejected")
		check(art.districts.size()==5 and Array(art.districts).all(func(x):return x>=2),"All five sectors have new scenery")
		check(art.equipment>=14 and art.groundcover >= (600 if quality=="high" else 100),"Safety props and denser alpine verge planting appear in both quality tiers")
		check(art.forest.trees>=180,"New conifers must be used throughout the lap")
		check(art.forest.lod_pairs>20 if quality=="high" else art.forest.lod_pairs==0,"High has paired LODs; Low uses only distant designs")
		check(place.find_children("*","CollisionObject3D",true,false).is_empty(),"No invented physics colliders")
		for ridge_id: String in ["Mesh_031","Mesh_032"]:
			var old := circuit.find_child(ridge_id,true,false) as GeometryInstance3D
			check(old != null and not old.visible,"Legacy ridge remains available in source without drawing over new horizon")
		for visual: MeshInstance3D in place.find_children("*","MeshInstance3D",false,false):
			if not visual.name.begins_with("SawtoothCrown") and not visual.name.begins_with("SlateRampart") and not visual.name.begins_with("GlacierBasin") and not visual.name.begins_with("TwinPinnacles"): continue
			var inv:=visual.transform.affine_inverse()
			var bounds:=visual.mesh.get_aabb().grow(24.0)
			var clear:=true
			for i in range(0,track.n,3):
				var road:=inv*Vector3(track.px[i],track.py[i],track.pz[i])
				if road.x>=bounds.position.x and road.x<=bounds.end.x and road.z>=bounds.position.z and road.z<=bounds.end.z:
					clear=false
					break
			check(clear,"Mountain envelope must stay outside the sampled course: " + String(visual.name))
		var supports:=place.get_node_or_null("AlpineTrailSpan") as MeshInstance3D
		if supports:
			var surface: PackedVector3Array=supports.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var safe:=true
			var overhead:=0
			for v: Vector3 in surface:
				var p:=supports.transform*v
				if not track.clear_of_samples(p.x,p.z,track.apron+.22):
					overhead+=1
					var projected:=track.project(p.x,p.z)
					safe=safe and p.y-float(projected.y)>6.7
			check(safe and overhead>20,"Arch over the approach must have real full-width clearance")
		var shadowless:=true
		var with_colors:=0
		for batch: MultiMeshInstance3D in place.find_children("*","MultiMeshInstance3D",true,false):
			if not batch.name.begins_with("Alpine") and not batch.name.begins_with("SilverFir") and not batch.name.begins_with("RidgePine") and not batch.name.begins_with("YoungConifer"): continue
			var material:=batch.multimesh.mesh.surface_get_material(0) as BaseMaterial3D
			if material and material.vertex_color_use_as_albedo: with_colors+=1
			shadowless=shadowless and batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		check(shadowless and with_colors>30,"Repeated tree batches retain vertex paint and avoid duplicated shadow passes")
		var road_source:=circuit.find_child("Mesh_004",true,false) as MeshInstance3D
		check(road_source!=null and road_source.get_active_material(0) is ShaderMaterial,"Red-white kerbs use the revised finish without changing geometry")
		print("SIERRA ALTA ALPINE ",quality,": ",JSON.stringify(art))
		circuit.free()
	print("SIERRA ALTA ALPINE: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
