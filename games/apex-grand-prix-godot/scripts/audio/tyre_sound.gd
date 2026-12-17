extends RefCounted
## Map existing contact and vehicle telemetry to the four channels of the tyre bank.
## Braking and acceleration use signed slip in the direction of travel.
const Model = preload("res://scripts/audio/native_audio_model.gd")
const LAYERS = ["scrub","slide","spin","lock"]
const RATE := 22050
static var clips: Array[AudioStreamWAV] = []
static var samples := PackedVector4Array()

static func prepare() -> void:
	if not samples.is_empty(): return
	var pcm: Array[PackedByteArray] = []
	for name in LAYERS:
		var file := "res://assets/audio/tyres/%s.wav" % name
		var clip := load(file) as AudioStreamWAV
		if clip==null or clip.stereo or clip.mix_rate!=RATE or clip.format!=AudioStreamWAV.FORMAT_16_BITS:
			push_error("Expected a mono PCM16 tyre recording at 22050 Hz: "+file)
			clips.clear()
			return
		var bytes := clip.data
		if bytes.is_empty() or (not pcm.is_empty() and bytes.size()!=pcm[0].size()):
			push_error("Tyre recordings must have equal, nonzero lengths: "+file)
			clips.clear()
			return
		pcm.append(bytes)
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin = 0
		clip.loop_end = bytes.size()/2
		clips.append(clip)
	# One cursor per wheel. A vector interpolation reads all four waveforms,
	# even as the tyre transitions from handbrake lock to lateral slip.
	samples.resize(pcm[0].size()/2)
	var scrub := pcm[0]
	var slide := pcm[1]
	var spin := pcm[2]
	var locked := pcm[3]
	for i in samples.size():
		var p := i*2
		samples[i] = Vector4(scrub.decode_s16(p),slide.decode_s16(p),spin.decode_s16(p),locked.decode_s16(p))/32768.0

static func character(id: String, front: bool) -> float:
	return float(Model.TYRE_TONE.get(id,0.0))+(.025 if front else 0.0)

static func axle(car, front: bool, slip: float, speed: float, index: int=-1) -> Dictionary:
	var angle := absf(float(Model.value(car,"af_rel" if front else "ar_rel",0.0)))
	var travel := float(Model.value(car,"forward_speed",speed))
	var ratio := float(Model.value(car,"kap_f" if front else "kap_r",0.0))
	var rolling := float(Model.value(car,"driven_wheel_speed",speed))
	if index>=0:
		var patch:Vector2=car.patch_slip(index)
		angle=absf(patch.y)
		ratio=patch.x
		rolling=car.rolling_at(index)
		var slide:float=(angle-(.075 if front else .085))/(.21 if front else .25)
		var spin:float=(absf(ratio)-(.13 if front else .14))/(.42 if front else .48)
		var moving:=maxf(clampf((speed-1.5)/8.,0.,1.),clampf((absf(rolling)-2.)/12.,0.,1.))
		slip=clampf(maxf(slide,spin),0.,1.)*moving
	if travel < -0.5 or (absf(travel)<.5 and Model.value(car,"reverse",false)): ratio = -ratio
	# The network snapshot may only have a drift amount. Keep its lateral
	# component, without turning a driven wheel's spin into a sideways slide.
	var lateral := maxf(0.0,angle-(.075 if front else .085))*speed
	var longitudinal := maxf(0.0,absf(ratio)-.12)*maxf(1.4,absf(travel))
	if not front and angle<.001 and absf(ratio)<.12: lateral = slip*speed*.27
	if ratio>.12:
		var launch := maxf(0.0,absf(rolling)-speed)
		longitudinal = maxf(longitudinal,launch)
	var sliding_speed := sqrt(lateral*lateral+longitudinal*longitudinal)
	var fraction := longitudinal/maxf(.01,sliding_speed)
	var along := signf(ratio)*smoothstep(.18,.95,fraction)
	var intensity := clampf(slip,0.0,1.0)
	var lock := smoothstep(.16,.36,-ratio)*smoothstep(3.0,13.0,speed)
	var wet := maxf(smoothstep(.12,.85,intensity),lock*.9)
	# Keep some change of tone after the shared skid-mark threshold saturates.
	var stress := sliding_speed/(sliding_speed+6.5)
	var pitch := .79+.105*minf(1.0,speed/54.0)+.21*stress+.046*along
	return {"level":intensity,"wet":wet,"along":along,"pitch":pitch,"stress":stress}

static func weights(wet: float, along: float) -> Vector4:
	# Equal power for mutually uncorrelated recordings.
	return Vector4(sqrt(1.0-wet),sqrt(wet*(1.0-absf(along))),
		sqrt(wet*maxf(0.0,along)),sqrt(wet*maxf(0.0,-along)))
