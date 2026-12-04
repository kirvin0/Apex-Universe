extends SceneTree
# Keep the old scan here as an independent oracle for full and hinted queries.
func old_scan(track: NativeTrack, x: float, z: float, hint: int) -> int:
	var best := maxi(0,hint)
	var distance := INF
	for k: int in (range(track.n) if hint < 0 else range(-40,41)):
		var i := k if hint < 0 else posmod(hint+k,track.n)
		var d := (track.px[i]-x)*(track.px[i]-x)+(track.pz[i]-z)*(track.pz[i]-z)
		if d < distance:
			distance = d
			best = i
	return best

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 87019
	var checked := 0
	var wrong := 0
	for id in ["apex-park","port-aurora","sierra-alta","drag-strip","short"]:
		var raw: Dictionary = {"px":[0,0,1,1],"pz":[0,1,0,1]} if id == "short" else JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
		var track := NativeTrack.new(raw)
		for j in 1450:
			var i := rng.randi_range(0,track.n-1)
			var spread := 0.0 if j%13 == 0 else (3.0 if j%3 == 0 else 85.0)
			var x := track.px[i]+rng.randf_range(-spread,spread)
			var z := track.pz[i]+rng.randf_range(-spread,spread)
			var hint := -1 if j%6 == 0 else rng.randi_range(i-52,i+52)
			if id == "short" and j%37 == 0:
				x = .5
				z = .5
			checked += 1
			if track.nearest(x,z,hint) != old_scan(track,x,z,hint) or track.project_height(x,z,hint)!=float(track.project(x,z,hint).y) or track.height_at(float(i)*track.ds+.42)!=float(track.at(float(i)*track.ds+.42).y):
				wrong += 1
				push_error("Search order regression: %s (%f, %f), hint %d" % [id,x,z,hint])
	print("NATIVE PROJECTION: %d queries, %d mismatches" % [checked,wrong])
	quit(1 if wrong > 0 else 0)
