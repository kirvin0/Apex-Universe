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
	var authored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/sierra-alta-instances.json"))
	var circuit := Node3D.new()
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
	circuit.free()
	print("SIERRA ALTA BRAKING BOARDS: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
