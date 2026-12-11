extends SceneTree

const Voice = preload("res://scripts/audio/native_audio_voice.gd")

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
		if spec.powertrain.electric:
			_check_electric(voice, car)
			continue
		_check_pitch(voice, car)
		if spec.id == "veloce":
			_check_loads(voice, car)
			_check_grid(car)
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
