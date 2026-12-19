extends RefCounted
## Only the main car needs the near-field resolve. For rivals, mirrors
## and distant views the opaque BRDF and the sector/valley probes suffice.
const Transfer=preload("res://scripts/presentation/display_transfer.gd")
const Circuit=preload("res://scripts/presentation/panel_reflection.gdshader")
const Valley=preload("res://scripts/roam/panel_reflection.gdshader")
const LOCAL=["venue_atlas","venue_centres","venue_bounds","venue_sectors","volume_weight",
	"vista","sundome","earth","ink","survey","reflection_budget","bore_spline"]
const SECTORS=["sector_position","venue_reflection","sector_eyes"]

static func configure(binding:Dictionary,quality:String,env:Environment)->void:
	var source:=preload("res://scripts/presentation/render_profile.gd").option("reflection")
	var eligible:=(quality in ["high","cinematic"] or source=="panel") and DisplayServer.get_name()!="headless"
	var valley:=binding.has("landscape_finishes")
	# Native SSR resolves the opaque scene. Keep one specular owner per surface.
	# In hybrid mode the engine owns opaque hits, the surveyed atlas fills misses,
	# and transparent water retains its own depth-gated trace.
	eligible=eligible and not (source=="off" or (env and env.ssr_enabled))
	var steps:=11 if quality!="cinematic" else 21 if OS.get_cmdline_user_args().has("--max-lighting") else 14
	for paint:ShaderMaterial in binding.get("shell_paints",[]):
		var pass_mat:=paint.next_pass as ShaderMaterial
		paint.set_shader_parameter("local_specular",0. if source=="engine" and env and env.ssr_enabled else 1.)
		if pass_mat and pass_mat.shader!=Circuit and pass_mat.shader!=Valley:continue
		if not eligible:
			paint.next_pass=null
			continue
		if not pass_mat:
			pass_mat=ShaderMaterial.new()
			pass_mat.shader=Valley if valley else Circuit
			# After opaque paint, before the airborne film and dirt layers.
			pass_mat.render_priority=-12
			paint.next_pass=pass_mat
		for parameter in ["paint_color","finish_profile","ground_plane"]+(LOCAL if valley else SECTORS):
			var value=paint.get_shader_parameter(parameter)
			if value!=null:pass_mat.set_shader_parameter(parameter,value)
		pass_mat.set_shader_parameter("display_gain",Transfer.gain(env))
		pass_mat.set_shader_parameter("ray_steps",steps)
