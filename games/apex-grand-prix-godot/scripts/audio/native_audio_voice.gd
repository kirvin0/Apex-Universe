class_name NativeAudioVoice
extends RefCounted

const Model = preload("res://scripts/audio/native_audio_model.gd")
const Sound = preload("res://scripts/audio/race_sound.gd")
const RATE := 22050.0
const BLOCK := 256
# One 11.6 ms block of a 21 ms gain envelope and a 14 ms pitch envelope.
const GAIN_FOLLOW := 0.428
const PITCH_FOLLOW := 0.565

class EngineLoop:
	var bank: String
	var rpm: float
	var gain: float
	var samples: PackedFloat32Array
	var start: int
	var rate: float
	var cursor: float
	var level := 0.0
	var target := 0.0
	var step := 1.0
	var target_step := 1.0

var profile_id := ""
var profile: Dictionary = {}
var parameters: Dictionary = {}
var signal_state: Dictionary = {}
var exhaust_wave := PackedFloat32Array()
var intake_wave := PackedFloat32Array()
var phase_exhaust := 0.0
var phase_intake := 0.0
var phase_turbo := 0.0
var exhaust_filtered := 0.0
var intake_filtered := 0.0
var sum_low := 0.0
var hp_low := 0.0
var boost := 0.0
var colour := Vector4.ZERO
var inlet := PackedFloat32Array()
var inlet_cursor := 0.0
var inlet_level := 0.0
var _bass := 0.0
var _body := 0.0
var _spool_hz := 0.0
var _pedal := 0.0
var _tip_in := 0.0
var _airbox := 0.0
var _rpm_ratio := 1.0
var _field_weight := 1.0
var air_noise := PackedFloat32Array()
var pass_gain := 0.0
var _air_noise_idx := 0
var _rush := 0.0
var smooth_level := 0.0
var active := false
var applied := {}
var anchors: Array[EngineLoop] = []
var banks: Dictionary = {}
var field_mix := 0.0
var wanted_field_mix := 0.0
var field_samples := PackedFloat32Array()
var has_field_bank := false
var use_anchors := false
var needs_start_phase := true
var bank_load := -1.0
var bank_coast := 0.0
var target_car: WeakRef
var output := PackedVector2Array()

func _init() -> void:
	output.resize(BLOCK)
	field_samples.resize(BLOCK)

func configure(id_value: String) -> void:
	if profile_id==id_value: return
	profile_id=id_value
	needs_start_phase = true
	var data := Model.load_library()
	profile=data.profiles.get(id_value,data.profiles.aurora)
	colour=Sound.VOICING.get(id_value,Sound.VOICING.aurora)
	inlet=Sound.intake(id_value) if Sound.VOICING.has(id_value) else PackedFloat32Array()
	inlet_level=0.0
	_bass=0.0
	_body=0.0
	_spool_hz=profile.whistleHz
	_pedal=0.0
	_tip_in=0.0
	_airbox=0.0
	_rpm_ratio=1.0
	smooth_level=0.0
	var waves := Model.wave_bank(id_value)
	exhaust_wave=waves[0]
	intake_wave=waves[1]
	var field: Dictionary = Model.field_bank().cars.get(id_value, {})
	anchors.clear()
	banks.clear()
	for bank in ["steady", "coast", "power"]:
		var clips: Array = field.get(bank, [])
		for item in clips:
			var source := Model.field_loop(item.file)
			if source.is_empty(): continue
			var anchor := EngineLoop.new()
			anchor.bank = bank
			anchor.rpm = float(item.rpm)
			anchor.gain = float(item.get("gain", 1.0))
			anchor.samples = source.samples
			anchor.start = source.loop_start
			anchor.rate = source.sample_rate
			anchor.cursor = anchor.start
			anchors.append(anchor)
			if not banks.has(bank): banks[bank] = []
			banks[bank].append(anchor)
	has_field_bank = not field.is_empty() and not anchors.is_empty()
	field_mix = 0.0
	wanted_field_mix = 0.0
	bank_load = -1.0
	bank_coast = 0.0
	boost=0.0
	applied.clear()
	exhaust_filtered=0.0
	intake_filtered=0.0
	sum_low=0.0
	hp_low=0.0

func set_vehicle(car,options: Dictionary,dt: float) -> void:
	var spec: Dictionary=Model.value(car,"spec",{})
	configure(str(spec.get("id","aurora")))
	if needs_start_phase:
		# Identical cars on the grid must not play the same engine cycle in lockstep.
		var entrant := maxi(1, int(Model.value(car, "num", 1)))
		var cycle_offset := fmod((entrant-1)*.61803398875, 1.0)
		phase_exhaust = cycle_offset*exhaust_wave.size()
		phase_intake = cycle_offset*intake_wave.size()
		phase_turbo = cycle_offset*TAU
		inlet_cursor = cycle_offset*inlet.size()
		_air_noise_idx=int(cycle_offset*air_noise.size())
		for anchor in anchors:
			anchor.cursor = anchor.start + cycle_offset*(anchor.samples.size()-anchor.start)
		needs_start_phase = false
	parameters=Model.voice_parameters(car,profile,options)
	if car is NativeVehicle and not car.engine_running:parameters.level=0.
	signal_state=parameters.state
	# The inlet opens immediately on a fast pedal application. The exhaust and
	# compressor follow the torque and boost, including a real shift interruption.
	var pedal: float=signal_state.throttle
	_tip_in=minf(1.0,_tip_in*exp(-dt*7.8)+maxf(0,pedal-_pedal))
	_pedal=pedal
	var rear: float=options.get("rear",.6)
	var near_motor: float=rear if profile.motorZ<0 else 1.0-rear
	var drive: float=.64*signal_state.effort+.36*signal_state.load
	var flow: float=.18+.67*drive+.35*_tip_in+.16*signal_state.coast
	if profile.electric:
		flow=.18+.49*drive+.95*signal_state.coast
	else:
		var parts: Dictionary=Model.value(car,"setup",{}).get("components",{})
		flow*=1.0+.135*clampf(float(parts.get("induction",0)),0,2)*drive
	_airbox=colour.z*flow*(.76+near_motor*.58) if options.get("intake",true) else 0.0
	_rpm_ratio=float(options.get("dop",1.0))
	_field_weight=options.get("field_weight",1.0)
	pass_gain=options.get("pass_gain",0.0)
	var target: float=signal_state.boost
	var spool: float=profile.spoolIn if target>boost else profile.spoolOut
	boost=lerpf(boost,target,1.0-exp(-minf(0.12,maxf(0.0,dt))/maxf(0.01,spool)))
	active=true
	use_anchors=not anchors.is_empty() and options.get("recordings",true)
	if use_anchors: _select_anchors(float(options.get("dop",1.0)))

func quiet() -> void:
	active=false
	boost=0.0
	bank_load=-1.0
	target_car=null

func _select_anchors(doppler: float) -> void:
	var rpm: float = signal_state.rpm
	var load: float = signal_state.load
	for anchor in anchors:
		anchor.target = 0.0
		var ratio := rpm / anchor.rpm
		if profile.electric:
			# Road recordings contain rolling noise as well as motor orders. Keep the
			# soundscape credible outside their relative speed references.
			ratio = clampf(ratio, .65, 1.65) if anchors.size() > 1 else lerpf(.76, 1.54, signal_state.rev)
		anchor.target_step = ratio * doppler * anchor.rate / RATE

	var strength := 0.0
	if profile.electric:
		var motor_gain := clampf(.10 + signal_state.effort*.62 + signal_state.coast*.42, 0.0, 1.0)
		var regen := smoothstep(.05, .75, signal_state.coast)
		var drive := smoothstep(.15, .8, signal_state.effort) * (1.0-regen)
		var specific := _select_bank("coast", rpm, motor_gain*sqrt(regen))
		specific += _select_bank("power", rpm, motor_gain*sqrt(drive))
		var steady_gain := sqrt(maxf(0.0, motor_gain*motor_gain-specific))
		strength = specific + _select_bank("steady", rpm, steady_gain)
	else:
		# A torque interruption changes the level and RPM immediately. Keep the
		# same exhaust take through the cut so a shift doesn't jump to cruise and back.
		if not signal_state.shifting or bank_load < 0.0:
			bank_load = load
			bank_coast = smoothstep(0.0, .8, signal_state.coast) * float(signal_state.engagement)
		var coast := bank_coast
		var power := smoothstep(.26, .72, bank_load) * (1.0-coast)
		strength = _select_bank("coast", rpm, sqrt(coast)) + _select_bank("power", rpm, sqrt(power))
		# Sparse or absent coast/power recordings leave room for the steady bank.
		var steady_gain := lerpf(.68, 1.0, bank_load) * sqrt(maxf(0.0, 1.0-strength))
		var steady_energy := _select_bank("steady", rpm, steady_gain)
		strength += steady_energy
		# A close-miked take at the right shaft speed also works as light-throttle
		# texture when there is a gap in the cruise recordings.
		var missing := steady_gain*steady_gain - steady_energy
		if has_field_bank and missing > .015:
			var nearest: EngineLoop
			var distance := log(1.40)
			for anchor in anchors:
				if anchor.bank == "steady": continue
				var offset := absf(log(rpm / anchor.rpm))
				if offset < distance:
					nearest = anchor
					distance = offset
			if nearest != null:
				var fill := missing * (1.0-smoothstep(log(1.16),log(1.40),distance))
				nearest.target = sqrt(nearest.target*nearest.target + fill)
				strength += fill
	wanted_field_mix = minf(.96, sqrt(strength)*1.3) if has_field_bank else 0.0
	if profile.electric: wanted_field_mix *= .78 if anchors.size() > 1 else .63
	if _field_weight<1.0:
		for anchor in anchors: anchor.target*=_field_weight
		wanted_field_mix*=_field_weight

func _select_bank(bank: String, rpm: float, gain: float) -> float:
	if gain <= .0001 or not banks.has(bank): return 0.0
	var clips: Array = banks[bank]
	var lower: EngineLoop = clips.front()
	var upper: EngineLoop = clips.back()
	for anchor: EngineLoop in clips:
		if anchor.rpm <= rpm: lower = anchor
		if anchor.rpm >= rpm:
			upper = anchor
			break
	var blend := 0.0
	if lower != upper:
		var span := log(upper.rpm/lower.rpm)
		# Independent microphone takes beat against each other when both play
		# for a whole RPM interval. Cross at its geometric midpoint and keep
		# a single take elsewhere. EV layers include road noise and blend broadly.
		var width := span if profile.electric else minf(span*.55, log(1.15))
		blend = smoothstep((span-width)*.5, (span+width)*.5, log(rpm/lower.rpm))
	lower.target = gain * sqrt(1.0-blend) * lower.gain * _pitch_coverage(lower, rpm)
	var energy := lower.target * lower.target
	if upper != lower:
		upper.target = gain * sqrt(blend) * upper.gain * _pitch_coverage(upper, rpm)
		energy += upper.target * upper.target
	return energy

func _pitch_coverage(anchor: EngineLoop, rpm: float) -> float:
	if not has_field_bank or profile.electric: return 1.0
	var ratio := rpm / anchor.rpm
	# Fade an overly stretched recording into the matching firing-order synthesis.
	# Its pitch must keep tracking the engine until the last audible sample.
	return 1.0 - smoothstep(1.28, 1.90, maxf(ratio, 1.0 / maxf(.05, ratio)))

func _align_entry(incoming: EngineLoop, reference: EngineLoop) -> void:
	# Match one full four-stroke cycle to the already-audible microphone
	# before fading another take in. Only the silent cursor may move.
	# Search locally to retain its position in the non-repeating exhaust texture.
	const TAPS := 32
	var source_period := incoming.rate * 120.0 / incoming.rpm
	var reference_period := reference.rate * 120.0 / reference.rpm
	var source_span := incoming.samples.size()-incoming.start
	var reference_span := reference.samples.size()-reference.start
	var pattern := PackedFloat32Array()
	pattern.resize(TAPS)
	for i in TAPS:
		var offset := int(reference.cursor-reference.start+i*reference_period/TAPS)
		pattern[i] = reference.samples[reference.start+offset%reference_span]
	var best := -INF
	var best_offset := 0
	for phase in TAPS:
		var base := int(incoming.cursor-incoming.start+phase*source_period/TAPS)
		var cross := 0.0
		var energy := 0.0
		for i in TAPS:
			var offset := base+int(i*source_period/TAPS)
			var sample := incoming.samples[incoming.start+offset%source_span]
			cross += pattern[i]*sample
			energy += sample*sample
		var score := cross/sqrt(maxf(1e-12,energy))
		if score > best:
			best = score
			best_offset = phase
	incoming.cursor = incoming.start+fmod(incoming.cursor-incoming.start+best_offset*source_period/TAPS,source_span)

func _mix_recorded_block(block_start_rpm: float) -> void:
	field_samples.fill(0.0)
	if active and use_anchors and has_field_bank and not profile.electric:
		var reference: EngineLoop
		for anchor in anchors:
			if anchor.level>.12 and (reference==null or anchor.level>reference.level):
				reference=anchor
		if reference!=null:
			for anchor in anchors:
				if anchor.target>.0001 and anchor.level==0.0:
					_align_entry(anchor,reference)
	for anchor in anchors:
		var target: float=anchor.target if use_anchors and active else 0.0
		var gain := anchor.level
		if target+gain<.0001:
			anchor.level = 0.0
			continue
		var samples := anchor.samples
		var size := samples.size()
		var start := anchor.start
		var cursor := anchor.cursor
		var step := anchor.step
		if gain <= .001:
			step = anchor.target_step if profile.electric else block_start_rpm / anchor.rpm * anchor.rate / RATE
		var step_change := (anchor.target_step-step)*PITCH_FOLLOW/BLOCK
		var gain_change := (target-gain)*GAIN_FOLLOW/BLOCK
		for frame in range(BLOCK):
			gain += gain_change
			var index := int(cursor)
			var next := index+1 if index+1<size else start
			field_samples[frame] += lerpf(samples[index], samples[next], cursor-index)*gain
			step += step_change
			cursor += step
			if cursor>=size: cursor=start+fmod(cursor-start,size-start)
		anchor.cursor=cursor
		anchor.level=gain
		anchor.step=step

func render_block() -> PackedVector2Array:
	if (not active and smooth_level<.00003) or parameters.is_empty():
		output.fill(Vector2.ZERO)
		return output
	if applied.is_empty(): applied=parameters.duplicate()
	var block_start_rpm: float = applied.exhaust_hz * 120.0
	var exhaust_step: float = applied.exhaust_hz/RATE*exhaust_wave.size()
	var intake_step: float = applied.intake_hz/RATE*intake_wave.size()
	applied.exhaust_hz = lerpf(applied.exhaust_hz, parameters.exhaust_hz, PITCH_FOLLOW)
	applied.intake_hz = lerpf(applied.intake_hz, parameters.intake_hz, PITCH_FOLLOW)
	var exhaust_delta: float = (applied.exhaust_hz/RATE*exhaust_wave.size()-exhaust_step)/BLOCK
	var intake_delta: float = (applied.intake_hz/RATE*intake_wave.size()-intake_step)/BLOCK
	for key in ["exhaust_lp","intake_lp","exhaust_gain","intake_gain","lp"]:
		applied[key]=lerpf(applied[key],parameters[key],.31)
	var a_ex := 1.0-exp(-TAU*minf(9000.0,applied.exhaust_lp)/RATE)
	var a_in := 1.0-exp(-TAU*minf(9000.0,applied.intake_lp)/RATE)
	var final_cutoff: float = applied.lp
	if use_anchors and has_field_bank and not profile.electric:
		# Closed-throttle exhaust loses its upper harmonics even in a steady-only bank.
		var breathing: float = maxf(bank_load, .45 * signal_state.effort)
		var source_cutoff: float = 1550.0 + signal_state.rev*2050.0 + 6200.0*smoothstep(.04, .8, breathing)
		final_cutoff = minf(final_cutoff, source_cutoff)
	applied.final_cutoff = lerpf(applied.get("final_cutoff", final_cutoff), final_cutoff, GAIN_FOLLOW)
	var a_sum := 1.0-exp(-TAU*minf(9000.0,applied.final_cutoff)/RATE)
	var a_hp := 1.0-exp(-TAU*42.0/RATE)
	var pan := clampf(applied.pan,-1.0,1.0)
	var left := sqrt((1.0-pan)*0.5)
	var right := sqrt((1.0+pan)*0.5)
	var target_level: float=parameters.level*parameters.shift_gain if active else 0.0
	var level_smoothing := .0038 if parameters.shift_gain<.99 else .001007
	var exhaust_gain: float=applied.exhaust_gain
	var intake_gain: float=applied.intake_gain
	var exhaust_size := exhaust_wave.size()
	var intake_size := intake_wave.size()
	var phase_e := phase_exhaust
	var phase_i := phase_intake
	var filtered_e := exhaust_filtered
	var filtered_i := intake_filtered
	var low := sum_low
	var high_pass := hp_low
	var level := smooth_level
	var turbo_frequency: float=(profile.whistleHz+boost*profile.whistleSweep+signal_state.rev*profile.whistleSweep*.16)*_rpm_ratio
	var turbo_delta := (turbo_frequency-_spool_hz)*.27/BLOCK
	var turbo_level: float=boost*profile.whistleGain*(.46+.33*signal_state.load)
	var turbo_phase := phase_turbo
	var has_anchors := not anchors.is_empty()
	if has_anchors: _mix_recorded_block(block_start_rpm)
	var target_mix := wanted_field_mix if use_anchors and active else 0.0
	var recorded_blend := field_mix
	var blend_delta := (target_mix-field_mix)*GAIN_FOLLOW/BLOCK
	var recorded_gain := 1.46*colour.w
	var bass := _bass
	var body := _body
	var low_shelf := colour.x
	var presence := colour.y
	var air_size := inlet.size()
	var air_phase := inlet_cursor
	# The induction loop contains 72 complete cycles at 3600 RPM. Keep it
	# locked to the same smoothed crank ramp even as a gear engages.
	var air_step := block_start_rpm/3600.0
	var air_delta: float = (applied.exhaust_hz*120.0/3600.0-air_step)/BLOCK
	var electric: bool=profile.electric
	if electric:
		air_step=maxf(.15,signal_state.rpm*_rpm_ratio/3600.0)
		air_delta=0.0
	var air := inlet_level
	var air_change := ((_airbox if active and use_anchors else 0.0)-air)*.49/BLOCK
	var mix_air := air_size>0 and (air>.0001 or air_change>0)
	if electric:
		# Several EV takes concentrate almost all their energy in a single
		# winding order. Keep that line behind the air and reduction gear.
		recorded_gain*=.41-.19*smoothstep(.35,.91,signal_state.rev)
	var rush := _rush
	var rush_delta := ((pass_gain if active else 0.0)-rush)*.31/BLOCK
	var whoosh := not air_noise.is_empty() and (rush>.0001 or rush_delta>0.0)
	var air_idx := _air_noise_idx
	var angle := clampf(parameters.pan,-1.0,1.0)
	applied.pan=lerpf(pan,angle,.48)
	var left_step := (sqrt((1.0-applied.pan)*.5)-left)/BLOCK
	var right_step := (sqrt((1.0+applied.pan)*.5)-right)/BLOCK
	for i in range(BLOCK):
		var eidx := int(phase_e)
		var iidx := int(phase_i)
		var exhaust := lerpf(exhaust_wave[eidx],exhaust_wave[eidx+1 if eidx+1<exhaust_size else 0],phase_e-eidx)
		var intake := lerpf(intake_wave[iidx],intake_wave[iidx+1 if iidx+1<intake_size else 0],phase_i-iidx)
		exhaust_step += exhaust_delta
		intake_step += intake_delta
		phase_e+=exhaust_step
		phase_i+=intake_step
		if phase_e>=exhaust_size: phase_e-=exhaust_size
		if phase_i>=intake_size: phase_i-=intake_size
		filtered_e+=(exhaust-filtered_e)*a_ex
		filtered_i+=(intake-filtered_i)*a_in
		var raw := filtered_e*exhaust_gain+filtered_i*intake_gain
		if has_anchors:
			recorded_blend += blend_delta
			# Shelves at 240 and 1650 Hz trim the actual microphone, leaving
			# remote fallback voices and their engine orders intact.
			var mic := field_samples[i]
			bass += (mic-bass)*.0661
			body += (mic-body)*.375
			var voiced := mic+bass*low_shelf+(mic-body)*presence
			if electric: raw *= .23
			raw = raw*(1.0-recorded_blend*.93) + voiced*recorded_gain
		if mix_air:
			air += air_change
			var ai := int(air_phase)
			raw += lerpf(inlet[ai],inlet[ai+1 if ai+1<air_size else 0],air_phase-ai)*air
			air_step += air_delta
			air_phase += air_step
			if air_phase>=air_size: air_phase-=air_size
		if turbo_level>0.000001:
			raw+=sin(turbo_phase)*turbo_level
			_spool_hz+=turbo_delta
			turbo_phase+=TAU*_spool_hz/RATE
			if turbo_phase>=TAU: turbo_phase-=TAU
		if whoosh:
			raw+=air_noise[air_idx]*rush
			rush+=rush_delta
			air_idx=(air_idx+1)%air_noise.size()
		low+=(raw-low)*a_sum
		high_pass+=(low-high_pass)*a_hp
		level+=(target_level-level)*level_smoothing
		var mixed := (low-high_pass)*level
		# Soft knee before the fleet sum leaves headroom for shift and tyre peaks.
		if absf(mixed)>.65:
			var over := absf(mixed)-.65
			mixed=signf(mixed)*(.65+.29*over/(.29+over))
		output[i]=Vector2(mixed*left,mixed*right)
		left+=left_step
		right+=right_step
	_rush=rush if whoosh else 0.0
	_air_noise_idx=air_idx
	_bass=bass
	_body=body
	inlet_cursor=air_phase
	inlet_level=air if mix_air else 0.0
	phase_exhaust=phase_e
	phase_intake=phase_i
	exhaust_filtered=filtered_e
	intake_filtered=filtered_i
	sum_low=low
	hp_low=high_pass
	smooth_level=level
	phase_turbo=turbo_phase
	field_mix=recorded_blend
	return output
