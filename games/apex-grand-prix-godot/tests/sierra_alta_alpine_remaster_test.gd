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
	check(FileAccess.get_file_as_string(TrackPath).replace("\r\n", "\n").sha256_text()=="f26056f28230f7e50903302cfd500105772743329b1ab572b3bea64998440562","Protected native route changed")
	check(FileAccess.get_sha256(ScenePath)=="af147dcce11c12749eb9204d8366dd210aef9df79fd778c87241bc32f36c47b5","Protected imported road and infrastructure changed")
	var course: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(TrackPath))
	var track:=NativeTrack.new(course)
	var scene:=load(ScenePath) as PackedScene
	for quality: String in ["low","medium","high"]:
		var circuit:=scene.instantiate() as Node3D
		root.add_child(circuit)
		var info:=Venue.attach(circuit,track,quality)
		var art: Dictionary=info.alpine
		var place:=circuit.get_node("SierraAltaVenue")
		check(art.terraces==50 and art.massifs==4,"All terrain and four layered distant ridges are required")
		var backdrop:=place.get_node_or_null("SierraAltaDistantBackdrop")
		check(backdrop!=null and backdrop.find_children("*","CollisionObject3D",true,false).is_empty(),"Distant ridges and forest are visual-only")
		check(art.distant_forest>=90,"A Blackstone treeline fills the far foothill belt")
		check(art.buildings>=5 and art.rocks>=13 and art.arch,"Distinct course landmarks should not be silently rejected")
		check(art.districts.size()==5 and Array(art.districts).all(func(x):return x>=2),"All five sectors have new scenery")
		check(art.equipment>=14 and art.groundcover >= (600 if quality=="high" else 100),"Safety props and denser alpine verge planting appear in both quality tiers")
		check(art.forest.trees>=180,"New conifers must be used throughout the lap")
		if quality=="medium":
			check(art.forest.lod_pairs>0,"Medium keeps paired trees along the racing line")
		else:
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
		var spatial_batches:=true
		for batch: MultiMeshInstance3D in place.find_children("*","MultiMeshInstance3D",true,false):
			if batch.multimesh and batch.multimesh.instance_count>0:
				var local_center:=Vector3.ZERO
				for instance_id in batch.multimesh.instance_count:
					local_center+=batch.multimesh.get_instance_transform(instance_id).origin
				local_center/=float(batch.multimesh.instance_count)
				spatial_batches=spatial_batches and local_center.length()<.01 and batch.multimesh.get_aabb().size.length()<520.0
			if batch.get_meta("sierra_visibility_kind","") not in ["tree","near_tree"]: continue
			var mesh := batch.multimesh.mesh as ArrayMesh
			if not mesh: continue
			var material := mesh.surface_get_material(0) as ShaderMaterial
			if material == Alpine.BLACKSTONE.WIND.tree() and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0:
				with_colors+=1
			shadowless=shadowless and batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		check(shadowless and with_colors>30,"Repeated tree batches retain vertex paint and avoid duplicated shadow passes")
		check(spatial_batches,"MultiMesh scenery is centered per spatial batch for correct distance and frustum culling")
		if quality == "low":
			for geometry: MultiMeshInstance3D in place.find_children("*","MultiMeshInstance3D",true,false):
				if geometry.get_meta("sierra_visibility_kind","")=="tree":
					check(not geometry.multimesh.use_custom_data and geometry.visibility_range_begin==0.0,"Low retains a single tree profile")
		if quality in ["medium","high"]:
			var far_tree: GeometryInstance3D
			var near_tree: GeometryInstance3D
			for geometry: GeometryInstance3D in place.find_children("*","GeometryInstance3D",true,false):
				if not geometry.has_meta("sierra_visibility_kind"): continue
				if geometry.get_meta("sierra_visibility_kind")=="tree" and far_tree==null: far_tree=geometry
				if geometry.get_meta("sierra_visibility_kind")=="near_tree" and near_tree==null: near_tree=geometry
			Alpine.apply_visibility_budget(place,quality,3)
			var reduced:=far_tree!=null and far_tree.visibility_range_end<float(far_tree.get_meta("sierra_base_visibility_end"))
			var near_kept:=near_tree!=null and is_equal_approx(near_tree.visibility_range_end,float(near_tree.get_meta("sierra_base_visibility_end")))
			check(reduced and near_kept,"Adaptive culling shortens distant tree LOD while preserving nearby detail")
			var pairs := 0
			for detail: MultiMeshInstance3D in place.find_children("*_High","MultiMeshInstance3D",true,false):
				if detail.get_meta("sierra_visibility_kind","")!="near_tree": continue
				var proxy:=place.get_node_or_null(str(detail.name).trim_suffix("_High")) as MultiMeshInstance3D
				check(proxy!=null and proxy.multimesh.use_custom_data and detail.multimesh.use_custom_data
					and proxy.multimesh.instance_count==detail.multimesh.instance_count and proxy.transform==detail.transform
					and proxy.layers==detail.layers,"Main and mirror views share matched individual-tree detail")
				check(proxy!=null and detail.visibility_range_end>Alpine.LOD_END*1.10
					and proxy.visibility_range_begin<Alpine.LOD_END*.90
					and detail.visibility_range_end_margin==0.0 and proxy.visibility_range_begin_margin==0.0,
					"Paired groups remain available for the full per-tree handoff")
				check(proxy!=null and float(proxy.get_meta("sierra_tree_band_end",INF))+12.0<=proxy.visibility_range_end-proxy.visibility_range_end_margin+.001,
					"Adaptive budget preserves the final individual transition before terminal fading")
				pairs+=1
			check(pairs==art.forest.lod_pairs,"Every paired tree batch is checked at minimum budget")
			Alpine.apply_visibility_budget(place,quality,0)
		var road_source:=circuit.find_child("Mesh_004",true,false) as MeshInstance3D
		check(road_source!=null and road_source.get_active_material(0) is ShaderMaterial,"Red-white kerbs use the revised finish without changing geometry")
		print("SIERRA ALTA ALPINE ",quality,": ",JSON.stringify(art))
		circuit.free()
	print("SIERRA ALTA ALPINE: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
