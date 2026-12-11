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
	# The two straights overlap exactly but are farther apart in route order
	# than the driver's 81-point window. Include cell edges, equidistant
	# samples, and the two ends of the window as the only eligible winners.
	var x_values := PackedFloat64Array()
	var z_values := PackedFloat64Array()
	for i in 200:
		x_values.append(float(i%100))
		z_values.append(0.0)
	var crossing := NativeTrack.new({"px":x_values,"pz":z_values})
	for x: float in [0.0,.5,6.0,12.5,50.0,88.5,99.0]:
		for z: float in [0.0,6.0,14.999,15.0,15.001]:
			for hint: int in [-1,0,9,40,49,60,90,100,140,159,199,217]:
				checked+=1
				if crossing.nearest(x,z,hint) != old_scan(crossing,x,z,hint):
					wrong+=1
					push_error("Overlap or window-end regression: (%f, %f), hint %d" % [x,z,hint])
	print("NATIVE PROJECTION: %d queries, %d mismatches" % [checked,wrong])
	quit(1 if wrong > 0 else 0)
