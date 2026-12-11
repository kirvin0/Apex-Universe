extends SceneTree

const Voice = preload("res://scripts/audio/native_audio_voice.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const DT := Voice.BLOCK / Voice.RATE

var checks := 0
var failures := 0

func check(passed: bool, message: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var cars: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	for spec in cars:
		var voice := Voice.new()
		var car := {
			"spec": spec, "powertrain": spec.powertrain, "rpm": .64,
			"throttle": .95, "speed": 36.0, "driven_wheel_speed": 36.0
		}
		voice.set_vehicle(car, {}, 1./60.)
		_check_gears(spec)
		if spec.powertrain.electric:
			_check_electric(voice, car)
			continue
		_check_pitch(voice, car)
		if spec.id == "veloce":
			_check_loads(voice, car)
			_check_grid(car)
			_check_missing_bank(car)
			_check_loop_entry()
	print("ENGINE VOICE CHECKS: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)

func _check_pitch(voice: NativeAudioVoice, car: Dictionary) -> void:
	for rev in [0.0, .23, .62, .99]:
		car.rpm = rev
		voice.set_vehicle(car, {"dop": 1.08}, 1./60.)
		var stayed_in_tune := true
		for anchor in voice.anchors:
			if anchor.target < .015: continue
			var implied_rpm: float = anchor.rpm * anchor.target_step * Voice.RATE / anchor.rate
			stayed_in_tune = stayed_in_tune and absf(implied_rpm - 1.08*voice.signal_state.rpm) < 1.0
		check(stayed_in_tune, "%s audible anchors follow RPM and Doppler at %.2f" % [car.spec.id, rev])
	# Both tones must traverse a throttle blip or shift with the same pitch envelope.
	# Pick an anchor that stays audible across the step.
	car.rpm = .43
	voice.set_vehicle(car, {}, 1./60.)
	for i in 30: voice.render_block()
	car.rpm = .47
	voice.set_vehicle(car, {}, 1./60.)
	voice.render_block()
	var pitch_matches := true
	for anchor in voice.anchors:
		if anchor.level < .04 or anchor.target < .04: continue
		var recorded_rpm: float = anchor.rpm * anchor.step * Voice.RATE / anchor.rate
		pitch_matches = pitch_matches and absf(recorded_rpm - voice.applied.exhaust_hz*120.) < 2.0
	check(pitch_matches, car.spec.id + " recording and synthesis follow the same RPM transition")

func _bank_gain(voice: NativeAudioVoice, bank: String) -> float:
	var energy := 0.0
	for anchor in voice.anchors:
		if anchor.bank == bank: energy += anchor.target * anchor.target
	return sqrt(energy)

func _check_missing_bank(car: Dictionary) -> void:
	var original := Voice.Model.field_bank()
	for entry in [{}, {"steady":[{"file":"", "rpm":1000}]}]:
		Voice.Model.recorded_library = {"cars":{car.spec.id:entry}}
		var fallback := Voice.new()
		var synth := Voice.new()
		fallback.set_vehicle(car, {}, DT)
		synth.set_vehicle(car, {"recordings":false}, DT)
		var matched := fallback.anchors.is_empty()
		var energy := 0.0
		for i in 12:
			var block := fallback.render_block()
			matched = matched and block==synth.render_block()
			for sample in block: energy+=sample.length_squared()
		check(matched and energy>.01, "Unavailable field PCM uses the running procedural engine")
	Voice.Model.recorded_library = original

func _check_loop_entry() -> void:
	var voice := Voice.new()
	voice.active = true
	voice.use_anchors = true
	voice.has_field_bank = true
	voice.profile = {"electric": false}
	for polarity in [1.0, -1.0]:
		var loop := Voice.EngineLoop.new()
		loop.rate = Voice.RATE
		loop.rpm = Voice.RATE*120.0/128.0
		loop.target = .5
		loop.level = .5 if polarity>0.0 else 0.0
		loop.cursor = 4080
		for i in 4096:
			loop.samples.append(polarity*sin(TAU*i/128.0))
		voice.anchors.append(loop)
	for block in 12:
		voice._mix_recorded_block(voice.anchors[0].rpm)
	var energy := 0.0
	for value in voice.field_samples: energy+=value*value
	check(sqrt(energy/Voice.BLOCK)>.65,"Opposite-phase takes keep their firing tone through a crossover at the loop seam")

# Measure repetition in the final PCM across one four-stroke cycle. Several
# orders may be present, so allow a small lag tolerance for the microphone takes.
func _periodicity(samples: PackedFloat32Array, rpm: float) -> Dictionary:
	var period := Voice.RATE * 120.0 / rpm
	# Isolate crank orders from broadband induction and exhaust noise.
	var band := PackedFloat32Array()
	var low := 0.0
	var sub := 0.0
	var sub2 := 0.0
	var alpha := 1.0-exp(-TAU*1000.0/Voice.RATE)
	var rumble := 1.0-exp(-TAU*100.0/Voice.RATE)
	for sample in samples:
		low += alpha*(sample-low)
		sub += rumble*(low-sub)
		var high := low-sub
		sub2 += rumble*(high-sub2)
		band.append(high-sub2)
	var best := -1.0
	var best_lag := 0
	for lag in range(floori(period*.94), ceili(period*1.06)+1):
		var cross := 0.0
		var first := 0.0
		var second := 0.0
		for i in range(128+lag, samples.size(), 4):
			var a := band[i]
			var b := band[i-lag]
			cross += a*b
			first += a*a
			second += b*b
		var score := cross / sqrt(maxf(1e-16, first*second))
		if score > best:
			best = score
			best_lag = lag
	return {"score": best, "rpm": Voice.RATE*120.0/maxi(1, best_lag)}

func _gear_segment(car: NativeVehicle, voice: NativeAudioVoice, speed: float) -> Dictionary:
	var samples := PackedFloat32Array()
	var energy := 0.0
	var cut_energy := 0.0
	var cut_frames := 0
	var phase_error := 0.0
	var continuity := true
	var max_cut_power_loss := 0.0
	car.vz = speed
	car.driven_wheel_speed = speed
	for frame in 44:
		var previous_power := _bank_gain(voice, "power") if not voice.parameters.is_empty() else 0.0
		car.step_gearbox(DT, speed, speed)
		car.driveline_torque_nm = car.powertrain.peakTorque*car.throttle*car.power_cut
		voice.set_vehicle(car, {}, DT)
		var phase := voice.phase_exhaust
		var hz: float = voice.applied.get("exhaust_hz", voice.parameters.exhaust_hz)
		var block := voice.render_block()
		# The per-sample ramp increments frequency before advancing phase.
		var final_hz: float = voice.applied.exhaust_hz
		var turns := DT*((hz+final_hz)*.5+(final_hz-hz)/(2.*Voice.BLOCK))
		var actual_phase := voice.phase_exhaust / voice.exhaust_wave.size()
		phase_error = maxf(phase_error, absf(wrapf(actual_phase-phase/voice.exhaust_wave.size()-turns,-.5,.5)))
		if car.shift_flash > 0.0:
			max_cut_power_loss = maxf(max_cut_power_loss, previous_power-_bank_gain(voice, "power"))
		for s in block:
			continuity = continuity and s.is_finite() and s.length() < .96
			if car.shift_flash > 0.0:
				cut_energy += s.x*s.x
				cut_frames += 1
			if frame >= 28:
				samples.append(s.x)
				energy += s.x*s.x
	var rpm: float = voice.signal_state.rpm
	var measured := {} if car.powertrain.electric else _periodicity(samples, rpm)
	return {"rpm": rpm, "pcm": measured, "rms": sqrt(energy/samples.size()),
		"cut_rms": sqrt(cut_energy/maxi(1,cut_frames)), "cut_frames": cut_frames,
		"continuous": continuity and phase_error < 1e-5, "cut_power_loss": max_cut_power_loss}

func _check_gears(spec: Dictionary) -> void:
	var car := Vehicle.new(spec)
	car.manual = true
	car.throttle = .95
	var voice := Voice.new()
	var motor := car.powertrain
	var rpm_per_mps: float = 60.0*motor.final / (TAU*motor.radius)
	if motor.electric:
		var ev := _gear_segment(car, voice, motor.redline*.64/(rpm_per_mps*motor.ratios[0]))
		check(car.gear==1 and not car.shift_up() and not car.shift_down() and ev.cut_frames==0
			and ev.rms>.01 and ev.continuous, "Volt produces continuous motor PCM through its fixed reduction")
		return
	var minimum_periodicity := 1.0
	var widest_error := 0.0
	for index in range(motor.ratios.size()-1):
		car.gear_sel = index+1
		var speed: float = motor.shiftRpm*.94/(rpm_per_mps*motor.ratios[index])
		var lower := _gear_segment(car, voice, speed)
		check(car.shift_up(), "%s accepts %d to %d" % [spec.id,index+1,index+2])
		var upper := _gear_segment(car, voice, speed)
		check(car.shift_down(), "%s accepts %d to %d" % [spec.id,index+2,index+1])
		var back := _gear_segment(car, voice, speed)
		for segment in [lower, upper, back]:
			minimum_periodicity = minf(minimum_periodicity, segment.pcm.score)
			widest_error = maxf(widest_error, absf(segment.pcm.rpm/segment.rpm-1.0))
			check(segment.rms>.015 and segment.continuous and segment.pcm.score>.20,
				"%s gears %d/%d PCM periodicity %.3f, RMS %.3f, phase continuous %s" % [
					spec.id, index+1, index+2, segment.pcm.score, segment.rms, segment.continuous])
		check(upper.cut_frames>0 and back.cut_frames>0 and minf(upper.cut_rms,back.cut_rms)>.005
			and maxf(upper.cut_power_loss,back.cut_power_loss)<.20,
			"%s keeps a continuous exhaust take during both cuts in gears %d/%d" % [spec.id,index+1,index+2])
		var ratio: float = motor.ratios[index+1]/motor.ratios[index]
		check(absf(upper.pcm.rpm/lower.pcm.rpm-ratio)<.065 and absf(upper.pcm.rpm/back.pcm.rpm-ratio)<.065,
			"%s audible upshift and downshift track gears %d/%d at constant axle speed" % [spec.id,index+1,index+2])
	print("%s %d gears, minimum PCM cycle correlation %.3f, maximum measured RPM error %.1f%%" % [
		spec.id, motor.gears, minimum_periodicity, widest_error*100.0])

func _check_loads(voice: NativeAudioVoice, car: Dictionary) -> void:
	car.merge({"rpm": 0.0, "throttle": 0.0, "speed": 0.0, "driven_wheel_speed": 0.0}, true)
	voice.set_vehicle(car, {}, 1./60.)
	check(_bank_gain(voice, "coast") < .001 and _bank_gain(voice, "steady") > .30,
		"Veloce uses its running engine at stationary idle")
	car.merge({"rpm": .58, "speed": 38., "driven_wheel_speed": 38.}, true)
	voice.set_vehicle(car, {}, 1./60.)
	check(_bank_gain(voice, "coast") > .65, "Veloce enters overrun during a moving lift")
	for i in 24: voice.render_block()
	car.throttle = 1.0
	voice.set_vehicle(car, {}, 1./60.)
	voice.render_block()
	var tail := 0.0
	for anchor in voice.anchors:
		if anchor.bank == "coast": tail += anchor.level
	check(_bank_gain(voice, "coast") < .001 and tail > .05, "Roll-on fades the live overrun recording out")
	car.power_cut = .04
	car.shift_flash = .10
	voice.set_vehicle(car, {}, 1./60.)
	check(_bank_gain(voice, "coast") < .001 and voice.parameters.shift_gain < 1.0,
		"Full-pedal shift cuts torque without starting closed-throttle overrun")
	car.merge({"rpm": .55, "throttle": 0.0, "power_cut": 1.0, "shift_flash": 0.0, "audio_free_rev": true}, true)
	voice.set_vehicle(car, {}, 1./60.)
	check(voice.signal_state.coast==0.0 and _bank_gain(voice,"coast")<.001,
		"A free-rev lift does not pick road-speed engine braking")
	car.audio_free_rev = false
	car.throttle = 1.0
	car.power_cut = 1.0
	car.shift_flash = 0.0
	voice.set_vehicle(car, {}, 1./60.)
	# Null just the recorded PCM in a duplicate voice. It retains exactly the
	# same filters, synthesis attenuation, phase ramps and spatial settings.
	var full := Voice.new()
	var residual := Voice.new()
	full.set_vehicle(car, {}, 1./60.)
	residual.set_vehicle(car, {}, 1./60.)
	for anchor in residual.anchors:
		anchor.samples = anchor.samples.duplicate()
		anchor.samples.fill(0.0)
	var recorded_energy := 0.0
	var synthetic_energy := 0.0
	var peak := 0.0
	for i in 100:
		var complete := full.render_block()
		var synthetic := residual.render_block()
		if i < 32: continue
		for j in complete.size():
			peak = maxf(peak, absf(complete[j].x))
			var recorded := complete[j].x - synthetic[j].x
			recorded_energy += recorded*recorded
			synthetic_energy += synthetic[j].x*synthetic[j].x
	var relative_db := linear_to_db(sqrt(recorded_energy / maxf(synthetic_energy, 1.e-12)))
	print("Veloce on load, recorded/synthetic dB %.2f, peak %.3f" % [relative_db, peak])
	check(relative_db > 15.0 and peak < .88, "Field recording leads the loaded Veloce with headroom")

func _check_electric(voice: NativeAudioVoice, car: Dictionary) -> void:
	car.merge({"rpm": 0.0, "throttle": 0.0, "speed": 0.0, "driven_wheel_speed": 0.0,
		"electric": {"effort": 0.0, "regenKw": 0.0}}, true)
	voice.set_vehicle(car, {}, 1./60.)
	var stopped := voice.render_block()
	check(stopped.count(Vector2.ZERO) == stopped.size(), "Parked Volt has a silent traction motor")
	car.merge({"rpm": .55, "speed": 24.0, "driven_wheel_speed": 24.0, "electric": {"effort": 0.0, "regenKw": 68.0}}, true)
	voice.set_vehicle(car, {}, 1./60.)
	for i in 32: voice.render_block()
	var regen_bank := "coast" if voice.banks.has("coast") else "steady"
	check(_bank_gain(voice, regen_bank) > .3 and voice.smooth_level > .1 and voice.parameters.shift_gain == 1.,
		"Volt regeneration excites its motor recording without a gear cut")


func _check_grid(car: Dictionary) -> void:
	var player := Voice.new()
	var rival := Voice.new()
	car.merge({"rpm": .0, "throttle": .0, "speed": .0, "driven_wheel_speed": .0, "num": 1}, true)
	player.set_vehicle(car, {}, 1./60.)
	car.num = 2
	rival.set_vehicle(car, {}, 1./60.)
	var cross := 0.0
	var left_energy := 0.0
	var right_energy := 0.0
	for k in 70:
		var a := player.render_block()
		var b := rival.render_block()
		if k < 18: continue
		for i in a.size():
			cross += a[i].x*b[i].x
			left_energy += a[i].x*a[i].x
			right_energy += b[i].x*b[i].x
	var correlation := cross / sqrt(left_energy*right_energy)
	print("Same-model grid idle correlation %.3f" % correlation)
	check(absf(correlation) < .85, "Same-model grid engines have independent recorded and firing phases")
