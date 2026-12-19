extends Node3D
## Entirely local scenery. No session car, collider, AI, minimap marker or
## input/camera takeover. Only the Journey owns progression and the clock.
const Trail=preload("res://scripts/roam/echo_trail.gd")
const Assets=preload("res://assets/native_assets.gd")
const Column=preload("res://scripts/roam/echo_column.gdshader")
const ICE:=Color("65fff4")
const AMBER:=Color("ff722b")
const SPAN:=7.4
const BITS:=62

var receiver:Node3D
var pulse:StandardMaterial3D
var ping:AudioStreamPlayer3D
var drone:AudioStreamPlayer3D
var scene:Node3D
var disc:Node3D
var rotor:Node3D
var iris:Node3D
var shaft:MeshInstance3D
var rays:ShaderMaterial
var glow:OmniLight3D
var lift:Node3D
var debris:MultiMesh
var reflection:Node3D
var display_key:=""
var vehicle_instance:=0
var clip_time:=-1.
var previous_ping:=-1
var near_since:=-1.
var next_model:=""
var waiting:=false
var active:=false

static func _metal(hex:String,gloss:=.34,emission:=0.)->StandardMaterial3D:
	var finish:=StandardMaterial3D.new()
	finish.albedo_color=Color(hex)
	finish.metallic=.63 if emission==0. else .08
	finish.roughness=gloss
	if emission>0.:
		finish.emission_enabled=true
		finish.emission=finish.albedo_color
		finish.emission_energy_multiplier=emission
	return finish

static func _part(parent:Node3D,mesh:Mesh,finish:Material,at:Vector3)->MeshInstance3D:
	var mi:=MeshInstance3D.new()
	mi.mesh=mesh
	mi.material_override=finish
	mi.position=at
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _box(parent:Node3D,size:Vector3,at:Vector3,finish:Material)->MeshInstance3D:
	var box:=BoxMesh.new()
	box.size=size
	return _part(parent,box,finish,at)

static func _panel(parent:Node3D,upper:float,lower:float,h:float,y:float,finish:Material)->MeshInstance3D:
	var hull:=CylinderMesh.new()
	hull.radial_segments=80
	hull.rings=1
	hull.top_radius=upper
	hull.bottom_radius=lower
	hull.height=h
	return _part(parent,hull,finish,Vector3.UP*y)

static func _ring(parent:Node3D,radius:float,width:float,y:float,finish:Material)->void:
	var ring:=TorusMesh.new()
	ring.rings=96
	ring.ring_segments=8
	ring.inner_radius=radius-width
	ring.outer_radius=radius+width
	_part(parent,ring,finish,Vector3.UP*y)

static func _instances(parent:Node3D,mesh:Mesh,n:int,finish:Material)->MultiMesh:
	var group:=MultiMeshInstance3D.new()
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=mesh
	batch.instance_count=n
	group.multimesh=batch
	group.material_override=finish
	group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(group)
	return batch

static func _array(parent:Node3D,n:int,radius:float,y:float,size:Vector3,finish:Material,slope:=0.)->void:
	var strip:=BoxMesh.new()
	strip.size=size
	var batch:=_instances(parent,strip,n,finish)
	for i in n:
		var basis:=Basis(Vector3.UP,TAU*i/n)
		batch.set_instance_transform(i,Transform3D(basis*Basis(Vector3.RIGHT,slope),basis.z*radius+Vector3.UP*y))

# Both sounds use the existing ambience bus, volume controls and listener.
# The same three notes are heard first at the entrance and again at the end.
static func _voice(parent:Node3D,bus:StringName,loop:bool)->AudioStreamPlayer3D:
	var source:=AudioStreamPlayer3D.new()
	var wave:=AudioStreamWAV.new()
	var pcm:=PackedByteArray()
	var n:=11025 if loop else 2048
	pcm.resize(2*n)
	for i in n:
		var t:=TAU*i/11025.
		var sample:float
		if loop:
			sample=(sin(55.*t+.46*sin(2.*t))*.34+sin(82.*t)*.18+sin(110.*t+.36*sin(t))*.14+sin(164.*t)*.09+sin(221.*t)*.045)*(.81+.19*cos(3.*t))
		else:
			sample=(sin(734.*t)+.19*sin(1468.*t))*.41*smoothstep(0.,120.,i)*pow(1.-float(i)/n,1.8)
		pcm.encode_s16(2*i,roundi(sample*32760.))
	wave.mix_rate=11025
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.data=pcm
	if loop:
		wave.loop_end=n
		wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
	source.bus=bus
	source.stream=wave
	source.unit_size=8. if loop else 8.5
	source.max_distance=42. if loop else 32.
	source.volume_db=-12. if loop else -13.
	parent.add_child(source)
	source.position.y=3. if loop else 1.24
	return source

func _receiver(view)->void:
	receiver=Node3D.new()
	add_child(receiver)
	var at:=Trail.BEACON
	receiver.position=Vector3(at.x,view.field.field_height(at),at.y)
	receiver.rotation=Vector3(.09,.64,-.08)
	var iron:=_metal("534539",.72)
	var case:=_metal("b48753",.59)
	var band:=_metal("242b2c")
	pulse=_metal("ffba47",.3,.1)
	_panel(receiver,.062,.088,1.69,.55,iron)
	_box(receiver,Vector3(.32,.43,.21),Vector3(0.,1.02,0.),case)
	_box(receiver,Vector3(.35,.03,.24),Vector3(0.,1.25,0.),band)
	_panel(receiver,.068,.075,.12,1.32,pulse)
	_panel(receiver,.079,.079,.027,1.395,band)
	_box(receiver,Vector3(.014,.56,.014),Vector3(.12,1.54,0.),band)
	for i in 4:
		_box(receiver,Vector3(.21,.02,.025),Vector3(0.,.92+i*.05,.105),band)
	ping=_voice(receiver,view.native_audio.bus_names.ambientVolume,false)

func _build(view)->void:
	scene=Node3D.new()
	add_child(scene)
	var at:=Trail.CLEARING
	scene.position=Vector3(at.x,view.field.field_height(at),at.y)
	scene.hide()
	disc=Node3D.new()
	scene.add_child(disc)
	rotor=Node3D.new()
	disc.add_child(rotor)
	iris=Node3D.new()
	disc.add_child(iris)
	var dark:=_metal("151e2e",.38)
	var steel:=_metal("647581",.29)
	var trim:=_metal("314356")
	var ceramic:=_metal("d6ded7",.38)
	var plasma:=_metal(ICE.to_html(false),.21,4.6)
	var amber:=_metal(AMBER.to_html(false),.32,3.8)
	# Recessed equator, stepped double shell and counter-rotating aperture.
	_panel(disc,2.1,7.63,1.17,1.47,steel)
	_panel(disc,7.63,7.92,.17,.80,ceramic)
	_panel(disc,7.7,7.7,.37,.53,dark)
	_panel(disc,7.93,7.47,.24,.24,steel)
	_panel(disc,7.47,3.04,1.00,-.38,trim)
	_panel(disc,3.05,2.82,.33,-1.03,dark)
	_panel(disc,2.82,1.91,.19,-1.27,steel)
	_panel(disc,1.91,1.29,.21,-1.44,dark)
	_panel(disc,1.24,1.09,.11,-1.57,plasma)
	_panel(disc,1.46,2.17,.54,2.28,trim)
	_panel(disc,.76,1.46,.22,2.66,dark)
	_ring(disc,7.71,.031,.41,plasma)
	_ring(disc,7.14,.043,.005,amber)
	_ring(disc,4.06,.067,-.68,steel)
	_ring(disc,2.86,.046,-1.13,plasma)
	_ring(disc,1.65,.03,-1.47,plasma)
	_array(rotor,64,7.71,.57,Vector3(.48,.12,.064),plasma)
	_array(rotor,48,5.63,-.31,Vector3(.47,.13,2.11),dark,-.22)
	_array(rotor,24,5.63,-.385,Vector3(.12,.068,1.45),steel,-.22)
	_array(rotor,12,6.53,-.196,Vector3(.76,.11,.21),plasma,-.22)
	_array(iris,36,3.59,-.84,Vector3(.24,.17,.93),dark,-.22)
	_array(iris,18,3.59,-.93,Vector3(.11,.08,.54),amber,-.22)
	_array(iris,12,2.21,-1.41,Vector3(.52,.13,.5),trim,-.2)
	_array(iris,6,2.21,-1.49,Vector3(.22,.04,.32),plasma,-.2)
	var cone:=CylinderMesh.new()
	cone.cap_top=false
	cone.cap_bottom=false
	cone.top_radius=1.1
	cone.bottom_radius=4.16
	cone.height=1.
	cone.radial_segments=56
	rays=ShaderMaterial.new()
	rays.shader=Column
	shaft=_part(scene,cone,rays,Vector3.ZERO)
	glow=OmniLight3D.new()
	glow.light_color=ICE
	glow.omni_range=10.4
	glow.omni_attenuation=1.26
	scene.add_child(glow)
	lift=Node3D.new()
	scene.add_child(lift)
	var stone:=SphereMesh.new()
	stone.radial_segments=5
	stone.rings=2
	debris=_instances(scene,stone,BITS,_metal("746d5d",.86))
	drone=_voice(scene,view.native_audio.bus_names.ambientVolume,true)

# Load just the race shell. Reusing the live rig would also copy the driver
# electronics, mirror viewports and wheel scripts into the clearing.
# Balance every asynchronous request, even if the driver turns around
# before the prop is built or changes cars at the approach.
func _finish_request()->PackedScene:
	if not waiting:return null
	waiting=false
	return ResourceLoader.load_threaded_get(next_model) as PackedScene

func _exit_tree()->void:
	_finish_request()

func _request(view)->void:
	var path:="res://assets/cars/%s-race.glb"%view.sim.player.spec.id
	if path==next_model:return
	_finish_request()
	next_model=path
	waiting=ResourceLoader.load_threaded_request(path,"PackedScene")==OK

func _shell(view)->void:
	var vehicle:int=view.sim.player.get_instance_id()
	if vehicle==vehicle_instance:return
	var id:=str(view.sim.player.spec.id)
	var tint:Color=view.app.paint_color(id)
	var key:=id+tint.to_html()
	if key==display_key:
		vehicle_instance=vehicle
		return
	var prefab:PackedScene
	if waiting:
		if ResourceLoader.load_threaded_get_status(next_model)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
		prefab=_finish_request()
	if not prefab:prefab=load(view._car_scene(view.sim.player)) as PackedScene
	if reflection:reflection.free()
	reflection=prefab.instantiate()
	lift.add_child(reflection)
	Assets.apply_source_visibility(reflection)
	var paint:=_metal(tint.to_html(false),.24)
	paint.metallic=.38
	paint.clearcoat_enabled=true
	var glass:=_metal("162433",.14)
	for part:MeshInstance3D in reflection.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		for surface in part.mesh.get_surface_count():
			var base:=part.get_active_material(surface)
			if not base:continue
			if base.resource_name=="exterior_paint":
				part.set_surface_override_material(surface,paint)
			elif base.resource_name=="glass":
				part.set_surface_override_material(surface,glass)
	vehicle_instance=vehicle
	display_key=key

func _animate(t:float)->void:
	if t==clip_time:return
	clip_time=t
	var approach:=smoothstep(0.,1.4,t)
	var charge:=smoothstep(.76,1.58,t)
	var pull:=smoothstep(1.48,4.71,t)
	var wave:=sin(t*1.25)
	var h:=SPAN+.22*wave+4.4*(1.-approach)
	disc.position.y=h
	disc.scale=Vector3.ONE*maxf(.001,approach)
	disc.rotation=Vector3(.026*sin(.87*t),.17*t,.027*cos(.76*t))
	rotor.rotation.y=-.68*t
	iris.rotation.y=1.44*t
	shaft.visible=charge>0.
	shaft.position.y=(h-2.04)*.5
	shaft.scale.y=h-1.08
	rays.set_shader_parameter("charge",charge)
	rays.set_shader_parameter("phase",t)
	glow.position.y=2.74+.8*wave
	glow.light_energy=charge*(4.4+.88*wave)
	lift.visible=t>1.17
	lift.scale=Vector3.ONE*maxf(.001,smoothstep(1.17,1.65,t))
	lift.position=Vector3(.31*pull*sin(.7*t),.47+pull*(2.19+.45*wave),.32*pull*cos(.7*t))
	lift.rotation=Vector3(.36*pull*sin(t*.71),-.46+.59*t,.78*pull*sin(.91*t))
	for i in BITS:
		var cycle:=fposmod(t*(.21+.04*sin(i*1.63))+i*.618,1.)
		var theta:=i*2.39+cycle*3.4+.31*t
		var r:=(3.47+.71*sin(13.*i))*(1.-.73*cycle)
		var s:=maxf(.0001,charge*(.076+.037*cos(i*4.))*sin(PI*cycle))
		var pos:=Vector3(sin(theta)*r,.13+(h-1.7)*cycle,cos(theta)*r)
		var spin:=Basis(Vector3(.5,.71,.3).normalized(),i+3.*t).scaled(Vector3(s,s*.7,s*1.52))
		debris.set_instance_transform(i,Transform3D(spin,pos))
	drone.pitch_scale=.64+.37*charge+.053*wave+.14*exp(-pow((t-1.77)*2.,2.))
	drone.volume_db=-18.+6.*charge

func _signal(t:float)->void:
	var phase:=fposmod(t,4.2)
	var beat:=floori(phase/.274)
	var on:=beat<3 and fposmod(phase,.274)<.139
	pulse.emission_energy_multiplier=4.2 if on else 0.
	if on and beat!=previous_ping:
		ping.pitch_scale=[1.,1.2599,1.4983][beat]
		ping.play()
	previous_ping=beat

func present(view)->void:
	if not view.sim.journey or not view.native_audio:return
	var p:=Vector2(view.sim.player.pos.x,view.sim.player.pos.z)
	var entry:=p.distance_squared_to(Trail.BEACON)
	var dist:=p.distance_squared_to(Trail.CLEARING)
	if entry>72.*72. and dist>108.*108. and not active:return
	var state:Trail=view.sim.journey.echo
	active=entry<=72.*72. or dist<=108.*108.
	if not receiver and entry<72.*72.:_receiver(view)
	var bus:StringName=view.native_audio.bus_names.ambientVolume
	if receiver:
		receiver.visible=entry<72.*72.
		if ping.bus!=bus:ping.bus=bus
		if entry<21.*21.:
			var now:=float(view.sim.journey.records.seconds)
			if near_since<0.:near_since=now
			_signal(now-near_since)
		else:
			near_since=-1.
			previous_ping=-1
			pulse.emission_energy_multiplier=0.
	if dist<108.*108.:_request(view)
	if not scene and dist<68.*68.:_build(view)
	if not scene:return
	if dist<68.*68.:_shell(view)
	scene.visible=state.age>=0. and dist<62.*62.
	if not scene.visible:
		if drone.playing:drone.stop()
		clip_time=-1.
		return
	if drone.bus!=bus:drone.bus=bus
	if not drone.playing:drone.play()
	_animate(state.age)

func _process(_delta:float)->void:
	if not active:return
	var audio=get_parent().native_audio
	var paused:bool=not is_instance_valid(audio) or audio.paused or audio._focus_suspended
	if ping and ping.stream_paused!=paused:ping.stream_paused=paused
	if drone and drone.stream_paused!=paused:drone.stream_paused=paused
