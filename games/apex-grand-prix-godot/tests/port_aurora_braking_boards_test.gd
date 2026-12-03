extends SceneTree

const Venue = preload("res://scripts/presentation/port_aurora_venue.gd")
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
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/port-aurora.json"))
	var track := NativeTrack.new(raw)
	var low_vertices := 0
	for quality: String in ["low","medium","high","cinematic"]:
		var circuit := (load("res://assets/tracks/port-aurora.glb") as PackedScene).instantiate() as Node3D
		root.add_child(circuit)
		Assets.apply_source_visibility(circuit)
		var info := Venue.attach(circuit, track, quality)
		var venue := circuit.get_node("PortAuroraVenue") as Node3D
		var water := circuit.find_child("port-open-sea", true, false) as MeshInstance3D
		check(info.textured_water and water != null and water.material_override is ShaderMaterial
			and water.material_override.get_shader_parameter("fine_ripple") == (quality in ["high","cinematic"]),
			"The authored sea gets a lightweight texture, with fine detail only in higher presets")
		var quay := circuit.find_child("port-concrete-quays", true, false) as MeshInstance3D
		check(info.textured_quay and quay != null and quay.material_override is ShaderMaterial
			and quay.material_override.get_shader_parameter("fine_grain") == (quality in ["high","cinematic"]),
			"The existing quay gets concrete joints at all presets, with fine grain only in higher presets")
		var control := venue.get_node_or_null("HarborControl") as MeshInstance3D
		check(control != null and control.mesh.get_surface_count() == 1
			and control.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and control.get_aabb().size.y > 20.0 and control.mesh.surface_get_array_len(0) < 2800,
			"The landmark has a silhouette on all presets and stays within a single draw and bounded mesh")
		if control:
			var clear := true
			var points: PackedVector3Array = control.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for point in points:
				var pos := control.transform * point
				if not track.clear_of_samples(pos.x, pos.z, track.half_width + track.apron):
					clear = false
					break
			check(clear, "The control tower must remain fully outside every usable track apron")
		check(venue.find_children("*", "CollisionObject3D", true, false).is_empty(), "Port scenery must remain non-colliding")
		var vertex_total := 0
		for title in ["WorkingBerth","ShipToShoreCrane","ContainerFreighter"]:
			var scenery := venue.get_node_or_null(title) as MeshInstance3D
			check(scenery != null and scenery.mesh.get_surface_count() == 1 and scenery.visibility_range_end > 0.0
				and scenery.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"%s stays a single distance-culled draw with no extra shadow passes" % title)
			if not scenery: continue
			var vertices: PackedVector3Array = scenery.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			vertex_total += vertices.size()
			var clear := true
			for i in range(0, vertices.size(), 3):
				var pos := scenery.transform * vertices[i]
				if not track.clear_of_samples(pos.x,pos.z,track.half_width+track.apron):
					clear = false
					break
			check(clear, "%s stays beyond the edge of the usable track apron" % title)
		if quality == "low": low_vertices = vertex_total
		check(0 < vertex_total and vertex_total < 17500 and ((vertex_total > low_vertices) == (quality in ["high","cinematic"])),
			"High detail adds geometry; every preset retains a bounded silhouette batch (%s: %d verts)" % [quality,vertex_total])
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
