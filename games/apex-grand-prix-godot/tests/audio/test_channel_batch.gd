extends SceneTree
# Drive the very same voices and beds, then check every stereo sample in
# queue order. Unequal depths exercise catch-up and inactive streams.
const Batch=preload("res://scripts/audio/channel_batch.gd")
const Voice=preload("res://scripts/audio/native_audio_voice.gd")
const Bed=preload("res://scripts/audio/native_audio_bed.gd")

func _sources(noise:PackedFloat32Array)->Array:
	var channels:=[]
	for i in 5:
		var engine:=Voice.new()
		engine.air_noise=noise
		channels.append(engine)
	for name in ["road","gearbox","ambient"]:
		var bed:=Bed.new(name,noise)
		bed.gains=PackedFloat32Array([.08,.04,.06,.02,.03,.01])
		if name=="road":
			bed.gravel=noise
			bed.gravel_gain=.035
		if name=="gearbox":bed.play_engagement(noise,.25)
		channels.append(bed)
	return channels

func _initialize():
	var catalog:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	var noise:=PackedFloat32Array()
	for i in 65536:noise.append(sin(float(i)*.314)*.12)
	var original:=_sources(noise)
	var grouped:=_sources(noise)
	var batch:=Batch.new(grouped)
	batch.workers=4
	var blocks:=0
	var dt:=1./60.
	var errors:=0
	for tick in 96:
		for i in 5:
			var spec:Dictionary=catalog[(i+5*(tick/48))%catalog.size()]
			var car:={"spec":spec,"powertrain":spec.powertrain,"rpm":.25+.6*sin(.08*tick)*sin(.08*tick),"throttle":.87 if tick%22<17 else .0,"speed":30.,"driven_wheel_speed":31.}
			for kit in [original,grouped]:
				kit[i].set_vehicle(car,{"dop":1.+.012*i},dt)
				if i>1 and tick%13<3:kit[i].quiet()
		var depths:=PackedInt32Array([1,1,1,1,1,1,1,1])
		for i in 8:depths[i]=12 if tick%27==1 else (tick+i*3)%5
		if not batch.fill(depths):
			push_error("Group did not run")
			quit(1)
			return
		for remaining in range(12,0,-1):
			for i in 8:
				if depths[i]<remaining:continue
				var block:=batch.take(i,remaining)
				if original[i].render_block().to_byte_array()!=block.to_byte_array():errors+=1
				blocks+=1
	print("PCM bytes ",blocks*Voice.BLOCK*8," mismatched blocks ",errors," of ",blocks)
	quit(1 if errors else 0)
