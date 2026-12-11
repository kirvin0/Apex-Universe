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
var coefficients := PackedFloat64Array([0,0,0,0,0,0])
var levels := PackedFloat32Array([0,0,0,0,0,0])
var active_bands: Array[int] = []
var band_pans := PackedFloat64Array([0,0,0,0,0,0])
var active_wheels: Array[int] = []

func _init(bed_kind: String = "road",shared_noise: PackedFloat32Array = PackedFloat32Array()) -> void:
	kind=bed_kind
	noise=shared_noise
	output.resize(256)

func play_engagement(samples: PackedFloat32Array, gain: float) -> void:
	engagement = samples
	engagement_frame = 0
	engagement_gain = gain

func render_block() -> PackedVector2Array:
	active_bands.clear()
	var road := kind=="road"
	var gearbox := kind=="gearbox"
	var noise_size := noise.size()
	var gear_increment := TAU*frequencies[0]/RATE
	for band in range(6):
		if gains[band] + levels[band] <= .00003: continue
		active_bands.append(band)
		band_pans[band]=rolling_pan if road and not mono and (band==1 or band==2 or band==4) else 0.0
		coefficients[band]=1.0-exp(-TAU*minf(9000.0,frequencies[band])/RATE)
	active_wheels.clear()
	if road and not scrub.is_empty() and slide.size()==scrub.size():
		for wheel in range(4):
			if tyre_gains[wheel]+tyre_smooth[wheel]>.00003: active_wheels.append(wheel)
	var gravel_active := gravel_gain+gravel_level>.00003 and not gravel.is_empty()
	if active_bands.is_empty() and active_wheels.is_empty() and not gravel_active and engagement_frame>=engagement.size():
		output.fill(Vector2.ZERO)
		return output
	var gravel_size := gravel.size()
	var gravel_pan := 0.0 if mono else rolling_pan
	for frame in range(256):
		var left := 0.0
		var right := 0.0
		for band in active_bands:
			var sample := 0.0
			if gearbox and band==0:
				_input_hz+=(input_mesh_hz-_input_hz)*.006
				_input_level+=(input_mesh_gain-_input_level)*.004
				_input_phase=fmod(_input_phase+TAU*_input_hz/RATE,TAU)
				var axle := sin(phases[band])
				var tooth := sin(_input_phase)
				sample=lerpf(axle,tooth*(.84+.16*cos(_input_phase)),_input_level)
				phases[band]=fmod(phases[band]+gear_increment,TAU)
			else:
				var offset := int(phases[band])
				sample=noise[offset]
				phases[band]=(offset+1)%noise_size
			filtered[band]+=(sample-filtered[band])*coefficients[band]
			levels[band]+=(gains[band]-levels[band])*.002
			var pan := band_pans[band]
			left+=filtered[band]*levels[band]*(1.0-pan)
			right+=filtered[band]*levels[band]*(1.0+pan)
		for wheel in active_wheels:
			# Both textures share a circular sample grid. Slip, including front
			# lockup or rear wheelspin, determines which friction sound is heard.
			var cursor := tyre_phases[wheel]
			var index := int(cursor)
			var next := index+1 if index+1<scrub.size() else 0
			var fraction := cursor-index
			tyre_blend[wheel]+=(tyre_slide[wheel]-tyre_blend[wheel])*.0016
			var rolling := lerpf(scrub[index],scrub[next],fraction)
			var sliding := lerpf(slide[index],slide[next],fraction)
			var sample := lerpf(rolling,sliding,tyre_blend[wheel])*tyre_smooth[wheel]
			tyre_smooth[wheel]+=(tyre_gains[wheel]-tyre_smooth[wheel])*(.0018 if tyre_gains[wheel]>tyre_smooth[wheel] else .00055)
			cursor+=tyre_rates[wheel]*scrub_rate/RATE
			tyre_phases[wheel]=cursor if cursor<scrub.size() else fmod(cursor,scrub.size())
			var pan := tyre_pan[wheel] if not mono else 0.0
			left+=sample*(1.0-pan)
			right+=sample*(1.0+pan)
		if gravel_active:
			gravel_level += (gravel_gain-gravel_level)*.0014
			var index := int(gravel_cursor)
			var sample := lerpf(gravel[index], gravel[(index+1)%gravel_size], gravel_cursor-index)*gravel_level
			gravel_cursor=fmod(gravel_cursor+gravel_rate, gravel_size)
			left += sample*(1.0-gravel_pan)
			right += sample*(1.0+gravel_pan)
		output[frame]=Vector2(left,right).clamp(Vector2(-.95,-.95),Vector2(.95,.95))
	var remaining := mini(256,engagement.size()-engagement_frame)
	if remaining>0:
		var limit := Vector2(.95,.95)
		for frame in range(remaining):
			var sample := engagement[engagement_frame+frame]*engagement_gain
			output[frame]=(output[frame]+Vector2(sample,sample)).clamp(-limit,limit)
		engagement_frame+=remaining
	return output
