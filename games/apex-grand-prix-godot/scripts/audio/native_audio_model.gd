class_name NativeAudioModel
extends RefCounted

const BUS_KEYS := ["engineVolume","rivalVolume","gearboxVolume","roadVolume","impactVolume","ambientVolume","uiVolume"]
const ALIASES := {"engineVolume":"engine","rivalVolume":"rivals","gearboxVolume":"gearbox","roadVolume":"tyres","impactVolume":"impact","ambientVolume":"ambient","uiVolume":"ui"}
const TYRE_TONE := {"aurora":0.035,"veloce":-0.035,"nord":-0.015,"tempest":0.0,"pinnacle":-0.025,"kerbside":0.05,"cinder":0.03,"volt":-0.045,"stratos":0.015,"apex-gt":-0.03}
static var library: Dictionary = {}
static var wave_cache: Dictionary = {}
static var clip_cache: Dictionary = {}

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
	var engagement := 0.0 if bool(value(car,"audio_free_rev",value(car,"audioFreeRev",false))) else cut if float(value(car,"shift_flash",value(car,"shiftFlash",0.0)))>0.0 else 1.0
	var coupled := engagement*clampf(wheel_speed/9.0,0.0,1.0)
	var load := clampf(effort*(0.23+0.77*coupled)+coast*0.09,0.0,1.0)
	return {"rpm":rpm,"rev":rev,"load":load,"throttle":throttle,"coast":coast,"effort":effort,"engagement":engagement,
		"torque":effort*float(motor.get("peakTorque",0.0)),"wheelSpeed":wheel_speed,"meshHz":wheel_speed*float(motor.get("final",3.5))*18.0/(TAU*float(motor.get("radius",0.33))),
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
	var result := {"state":state,"exhaust_hz":fundamental*float(options.get("dop",1.0)),"intake_hz":(155.0+fundamental*(2.05+0.18*coast) if electric else fundamental)*float(options.get("dop",1.0)),
		"exhaust_gain":0.072+effort*0.15+coast*0.09 if electric else (0.14+load*0.31+coast*0.052)*(0.65+rear*0.56),
		"intake_gain":(effort*0.076+coast*0.035 if electric else (0.03+profile.intakeGain*(0.09+load*0.31))*(1.25-rear*0.5)) if options.get("intake",true) else 0.0,
		"exhaust_lp":680.0+2450.0*rev+540.0*coast if electric else profile.pipeHz+profile.pipeSweep*(0.23+rev*0.67+load*0.34),
		"intake_lp":1700.0+rev*2400.0 if electric else profile.intakeHz+rev*profile.intakeSweep,
		"level":minf(0.88,output*float(options.get("level",1.0))),"lp":float(options.get("lp",6500.0)),"pan":float(options.get("pan",0.0)),
		"texture_gain":profile.sampleGain*(0.035+load*0.17) if not electric and options.get("recordings",true) else 0.0,"texture_rate":(0.82+rev*0.43)*float(options.get("dop",1.0))}
	return result

static func tyre_slip_levels(car) -> Vector2:
	var moving := clampf((absf(float(value(car,"speed",0.0)))-1.5)/8.0,0.0,1.0)
	var asphalt := 1.0-clampf(float(value(car,"off_track",0.0))*2.5,0.0,1.0)
	var front := maxf((absf(float(value(car,"af_rel",0.0)))-0.075)/0.21,(absf(float(value(car,"kap_f",0.0)))-0.13)/0.42)
	var rear := maxf(maxf((absf(float(value(car,"ar_rel",value(car,"slip_rear",value(car,"slip",0.0)))))-0.085)/0.25,(absf(float(value(car,"kap_r",0.0)))-0.14)/0.48),float(value(car,"drifting",0.0))*0.96)
	return Vector2(clampf(front,0.0,1.0)*moving*asphalt,clampf(rear,0.0,1.0)*moving*asphalt)

static func contact_mix(car) -> Dictionary:
	var track=value(car,"track",null)
	var off := clampf(float(value(car,"off_track",0.0)),0.0,1.0)
	var result := {"road":1.0-off,"kerb":0.0,"runoff":off,"left":0.0,"right":0.0,"rough":0.18,"material":"гравий"}
	if track==null: return result
	var theme := str(value(track,"theme","park"))
	result.rough=1.0 if theme=="mountain" else 0.54 if theme=="harbor" else 0.18
	result.material="портовый отсев" if theme=="harbor" else "гравий"
	var surface: Dictionary=value(car,"surface",{})
	if surface.is_empty(): return result
	var body: Dictionary=value(car,"spec",{}).get("body",{})
	var phys: Dictionary=value(car,"phys",{})
	var i := int(surface.get("index",0))
	var car_right: Vector3=value(car,"right",Vector3(-1,0,0))
	var car_forward: Vector3=value(car,"forward",Vector3(0,0,1))
	var side: float=(car_right.x*track.rx[i]+car_right.z*track.rz[i])*float(body.get("track",1.55))/2.0
	var axle: float=(car_forward.x*track.rx[i]+car_forward.z*track.rz[i])*float(phys.get("wb",2.5))/2.0
	var contact: Array=value(car,"contact",[1.0,1.0])
	result.road=0.0
	result.runoff=0.0
	var total := 0.0
	var grass := 0.0
	for corner in range(4):
		var left := corner%2==0
		var front := corner<2
		var lateral := absf(surface.get("lateral",0.0)+(-side if left else side)+(axle if front else -axle))
		var weight := float(contact[0 if front else 1])
		var wheel_off := clampf((lateral-track.half_width+0.08)/0.16,0.0,1.0)
		var kerb := wheel_off*clampf((track.half_width+float(value(track,"kerb_width",1.6))+0.08-lateral)/0.16,0.0,1.0) if track.radius[i]<=250.0 else 0.0
		total+=weight
		if lateral>track.apron and theme in ["park","drag"]: grass+=weight
		result.road+=(1.0-wheel_off)*weight
		result.kerb+=kerb*weight
		result.runoff+=(wheel_off-kerb)*weight
		if left: result.left+=kerb*weight
		else: result.right+=kerb*weight
	if grass>result.runoff*0.5: result.material="трава"
	for key in ["road","kerb","runoff","left","right"]: result[key]/=maxf(0.01,total)
	return result
