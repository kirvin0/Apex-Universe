extends RefCounted
## Pure presentation. No simulation objects, collisions or player/car lists
## are touched here. Pool by stable network id, never by roster position.
const Art=preload("res://scripts/roam/civil_art.gd")
const Labels=preload("res://scripts/roam/civil_art_labels.gd")
const PALETTE:=[
	Color("e4e6e3"),Color("353b43"),Color("828789"),Color("a82f27"),
	Color("d2cabe"),Color("325378"),Color("4a505b"),Color("225955"),
	Color("bfcad2"),Color("e29630"),Color("672e38"),Color("6b7b68"),
	Color("767984"),Color("b7b7ad"),Color("467686"),Color("282932")]
const WORK:=[Color("e8e7e2"),Color("c4ccce"),Color("265d7e"),Color("bf5326"),
	Color("dfdcd2"),Color("d89b37"),Color("316758"),Color("495263")]

class Slot:
	var node:=MeshInstance3D.new()
	var id:=0
	var seed:=0
	var level:=-1
	var kind:=-1
	var stamp:=0
	var phase:=0.
	var last_lights:=-1
	var lean:=Vector2.ZERO
	var sampled:=-1.
	var facing:=Vector2.ZERO
	var tilt:=Vector2.ZERO
	var tilt_rate:=Vector2.ZERO
	var turn:=0.
	var span:=0.

var sound:=preload("res://scripts/roam/civil_audio.gd").new()
var bank:Array[ArrayMesh]=[]
var root:Node3D
var spare:Array[Slot]=[]
var active:Dictionary={}
var warm:Array[Slot]=[]
var shown:=0
var voices:=0
var tick:=0
var paused:=false
var paint:ShaderMaterial
var glazing:ShaderMaterial
var visibility:=1.
var trial:=false
var pressure:=.0

func _reserve()->Slot:
	var slot:=Slot.new()
	slot.node.hide()
	slot.node.extra_cull_margin=.32
	slot.node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(slot.node)
	return slot

func prepare(view)->void:
	if is_instance_valid(root):return
	root=Node3D.new()
	root.name="CivilTraffic"
	view.add_child(root)
	var body:=ShaderMaterial.new()
	body.shader=preload("res://scripts/roam/civil_art.gdshader")
	body.set_shader_parameter("typography",Labels.texture())
	var glass:=ShaderMaterial.new()
	paint=body
	glazing=glass
	glass.shader=preload("res://scripts/roam/civil_art_glass.gdshader")
	var shop:=Art.new()
	for kind in 8:
		for level in 3:bank.append(shop.build(kind,level,body,glass))
	for i in 64:spare.append(_reserve())
	sound.prepare(root)

func prime(view)->void:
	if not warm.is_empty() or bank.is_empty():return
	for level in 3:
		var slot:=spare.pop_back() as Slot if not spare.is_empty() else _reserve()
		warm.append(slot)
		_dress(slot,6,137+level,level)
		slot.node.global_transform=view.camera.global_transform*Transform3D(Basis.IDENTITY,Vector3((level-1)*3.,-1.,-12.))
		slot.node.show()

func unprime()->void:
	for slot in warm:
		slot.node.hide()
		slot.level=-1
		spare.append(slot)
	warm.clear()

static func finish(kind:int,seed_value:int)->Vector4:
	var code:=absi(hash(Vector2i(kind,seed_value)))
	var tones:Array=WORK if kind>=6 else PALETTE
	var tint:Color=tones[(code>>6)%tones.size()]
	return Vector4(tint.r,tint.g,tint.b,100000+code%900000)

static func lamps(bits:int,age:float)->int:
	# Both sides of the hazard switch use the same authoritative trip clock.
	return bits if fposmod(age,.714)<.378 else bits&~6

static func detail(distance2:float,level:int)->int:
	if distance2<(1849. if level==0 else 1156.):return 0
	if distance2<(18225. if level==1 else 13225.):return 1
	return 2

func _dress(slot:Slot,kind:int,key:int,level:int)->void:
	slot.kind=kind
	slot.seed=key
	slot.level=level
	slot.last_lights=-1
	slot.node.mesh=bank[3*kind+level]
	slot.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slot.node.set_instance_shader_parameter(&"finish",finish(kind,key))
	if level==2:slot.node.set_instance_shader_parameter(&"spring",Vector4.ZERO)

func _present(car:Dictionary,distance2:float,dt:float,offset:float)->void:
	var slot:Slot=active.get(car.id)
	if not slot or slot.seed!=car.seed or slot.kind!=car.kind:
		if not slot:slot=spare.pop_back() if not spare.is_empty() else _reserve()
		slot.id=car.id
		slot.level=-1
		slot.phase=fposmod(car.seed*.073,TAU)
		slot.lean=Vector2.ZERO
		slot.sampled=-1.
		active[car.id]=slot
	slot.stamp=tick
	var lod:=detail(distance2*(1.+pressure*.78 if distance2>4900. else 1.),slot.level)
	if lod!=slot.level:_dress(slot,car.kind,car.seed,lod)
	var dir:Vector2=car.dir
	var tilt:=Vector2(car.pitch,car.roll)
	var at:Vector3=car.pos
	# The player's carrier blends from the previous tick. vel is the actual
	# displacement over the latest route sample, including lane changes.
	# Only sparse cars need to coast beyond that sample. Guest poses have
	# their own relay clock and must never be extrapolated a second time.
	if car.has("update"):
		if slot.sampled!=car.update:
			slot.span=car.update-slot.sampled
			if slot.sampled>=0. and slot.span>.001 and slot.span<.25:
				slot.turn=clampf(slot.facing.angle_to(dir)/slot.span,-2.,2.)
				slot.tilt_rate=(tilt-slot.tilt)/slot.span
			else:
				slot.turn=0.
				slot.tilt_rate=Vector2.ZERO
			slot.facing=dir
			slot.tilt=tilt
			slot.sampled=car.update
		var t:=minf(.15,car.age-car.update+offset)
		if t!=0. and car.parked<=0.:
			var planar:Vector2=car.vel
			if slot.turn!=0.:
				# The last chord points halfway back along a bend.
				if t>0.:planar=planar.rotated(.5*slot.turn*(slot.span+t))
				dir=dir.rotated(slot.turn*t)
			tilt+=slot.tilt_rate*t
			at+=Vector3(planar.x,car.speed*sin(tilt.x),planar.y)*t
	else:slot.sampled=-1.
	var pose:=Basis(Vector3(-dir.y,0.,dir.x),Vector3.UP,Vector3(-dir.x,0.,-dir.y))
	slot.node.global_transform=Transform3D(pose*Basis.from_euler(Vector3(tilt.x,0.,tilt.y)),at)
	var v:float=car.speed
	var steer:float=car.steer
	slot.phase=fposmod(slot.phase+v*dt/Art.RADIUS[slot.kind],TAU)
	var lights:=lamps(car.lamps,car.age)
	if lod<2 or slot.last_lights!=lights:
		slot.node.set_instance_shader_parameter(&"motion",Vector4(slot.phase,steer,lights,car.damage))
		slot.last_lights=lights
	if lod<2:
		var dip:=clampf(car.accel*.0028,-.028,.017)
		var lean:=clampf(steer*v*v*.00094,-.035,.035)
		slot.lean=slot.lean.lerp(Vector2(dip,lean),1.-exp(-dt*9.))
		slot.node.set_instance_shader_parameter(&"spring",Vector4(slot.lean.x,slot.lean.y,0,0))
	if not slot.node.visible:slot.node.show()

func update(view,fleet:Array,dt:float,offset:=0.)->void:
	if not is_instance_valid(root):return
	# Timed events have a private clear road. Fade before the countdown
	# while the rest of the room continues to drive the very same traffic.
	# Off retires all leases. Bring the restarted fleet into view over
	# the same short interval on the host and the receiving clients.
	if fleet.is_empty():visibility=0.
	var target:=0. if trial or fleet.is_empty() else 1.
	if visibility!=target:
		visibility=move_toward(visibility,target,dt*1.6)
		paint.set_shader_parameter(&"presence",visibility)
		glazing.set_shader_parameter(&"presence",visibility)
	if visibility<=.0:fleet=[]
	tick+=1
	shown=0
	var camera:Camera3D=view.camera
	var eye:=camera.global_position
	# Horizon budget in projected height, independent of view direction.
	# Keep the rear hemisphere for the separate mirror frusta and quick
	# reversals. Large vehicles remain recognizable substantially farther.
	var reach:=.5/(tan(deg_to_rad(clampf(camera.fov,45.,85.)*.5))*.00185)
	var range2:=reach*reach
	for car:Dictionary in fleet:
		var at:Vector3=car.pos
		var distance2:=at.distance_squared_to(eye)
		var height:float=car.height
		var horizon:=range2*height*height
		if distance2>horizon and (distance2>horizon*1.41 or not active.has(car.id)):continue
		_present(car,distance2,dt,offset)
		if camera.is_position_in_frustum(at+Vector3.UP):shown+=1
	voices=0 if paused else sound.update(view,fleet,dt)
	if active.is_empty():return
	for id in active.keys():
		var slot:Slot=active[id]
		if slot.stamp==tick:continue
		slot.node.hide()
		active.erase(id)
		spare.append(slot)

func set_paused(on:bool)->void:
	paused=on
	if on:
		sound.stop()
		voices=0

func dispose()->void:
	shown=0
	voices=0
	paint=null
	glazing=null
	sound.dispose()
	if is_instance_valid(root):root.queue_free()
	root=null
	active.clear()
	spare.clear()
	warm.clear()
	bank.clear()
