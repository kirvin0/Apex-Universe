extends RefCounted
const Library=preload("res://scripts/roam/materials.gd")

static func environment(library:Library,quality:String)->Environment:
	var env:=Environment.new()
	var atmosphere:=ShaderMaterial.new()
	atmosphere.shader=preload("res://scripts/roam/valley_sky.gdshader")
	atmosphere.set_shader_parameter("sundome",library.daylight())
	var sky:=Sky.new()
	sky.process_mode=Sky.PROCESS_MODE_QUALITY
	sky.radiance_size=Sky.RADIANCE_SIZE_256 if quality=="cinematic" else Sky.RADIANCE_SIZE_128
	sky.sky_material=atmosphere
	env.sky=sky
	env.background_mode=Environment.BG_SKY
	env.background_energy_multiplier=1.03
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=.825
	env.ambient_light_color=Color("cadbec")
	env.ambient_light_energy=1.186
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.
	env.tonemap_white=4.2
	env.fog_enabled=true
	env.fog_density=.000119
	env.fog_aerial_perspective=.136
	env.fog_light_color=Color("9ab3cd")
	env.fog_light_energy=.733
	env.fog_sky_affect=.0
	env.fog_sun_scatter=.047
	return env

static func sun(light:DirectionalLight3D,quality:String):
	light.rotation_degrees=Vector3(-19.16,47,0)
	light.light_color=Color("ffe2b7")
	light.light_energy=1.34
	light.light_angular_distance=.53
	light.shadow_enabled=quality!="low"
	light.shadow_bias=.046
	light.shadow_normal_bias=.93
	light.directional_shadow_max_distance=145. if quality=="cinematic" else 105. if quality=="high" else 63.
	light.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality in ["high","cinematic"] else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_split_1=.073
	light.directional_shadow_split_2=.201
	light.directional_shadow_split_3=.49
	light.directional_shadow_blend_splits=true

# Adapt slowly to cover ahead. A change of viewing direction, one overhanging
# twig or a bright reflection cannot cause a frame-by-frame exposure pump.
# The same result is used by the main view and its mirrors, without a GPU
# readback, and never enters the tyre/steering calculation.
var field:=PackedByteArray()
var ev:=0.
var previous:=Vector2.INF

func _init():
	field=preload("res://scripts/roam/heightfield.gd").unpack("shelter",1024*1024)

func transmission(p:Vector2)->float:
	var x:=clampf(512.+.25*p.x,.0,1022.99)
	var z:=clampf(512.+.25*p.y,.0,1022.99)
	var i:=int(z)*1024+int(x)
	var dx:=x-int(x)
	var near:=lerpf(field[i],field[i+1],dx)
	var far:=lerpf(field[i+1024],field[i+1025],dx)
	return lerpf(near,far,z-int(z))*(1./255.)

func meter(camera:Camera3D,car,delta:float)->void:
	if field.size()!=1048576:return
	var p:=Vector2(car.pos.x,car.pos.z)
	var h:=Vector2(car.forward.x,car.forward.z)
	var eye:=-camera.global_basis.z
	var d:=Vector2(eye.x,eye.z).normalized()
	var ahead:=h.lerp(d,.26)
	var road:=transmission(p)*.28+transmission(p+ahead*13.)*.36
	road+=transmission(p+ahead*26.)*.24+transmission(p+ahead*49.)*.12
	var dusk:=smoothstep(.056,.973,road)
	var low:=smoothstep(.82,.99,eye.dot(Vector3(.691,.328,.645)))
	var request:=dusk*.56-low*.068
	if is_finite(car.track.structures.overhead(p)):request=.797
	if p.distance_squared_to(previous)>3600.:ev=request
	else:ev=lerpf(ev,request,1.-exp(-delta*(2.37 if request>ev else 4.67)))
	previous=p
	var gain:=pow(2.,ev)
	if absf(camera.environment.tonemap_exposure-gain)>.001:
		camera.environment.tonemap_exposure=gain
