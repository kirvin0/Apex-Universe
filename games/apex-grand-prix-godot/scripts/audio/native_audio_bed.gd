class_name NativeAudioBed
extends RefCounted

const RATE := 22050.0
var output := PackedVector2Array()
var gains := PackedFloat32Array([0,0,0,0,0,0])
var frequencies := PackedFloat32Array([200,400,800,1200,2200,80])
var phases := PackedFloat64Array([0,1731,5732,8723,11991,0])
var filtered := PackedFloat64Array([0,0,0,0,0,0])
var noise := PackedFloat32Array()
var kind := "road"
var scrub := PackedFloat32Array()
var slide := PackedFloat32Array()
var scrub_rate := 48000.0
var tyre_phases := PackedFloat64Array([0,0,0,0])
var tyre_rates := PackedFloat32Array([1,1,1,1])
var tyre_slide := PackedFloat32Array([0,0,0,0])
var tyre_blend := PackedFloat32Array([0,0,0,0])
var tyre_gains := PackedFloat32Array([0,0,0,0])
var tyre_pan := PackedFloat32Array([-.4,.4,-.4,.4])
var tyre_smooth := PackedFloat64Array([0,0,0,0])
var rolling_pan := 0.0
var gravel := PackedFloat32Array()
var gravel_gain := 0.0
var gravel_rate := 1.0
var gravel_cursor := 0.0
var gravel_level := 0.0
var input_mesh_hz := 40.0
var input_mesh_gain := 0.0
var _input_phase := 0.0
var _input_hz := 40.0
var _input_level := 0.0
var engagement := PackedFloat32Array()
var engagement_frame := 0
var engagement_gain := 0.0
var mono := false
var mix_left := PackedFloat64Array()
var mix_right := PackedFloat64Array()
var levels := PackedFloat32Array([0,0,0,0,0,0])
var active_bands: Array[int] = []
var active_wheels: Array[int] = []

func _init(bed_kind: String = "road",shared_noise: PackedFloat32Array = PackedFloat32Array()) -> void:
	kind=bed_kind
	noise=shared_noise
	output.resize(256)
	mix_left.resize(256)
	mix_right.resize(256)

func play_engagement(samples: PackedFloat32Array, gain: float) -> void:
	engagement = samples
	engagement_frame = 0
	engagement_gain = gain

func render_block() -> PackedVector2Array:
	active_bands.clear()
	var road := kind=="road"
	var gearbox := kind=="gearbox"
	for band in range(6):
		if gains[band] + levels[band] <= .00003: continue
		active_bands.append(band)
	active_wheels.clear()
	if road and not scrub.is_empty() and slide.size()==scrub.size():
		for wheel in range(4):
			if tyre_gains[wheel]+tyre_smooth[wheel]>.00003: active_wheels.append(wheel)
	var gravel_active := gravel_gain+gravel_level>.00003 and not gravel.is_empty()
	if active_bands.is_empty() and active_wheels.is_empty() and not gravel_active and engagement_frame>=engagement.size():
		output.fill(Vector2.ZERO)
		return output
	# Mix a whole band at a time so its filter and cursor stay in registers.
	# Each frame still adds the same sources in the same order and precision.
	mix_left.fill(0.0)
	mix_right.fill(0.0)
	for band in active_bands:
		var pan := rolling_pan if road and not mono and band in [1,2,4] else 0.0
		_mix_band(band, pan, gearbox and band == 0)
	for wheel in active_wheels:
		_mix_tyre(wheel)
	if gravel_active:
		var gravel_size := gravel.size()
		var pan := 0.0 if mono else rolling_pan
		for frame in output.size():
			gravel_level += (gravel_gain-gravel_level)*.0014
			var index := int(gravel_cursor)
			var sample := lerpf(gravel[index], gravel[(index+1)%gravel_size], gravel_cursor-index)*gravel_level
			gravel_cursor=fmod(gravel_cursor+gravel_rate, gravel_size)
			mix_left[frame] += sample*(1.0-pan)
			mix_right[frame] += sample*(1.0+pan)
	var limit := Vector2(.95,.95)
	for frame in output.size():
		output[frame] = Vector2(mix_left[frame],mix_right[frame]).clamp(-limit,limit)
	var remaining := mini(256,engagement.size()-engagement_frame)
	if remaining>0:
		for frame in range(remaining):
			var sample := engagement[engagement_frame+frame]*engagement_gain
			output[frame]=(output[frame]+Vector2(sample,sample)).clamp(-limit,limit)
		engagement_frame+=remaining
	return output

func _mix_band(band: int, pan: float, gear_mesh: bool) -> void:
	var coefficient := 1.0-exp(-TAU*minf(9000.0,frequencies[band])/RATE)
	var target := gains[band]
	var value := filtered[band]
	var phase := phases[band]
	var gear_increment := TAU*frequencies[0]/RATE
	var noise_size := noise.size()
	var left_gain := 1.0-pan
	var right_gain := 1.0+pan
	for frame in output.size():
		var sample: float
		if gear_mesh:
			_input_hz+=(input_mesh_hz-_input_hz)*.006
			_input_level+=(input_mesh_gain-_input_level)*.004
			_input_phase=fmod(_input_phase+TAU*_input_hz/RATE,TAU)
			sample=lerpf(sin(phase),sin(_input_phase)*(.84+.16*cos(_input_phase)),_input_level)
			phase=fmod(phase+gear_increment,TAU)
		else:
			var offset := int(phase)
			sample=noise[offset]
			phase=(offset+1)%noise_size
		value+=(sample-value)*coefficient
		levels[band]+=(target-levels[band])*.002
		var scaled := value*levels[band]
		mix_left[frame]+=scaled*left_gain
		mix_right[frame]+=scaled*right_gain
	filtered[band]=value
	phases[band]=phase

func _mix_tyre(wheel: int) -> void:
	var size := scrub.size()
	var cursor := tyre_phases[wheel]
	var step := tyre_rates[wheel]*scrub_rate/RATE
	var gain := tyre_smooth[wheel]
	var target := tyre_gains[wheel]
	var slide_target := tyre_slide[wheel]
	var pan := tyre_pan[wheel] if not mono else 0.0
	var left_gain := 1.0-pan
	var right_gain := 1.0+pan
	for frame in output.size():
		var index := int(cursor)
		var next := index+1 if index+1<size else 0
		var fraction := cursor-index
		tyre_blend[wheel]+=(slide_target-tyre_blend[wheel])*.0016
		var rolling := lerpf(scrub[index],scrub[next],fraction)
		var sliding := lerpf(slide[index],slide[next],fraction)
		var sample := lerpf(rolling,sliding,tyre_blend[wheel])*gain
		gain+=(target-gain)*(.0018 if target>gain else .00055)
		cursor+=step
		if cursor>=size: cursor=fmod(cursor,size)
		mix_left[frame]+=sample*left_gain
		mix_right[frame]+=sample*right_gain
	tyre_phases[wheel]=cursor
	tyre_smooth[wheel]=gain
