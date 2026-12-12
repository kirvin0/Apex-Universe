extends SceneTree
# Fixed five engine/road workloads elsewhere exercise unmuted playback.
# This deterministic PCM probe checks two synthesis beds without device timing.
const Bed = preload("res://scripts/audio/native_audio_bed.gd")

func _initialize() -> void:
	var noise := PackedFloat32Array()
	var clip := PackedFloat32Array()
	for i in 16384:
		noise.append(sin(float(i)*2.381)+.21*cos(float(i)*.163))
		if i<9600:
			clip.append(.4*sin(float(i)*.051)+.07*cos(float(i)*.21))
	var road := Bed.new("road",noise)
	var gearbox := Bed.new("gearbox",noise)
	road.gains = PackedFloat32Array([.08,.04,.06,.02,.03,.01])
	road.tyre_gains = PackedFloat32Array([.04,.025,.02,.015])
	road.tyre_samples.resize(clip.size())
	for i in clip.size():
		road.tyre_samples[i] = Vector4(clip[i],clip[i],clip[i],clip[i])
	road.gravel = clip
	road.gravel_gain = .065
	road.rolling_pan = -.22
	gearbox.gains = PackedFloat32Array([.04,.01,.025,.01,.012,.008])
	gearbox.play_engagement(clip,.75)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var samples := PackedInt64Array()
	for i in 480:
		var start := Time.get_ticks_usec()
		var a := road.render_block()
		var b := gearbox.render_block()
		if i>=32:
			samples.append(Time.get_ticks_usec()-start)
		hash.update(a.to_byte_array())
		hash.update(b.to_byte_array())
	samples.sort()
	print("AUDIO PERF: ",JSON.stringify({"median_us":samples[samples.size()/2],"p95_us":samples[ceili(samples.size()*.95)-1],"pcm_sha256":hash.finish().hex_encode()}))
	quit()
