extends RefCounted
## Low beams in the sprung frame. The player's switch always has priority.
## Only the road presentation consumes this, never the driving or lobby state.
const Profile=preload("res://scripts/presentation/render_profile.gd")
static var pattern:ImageTexture
const SPREAD:=19.5
const DIP:=.110

static func available(grade:String)->bool:
	return Profile.forward() and not Profile.matched() and Profile.enabled("lenses",grade in ["high","cinematic"])

static func cutoff()->ImageTexture:
	if pattern:return pattern
	# Light projectors use the sRGB decal atlas. Shape in linear energy,
	# encode once and keep the skirt continuous across mip levels.
	const N:=128
	var pixels:=PackedByteArray()
	pixels.resize(N*N*4)
	for row in N:
		var y:=(row+.5)*(2./N)-1.
		for col in N:
			var x:=(col+.5)*(2./N)-1.
			# Raise the shoulder on the verge; keep the oncoming lane dark.
			var edge:=-.245-.063*smoothstep(-.04,.36,x)
			var above:=smoothstep(edge-.032,edge+.036,y)
			var core:=exp(-x*x*4.55-(y+.139)*(y+.139)*28.)
			var spill:=exp(-1.22*x*x-3.1*y*y)
			var f:=(1.-smoothstep(.77,1.,x*x+y*y))*above*(.61*core+.39*spill)
			var k:=(row*N+col)*4
			var intensity:=roundi(255.*(12.92*f if f<.0031308 else 1.055*pow(f,1./2.4)-.055))
			pixels[k]=intensity
			pixels[k+1]=intensity
			pixels[k+2]=intensity
			pixels[k+3]=255
	var image:=Image.create_from_data(N,N,false,Image.FORMAT_RGBA8,pixels)
	image.generate_mipmaps()
	pattern=ImageTexture.create_from_image(image)
	return pattern

static func driver(light:SpotLight3D,grade:String,preview:bool)->void:
	if preview:return
	var shaped:=available(grade)
	light.shadow_enabled=grade!="low"
	light.light_projector=cutoff() if shaped else null
	light.spot_angle=SPREAD if shaped else 20.5
	light.spot_angle_attenuation=.43 if shaped else .52
	light.light_energy=21.4 if shaped else 12.6
	light.light_volumetric_fog_energy=.26 if shaped else 1.
	light.light_indirect_energy=0. if shaped else 1.

# Opponents carry one blended pool on the pavement. For nearby vehicles
# the closest beams get a shadow atlas slot. The two main headlamps never
# compete for that budget. Remote switches aren't part of the old protocol;
# their automatic cover lights follow the surveyed roof on this client.
var force:=Profile.enabled("pack",false)
var _lit:Array[Dictionary]=[]
var _active:=false
var _grade:=""
var _shadows:=0
var _ready:=false
var _last_count:=-1
var _revision:=-1

func _fixture(rig:Node3D,length_m:float)->SpotLight3D:
	var lamp:=SpotLight3D.new()
	lamp.name="RoadBeam"
	lamp.light_color=Color("f7f5ef")
	lamp.spot_angle=19.
	lamp.spot_range=36.
	lamp.light_energy=0.
	lamp.spot_attenuation=.89
	lamp.spot_angle_attenuation=.95
	lamp.light_specular=.46
	lamp.light_indirect_energy=0.
	lamp.light_volumetric_fog_energy=.15
	lamp.shadow_bias=.046
	lamp.shadow_normal_bias=.58
	lamp.shadow_blur=1.09
	lamp.shadow_opacity=0.
	lamp.layers=3
	lamp.visible=false
	lamp.position=Vector3(0.,.66,.5*length_m+.083)
	lamp.basis=Basis.looking_at(Vector3(0.,-.255,1.).normalized())
	rig.add_child(lamp)
	return lamp

func advance(states:Array,cars:Array,owner:int,grade:String,dt:float)->void:
	if grade!=_grade or states.size()!=_last_count or _revision!=Profile.generation:
		_revision=Profile.generation
		_grade=grade
		_last_count=states.size()
		_active=states.size()>1 and available(grade)
		_shadows=2 if grade=="cinematic" else 1
		_ready=false
		if not _active:
			for state in states:
				if state.has("road_beam"):state.road_beam.hide()
	if not _active or owner<0 or owner>=cars.size() or cars.size()!=states.size():return
	if not (force or cars[owner].track.mode=="roam"):return
	_lit.clear()
	var origin:Vector3=cars[owner].pos
	for i in states.size():
		if i==owner:continue
		var state:Dictionary=states[i]
		var car=cars[i]
		if car.ghost and not car.online_driver:continue
		if not state.has("road_beam"):state.road_beam=_fixture(state.model,car.spec.body.L)
		var beam:SpotLight3D=state.road_beam
		var distance:=origin.distance_to(car.pos)
		var w:=1.-smoothstep(42.,84.,distance)
		if w>.001 and not force:
			var p:=Vector2(car.pos.x,car.pos.z)
			if not is_finite(car.track.structures.overhead(p)):w=0.
		var target:=9.6*w
		if not _ready or state.get("placement_changed",false):
			beam.light_energy=target
		elif dt>0.:
			beam.light_energy=lerpf(beam.light_energy,target,1.-exp(-dt*8.))
		beam.visible=beam.light_energy>.017
		if beam.visible:
			var priority:float=distance-(4. if beam.shadow_enabled else 0.)
			state.beam_rank=priority
			_lit.append(state)
		elif beam.shadow_enabled:
			beam.shadow_enabled=false
			beam.shadow_opacity=0.
	_ready=true
	if _lit.is_empty():return
	_lit.sort_custom(_nearer)
	for i in _lit.size():
		var lamp:SpotLight3D=_lit[i].road_beam
		var level:float=1.-smoothstep(17.,31.,_lit[i].beam_rank) if i<_shadows else 0.
		lamp.shadow_opacity=move_toward(lamp.shadow_opacity,level,dt*4.)
		lamp.shadow_enabled=lamp.shadow_opacity>.002

static func _nearer(a:Dictionary,b:Dictionary)->bool:
	return a.beam_rank<b.beam_rank
