class_name NativeAudioVoice
extends RefCounted

const Model = preload("res://scripts/audio/native_audio_model.gd")
const RATE := 22050.0
var profile_id := ""
var profile: Dictionary = {}
var parameters: Dictionary = {}
var signal_state: Dictionary = {}
var exhaust_wave := PackedFloat32Array()
var intake_wave := PackedFloat32Array()
var recording := PackedFloat32Array()
var recording_rate := 32000.0
var loop_start := 0
var recording_cursor := 0.0
var phase_exhaust := 0.0
var phase_intake := 0.0
var phase_turbo := 0.0
var exhaust_filtered := 0.0
var intake_filtered := 0.0
var recording_low := 0.0
var recording_high := 0.0
var sum_low := 0.0
var hp_low := 0.0
var boost := 0.0
var smooth_level := 0.0
var active := false
var target_car: WeakRef
var output := PackedVector2Array()

func _init() -> void:
	output.resize(256)

func configure(id_value: String) -> void:
	if profile_id==id_value: return
	profile_id=id_value
	var data := Model.load_library()
	profile=data.profiles.get(id_value,data.profiles.aurora)
	var waves := Model.wave_bank(id_value)
	exhaust_wave=waves[0]
	intake_wave=waves[1]
	var clip := Model.clip(str(data.recordings.get(id_value,{}).get("texture","")))
	recording=clip.get("samples",PackedFloat32Array())
	recording_rate=float(clip.get("sample_rate",32000.0))
	loop_start=int(clip.get("loop_start",0))
	recording_cursor=loop_start+(recording.size()-loop_start)*0.23
	boost=0.0
	exhaust_filtered=0.0
	intake_filtered=0.0
	recording_low=0.0
	recording_high=0.0
	sum_low=0.0
	hp_low=0.0

func set_vehicle(car,options: Dictionary,dt: float) -> void:
	var spec: Dictionary=Model.value(car,"spec",{})
	configure(str(spec.get("id","aurora")))
	parameters=Model.voice_parameters(car,profile,options)
	signal_state=parameters.state
	var target: float=signal_state.boost
	var spool: float=profile.spoolIn if target>boost else profile.spoolOut
	boost=lerpf(boost,target,1.0-exp(-minf(0.12,maxf(0.0,dt))/maxf(0.01,spool)))
	active=true

func quiet() -> void:
	active=false
	smooth_level=0.0
	boost=0.0
	target_car=null

static func _sample(wave: PackedFloat32Array,cursor: float) -> float:
	var i := int(cursor)
	return lerpf(wave[i],wave[(i+1)%wave.size()],cursor-i)

func render_block() -> PackedVector2Array:
	if not active or parameters.is_empty():
		output.fill(Vector2.ZERO)
		return output
	var exhaust_step: float=parameters.exhaust_hz/RATE*exhaust_wave.size()
	var intake_step: float=parameters.intake_hz/RATE*intake_wave.size()
	var recording_step: float=parameters.texture_rate*recording_rate/RATE
	var a_ex := 1.0-exp(-TAU*minf(9000.0,parameters.exhaust_lp)/RATE)
	var a_in := 1.0-exp(-TAU*minf(9000.0,parameters.intake_lp)/RATE)
	var a_sum := 1.0-exp(-TAU*minf(9000.0,parameters.lp)/RATE)
	var a_hp := 1.0-exp(-TAU*42.0/RATE)
	var texture_center: float=profile.bump*3.0+signal_state.rev*1250.0
	var a_record_low := 1.0-exp(-TAU*minf(9000.0,texture_center*1.65)/RATE)
	var a_record_high := 1.0-exp(-TAU*texture_center*0.48/RATE)
	var pan := clampf(parameters.pan,-1.0,1.0)
	var left := sqrt((1.0-pan)*0.5)
	var right := sqrt((1.0+pan)*0.5)
	var target_level: float=parameters.level
	var exhaust_gain: float=parameters.exhaust_gain
	var intake_gain: float=parameters.intake_gain
	var texture_gain: float=parameters.texture_gain
	var exhaust_size := exhaust_wave.size()
	var intake_size := intake_wave.size()
	var recording_size := recording.size()
	var use_recording := recording_size>0 and texture_gain>0.0
	var phase_e := phase_exhaust
	var phase_i := phase_intake
	var cursor := recording_cursor
	var filtered_e := exhaust_filtered
	var filtered_i := intake_filtered
	var record_low := recording_low
	var record_high := recording_high
	var low := sum_low
	var high_pass := hp_low
	var level := smooth_level
	var turbo_frequency: float=profile.whistleHz+boost*profile.whistleSweep+signal_state.rev*profile.whistleSweep*0.16
	var turbo_step := TAU*turbo_frequency/RATE
	var turbo_level: float=boost*profile.whistleGain*0.46
	var turbo_phase := phase_turbo
	for i in range(256):
		var eidx := int(phase_e)
		var iidx := int(phase_i)
		var exhaust := lerpf(exhaust_wave[eidx],exhaust_wave[(eidx+1)%exhaust_size],phase_e-eidx)
		var intake := lerpf(intake_wave[iidx],intake_wave[(iidx+1)%intake_size],phase_i-iidx)
		phase_e+=exhaust_step
		phase_i+=intake_step
		if phase_e>=exhaust_size: phase_e-=exhaust_size
		if phase_i>=intake_size: phase_i-=intake_size
		filtered_e+=(exhaust-filtered_e)*a_ex
		filtered_i+=(intake-filtered_i)*a_in
		var texture := 0.0
		if use_recording:
			var ridx := int(cursor)
			texture=lerpf(recording[ridx],recording[(ridx+1)%recording_size],cursor-ridx)
			cursor+=recording_step
			if cursor>=recording_size: cursor=loop_start+(cursor-recording_size)
			record_low+=(texture-record_low)*a_record_low
			record_high+=(texture-record_high)*a_record_high
			texture=(record_low-record_high)*texture_gain
		var raw := filtered_e*exhaust_gain+filtered_i*intake_gain+texture
		if turbo_level>0.000001:
			raw+=sin(turbo_phase)*turbo_level
			turbo_phase+=turbo_step
			if turbo_phase>=TAU: turbo_phase-=TAU
		low+=(raw-low)*a_sum
		high_pass+=(low-high_pass)*a_hp
		level+=(target_level-level)*0.001007
		var mixed := clampf((low-high_pass)*level,-0.95,0.95)
		output[i]=Vector2(mixed*left,mixed*right)
	phase_exhaust=phase_e
	phase_intake=phase_i
	recording_cursor=cursor
	exhaust_filtered=filtered_e
	intake_filtered=filtered_i
	recording_low=record_low
	recording_high=record_high
	sum_low=low
	hp_low=high_pass
	smooth_level=level
	phase_turbo=turbo_phase
	return output
