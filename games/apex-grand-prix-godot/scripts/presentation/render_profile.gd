extends RefCounted
## Rendering policy is per game instance. Never infer HDR from a driver name.
## Switch API before device creation. All other options are renderer capabilities.
const LOCAL := "moterrain_local"
const DRIVERS := {"vulkan":"Vulkan","d3d12":"Direct3D 12","opengl3":"OpenGL"}
# Preferences are per pilot. The adapter is machine-local and selected by
# the launcher before creating a graphics context. Only an explicit restart
# from the front end returns this code, never a renderer initialization error.
const RESTART := 75
const DRIVER_FILE := "user://renderer.txt"
const WINDOWS_CONFIG := "user://moterrain-renderer.cfg"
const WINDOW_SIZES := ["960x540","1152x648","1280x720","1366x768","1440x810","1600x900","1920x1080","2560x1440","3200x1800","3840x2160"]

static func window_sizes()->Array:
	var values:=[["auto","Стандартный"]]
	var space:=Vector2i(1920,1080)
	if DisplayServer.get_name()!="headless":
		space=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	for item:String in WINDOW_SIZES:
		var pixels:=window_pixels(item)
		if pixels.x+24<=space.x and pixels.y+64<=space.y:
			values.append([item,item.replace("x"," × ")])
	return values

static func window_pixels(item:String)->Vector2i:
	if item not in WINDOW_SIZES:return Vector2i(1440,810)
	return Vector2i(item.get_slice("x",0).to_int(),item.get_slice("x",1).to_int())

const TIERS := ["auto","low","medium","high","cinematic"]
const MODES := ["auto","on","off"]
const CHOICES := {
	"scale":["auto","50","67","75","85","100","115","125"],
	"aniso":["auto","1","2","4","8","16"],
	"shadow-tier":TIERS,"mirror-tier":TIERS,"particles":TIERS,
	"forest":TIERS,"marks":TIERS,"surfaces":TIERS,
	"mirrors":["auto","round","focus"],
	"reflection":["auto","panel","hybrid","engine","off"],
	"contact":["auto","local","engine","off"],
	"air":["auto","shafts","off"],
	"glow":MODES,"ssil":MODES,"pcss":MODES,"blend":MODES,"deband":MODES,
	"film":MODES,"water":MODES,"lenses":MODES,"detail":MODES,
}
const FORWARD_ONLY := ["pcss","glow","ssil","film","water","lenses","detail","deband"]
static var _choices:Dictionary={}
static var _automatic:Dictionary={}
static var generation:=0

static func retail()->bool:
	return OS.has_feature("moterrain_windows") and OS.has_feature("windows")

static func preference_path()->String:
	return WINDOWS_CONFIG if retail() else DRIVER_FILE

static func driver_config(api:String)->String:
	# Godot loads this override before it creates the display. The choices
	# are fixed, independent of the pilot and never included in cloud data.
	if api not in DRIVERS:return ""
	var method:="gl_compatibility" if api=="opengl3" else "forward_plus"
	var device:="d3d12" if api=="d3d12" else "vulkan"
	return '[rendering]\nrenderer/rendering_method="%s"\nrendering_device/driver.windows="%s"\n'%[method,device]

static func decode_config(payload:String)->String:
	for api:String in DRIVERS:
		if driver_config(api)==payload.replace("\r\n","\n"):return api
	return ""

static func legacy_launcher()->bool:
	if not retail() or option("launcher")=="transfer":return false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--apex-session="):return true
	return false

static func selected_driver()->String:
	var current:=RenderingServer.get_current_rendering_driver_name()
	if retail():
		if not FileAccess.file_exists(WINDOWS_CONFIG):return "vulkan"
		var choice:=decode_config(FileAccess.get_file_as_string(WINDOWS_CONFIG))
		return choice if choice in DRIVERS else "vulkan"
	if not FileAccess.file_exists(DRIVER_FILE):return current
	var api:=FileAccess.get_file_as_string(DRIVER_FILE).strip_edges()
	return api if api in DRIVERS else current

static func launcher()->bool:
	return retail() or (option("launcher")=="local" and OS.has_feature("windows"))

static func set_options(settings:Dictionary,auto_scale:="",auto_aa:="")->void:
	var next:Dictionary={}
	var automatic:Dictionary={}
	if not matched():
		var rd:=forward()
		for key:String in CHOICES:
			var value:=str(settings.get("gfx_"+key,"auto"))
			if value=="auto" or value not in CHOICES[key]:continue
			if not rd and (key in FORWARD_ONLY or value in ["engine","hybrid"]):continue
			next[key]=value
		var preferred:=str(settings.get("forward_aa" if rd else "compatibility_aa","auto"))
		var temporal_mode:=rd and (preferred in FSR or preferred in FSR3 or preferred in DLSS)
		if not next.has("scale") and not temporal_mode and auto_scale in CHOICES.scale:
			automatic["scale"]=auto_scale
		if not rd and preferred in ["0","2","4","8"]:
			next["aa"]=preferred
		elif preferred=="auto" and auto_aa in ["0","2","4","8"]:
			automatic["aa"]=auto_aa
	if next!=_choices or automatic!=_automatic:
		_automatic=automatic
		_choices=next
		generation+=1

static func tier(key:String,quality:String)->String:
	var choice:=option(key)
	return choice if choice in ["low","medium","high","cinematic"] else quality

# Keep the exact original reconstruction ratio for existing pilots. A
# temporal mode owns its input size, independent of the stored MSAA scale.
const FSR := {"fsr2_native":1.0,"fsr2_85":.85,"fsr2":.75,"fsr2_67":.67,"fsr2_50":.5}
const FSR3 := {"fsr3_native":1.0,"fsr3_85":.85,"fsr3":.75,"fsr3_67":.67,"fsr3_50":.5}
const DLSS := {"dlaa":1,"dlss_q":2,"dlss_b":3,"dlss_p":4}
const NVIDIA := &"LatencyUpscaling"

# Only builds with an actual temporal FSR3 implementation can select it.
# Do not assume an enum index or substitute FSR2 behind a newer name.
static var _fsr3_mode:int=ClassDB.class_get_integer_constant(&"Viewport",&"SCALING_3D_MODE_FSR3") if ClassDB.class_has_integer_constant(&"Viewport",&"SCALING_3D_MODE_FSR3") else -1

static func supports_fsr3()->bool:
	return _fsr3_mode>=0 and forward() and RenderingServer.get_rendering_device()!=null

static func dlss_provider():
	if not OS.has_feature("windows") or not forward() or RenderingServer.get_current_rendering_driver_name()!="vulkan" or not Engine.has_singleton(NVIDIA):return null
	var sdk:=Engine.get_singleton(NVIDIA)
	for method in [&"is_dlss_supported",&"get_dlss_render_size",&"reset_dlss_history",&"is_dlss_active"]:
		if not sdk.has_method(method):return null
	if not "dlss_enabled" in sdk or not "dlss_quality" in sdk or not sdk.is_dlss_supported():return null
	return sdk

static func dlss_size(mode:String,size:Vector2i)->Vector2i:
	var sdk=dlss_provider()
	if sdk and mode in DLSS:return sdk.get_dlss_render_size(DLSS[mode],size)
	return size

static func temporal(view:Viewport)->bool:
	if view.use_taa or view.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2 or view.scaling_3d_mode==_fsr3_mode:return true
	return bool(view.get_meta(&"moterrain_dlss",false))

static func render_scale(mode:String)->float:
	if mode in FSR:return FSR[mode]
	if mode in FSR3:return FSR3[mode]
	if mode in DLSS:return 1.
	return clampf(float(option("scale","100"))*.01,.5,1.25)

static var _args := {}
static var _parsed := false

static func option(key: String, fallback := "") -> String:
	if not _parsed:
		_parsed = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--render-"):
				var pair := arg.trim_prefix("--render-").split("=", true, 1)
				_args[pair[0]] = pair[1] if pair.size()==2 else "on"
	return _args.get(key, _choices.get(key,_automatic.get(key,fallback)))

# Command-line and player overrides are fixed. A learned baseline is not
# a manual override of the race's temporary adaptive budget.
static func pinned(key:String)->bool:
	if not _parsed:option(key)
	return _args.has(key) or _choices.has(key)

static func forward() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"

# Terminal scenery only. A paired near/far LOD must keep its exact seam.
# Godot brackets the cut distance by +/- margin. Preserve an authored
# hysteresis band. When adding a new band keep the old range fully opaque.
static func soften_distance(node: GeometryInstance3D, extra: float = 0.0) -> void:
	if not forward() or node.visibility_range_end <= 0.0: return
	if node.visibility_range_end_margin <= 0.0 and extra > 0.0:
		node.visibility_range_end += extra
		node.visibility_range_end_margin = extra
	if node.visibility_range_end_margin > 0.0:
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

# Unlike an unpaired terminal cutoff, the centre of a model swap must
# stay fixed. Godot fades over +/- margin, also on the incoming mesh.
# Calculate both bands from the same boundary, independently of mesh size.
static func soften_scenery(node: GeometryInstance3D) -> void:
	if not forward(): return
	var first := node.visibility_range_begin
	var last := node.visibility_range_end
	if first <= 0.0 and last <= 0.0: return
	if first > 0.0:
		node.visibility_range_begin_margin = clampf(first * .135, 4.0, 40.0)
	if last > 0.0:
		var margin := clampf(last * .135, 4.0, 40.0)
		if first > 0.0:
			margin = minf(margin, maxf(0.0, last-first-node.visibility_range_begin_margin))
		node.visibility_range_end_margin = margin
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

static func compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

static func device_label() -> String:
	var name := RenderingServer.get_current_rendering_driver_name()
	var method := RenderingServer.get_current_rendering_method()
	return "%s   ·   %s   ·   %s" % ["Forward+" if forward() else "Compatibility" if compatibility() else method, DRIVERS.get(name,name), RenderingServer.get_video_adapter_name()]

## Fail closed before account or graphics settings are read. The diagnostic
## channel has no updater, user-data migration or automatic renderer retries.
static func validate_start() -> bool:
	if DisplayServer.get_name()=="headless": return true
	var method := RenderingServer.get_current_rendering_method()
	var driver := RenderingServer.get_current_rendering_driver_name()
	var expected := option("driver")
	var info: Variant = OS.call("get_video_adapter_driver_info") if OS.has_method("get_video_adapter_driver_info") else []
	print("MOTERRAIN renderer=",method," api=",driver," GPU=",RenderingServer.get_video_adapter_name(),
		" driver_info=",info," Godot=",Engine.get_version_info().string," expected=",expected)
	if retail() and expected.is_empty() and driver!=selected_driver():
		print("MOTERRAIN requested=",selected_driver()," active=",driver," (fallback or recovery)")
	if OS.has_feature(LOCAL):
		if OS.get_user_data_dir().get_file() != "MOTERRAIN Valley Local":
			push_error("Missing local profile isolation. Game stopped before save access.")
			return false
		if expected.is_empty() and method != "forward_plus":
			push_error("Unexpected renderer fallback. Start the dedicated Compatibility shortcut.")
			return false
	if not expected.is_empty():
		var target := "gl_compatibility" if expected == "opengl3" else "forward_plus"
		if method != target or driver != expected or not DRIVERS.has(expected):
			push_error("Requested "+expected+", received "+method+"/"+driver+". Stopped without a retry.")
			return false
	return true

static func matched() -> bool:
	return option("path") == "common"

static func enabled(pass_name: String, preferred: bool) -> bool:
	return option(pass_name, "on" if preferred else "off") == "on"

# Godot 4.7.2 RD leaks the working cube and six view RIDs whenever a
# reflection atlas is retired (godotengine/godot#122498). Use our parallax
# corrected captures and prefiltered sky on both RD APIs. The optional
# common path runs the same capture-only arrangement on Compatibility.
static func native_probe() -> bool:
	return enabled("probe",not forward() and not matched())

static func antialiasing(quality: String, preferred: String="auto") -> String:
	var mode := option("aa")
	if mode.is_empty() and forward() and not matched() and (preferred in FSR or preferred in FSR3 or preferred in DLSS or preferred in ["taa","0","2","4","8"]):
		mode=preferred
	if mode.is_empty():
		if OS.get_cmdline_user_args().has("--cinematic-msaa-2") or matched(): return "2"
		if quality == "low": return "0"
		if quality == "cinematic": return "4" if forward() else "8"
		return "2"
	if mode in ["2","4","8","0"]: return mode
	if mode in DLSS:return mode if dlss_provider() else "2"
	if mode in FSR3:return mode if supports_fsr3() else "2"
	return mode if forward() and (mode=="taa" or mode in FSR) else "2"

static func surface(viewport: Viewport, quality: String, preferred: String="auto") -> void:
	if forward():
		var pcf := RenderingServer.SHADOW_QUALITY_SOFT_LOW
		if not matched():
			var shadows:=tier("shadow-tier",quality)
			if shadows=="high":pcf=RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			if shadows=="cinematic":pcf=RenderingServer.SHADOW_QUALITY_SOFT_HIGH
		RenderingServer.directional_soft_shadow_filter_set_quality(pcf)
	var aa := antialiasing(quality,preferred)
	var upscale := aa in FSR or aa in FSR3
	var sdk=dlss_provider() if viewport==viewport.get_window() else null
	if aa in DLSS and not sdk:aa="2"
	var use_dlss:=aa in DLSS
	if sdk and not use_dlss and sdk.get("dlss_enabled"):sdk.set("dlss_enabled",false)
	if use_dlss or viewport.has_meta(&"moterrain_dlss"):viewport.set_meta(&"moterrain_dlss",use_dlss)
	var scale:=render_scale(aa)
	var aniso:=["1","2","4","8","16"].find(option("aniso","4"))
	if aniso>=0 and int(viewport.anisotropic_filtering_level)!=aniso:
		viewport.anisotropic_filtering_level=aniso as Viewport.AnisotropicFiltering
	var scaling := Viewport.SCALING_3D_MODE_FSR2 if upscale else Viewport.SCALING_3D_MODE_BILINEAR
	if aa in FSR3:scaling=_fsr3_mode as Viewport.Scaling3DMode
	var samples := Viewport.MSAA_DISABLED
	match aa:
		"2": samples=Viewport.MSAA_2X
		"4": samples=Viewport.MSAA_4X
		"8": samples=Viewport.MSAA_8X
	# Don't reallocate the swap chain on an unrelated audio/settings change.
	if viewport.use_taa and aa!="taa": viewport.use_taa=false
	if samples==Viewport.MSAA_DISABLED and viewport.msaa_3d!=samples: viewport.msaa_3d=samples
	if not use_dlss or not sdk.get("dlss_enabled"):
		if viewport.scaling_3d_mode != scaling: viewport.scaling_3d_mode=scaling
		if not is_equal_approx(viewport.scaling_3d_scale,scale): viewport.scaling_3d_scale=scale
	if use_dlss:
		if sdk.get("dlss_quality")!=DLSS[aa]:sdk.set("dlss_quality",DLSS[aa])
		if not sdk.get("dlss_enabled"):sdk.set("dlss_enabled",true)
	if viewport.msaa_3d != samples: viewport.msaa_3d=samples
	if aa=="taa" and not viewport.use_taa: viewport.use_taa=true
	if upscale: viewport.fsr_sharpness=.35
	viewport.use_debanding=forward() and not matched() and enabled("deband",quality in ["high","cinematic"])

static func cut(viewport: Viewport) -> void:
	# Godot 4.7 has no public history-reset method. Rebuild only the active
	# temporal buffers on a cut. This never touches the mirror viewports.
	if not is_instance_valid(viewport):return
	if viewport.get_meta(&"moterrain_dlss",false):
		var sdk=dlss_provider()
		if sdk:sdk.reset_dlss_history()
		return
	var method:=viewport.scaling_3d_mode
	var fsr := method==Viewport.SCALING_3D_MODE_FSR2 or method==_fsr3_mode
	if not fsr and not viewport.use_taa:return
	var frame := Engine.get_process_frames()
	if viewport.get_meta(&"moterrain_last_cut",-1)==frame:return
	viewport.set_meta(&"moterrain_last_cut",frame)
	if fsr:
		viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_mode=method
	else:
		viewport.use_taa=false
		viewport.use_taa=true

static func supports_hdr_output() -> bool:
	return forward() and DisplayServer.get_name()!="headless" and DisplayServer.window_is_hdr_output_supported()

static func display(request: bool) -> void:
	var use_hdr := request and supports_hdr_output()
	if DisplayServer.window_is_hdr_output_requested()!=use_hdr:
		DisplayServer.window_request_hdr_output(use_hdr)

## Only the main 3D image receives screen-space lighting. The actual
## hemisphere, fog, sky and exposure are shared with the mirror cameras.
static func secondary(environment: Environment) -> Environment:
	if not forward() or not environment: return environment
	var copy := environment.duplicate(false) as Environment
	copy.ssr_enabled=false
	copy.ssil_enabled=false
	copy.ssao_enabled=false
	copy.glow_enabled=false
	copy.volumetric_fog_enabled=false
	copy.sdfgi_enabled=false
	return copy

static func environment(env: Environment, quality: String, valley: bool, studio:=false) -> void:
	if not env or not forward(): return
	var extra := not matched() and quality in ["high","cinematic"]
	var cinema := extra and quality=="cinematic"
	var reflection := option("reflection","panel")
	# Manual passes take precedence over a preset. Never stack them with
	# the local implementation or enable them in the matched benchmark.
	env.ssr_enabled=not matched() and not studio and reflection in ["engine","hybrid"]
	if env.ssr_enabled:
		env.ssr_max_steps=48 if cinema else 28
		env.ssr_depth_tolerance=.18
		env.ssr_fade_in=.12
		env.ssr_fade_out=1.6
	env.ssil_enabled=not matched() and enabled("ssil",false)
	if env.ssil_enabled:
		env.ssil_radius=1.75 if valley else 1.20
		env.ssil_intensity=.38
		env.ssil_normal_rejection=.82
		env.ssil_sharpness=.77
	env.ssao_enabled=not matched() and not studio and option("contact")=="engine"
	if env.ssao_enabled:
		env.ssao_radius=.91
		env.ssao_intensity=1.30
		env.ssao_detail=.3
		env.ssao_power=1.13
	env.volumetric_fog_enabled=extra and valley and option("air")=="volume"
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density=.0
		env.volumetric_fog_length=153.
		env.volumetric_fog_anisotropy=.53
		env.volumetric_fog_temporal_reprojection_enabled=false
		env.volumetric_fog_sky_affect=.0
	env.glow_enabled=not matched() and enabled("glow",cinema)
	if env.glow_enabled:
		env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
		env.glow_hdr_threshold=1.23
		env.glow_hdr_scale=1.65
		env.glow_hdr_luminance_cap=4.
		env.glow_intensity=.21
		env.glow_bloom=.0
		env.glow_strength=.76

static func daylight(light: DirectionalLight3D, quality: String) -> void:
	light.directional_shadow_blend_splits=enabled("blend",true)
	if not forward(): return
	# A non-zero angular distance on the directional light switches on PCSS.
	# Keep the ordinary filtered path independently measurable.
	light.light_angular_distance=.53 if enabled("pcss",false) else 0.
	# A smaller world footprint and more taps break up the 2K atlas
	# stipple on wheel shadows without increasing atlas or cascade count.
	if light.light_angular_distance==0. and not matched():
		light.shadow_blur=.64 if quality=="cinematic" else .88 if quality=="high" else 1.05
	if not enabled("shadows",true):light.shadow_enabled=false
