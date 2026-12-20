extends RefCounted
const Film=preload("res://scripts/presentation/render_profile.gd")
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
	env.background_energy_multiplier=.949
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=.764
	env.ambient_light_color=Color("d6dfe5")
	# Retain a cooler shaded side in HDR. Exposure is still shared with mirrors.
	env.ambient_light_energy=.695 if Film.forward() else 1.108
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.
	# GL writes a shadowed light and the base pass separately. Reserve
	# headroom for their combined shoulder on white hangars and bodywork.
	env.tonemap_white=6.9 if Film.compatibility() else (5.8 if Film.forward() else 5.10)
	env.fog_enabled=true
	env.fog_density=.000151
	env.fog_aerial_perspective=.21
	env.fog_light_color=Color("a0b7ce")
	env.fog_light_energy=.635
	if Film.forward():
		env.fog_density=.000108
		env.fog_light_color=Color("9fbede")
		env.fog_aerial_perspective=.32
	env.fog_sky_affect=.0
	env.fog_sun_scatter=.069
	Film.environment(env,quality,true)
	return env

static func sun(light:DirectionalLight3D,quality:String):
	light.rotation_degrees=Vector3(-19.16,47,0)
	light.light_color=Color("ffe6c4")
	match RenderingServer.get_current_rendering_method():
		"gl_compatibility": light.light_energy=1.29
		"forward_plus":
			light.light_energy=3.77
			light.light_color=Color("ffdeaa")
		_: light.light_energy=1.56
	light.light_specular=.93 if Film.forward() else .81
	light.light_angular_distance=.53
	light.shadow_enabled=quality!="low"
	light.shadow_bias=.028
	light.shadow_normal_bias=.69
	light.shadow_blur=1.18
	light.directional_shadow_fade_start=.76
	light.directional_shadow_max_distance=145. if quality=="cinematic" else 105. if quality=="high" else 63.
	light.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality in ["high","cinematic"] else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_split_1=.081
	light.directional_shadow_split_2=.234
	light.directional_shadow_split_3=.53
	light.directional_shadow_blend_splits=true
	Film.daylight(light,quality)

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
	# A single car-space meter, unaffected by mirrors, dashboard and HUD.
	var request:=dusk*.41-low*.11
	if is_finite(car.track.structures.overhead(p)):
		var far_inside:=is_finite(car.track.structures.overhead(p+ahead*37.))
		var near_inside:=is_finite(car.track.structures.overhead(p+ahead*17.))
		request=.43+.19*float(near_inside)+.13*float(far_inside)
	request=clampf(request,-.11,.75)
	if p.distance_squared_to(previous)>3600.:ev=request
	else:ev=lerpf(ev,request,1.-exp(-delta*(2.62 if request>ev else 5.34)))
	previous=p
	var gain:=pow(2.,ev)
	if absf(camera.environment.tonemap_exposure-gain)>.001:
		camera.environment.tonemap_exposure=gain
