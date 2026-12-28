extends RefCounted
## Contact sound emission and LOD independent of the renderer. The bed
## follows hub motion, the stripping layer follows tread-relative motion,
## the liner takes discrete impacts. All samples are resident before play.
const Terrain = preload("res://scripts/roam/heightfield.gd")
const Ground = preload("res://scripts/roam/ground.gd")
const Wheel = preload("res://scripts/roam/contact.gd")
const SR:=22050
const LOOP:=4*SR
const SHORT:=SR/4
const SIZE:=20*LOOP+SHORT*12
const GAINS:=[.059,.110,.093,.162,.109,.147,.122,.143,.117,.164,.174,.198,.227]
const PITCH:=[.97,1.04,1.03,1.06,1.,.96,1.07,1.04,1.,.98,1.,.94,1.]
const N:=17  # rolling 0..12, shearing 13..15, grit tail 16
const ARCH:=6
const IMPACT:=8
var bank:Array[AudioStreamWAV]=[]
var contacts:Array[AudioStreamPlayer3D]=[]
var impacts:Array[AudioStreamPlayer3D]=[]
var surrounds:Array[AudioStreamPlayer]=[]
var gains:=PackedFloat32Array()
var rates:=PackedFloat32Array()
var levels:=PackedFloat32Array()
var slots:=PackedInt32Array()
var seeds:=RandomNumberGenerator.new()
var release:=PackedFloat32Array([.0,.0,.0,.0])
var taps:=Vector2i.ZERO
var environment:=Vector4.ZERO
var mountain:=0.
var _event:=0
var _probe:=0.
var _air:=Ground.Patch.new()
var _disabled:=false
var _suspended:=false

static func contact(car) -> Dictionary:
	var mix:={"road":0.,"kerb":0.,"runoff":0.,"grass":0.,"rough":0.,"wheels":[],"roam":true}
	for w:Wheel in car.wheels:
		var s:=w.patch
		var strength:=clampf(w.normal/w.rest,0.,2.2)
		var hard:=1.-s.yielding
		var rain:=maxf(w.water_film,s.wet)
		var stone:=_weight(s,Ground.GRAVEL)
		var weed:=_weight(s,Ground.GRASS)+_weight(s,Ground.DEW)
		var seal:=hard*(1.-smoothstep(.0,.11,s.water))*(1.-.52*rain)
		var offset:Vector3=car.forward*w.z+car.right*w.x
		mix.wheels.append({"offset":offset,"load":strength,"road":seal,"kerb":0.,
			"gravel":stone,"grass":weed,"material":Ground.NAME[s.kind]})
		mix.road+=seal*strength*.25
		mix.rough+=s.yielding*strength*.25
	return mix

static func _weight(s:Ground.Patch,id:int)->float:
	return (1.-s.mix if s.primary==id else 0.)+(s.mix if s.secondary==id else 0.)

func install(host:Node,bus:Dictionary,forest:AudioStream,mount:AudioStream) -> void:
	var pcm:=Terrain.unpack("undertray",SIZE*2)
	if pcm.size()!=SIZE*2:return
	var cursor:=0
	for i in 32:
		var looped:=i<20
		var count:=LOOP if looped else SHORT
		var wave:=AudioStreamWAV.new()
		wave.format=AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate=SR
		wave.data=pcm.slice(cursor,cursor+count*2)
		if looped:
			wave.loop_end=count
			wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
		cursor+=count*2
		bank.append(wave)
	gains.resize(N*4)
	rates.resize(N*4)
	levels.resize(ARCH*4)
	slots.resize(ARCH*4)
	for i in ARCH*4+IMPACT:
		var source:=AudioStreamPlayer3D.new()
		source.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		source.bus=bus.roadVolume
		source.volume_db=-80.
		host.add_child(source)
		if i<ARCH*4:contacts.append(source)
		else:impacts.append(source)
	for sound in [bank[17],bank[18],bank[19],forest,mount]:
		var source:=AudioStreamPlayer.new()
		source.bus=bus.ambientVolume
		source.volume_db=-80.
		source.stream=sound
		host.add_child(source)
		surrounds.append(source)
	seeds.seed=719820
	stop()

func stop()->void:
	for p in contacts:p.stop()
	for p in impacts:p.stop()
	for p in surrounds:
		p.volume_db=-80.
		p.stop()
	levels.fill(0.)
	slots.fill(-1)
	gains.fill(0.)
	rates.fill(1.)
	for i in 4:release[i]=seeds.randf_range(.1,1.7)
	taps=Vector2i.ZERO
	_probe=0.
	environment=Vector4.ZERO
	mountain=0.

func suspend(disabled:bool)->void:
	if disabled==_suspended:return
	_suspended=disabled
	# In 3D a pending play() is not paused until the next physics tick.
	# Cancel those starts as well as active taps; the next contact update
	# cues a fresh phase without replaying impacts from before the pause.
	if disabled:
		for p in contacts:p.stop()
		for p in impacts:p.stop()
		levels.fill(0.)
		slots.fill(-1)
	for p in surrounds:p.stream_paused=disabled

func mix(car,dt:float,level:float,doppler:float,listener:Vector3,mono:bool,cabin:float,ambient:bool) -> void:
	if _suspended or bank.is_empty():return
	gains.fill(0.)
	if level<=.00001:
		if not _disabled:stop()
		_disabled=true
	else:
		_disabled=false
		for wheel:Wheel in car.wheels:
			var at:=Vector3(wheel.patch.at.x,wheel.patch.height+.08,wheel.patch.at.y)
			_emit(wheel,at,level,doppler,dt,mono,cabin)
			_refresh(wheel.index,at,dt,mono)
	_probe-=dt
	if _probe<=0.:
		_probe=.107
		_space(car,listener)
	var scale:float=lerpf(1.,.304,cabin)/(1.+absf(car.speed)*.024) if ambient else 0.
	scale*=1.-environment.w*.88
	_mix_surround(0,.086*environment.x*scale,dt)
	_mix_surround(1,.125*environment.y*scale,dt)
	_mix_surround(2,.224*environment.z*scale,dt)
	_mix_surround(3,.175*environment.x*scale,dt)
	_mix_surround(4,.25*mountain*scale,dt)

func _mix_surround(i:int,gain:float,dt:float)->void:
	var p:=surrounds[i]
	if not p.stream:return
	var volume:=lerpf(db_to_linear(p.volume_db),gain,1.-exp(-dt*2.7))
	p.volume_db=linear_to_db(maxf(.0001,volume))
	if gain>.001 and not p.playing:p.play()
	elif volume<.0009 and gain<=.001 and p.playing:p.stop()

func _space(car,listener:Vector3)->void:
	# Several near-field probes catch littoral creeks and forest pools even
	# while the listener is still on dry gravel. Do not query or wake rut pages.
	var world=car.track
	var p:=Vector2(listener.x,listener.z)
	var grove:=0.
	var wet:=0.
	for ray in [Vector2.ZERO,Vector2.UP,Vector2.LEFT,Vector2.DOWN,Vector2.RIGHT]:
		world.base_material(p+ray*17.,_air)
		wet+=smoothstep(.002,.124,_air.water)*.25
		if _air.ground in [Ground.GRASS,Ground.DEW,Ground.LOAM,Ground.DIRT]:grove+=.19
	var industry:=0.
	var forest:=0.
	var lake:=0.
	var bore:=0.
	if world.has_method("location"):
		bore=1. if is_finite(world.structures.overhead(p)) else 0.
		# The engine is the source. Keep a little return when an external
		# camera is just outside but the car has entered the workshop.
		if "yards" in world and world.yards and world.yards.courts:
			var rooms=world.yards.courts
			var dry:float=rooms.enclosure(listener)*.65+rooms.enclosure(car.pos)*.35
			bore=maxf(bore,dry*.73)
		for a in world.areas:
			var d:=p.distance_to(a.point)
			match a.id:
				"factory":industry=1.-smoothstep(185.,740.,d)
				"grove","fen":forest=maxf(forest,1.-smoothstep(390.,1000.,d))
				"lake":lake=1.-smoothstep(340.,740.,d)
	environment=Vector4(clampf(.16+.48*grove+.76*forest-industry*.43,0.,1.),
		industry,clampf(wet+lake*.47,0.,1.),bore)
	mountain=smoothstep(95.,238.,listener.y)

func _layer(i:int,id:int,gain:float,rate:float)->void:
	var k:=i*N+id
	gains[k]=maxf(gains[k],gain)
	rates[k]=clampf(rate,.51,1.58)

func _emit(w:Wheel,at:Vector3,level:float,doppler:float,dt:float,mono:bool,cabin:float)->void:
	var s:=w.patch
	var force:=clampf(w.normal/w.rest,0.,1.83)
	if force<.001:return
	var v:=sqrt(w.hub_speed*w.hub_speed+w.sideways*w.sideways)
	var scrub:=sqrt(w.slip_speed*w.slip_speed+w.sideways*w.sideways)
	var tread:=absf(w.rolling_speed)
	var drag:=smoothstep(.15,8.,scrub)
	var turn:=minf(1.,tread/38.)
	var velocity:=clampf(pow(maxf(0.,v-.12)/27.,.74),0.,1.3)
	var cut:=smoothstep(.006,.185,w.sunk+.32*s.rut)
	var flood:=smoothstep(.001,.12,s.water)*sqrt(s.coverage)
	var loading:=level*sqrt(force)
	var rate:=(.727+.36*turn+.174*smoothstep(0.,45.,v)-.041*(force-1.)-.126*cut+.021*w.index)*doppler
	var rolling:=velocity*loading*(1.-flood*.64)*(1.+.42*cut-.145*s.packed)
	var b:=s.mix if s.primary!=s.secondary else 0.
	for j in 2:
		var id:=s.primary if j==0 else s.secondary
		var share:=1.-b if j==0 else b
		if share<=.001:continue
		_layer(w.index,id,rolling*GAINS[id]*sqrt(share),rate*PITCH[id])
	var spray_power:=maxf(velocity,minf(1.,tread/29.)*.66)*(1.+minf(.15,s.flow.length()*.072))
	if s.water>.0003:
		_layer(w.index,Ground.WATER,GAINS[Ground.WATER]*loading*spray_power*pow(flood,.39),rate*(.92+.19*turn))
	# A tyre can be almost stationary in world space with the rear axle
	# spinning at the limiter. Use tread speed, not chassis speed, here.
	if s.yielding>.01 and drag>.0:
		var mud:=clampf(s.clay+s.wet*.29,0.,1.)
		var churn:=loading*drag*s.yielding*(.153+.054*cut+.032*minf(1.,w.wedge*8.))
		var pitch:=(.76+.49*smoothstep(.15,37.,scrub)-cut*.095)*doppler
		_layer(w.index,13,churn*sqrt(1.-mud),pitch)
		_layer(w.index,15,churn*sqrt(mud),pitch)
	var after:=maxf(.0,w.water_film-.10*float(s.ground==Ground.WET))
	_layer(w.index,14,spray_power*loading*after*(.078+.057*flood),1.04*rate)
	var carried:=w.loose_film*(1.-s.yielding)
	_layer(w.index,16,velocity*loading*carried*.074,.917*rate)
	# Poisson process in swept distance, accelerated by shearing. Suppress
	# at rest and in the air. Variants reflect different panel resonances.
	var stone:=_weight(s,Ground.GRAVEL)+_weight(s,Ground.DIRT)*.27
	var clay:=minf(1.,s.clay+_weight(s,Ground.LOAM)*.54)
	if w.trail_kind in [Ground.MUD,Ground.BOG,Ground.LOAM]:clay+=carried*.30
	else:stone+=carried*.22
	var rz:=clampf((tread-.25)/12.,0.,1.)*minf(1.,force)*(.24+.54*turn+.48*drag)
	release[w.index]-=dt*rz*(stone*3.47+clay*(2.45+cut*1.6))
	if release[w.index]>0.:return
	release[w.index]=.08-log(maxf(.0001,seeds.randf()))
	var splat:=seeds.randf()*(clay+stone)<clay
	var variant:=seeds.randi_range(0,5)
	var pop:=impacts[_event]
	_event=(_event+1)%IMPACT
	pop.stream=bank[(26 if splat else 20)+variant]
	pop.global_position=at+Vector3.UP*w.radius
	pop.panning_strength=.0 if mono else .68
	# Chassis-borne impacts carry better into the cabin than airborne hiss.
	var amp:=loading*seeds.randf_range(.078,.209)*(.38+.72*rz)*lerpf(1.,1.64,cabin)
	pop.volume_db=linear_to_db(maxf(.0001,amp))
	pop.pitch_scale=seeds.randf_range(.815,1.237)*doppler*(1.-.086*cut)
	pop.play()
	if splat:taps.y+=1
	else:taps.x+=1

func _refresh(i:int,at:Vector3,dt:float,mono:bool)->void:
	# Dynamic voice assignment is local to each tyre. Fade obsolete layers
	# while crossing a sub-metre seam at speed. Free silent voices entirely.
	var start:=i*ARCH
	var end:=start+ARCH
	for id in range(N):
		var k:=i*N+id
		if gains[k]<.0011:continue
		var destination:=start
		var quiet:=INF
		for j in range(start,end):
			if slots[j]==k:
				destination=-1
				break
			if slots[j]<0:
				destination=j
				quiet=0.
			elif maxf(gains[slots[j]],levels[j])<quiet:
				destination=j
				quiet=maxf(gains[slots[j]],levels[j])
		if destination<0 or quiet>=gains[k]:continue
		var p:=contacts[destination]
		p.stream=bank[id]
		p.global_position=at
		p.pitch_scale=rates[k]
		p.volume_db=-76.
		p.play(seeds.randf_range(.02,3.98))
		levels[destination]=0.
		slots[destination]=k
	var up:=1.-exp(-dt*38.)
	var down:=1.-exp(-dt*18.)
	var slew:=1.-exp(-dt*13.)
	for j in range(start,end):
		var k:=slots[j]
		if k<0:continue
		var p:=contacts[j]
		levels[j]=lerpf(levels[j],gains[k],up if levels[j]<gains[k] else down)
		if levels[j]<.00077 and gains[k]<.00077:
			p.stop()
			slots[j]=-1
			levels[j]=0.
			continue
		p.global_position=at
		p.panning_strength=0. if mono else .73
		p.pitch_scale=lerpf(p.pitch_scale,rates[k],slew)
		p.volume_db=linear_to_db(maxf(.0001,levels[j]))
