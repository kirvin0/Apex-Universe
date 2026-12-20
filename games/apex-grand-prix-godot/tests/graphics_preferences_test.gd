extends SceneTree

const Options=preload("res://scripts/presentation/render_profile.gd")
const Race=preload("res://scripts/presentation/race_view.gd")
var checks:=0
var failures:=0

func check(passed:bool,what:String)->void:
	checks+=1
	if not passed:
		failures+=1
		push_error(what)

func _initialize()->void:
	call_deferred("run")

func run()->void:
	for driver:String in Options.DRIVERS:
		check(Options.decode_config(Options.driver_config(driver))==driver,"Startup configuration "+driver)
	check(Options.driver_config('vulkan"\nother').is_empty(),"Reject arbitrary driver text")
	check(Options.decode_config('[rendering]\nrenderer/rendering_method="bad"').is_empty(),"Ignore invalid selection")
	Options.set_options({})
	var default_revision:=Options.generation
	Options.set_options({"gfx_scale":"333","gfx_aniso":"0","gfx_particles":"-1","gfx_unknown":"on","gfx_driver":"opengl3","gfx_launcher":"local"})
	check(Options.generation==default_revision,"Invalid options have no render or startup effect")
	check(Options.tier("particles","medium")=="medium","Fallback tier")
	check(Options.window_pixels("no") == Vector2i(1440,810),"Reject arbitrary sizes")
	check(Options.window_pixels("1600x900") == Vector2i(1600,900),"Selected size")
	check(Options.window_sizes()[0][0]=="auto","Automatic size always available")
	check(is_equal_approx(Race.target_scale(1.,"medium",0),.92),"Unmodified profile retains automatic venue scale")
	check(is_equal_approx(Race.target_scale(1.,"low",0),.82),"Unmodified low venue scale")
	var chosen:={"gfx_scale":"50","gfx_particles":"cinematic","gfx_marks":"low","gfx_deband":"off","gfx_contact":"engine","gfx_aniso":"16","compatibility_aa":"4"}
	Options.set_options(chosen)
	var revision:=Options.generation
	check(revision==default_revision+1,"One change invalidates once")
	Options.set_options(chosen.duplicate())
	check(Options.generation==revision,"Stable options retain caches")
	check(Options.tier("particles","medium")=="cinematic" and Options.tier("marks","medium")=="low","Plumes and tyre marks independent")
	check(Options.option("contact")==("engine" if Options.forward() else ""),"SSAO restricted to RD")
	check(Options.option("deband")==("off" if Options.forward() else ""),"Deband restricted to RD")
	check(Options.antialiasing("low","8")==("8" if Options.forward() else "4"),"Separate AA by renderer")
	check(is_equal_approx(Options.render_scale("fsr2"),.75),"FSR2 resolution owns its scale")
	check(is_equal_approx(Options.render_scale("4"),.50),"Other AA uses manual scale")
	for level in 4:
		check(is_equal_approx(Race.target_scale(.5,"high",level),.5),"Adaptive cannot raise 50%")
		check(is_equal_approx(Race.target_scale(.67,"cinematic",level),.67),"Adaptive cannot raise 67%")
	Options.set_options({"gfx_scale":"125"})
	check(is_equal_approx(Race.target_scale(1.25,"low",0),1.25),"Manual supersampling overrides low venue scale")
	check(is_equal_approx(Race.target_scale(1.25,"low",1),1.15),"Adaptive steps from chosen scale, including supersampling")
	Options.set_options({"gfx_scale":"100"})
	check(is_equal_approx(Race.target_scale(1.,"medium",0),1.),"Manual native scale")
	Options.set_options({})
	check(Options.option("scale")=="" and Options.option("aniso")=="","Reset clears overrides")
	check(Options.antialiasing("cinematic")==("4" if Options.forward() else "8"),"Reset restores defaults")
	for site in ["sierra","port"]:
		var view:=Race.new()
		root.add_child(view)
		view.set_process(false)
		view.app={"settings":{"adaptive":false,"quality":"low","forward_aa":"4","compatibility_aa":"4","gfx_scale":"50"}}
		Options.set_options(view.app.settings)
		Options.surface(root,"low","4")
		view.refresh_viewport_baseline()
		if site=="sierra":view._apply_sierra_frame_budget("low")
		else:view._apply_port_frame_budget("low")
		check(root.msaa_3d==Viewport.MSAA_4X,site+" low keeps manual MSAA")
		check(is_equal_approx(root.scaling_3d_scale,.50),site+" low keeps manual scale")
		view.app.settings.gfx_scale="100"
		view.app.settings.adaptive=true
		view.frame_budget.level=3
		Options.set_options(view.app.settings)
		Options.surface(root,"low","4")
		view.refresh_viewport_baseline()
		if site=="sierra":view._apply_sierra_frame_budget("low")
		else:view._apply_port_frame_budget("low")
		check(root.msaa_3d==Viewport.MSAA_4X,site+" pressure keeps manual AA")
		check(is_equal_approx(root.scaling_3d_scale,1.),site+" pressure keeps manual native resolution")
		# Automatic baselines are not manual locks. Windows can still use
		# its temporary frame budget and must recover to the selected scale.
		view.app.settings={"quality":"high","adaptive":true,"quality_auto":true}
		Options.set_options(view.app.settings,"85","2")
		Options.surface(root,"high")
		view.refresh_viewport_baseline()
		if site=="sierra":view._apply_sierra_frame_budget("high")
		else:view._apply_port_frame_budget("high")
		var metal:=preload("res://scripts/presentation/race_frame_budget.gd").uses_metal()
		check(is_equal_approx(root.scaling_3d_scale,.85 if metal else .68),site+" automatic scale respects the platform's frame budget")
		check(root.msaa_3d==(Viewport.MSAA_2X if metal else Viewport.MSAA_DISABLED),site+" automatic AA retains Metal stability and Windows recovery")
		view.frame_budget.level=0
		if site=="sierra":view._apply_sierra_frame_budget("high")
		else:view._apply_port_frame_budget("high")
		check(is_equal_approx(root.scaling_3d_scale,.85) and root.msaa_3d==Viewport.MSAA_2X,site+" returns to learned scale and AA")
		view.free()
	Options.set_options({})
	Options.surface(root,"high")
	print("Graphics preferences: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
