extends Node3D
## Two local sound sources, plus one short readout relay. No per-machine
## processors. The ambient bus, listener, focus handling and pause are shared.
const Ground=preload("res://scripts/roam/ground.gd")
const Bays=preload("res://scripts/roam/work_bays.gd")
const FONT=preload("res://assets/fonts/GolosText.ttf")
const TYPES:=["read","screen","motor","start","winch"]
var ore:=preload("res://scripts/roam/ore_train.gd").new()
var waves:Dictionary={}
var recorders:Array[Label3D]=[]
var gauge:=Vector2.INF
var reading:=Ground.Patch.new()
var sample_in:=.0
var relays:Array[Label3D]=[]
var weigh_bell:=Vector3.INF
var voices:Array[AudioStreamPlayer3D]=[]
var emitters:Array[Dictionary]=[]
var signal_player:AudioStreamPlayer3D
var starter:Array[MeshInstance3D]=[]
var wheel_light:StandardMaterial3D
var go:StandardMaterial3D
var cue:=0
var last_lamp:=-2
var chime:=0
var refresh:=0.
var last_point:=Vector3.INF
var pause_sound:=false

static func sound(parent,bus:StringName,repeating=true)->AudioStreamPlayer3D:
	var voice:=AudioStreamPlayer3D.new()
	voice.bus=bus
	voice.max_distance=42. if repeating else 21.
	voice.unit_size=8. if repeating else 6.
	voice.volume_db=-17. if repeating else -11.
	voice.max_db=-9.
	voice.attenuation_filter_cutoff_hz=4500.
	parent.add_child(voice)
	return voice

static func lens(colour:String)->StandardMaterial3D:
	var surface:=StandardMaterial3D.new()
	surface.albedo_color=Color(colour)
	surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.emission_enabled=true
	surface.emission=Color(colour)
	surface.emission_energy_multiplier=1.36
	return surface

func starter_lamps(point:Vector3,angle:float,horizontal:bool):
	if starter.is_empty():
		wheel_light=lens("fc5324")
		go=lens("50ee97")
	var shape:=SphereMesh.new()
	shape.radius=.284
	shape.height=.568
	shape.radial_segments=16
	shape.rings=6
	for i in range(-1,2):
		var head:=MeshInstance3D.new()
		head.mesh=shape
		head.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.visibility_range_end=90.
		head.position=point+(Vector3(i*.96,0,0).rotated(Vector3.UP,-angle) if horizontal else Vector3(0,-i*.866,0))
		head.rotation.y=-angle
		head.scale=Vector3(1.,1.,.207)
		head.hide()
		add_child(head)
		starter.append(head)

func signals(lane,silent:bool):
	if starter.is_empty():return
	if last_lamp!=lane.lamp:
		last_lamp=lane.lamp
		for i in starter.size():
			var head:=starter[i]
			head.material_override=go if last_lamp==4 else wheel_light
			head.visible=last_lamp==-1 or i%3<last_lamp
	if cue!=lane.cue:
		cue=lane.cue
		if not silent:
			signal_player.position=starter[1].position
			signal_player.stream=waves.start
			signal_player.play()

func build(view)->bool:
	name="WorksEquipment"
	var bank:=FileAccess.open("res://assets/blackstone/works_sfx.bsv",FileAccess.READ)
	if not bank or bank.get_buffer(4).get_string_from_ascii()!="BVS1":return false
	for id in TYPES:
		var count:=bank.get_32()
		if count<=0 or count>300000:return false
		var wave:=AudioStreamWAV.new()
		wave.format=AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate=24000
		wave.data=bank.get_buffer(count)
		if id not in ["read","start"]:
			wave.loop_end=count/2
			wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
		waves[id]=wave
	var bus:StringName=view.native_audio.bus_names.ambientVolume
	signal_player=sound(self,bus,false)
	for i in 2:voices.append(sound(self,bus))
	for row in view.field.yards.courts.plan.works:
		var point:=Vector3(row[1],row[2],row[3])
		match row[0]:
			"belt":
				ore.mount(self,view.terrain,point,Vector3(row[4],row[5],row[6]),row[7])
			"tree","post":
				starter_lamps(point,row[4],row[0]=="tree")
			"weigh_bell":
				weigh_bell=point
			"staff":
				gauge=Vector2(point.x,point.z)
			"repeat","depth":
				var board:=Label3D.new()
				board.font=FONT
				board.font_size=75
				board.pixel_size=row[5] if row.size()>5 else .005
				board.outline_size=0
				board.shaded=false
				board.double_sided=false
				board.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				board.position=point
				board.rotation.y=-row[4]
				board.modulate=Color("f7c861")
				board.text="0 КГ"
				board.visibility_range_end=73.
				board.visibility_range_end_margin=6.
				add_child(board)
				if row[0]=="depth":
					board.pixel_size=.0073
					board.text=""
					recorders.append(board)
				else:
					relays.append(board)
			"motor","screen","winch":
				emitters.append({"position":point,"kind":row[0]})
	return true

func _locate(p:Vector3):
	# A 4 m silent rim lets us put the motor back without a volume jump.
	var a:=-1
	var b:=-1
	var nearest:=46.*46.
	var next:=nearest
	for i in emitters.size():
		var d:=p.distance_squared_to(emitters[i].position)
		if d<nearest:
			b=a
			next=nearest
			a=i
			nearest=d
		elif d<next:
			b=i
			next=d
	for j in voices.size():
		var id:=a if j==0 else b
		var voice:=voices[j]
		if id<0:
			if voice.playing:voice.stop()
			continue
		var item:=emitters[id]
		var wave:AudioStreamWAV=waves[item.kind]
		if voice.position==item.position and voice.playing:continue
		voice.position=item.position
		voice.stream=wave
		voice.play(fposmod(Time.get_ticks_msec()*.001,wave.get_length()))

func gauge_depth(field,p:Vector3,dt:float):
	if recorders.is_empty() or not gauge.is_finite():return
	if Vector2(p.x,p.z).distance_squared_to(gauge)>10201.:
		sample_in=.0
		return
	sample_in-=dt
	if sample_in>.0:return
	sample_in=.114
	# Same bed, ruts and local surface as the wheels. This reads a patch
	# without advancing the water solve or moving its local simulation.
	field.sample(gauge,reading)
	var label:="%d ММ" % maxi(0,roundi(reading.water*1000.))
	for meter in recorders:
		if meter.text!=label:meter.text=label

func tick(view,dt:float):
	gauge_depth(view.field,view.camera.global_position,dt)
	ore.advance(view.camera.global_position,dt)
	var a=view.native_audio
	if not a:return
	var bus:StringName=a.bus_names.ambientVolume
	var silent:bool=a.paused or a._focus_suspended or a.settings.master<=.00001
	if signal_player.bus!=bus:
		signal_player.bus=bus
		for voice in voices:voice.bus=bus
	if silent!=pause_sound:
		pause_sound=silent
		set_quiet(silent)
	var p:Vector3=view.camera.global_position
	refresh-=dt
	if not silent and (refresh<=0. or p.distance_squared_to(last_point)>196.):
		last_point=p
		refresh=.208
		_locate(p)
	var desk=view.sim.bays
	signals(desk.lane,silent)
	if not relays.is_empty() and (relays[0].position.distance_squared_to(p)<8100. or relays[-1].position.distance_squared_to(p)<8100.):
		var output:String=desk.display
		if output=="":
			output="ЗАНЯТО" if Bays.occupied(desk.stops.scale,view.sim) else "0 КГ"
		for item in relays:
			if item.text==output:continue
			item.text=output
			item.modulate=Color("93efc1") if not desk.receipt.is_empty() else Color("f7c861")
	if chime!=desk.chime:
		chime=desk.chime
		if not silent and not relays.is_empty():
			signal_player.position=weigh_bell if weigh_bell.is_finite() else relays[0].position
			signal_player.stream=waves.read
			signal_player.play()

func set_quiet(quiet:bool):
	for voice in voices:voice.stream_paused=quiet
	if signal_player:signal_player.stream_paused=quiet
