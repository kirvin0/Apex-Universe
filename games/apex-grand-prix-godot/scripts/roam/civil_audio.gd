extends RefCounted
## Existing engine recordings, road bed and horn, spatialised independently
## of the race roster. The valley's rival bus already sends to its moving
## tunnel / workshop / mountain returns and the player's master limiter.
const Model=preload("res://scripts/audio/native_audio_model.gd")
const MAX_SOURCES:=4
const REACH:=84.
const MOTOR:=[
	"kerbside-steady-2012","nord-steady-2012","aurora-steady-2852","stratos-steady-2924",
	"tempest-steady-2000","cinder-steady-1772","aurora-coast-1000","cinder-steady-1028"]
# reference rpm, unloaded upshift rpm, road speed factor, tread pitch
const TUNE:=[
	Vector4(2026,3180,.91,1.08),Vector4(2017,3010,1.05,1.01),
	Vector4(2867,3200,1.03,.96),Vector4(2839,4610,1.22,1.04),
	Vector4(1997,2820,.99,.916),Vector4(1767,2540,.96,.878),
	Vector4(1051,2280,.92,.886),Vector4(1277,1720,.706,.711)]
const SHIFT:=[8.1,13.8,20.5,28.7,38.4,52.8]
const CLASS_LEVEL:=[.82,.91,.86,1.07,.95,1.02,1.05,1.22]
const WHINE:=[.049,.029,.036,.068,.04,.055,.076,.112]

class Voice:
	var engine:=AudioStreamPlayer3D.new()
	var tread:=AudioStreamPlayer3D.new()
	var gearbox:=AudioStreamPlayer3D.new()
	var horn:=AudioStreamPlayer3D.new()
	var layers:Array[AudioStreamPlayer3D]=[engine,tread,gearbox,horn]
	var id:=-1
	var kind:=-1
	var gear:=0
	var rpm:=0.
	var shift:=0.
	var power:=.0
	var horn_held:=false
	var gain:=0.
	var rate:=1.
	func release()->void:
		for p in layers:p.stop()
		id=-1
		gain=0.
		gear=0
		shift=0.
		power=0.
		rpm=0.
		rate=1.
		horn_held=false

var pool:Array[Voice]=[]
var loops:Array[AudioStreamWAV]=[]
var chosen:Array[Dictionary]=[]
var priority:=PackedFloat32Array()
var bus:StringName
var transmission:AudioStreamWAV
var rolling:AudioStreamWAV
var signal_clip:AudioStream
var voices:=0
var cabin:=0.

# A short periodic mesh / layshaft loop. The two orders follow vehicle
# speed and engaged ratio. Playback is native, no per-sample script in play.
static func _gear_sound()->AudioStreamWAV:
	var wave:=AudioStreamWAV.new()
	var data:=PackedByteArray()
	data.resize(11024)
	for i in 5512:
		var u:=TAU*i/5512.
		var mesh:=sin(157.*u+.28*sin(8.*u))+.38*sin(314.*u)+.25*sin(103.*u)
		data.encode_s16(i*2,roundi(mesh*6719.))
	wave.mix_rate=22048
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.loop_end=5512
	wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
	wave.data=data
	return wave

func prepare(host:Node3D)->void:
	for path in MOTOR:
		var source:=Model.field_stream(path)
		if not source:
			loops.append(null)
			continue
		# Do not change loop mode on a stream held by NativeAudio.
		var clip:=source.duplicate() as AudioStreamWAV
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=clip.data.size()/2
		loops.append(clip)
	transmission=_gear_sound()
	for i in MAX_SOURCES:
		var voice:=Voice.new()
		for p in voice.layers:
			p.volume_db=-80.
			p.unit_size=8.5
			p.max_db=0.
			p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			p.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
			p.max_polyphony=1
			host.add_child(p)
		voice.gearbox.stream=transmission
		pool.append(voice)

func stop()->void:
	for voice in pool:
		if voice.id!=-1:voice.release()
	voices=0

func dispose()->void:
	if not pool.is_empty() and is_instance_valid(pool[0].engine):stop()
	pool.clear()
	loops.clear()
	chosen.clear()
	bus=&""
	rolling=null
	signal_clip=null
	transmission=null

func _bind(audio)->void:
	# Player changes rebuild NativeAudio and its private buses. Rebind the
	# resident clips, and never route traffic around the new volume controls.
	stop()
	bus=audio.bus_names.rivalVolume
	rolling=null
	if audio.terrain_sound and not audio.terrain_sound.bank.is_empty():
		rolling=audio.terrain_sound.bank[0]
	signal_clip=audio.event_cache.get("horn")
	for voice in pool:
		for p in voice.layers:p.bus=bus
		voice.horn.stream=signal_clip
		voice.tread.stream=rolling

func _rank(fleet:Array,ear:Vector3,limit:int)->void:
	chosen.clear()
	priority.clear()
	for car:Dictionary in fleet:
		var pos:Vector3=car.pos
		var distance2:=ear.distance_squared_to(pos)
		if distance2>REACH*REACH or float(car.get("parked",0.))>0.:continue
		var score:float=CLASS_LEVEL[car.kind]*(.51+minf(1.,absf(car.speed)*.056))/(85.+distance2)
		if car.lamps&32:score*=4.5
		for voice in pool:
			if car.id==voice.id:
				score*=1.22
				break
		# Bounded insertion, no sort of the full simulation on each frame.
		var index:=0
		while index<chosen.size() and priority[index]>=score:index+=1
		if index>=limit:continue
		chosen.insert(index,car)
		priority.insert(index,score)
		if chosen.size()>limit:
			chosen.pop_back()
			priority.resize(limit)

func update(view,fleet:Array,dt:float)->int:
	var audio=view.native_audio
	if fleet.is_empty() or not is_instance_valid(audio) or not audio.race_active or audio.paused or audio._focus_suspended:
		stop()
		return 0
	if audio.settings.master<=.00001 or audio.settings.rivalVolume<=.00001:
		stop()
		return 0
	if bus!=audio.bus_names.rivalVolume:_bind(audio)
	var ear:Vector3=view.camera.global_position
	var closed:float=(1.-audio._open_window) if view.camera_mode=="cockpit" else 0.
	cabin=lerpf(cabin,closed,1.-exp(-dt*12.))
	var cap:=clampi(audio.max_rivals,1,MAX_SOURCES)
	_rank(fleet,ear,cap)
	# Keep phase and gear through rank changes. Only release the actual
	# losing voice. An incoming stream starts at a seed-dependent phase.
	for voice in pool:
		if voice.id<0:continue
		var keep:=false
		for car in chosen:
			if voice.id==car.id and voice.kind==car.kind:
				keep=true
				break
		if not keep:voice.release()
	voices=chosen.size()
	var budget:=1./sqrt(1.+.38*maxi(0,voices-1))
	for car in chosen:
		var assigned:Voice
		for voice in pool:
			if voice.id==car.id:
				assigned=voice
				break
			if voice.id<0:assigned=voice
		if assigned.id<0:
			assigned.id=car.id
			assigned.kind=car.kind
			assigned.engine.stream=loops[car.kind]
		_mix(assigned,car,ear,audio,budget,dt)
	return voices

func _drive(voice:Voice,car:Dictionary,dt:float)->void:
	var v:=absf(car.speed)
	var tune:Vector4=TUNE[voice.kind]
	var load:=clampf(.23+car.accel*.289+sin(car.pitch)*2.89,0.,1.)
	voice.power=lerpf(voice.power,load,1.-exp(-dt*9.))
	var factor:=tune.z*(1.+.162*voice.power)
	voice.shift=maxf(0.,voice.shift-dt)
	var old:=voice.gear
	if voice.rpm==0.:
		while voice.gear<5 and v>SHIFT[voice.gear]*factor:voice.gear+=1
	elif voice.shift<=0.:
		if voice.gear<5 and v>SHIFT[voice.gear]*factor:voice.gear+=1
		elif voice.gear>0 and v<SHIFT[voice.gear-1]*factor*.777:voice.gear-=1
		if voice.gear!=old:
			voice.shift=.274 if voice.kind>=6 else .08 if voice.kind==3 else .155
	var rev:float=v*tune.y/(SHIFT[voice.gear]*tune.z)
	var idle:=628. if voice.kind==7 else 797.
	var desired:=clampf(rev,idle+voice.power*374.,tune.y*1.41)
	voice.rpm=desired if voice.rpm==0. else lerpf(voice.rpm,desired,1.-exp(-dt*15.))

func _mix(voice:Voice,car:Dictionary,ear:Vector3,audio,budget:float,dt:float)->void:
	var v:float=car.speed
	var speed:=absf(v)
	var dir:=Vector3(car.dir.x,0.,car.dir.y)
	var origin:Vector3=car.pos
	var offset:=origin-ear
	var distance:=offset.length()
	var relative:Vector3=dir*v-audio._listener_velocity
	var spatial:=Model.spatial(offset,relative,audio._listener_right,21.)
	var approach:=smoothstep(8.,48.,relative.length())*(1.-smoothstep(3.,16.,distance))
	var tune:Vector4=TUNE[voice.kind]
	var envelope:=budget*(1.-smoothstep(34.,REACH,distance))*(1.-cabin*.421)
	voice.gain=lerpf(voice.gain,envelope,1.-exp(-dt*27.))
	voice.rate=lerpf(voice.rate,spatial.z,1.-exp(-dt*22.))
	_drive(voice,car,dt)
	var pull:=voice.power
	var shift_cut:=.52 if voice.shift>0. else 1.
	var level:float=voice.gain*CLASS_LEVEL[voice.kind]
	var engine:=level*(.11+.124*pull+.041*approach)*shift_cut
	var rolling_level:=level*(.088+.133*approach)*smoothstep(.2,23.,speed)*(1.-cabin*.441)
	var box:float=level*WHINE[voice.kind]*smoothstep(2.,21.,speed)*(.32+.68*pull)*shift_cut
	var engine_at:Vector3=origin+dir*(car.length*.284)+Vector3.UP*.681
	var mono:bool=audio.settings.audioOutput=="mono"
	for layer in voice.layers:
		layer.panning_strength=.0 if mono else .777
		layer.attenuation_filter_cutoff_hz=lerpf(10200.,2220.,cabin)
		layer.attenuation_filter_db=lerpf(-6.,-16.,cabin)
	var start:=fposmod(car.seed*.000741+car.age,1.)
	_play(voice.engine,engine_at,engine,voice.rpm/tune.x*voice.rate,start)
	_play(voice.tread,origin+Vector3.UP*.27,rolling_level*audio.settings.roadVolume,
		tune.w*(.703+.538*smoothstep(0.,39.,speed))*voice.rate,start)
	_play(voice.gearbox,engine_at,box*audio.settings.gearboxVolume,
		(.33+.49*voice.rpm/tune.y+.27*speed/33.)*voice.rate,start)
	# The simulation owns the horn request. Neither a close pass nor a
	# camera change may synthesize another request in presentation.
	var active:bool=bool(car.lamps&32)
	voice.horn.global_position=engine_at
	voice.horn.pitch_scale=voice.rate*(.685 if voice.kind==7 else .882 if voice.kind>=5 else 1.02)
	voice.horn.volume_db=linear_to_db(maxf(.0001,.84*envelope))
	if active and not voice.horn_held and signal_clip:voice.horn.play()
	voice.horn_held=active

func _play(layer:AudioStreamPlayer3D,where:Vector3,level:float,rate:float,start:float)->void:
	if level<.0005 or not layer.stream:
		if layer.playing:layer.stop()
		return
	layer.global_position=where
	layer.volume_db=linear_to_db(level)
	layer.pitch_scale=clampf(rate,.28,2.52)
	if not layer.playing:layer.play(start*layer.stream.get_length())
