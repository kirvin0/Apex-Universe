extends SceneTree

const Venue = preload("res://scripts/presentation/sierra_alta_venue.gd")
const Assets = preload("res://assets/native_assets.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		push_error(message)
		failures += 1

func run() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/sierra-alta.json"))
	var track := NativeTrack.new(raw)
	var scenery := load("res://assets/tracks/sierra-alta.glb") as PackedScene
	for detailed: bool in [false, true]:
		var terrain := scenery.instantiate() as Node3D
		root.add_child(terrain)
		var lower := terrain.find_child("Mesh_031", true, false) as MeshInstance3D
		var upper := terrain.find_child("Mesh_032", true, false) as MeshInstance3D
		var lower_mesh := lower.mesh
		var upper_mesh := upper.mesh
		var ridges := Venue._apply_ridgeline(terrain, detailed)
		check(ridges == 2 and lower.mesh == lower_mesh and upper.mesh == upper_mesh, "Keep the original mountain geometry")
		for source: MeshInstance3D in [lower,upper]:
			check(not source.visible and not source.get_parent().has_node("Sculpted_"+str(source.name)),
				"The retired ridge and its old copy must not overlap the new mountain belt")
		var forebanks: Dictionary = {}
		for title in ["Mesh_008", "Mesh_009"]:
			var bank := terrain.find_child(title, true, false) as MeshInstance3D
			if bank:
				forebanks[bank] = bank.mesh
		check(Venue._dress_scree_shoulders(terrain, detailed) == 2 and forebanks.size() == 2,
			"Two authored forebanks get rocky terrain")
		for bank: MeshInstance3D in forebanks:
			var shader := bank.get_surface_override_material(0) as ShaderMaterial
			check(shader != null and shader.shader == Venue.RIDGELINE and bank.mesh == forebanks[bank]
				and is_equal_approx(shader.get_shader_parameter("snowline"), 97.0),
				"The same shoulder mesh keeps a lower snowline than the distant massif")
		terrain.free()
	var authored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/sierra-alta-instances.json"))
	var circuit := scenery.instantiate() as Node3D
	root.add_child(circuit)
	var legacy_posts := 0
	for batch: Dictionary in authored.batches:
		if batch.name == "Mesh_023":
			legacy_posts += batch.transforms.size() / 16
		elif String(batch.name).begins_with("catch-fence-supports"):
			check(not Venue.replaces_instance(batch.name), "Preserve the original posts supporting the catch fence")
	check(legacy_posts == 28 and Venue.LEGACY_BRAKING_BOARDS.all(Venue.replaces_instance), "Suppress only the superseded distance boards and their own posts")
	var instances := Assets.attach_track_instances(circuit, "sierra-alta", null, authored, Venue.replaces_instance)
	check(instances.find_children("APEX_prototype_001_*", "MultiMeshInstance3D", true, false).is_empty(), "Do not draw the old posts")
	check(not instances.find_children("APEX_prototype_009_*", "MultiMeshInstance3D", true, false).is_empty(), "Keep the original guard fence support batches")
	var info := Venue.attach(circuit, track, "low")
	var boards := circuit.get_node_or_null("SierraAltaVenue/BrakingBoards")
	check(boards != null and boards.get_child_count() == 12 and info.get("braking_boards", 0) == 12, "All three braking sequences must survive the Low preset")
	if boards:
		check(boards.find_children("*", "CollisionObject3D", true, false).is_empty(), "No boards may add collisions")
		for i in 3:
			var reference: float = [704.0,1274.0,1806.0][i]
			for distance: int in [200,150,100,50]:
				var board := boards.get_node_or_null("Approach%d_%dm" % [i+1, distance]) as Node3D
				check(board != null, "Board missing before a major braking zone")
				if not board:
					continue
				var digits := board.get_node("Distance") as MeshInstance3D
				var frame := track.at(reference-distance)
				var tangent := Vector3(frame.tx,0,frame.tz).normalized()
				var offset := board.position-Vector3(frame.x,frame.y,frame.z)
				check((digits.mesh as TextMesh).text == str(distance) and absf(offset.dot(tangent)) < 0.02 and board.basis.z.dot(tangent) < -0.99, "Label must show the distance remaining and face oncoming drivers")
	var low_venue := circuit.get_node("SierraAltaVenue")
	_check_environment(circuit,track,false)
	check(low_venue.get_node_or_null("AlpineVergeSnow") == null and info.get("lookouts") == 4, "Four stops punctuate a single continuous verge")
	for title in ["ValleyTerrace", "StoneWindbreak", "SummitWeatherStation", "DescentShelter"]:
		var stop := low_venue.get_node_or_null(title) as MeshInstance3D
		check(stop != null and stop.mesh.get_surface_count() == 1 and stop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			title + " retains a single opaque batch")
		if not stop: continue
		var clear := true
		var points: PackedVector3Array = stop.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for point in points:
			var position := stop.transform * point
			if not track.clear_of_samples(position.x, position.z, track.apron+1.0):
				clear = false
				break
		check(clear, title + " keeps the usable road and apron clear")
	var low_refuge := low_venue.get_node_or_null("SummitRefuge") as MeshInstance3D
	check(info.get("refuges",0) == 5 and low_refuge != null, "All five refuges, including the summit landmark, exist at Low quality")
	if low_refuge:
		var s := Venue.SUMMIT_STATION
		var point := track.at(s)
		var approach := track.at(s - 20.0)
		var anchor := low_refuge.position
		var delta := Vector2(anchor.x-point.x,anchor.z-point.z)
		check(is_equal_approx(delta.length(),Venue.LODGE_OFFSET) and point.y > 70.0, "The summit refuge has a safe lateral offset and is high on the existing course")
		var toward_approach := Vector3(approach.x-anchor.x,0,approach.z-anchor.z).normalized()
		check(low_refuge.basis.z.normalized().dot(toward_approach) > .99, "Refuge windows and sign face the driver's approach")
		var label := low_refuge.get_node_or_null("SummitName") as Label3D
		check(label != null and label.text == "SIERRA ALTA", "Summit refuge has a unique, readable wayfinding sign")
		check(low_refuge.mesh.get_surface_count() == 1 and low_refuge.find_children("*","CollisionObject3D",true,false).is_empty(), "Architecture is a single opaque batch without collisions")
		var low_faces := low_refuge.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array
		var high_circuit := scenery.instantiate() as Node3D
		root.add_child(high_circuit)
		Venue.attach(high_circuit, track, "high")
		var high_refuge := high_circuit.get_node("SierraAltaVenue/SummitRefuge") as MeshInstance3D
		_check_environment(high_circuit,track,true)
		var high_faces := high_refuge.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array
		check(high_faces.size() > low_faces.size() and high_refuge.mesh.get_surface_count() == 1, "Higher quality adds masonry relief without another draw surface")
		high_circuit.free()
	circuit.free()
	print("SIERRA ALTA BRAKING BOARDS: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)

func _check_environment(circuit: Node3D, track: NativeTrack, detailed: bool) -> void:
	var venue := circuit.get_node("SierraAltaVenue")
	var backdrop := venue.get_node("SierraAltaDistantBackdrop")
	for path in ["LakeSpurs","Timberline","ScenicHorizon/NearLandscape","ScenicHorizon/FarLandscape"]:
		var ridge := backdrop.get_node_or_null(path) as MeshInstance3D
		check(ridge != null and ridge.visible and ridge.material_override is ShaderMaterial
			and ridge.material_override.shader == Venue.ALPINE.DISTANT.MOUNTAIN_SHADER,
			"All four replacement ridges must render with the alpine material")
	check(not venue.has_node("AlpineGrassVerge"), "No overlapping strip above the two grass banks")
	var material: ShaderMaterial
	for id in ["Mesh_006","Mesh_007"]:
		var bank := circuit.find_child(id,true,false) as MeshInstance3D
		var turf := bank.get_active_material(0) as ShaderMaterial
		check(turf != null and turf.shader == Venue.TURF.VERGE and turf.get_shader_parameter("turf") != null
			and turf.get_shader_parameter("fine_grain") == detailed, "Both shoulders must use textured grass at the selected quality")
		if material: check(turf == material, "The material must match across the road")
		material = turf
	var patches := venue.find_children("VergeBlades_*","MultiMeshInstance3D",false,false)
	var coverage := true
	var shadowless := true
	for start in range(0,roundi(track.length),Venue.TURF.GROUP_LENGTH):
		var patch := venue.get_node_or_null("VergeBlades_%04d" % start) as MultiMeshInstance3D
		if not detailed:
			coverage = coverage and patch == null
			continue
		if not patch or not patch.multimesh:
			coverage = false
			continue
		var metres := mini(roundi(track.length)-start,Venue.TURF.GROUP_LENGTH)
		coverage = coverage and patch.multimesh.instance_count >= 2*metres
		shadowless = shadowless and patch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(coverage and (detailed or patches.is_empty()), "Close grass covers every sector on High and stays disabled on Low")
	check(shadowless, "Grass must not add shadow passes")
