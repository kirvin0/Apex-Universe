extends RefCounted
## Cabin only. The driver's comfort setting never touches engine cooling.
const TARGET := [16.0,21.0,26.0]
var temperature := 21.0
var ambient := 21.0
var blower: AudioStreamPlayer
var settings: Dictionary
static var air: AudioStreamWAV

static func _air_loop() -> AudioStreamWAV:
	if air: return air
	var rate := 16000
	var pcm := PackedByteArray()
	pcm.resize(2*rate)
	var noise := RandomNumberGenerator.new()
	noise.seed=0x519
	var slow := 0.0
	var fast := 0.0
	for i in rate:
		var white := noise.randf_range(-1,1)
		slow += .054*(white-slow)
		fast += .39*(white-fast)
		var rotor := sin(TAU*142*i/rate)
		var sample := (fast-slow)*.63+.046*rotor
		var edge := clampf(mini(i,rate-i)/112.0,0,1)
		pcm.encode_s16(2*i,clampi(roundi(sample*edge*32000),-32768,32767))
	air=AudioStreamWAV.new()
	air.mix_rate=rate
	air.format=AudioStreamWAV.FORMAT_16_BITS
	air.data=pcm
	air.loop_mode=AudioStreamWAV.LOOP_FORWARD
	air.loop_end=rate
	return air

func tick(parent: Node,state: Dictionary,dt: float,audible: bool) -> void:
	var vent: float=state.fan/3.0
	var opened: float=maxf(state.window_left,state.window_right)
	temperature=lerpf(temperature,ambient,1.0-exp(-dt*(.008+opened*.35)))
	temperature=lerpf(temperature,TARGET[state.temperature],1.0-exp(-dt*vent*.21))
	var gain: float=float(settings.get("master",.75))*float(settings.get("ambient",.5))
	if not audible or not state.fan or gain<=.001:
		if is_instance_valid(blower) and blower.playing: blower.stop()
		return
	if not is_instance_valid(blower):
		blower=AudioStreamPlayer.new()
		blower.name="Ventilation"
		blower.stream=_air_loop()
		parent.add_child(blower)
	blower.pitch_scale=.64+.46*vent+.07*state.distribution
	blower.volume_db=linear_to_db(gain*vent*.45)
	if not blower.playing: blower.play()

static func horn_sample() -> AudioStreamWAV:
	var rate:=22050
	var frames:=int(rate*.41)
	var pcm:=PackedByteArray()
	pcm.resize(frames*2)
	for i in frames:
		var t:=float(i)/rate
		var sample:=0.0
		for pitch in [398.0,503.0]:
			var phase: float=TAU*pitch*(t-.0007*(1.0-exp(-45.0*t)))
			sample+=sin(phase)+.42*sin(2*phase)+.25*sin(3*phase)+.11*sin(5*phase)
		var envelope:=minf(t/.012,1)*exp(-maxf(t-.29,0)*45)
		pcm.encode_s16(i*2,roundi(8100*sample*envelope))
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=rate
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.data=pcm
	return clip
