class_name NativeAudioModel
extends RefCounted

const BUS_KEYS := ["engineVolume","rivalVolume","gearboxVolume","roadVolume","impactVolume","ambientVolume","uiVolume"]
const ALIASES := {"engineVolume":"engine","rivalVolume":"rivals","gearboxVolume":"gearbox","roadVolume":"tyres","impactVolume":"impact","ambientVolume":"ambient","uiVolume":"ui"}
const TYRE_TONE := {"aurora":0.035,"veloce":-0.035,"nord":-0.015,"tempest":0.0,"pinnacle":-0.025,"kerbside":0.05,"cinder":0.03,"volt":-0.045,"stratos":0.015,"apex-gt":-0.03}
const SHIFT_PROFILES := {
	"road": {"cut": .38, "body": .070, "mesh": .035, "tail": .051},
	"dct": {"cut": .16, "body": .026, "mesh": .014, "tail": .026},
	"sequential": {"cut": .46, "body": .086, "mesh": .059, "tail": .037},
	"rally": {"cut": .41, "body": .082, "mesh": .049, "tail": .061},
}
static var library: Dictionary = {}
static var wave_cache: Dictionary = {}
static var clip_cache: Dictionary = {}
static var recorded_library: Dictionary = {}
static var recorded_cache: Dictionary = {}

static func field_bank() -> Dictionary:
	if recorded_library.is_empty():
		recorded_library = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/recorded/bank.json"))
	return recorded_library

static func field_stream(file: String) -> AudioStreamWAV:
	if file.is_empty(): return null
	return ResourceLoader.load("res://assets/audio/recorded/" + file + ".wav") as AudioStreamWAV

static func field_loop(file: String) -> Dictionary:
	if not recorded_cache.has(file):
		var stream := field_stream(file)
		if stream == null or stream.stereo or stream.format != AudioStreamWAV.FORMAT_16_BITS: return {}
		var pcm := stream.data
		var samples := PackedFloat32Array()
		samples.resize(pcm.size() / 2)
		for i in range(samples.size()):
			samples[i] = pcm.decode_s16(i * 2) / 32768.0
		recorded_cache[file] = {"samples": samples, "sample_rate": float(stream.mix_rate), "loop_start": 0}
	return recorded_cache[file]

static func load_library() -> Dictionary:
	if library.is_empty(): library=JSON.parse_string(FileAccess.get_file_as_string("res://data/audio.json"))
	return library

static func wave_bank(id_value: String) -> Array:
	load_library()
	if not wave_cache.has(id_value):
		var data: Dictionary=library.waves.get(id_value,library.waves.aurora)
		wave_cache[id_value]=[Marshalls.base64_to_raw(data.exhaust).to_float32_array(),Marshalls.base64_to_raw(data.intake).to_float32_array()]
	return wave_cache[id_value]

static func clip(path: String) -> Dictionary:
	load_library()
	if path.is_empty() or not library.clips.has(path): return {}
	if not clip_cache.has(path):
		var data: Dictionary=library.clips[path]
		clip_cache[path]={"samples":Marshalls.base64_to_raw(data.pcm).to_float32_array(),"sample_rate":float(data.sample_rate),"loop_start":int(data.loop_start)}
	return clip_cache[path]

static func value(object,key: String,fallback = 0.0):
	if object==null: return fallback
	if object is Dictionary: return object.get(key,fallback)
	var found=object.get(key)
	return fallback if found==null else found

static func normalize_settings(raw: Dictionary) -> Dictionary:
	var quality := str(raw.get("audioQuality",raw.get("audio_quality","auto")))
	if quality not in ["low","medium","high","auto"]: quality="auto"
	var output := str(raw.get("audioOutput",raw.get("audio_output","speakers")))
	if output not in ["headphones","speakers","mono"]: output="speakers"
	var audio_range := str(raw.get("audioRange",raw.get("audio_range","full")))
	if audio_range not in ["full","night","dynamic"]: audio_range="full"
	var preset := str(raw.get("audioPreset",raw.get("audio_preset","standard")))
	if preset not in ["standard","competitive","cinema"]: preset="standard"
	var master := float(raw.get("master",raw.get("masterVolume",raw.get("volume",0.55))))
	var result := {"master":clampf(master,0.0,1.0) if is_finite(master) else 0.55,"audioQuality":quality,"audioOutput":output,"audioRange":audio_range,"audioPreset":preset,"camera":raw.get("camera","chase")}
	for key in BUS_KEYS:
		var level=raw.get(key,raw.get(ALIASES[key],1.0))
		result[key]=clampf(float(level),0.0,1.0) if (level is float or level is int) and is_finite(float(level)) else 1.0
	return result

static func mix_level(settings: Dictionary,key: String) -> float:
	load_library()
	return float(settings.get(key,1.0))*float(library.presets[settings.get("audioPreset","standard")].get(key,1.0))

static func engine_state(car,profile: Dictionary) -> Dictionary:
	var motor: Dictionary=value(car,"powertrain",{})
	var idle := float(motor.get("idle",profile.idle))
	var redline := float(motor.get("redline",profile.redline))
	var rev := clampf(float(value(car,"rpm",0.0)),0.0,1.05)
	var throttle := clampf(float(value(car,"throttle",0.0)),0.0,1.0)
	var cut := clampf(float(value(car,"power_cut",value(car,"powerCut",1.0))),0.0,1.0)
	var rpm := idle+rev*(redline-idle)
	var wheel_speed := float(value(car,"driven_wheel_speed",value(car,"drivenWheelSpeed",absf(float(value(car,"speed",0.0))))))
	var electric: bool=profile.electric
	var natural_coast := (1.0-throttle/0.12)*minf(rev*1.7,1.0) if wheel_speed>2.0 and throttle<0.12 else 0.0
	var ev: Dictionary=value(car,"electric",{})
	var coast := clampf(float(ev.get("regenKw",0.0))/85.0,0.0,1.0) if electric and not ev.is_empty() else natural_coast
	var normalized_torque := 0.65+rev*0.3
	if not motor.is_empty():
		var ratio := clampf(rpm/motor.redline,0.0,1.0)
		var curve := minf(1.0,0.42/maxf(0.1,ratio)) if motor.electric else 0.62+0.38*sin(PI*clampf((ratio-0.08)/1.23,0.0,1.0))
		normalized_torque=0.0 if rpm>motor.redline*1.015 else curve*float(motor.get("ecu",1.0))
	var effort := float(ev.effort) if electric and ev.has("effort") else throttle*normalized_torque*cut
	var actual_torque = value(car, "driveline_torque_nm", null)
	if actual_torque != null:
		effort = clampf(float(actual_torque) / maxf(1.0, float(motor.get("peakTorque", 0.0))), 0.0, 1.25)
	if electric and ev.has("driveKw") and not ev.has("effort"):
		effort = maxf(effort, clampf((float(ev.driveKw) - 0.62) / maxf(1.0, float(ev.limitKw)), 0.0, 1.0))
	var engagement := 0.0 if bool(value(car,"audio_free_rev",value(car,"audioFreeRev",false))) else cut if float(value(car,"shift_flash",value(car,"shiftFlash",0.0)))>0.0 else 1.0
	var coupled := engagement*clampf(wheel_speed/9.0,0.0,1.0)
	var load := clampf(effort*(0.23+0.77*coupled)+coast*0.09,0.0,1.0)
	return {"rpm":rpm,"rev":rev,"load":load,"throttle":throttle,"coast":coast,"effort":effort,"engagement":engagement,
		"torque":float(actual_torque) if actual_torque != null else effort*float(motor.get("peakTorque",0.0)),"wheelSpeed":wheel_speed,"meshHz":wheel_speed*float(motor.get("final",3.5))*18.0/(TAU*float(motor.get("radius",0.33))),
		"boost":0.0 if electric else profile.turbo*clampf(rev*0.54+load*0.82-0.25,0.0,1.0)}

static func voice_parameters(car,profile: Dictionary,options: Dictionary = {}) -> Dictionary:
	var state := engine_state(car,profile)
	var rev: float=state.rev
	var load: float=state.load
	var coast: float=state.coast
	var effort: float=state.effort
	var electric: bool=profile.electric
	var fundamental: float = maxf(16.0,state.rpm/60.0*3.0) if electric else state.rpm/120.0
	var rear := float(options.get("rear",0.6))
	var cut := 0.47+0.16*sin(float(options.get("time",0.0))*171.0) if bool(value(car,"over_rev",false)) and not electric and float(value(car,"power_cut",1.0))<0.2 else 1.0
	var output := clampf((rev*0.55+effort*0.24+coast*0.18)*0.9,0.0,0.72) if electric else cut*(0.52+rev*0.17+load*0.42)
	var shift_gain := 1.0
	if not electric and float(value(car,"shift_flash",0.0))>0.0:
		shift_gain-=gearbox_transition(car, profile).dip
	var result := {"state":state,"exhaust_hz":fundamental*float(options.get("dop",1.0)),"intake_hz":(155.0+fundamental*(2.05+0.18*coast) if electric else fundamental)*float(options.get("dop",1.0)),
		"exhaust_gain":0.072+effort*0.15+coast*0.09 if electric else (0.14+load*0.31+coast*0.052)*(0.65+rear*0.56),
		"intake_gain":(effort*0.076+coast*0.035 if electric else (0.03+profile.intakeGain*(0.09+load*0.31))*(1.25-rear*0.5)) if options.get("intake",true) else 0.0,
		"exhaust_lp":680.0+2450.0*rev+540.0*coast if electric else profile.pipeHz+profile.pipeSweep*(0.23+rev*0.67+load*0.34),
		"intake_lp":1700.0+rev*2400.0 if electric else profile.intakeHz+rev*profile.intakeSweep,
		"level":minf(0.88,output*float(options.get("level",1.0))),"lp":float(options.get("lp",6500.0)),"pan":float(options.get("pan",0.0)), "shift_gain": shift_gain,
		"texture_gain":profile.sampleGain*(0.035+load*0.17) if not electric and options.get("recordings",true) else 0.0,"texture_rate":(0.82+rev*0.43)*float(options.get("dop",1.0))}
	return result

static func gearbox_transition(car, profile: Dictionary) -> Dictionary:
	if profile.electric or bool(value(car, "reverse", false)):
		return {"remaining": 0.0, "progress": 1.0, "dip": 0.0}
	var motor: Dictionary = value(car, "powertrain", {})
	var duration := maxf(.02, float(motor.get("effects", {}).get("shiftTime", .12)))
	var remaining := clampf(float(value(car, "shift_flash", 0.0)), 0.0, duration)
	var progress := 1.0 - remaining/duration
	var cut := 1.0-clampf(float(value(car, "power_cut", 1.0)), 0.0, 1.0)
	var throttle := clampf(float(value(car, "throttle", 0.0)), 0.0, 1.0)
	var character: Dictionary = SHIFT_PROFILES.get(profile.gearbox, SHIFT_PROFILES.road)
	var dip: float = character.cut*cut*lerpf(.17, 1.0, throttle)*(1.0-smoothstep(.71, 1.0, progress))
	return {"remaining": remaining, "progress": progress, "dip": dip}

static func tyre_slip_levels(car, all_surfaces: bool=false) -> Vector2:
	var moving := clampf((absf(float(value(car,"speed",0.0)))-1.5)/8.0,0.0,1.0)
	if all_surfaces:
		var spin_speed := absf(float(value(car,"driven_wheel_speed",0.0)))
		moving = maxf(moving, clampf((spin_speed - 2.0) / 12.0, 0.0, 1.0))
		var scrub_at_launch := clampf(float(value(car,"throttle",0.0))*maxf(float(value(car,"kap_f",0.0)),float(value(car,"kap_r",0.0))),0.0,0.7)
		moving = maxf(moving,scrub_at_launch)
	else:
		moving *= 1.0-clampf(float(value(car,"off_track",0.0))*2.5,0.0,1.0)
	var front := maxf((absf(float(value(car,"af_rel",0.0)))-0.075)/0.21,(absf(float(value(car,"kap_f",0.0)))-0.13)/0.42)
	var rear := maxf(maxf((absf(float(value(car,"ar_rel",value(car,"slip_rear",value(car,"slip",0.0)))))-0.085)/0.25,(absf(float(value(car,"kap_r",0.0)))-0.14)/0.48),float(value(car,"drifting",0.0))*0.96)
	return Vector2(clampf(front,0.0,1.0)*moving,clampf(rear,0.0,1.0)*moving)

# Force/slip are axle totals in the driving model. Split only the contact
# footprint and lateral weight transfer by corner; never fabricate four sensors.
static func contact_mix(car) -> Dictionary:
	var track = value(car, "track", null)
	var surface: Dictionary = value(car, "surface", {})
	var axle_contact: Array = value(car, "contact", [1.0, 1.0])
	var body: Dictionary = value(car, "spec", {}).get("body", {})
	var width := float(body.get("track", 1.55))
	var wb := float(value(car, "phys", {}).get("wb", 2.5))
	var right: Vector3 = value(car, "right", Vector3(-1, 0, 0))
	var forward: Vector3 = value(car, "forward", Vector3(0, 0, 1))
	var lateral_accel := float(value(car, "last_lat_accel", 0.0))
	var lateral_transfer := clampf(lateral_accel * 0.08, -0.37, 0.37)
	var longitudinal := clampf(float(value(car, "throttle")) * .12 - float(value(car, "brake")) * .21,-.21,.12)
	var theme := str(value(track, "theme", "park"))
	var rough := 1.0 if theme == "mountain" else 0.54 if theme == "harbor" else 0.18
	var result := {"road":0.0,"kerb":0.0,"runoff":0.0,"grass":0.0,"rough":rough,"wheels":[]}
	for index in range(4):
		var side := -1.0 if index%2==0 else 1.0
		var axle := index/2
		var front := axle==0
		var offset := right*side*width*.5 + forward*(wb*.5 if front else -wb*.5)
		var off := clampf(float(value(car,"off_track")),0.0,1.0)
		var kerb := 0.0
		var grass := 0.0
		if track != null and not surface.is_empty():
			var i := int(surface.index)
			var lateral := absf(surface.lateral + offset.dot(Vector3(track.rx[i], 0.0, track.rz[i])))
			off = smoothstep(track.half_width-.08,track.half_width+.08,lateral)
			if track.radius[i]<=250.0:
				kerb = off*(1.0-smoothstep(track.half_width+track.kerb_width-.08,track.half_width+track.kerb_width+.08,lateral))
			if theme in ["park","drag"]: grass = (off-kerb)*smoothstep(track.apron-.2,track.apron+.2,lateral)
		var weight := clampf(float(axle_contact[axle]),0.0,1.0) * (1.0+side*lateral_transfer) * (1.0-longitudinal if front else 1.0+longitudinal)
		var road := 1.0-off
		var gravel := off-kerb-grass
		var material := "асфальт"
		if off>.5:
			material = "поребрик" if kerb>=maxf(grass,gravel) else "трава" if grass>=gravel else "гравий"
		result.wheels.append({"offset":offset,"load":weight,"road":road,"kerb":kerb,"gravel":gravel,"grass":grass,"material":material})
		result.road += road*weight*.25
		result.kerb += kerb*weight*.25
		result.runoff += gravel*weight*.25
		result.grass += grass*weight*.25
	return result

static func spatial(offset: Vector3, relative_velocity: Vector3, listener_right: Vector3, reference: float) -> Vector3:
	var distance := maxf(0.5, offset.length())
	var ray := offset / distance
	var recession := relative_velocity.dot(ray)
	return Vector3(1.0/(1.0+pow(distance/reference,2.0)),clampf(ray.dot(listener_right),-0.95,.95),clampf(343.0/(343.0+recession),.83,1.2))
