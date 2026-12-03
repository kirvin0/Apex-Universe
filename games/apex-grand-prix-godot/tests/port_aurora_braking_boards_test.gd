extends SceneTree

const Venue = preload("res://scripts/presentation/port_aurora_venue.gd")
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
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/port-aurora.json"))
	var track := NativeTrack.new(raw)
	for quality: String in ["low","medium","high"]:
		var circuit := Node3D.new()
		root.add_child(circuit)
		var info := Venue.attach(circuit, track, quality)
		var signs := circuit.get_node_or_null("PortAuroraVenue/BrakingBoards")
		check(signs != null and signs.get_child_count() == 6 and info.get("braking_boards") == 6, "Six boards at quality " + quality)
		if signs == null:
			circuit.free()
			continue
		check(signs.find_children("*", "CollisionObject3D", true, false).is_empty(), "Signs must not affect collisions")
		for i in 2:
			var reference := 878.0 if i == 0 else 2080.0
			for distance: int in [150, 100, 50]:
				var sign := signs.get_node_or_null("Approach%d_%dm" % [i+1, distance]) as Node3D
				check(sign != null, "Board missing for %s / %d" % [quality, distance])
				if not sign:
					continue
				var label := sign.get_node_or_null("Distance") as MeshInstance3D
				var numeral := label.mesh as TextMesh if label else null
				var frame := track.at(reference-distance)
				var front := Vector3(frame.tx,0,frame.tz).normalized()
				var offset := sign.position-Vector3(frame.x,frame.y,frame.z)
				var outside := Vector3(frame.rx,0,frame.rz).normalized()
				check(absf(offset.dot(front)) < 0.02 and offset.dot(outside) > track.half_width and track.clear_of_samples(sign.position.x, sign.position.z, track.half_width+1.5), "Board position must match its distance, be on the outside and clear all racing lanes")
				check(numeral != null and numeral.text == str(distance) and numeral.get_aabb().size.x > 0.5 and sign.basis.z.dot(front) < -0.99 and label.position.z > 0.10, "Correct distance must face approaching drivers")
		circuit.free()
	print("PORT AURORA BRAKING BOARDS: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
