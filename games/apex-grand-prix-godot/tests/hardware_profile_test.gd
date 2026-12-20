extends SceneTree
const Profile=preload("res://scripts/presentation/hardware_profile.gd")
const Graphics=preload("res://scripts/presentation/render_profile.gd")
var checks:=0
var failed:=0

func check(result:bool,message:String):
	checks+=1
	if not result:
		failed+=1
		push_error(message)

func _initialize():
	var hd:=Vector2i(1920,1080)
	check(Profile.initial("AMD Radeon RX 590 Series",false,12,16,hd,60.)==2,"Polaris Full HD")
	check(Profile.initial("Intel UHD Graphics 620",true,8,8,hd,60.)==0,"UHD")
	check(Profile.initial("Radeon 780M",true,16,16,hd,60.)==1,"Integrated APU")
	check(Profile.initial("Apple M4 Pro",true,12,24,hd,60.)==2,"Unified memory does not imply low tier")
	check(Profile.initial("AMD Radeon RX 560",false,12,16,hd,60.)==1,"Older discrete GPU")
	check(Profile.initial("NVIDIA GeForce RTX 4070 Ti 12GB",false,12,32,hd,60.)==3,"GPU with memory suffix")
	check(Profile.initial("AMD Radeon RX 7900 XTX",false,12,32,hd*2,60.)<3,"4K load")
	check(Profile.initial("NVIDIA RTX 4090",false,4,8,hd,60.)<=1,"RAM/CPU bounds")
	check(Profile.initial("NVIDIA RTX 4090",false,12,4,hd,60.)==0,"Low memory")
	check(Profile.goal(120,true,60.)==60. and Profile.goal(120,false,60.)==120.,"Sync cap")
	check(Profile.goal(0,false,0.)==60.,"Unlimited calibration target")
	var p:=Profile.new()
	var options:={"quality":"high","quality_auto":true,"gfx_scale":"100","forward_aa":"4"}
	p.configure_device(options,hd,"AMD Radeon RX 590 Series",false,12,16,"vulkan","Ryzen",60.,"forward_plus")
	for i in 740:p.sample(.025,5.)
	check(p.pending=="","CPU-limited race cannot reduce detail")
	for i in 340:p.sample(.025,23.)
	check(p.pending=="","One hot window is insufficient")
	for i in 680:p.sample(.025,24.)
	check(p.pending=="medium" and options.quality=="high","Sustained bottleneck deferred to menu")
	options.quality_auto=false
	check(not p.settle(options) and options.quality=="high" and p.pending=="","Manual mode cancels pending choice")
	p.cancel()
	for i in 1500:p.sample(1./60.,4.)
	check(p.pending=="cinematic","Sustained spare capacity")
	p.cancel()
	for i in 600:p.sample(.032,0.)
	check(p.pending=="","Missing GPU counters")
	p.cancel()
	for i in 1900:p.sample(1./60.,4.,true)
	check(p.pending=="","Adaptive reductions do not count as spare capacity")
	p.cancel()
	for i in 720:p.sample(1.,99.)
	check(p.pending=="" and p._windows==0,"Loading stalls and pauses")
	# Periodic slow frames can miss a substantial share of refreshes even
	# while the median and the 80th percentile look ideal.
	p.cancel()
	for i in 1060:p.sample(.032 if i%7==0 else .01667,19.)
	check(p.pending=="medium","Repeated missed refreshes lower quality despite a fast median")
	p.cancel()
	for i in 920:p.sample(.030,0.)
	check(p.pending=="medium","Sustained overload still calibrates without GPU counters")
	p.cancel()
	for i in 1440:p.sample(.023 if i%7==0 else 1./60.,0.)
	check(p.pending=="medium","Persistent missed frames near 57 FPS count without GPU counters")
	p.cancel()
	for i in 1450:p.sample(1./56.,0.)
	check(p.pending=="medium","A smooth but sustained 56 FPS is below the 60 FPS goal")
	p.cancel()
	for i in 1440:p.sample(.023 if i%7==0 else .0156,0.)
	check(p.pending=="","Compensated presentation jitter at 60 FPS is not GPU overload")
	p.cancel()
	for i in 1600:p.sample(.180 if i%220==0 else 1./60.,0.)
	check(p.pending=="","Rare streaming spikes alone do not lower or raise the profile")
	device_checks()
	for key in Graphics.FSR:
		check(Graphics.render_scale(key)==Graphics.FSR[key],"FSR ratio "+key)
	if not Graphics.supports_fsr3():
		check(Graphics.antialiasing("high","fsr3")=="2","Missing FSR3 fails back to native")
	if not Graphics.dlss_provider():
		check(Graphics.antialiasing("high","dlss_q")=="2","Missing DLSS fails back to native")
	print("HARDWARE PROFILE ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)

func device_checks():
	var hd:=Vector2i(1920,1080)
	var retina:=Vector2i(2880,1800)
	var settings:={"quality_auto":true,"quality":"cinematic","adaptive":true,"vsync":true,"fps":60}
	var p=Profile.new()
	p.cache_path="user://hardware-profile-test-%s.cfg"%OS.get_process_id()
	p.configure_device(settings,retina,"Apple M1 (Apple7)",true,8,8,"metal","Apple M1",60.,"mobile")
	check(settings.quality=="medium" and p.scale==67 and p.aa=="2","M1 Retina starts with the measured 60 Hz setup")
	p.apply_options(settings)
	check(is_equal_approx(Graphics.render_scale("2"),.67) and Graphics.antialiasing("medium")=="2","The viewport receives automatic scale and AA")
	check(not settings.has("gfx_scale") and not settings.has("compatibility_aa"),"Local tuning is not a manual override in player saves")
	var first:String=p.signature
	for i in 1540:p.sample(1./60.,5.)
	check(settings.quality=="medium" and p.scale==67,"Do not reallocate the viewport during a race")
	check(p.settle(settings) and p.scale==75 and settings.quality=="medium","Improve resolution before switching to a heavier tier")
	p.apply_options(settings)
	check(is_equal_approx(Graphics.render_scale("2"),.75),"Scale-only change reaches rendering")
	var restored=Profile.new()
	restored.cache_path=p.cache_path
	restored.configure_device(settings,retina,"Apple M1 (Apple7)",true,8,8,"metal","Apple M1",60.,"mobile")
	check(restored.measured and restored.scale==75,"Local plan restored on the same display")
	for i in 840:restored.sample(.025,24.)
	check(restored.settle(settings) and restored.scale==67,"Retreat one step on sustained overload")
	for i in 1600:restored.sample(.01667,4.)
	check(not restored.settle(settings) and restored.scale==67,"Avoid repeatedly selecting a rejected plan")
	restored.configure_device(settings,hd,"NVIDIA GeForce RTX 4070 Ti",false,16,32,"vulkan","Ryzen",144.,"forward_plus")
	check(restored.signature!=first and not restored.measured and settings.quality=="cinematic" and restored.scale==100 and restored.target==60.,"Fast Windows GPU can start at native cinematic, targeting the selected cap")
	for i in 820:restored.sample(.025,23.)
	check(restored.settle(settings) and settings.quality=="cinematic" and restored.aa=="2","Lower MSAA before sacrificing cinematic materials")
	var before:String=restored.signature
	settings.forward_aa="fsr2_67"
	restored.configure_device(settings,hd,"NVIDIA GeForce RTX 4070 Ti",false,16,32,"vulkan","Ryzen",144.,"forward_plus")
	check(restored.signature!=before and not restored.measured,"Temporal upscaler has an independent history")
	for i in 850:restored.sample(.025,22.)
	check(restored.settle(settings) and settings.quality=="high" and settings.forward_aa=="fsr2_67","No inert MSAA or scale steps under temporal upscaling")
	settings.gfx_scale="85"
	settings.forward_aa="4"
	settings.compatibility_aa="4"
	restored.configure_device(settings,retina,"Apple M1 (Apple7)",true,8,8,"metal","Apple M1",60.,"mobile")
	restored.apply_options(settings)
	check(Graphics.option("scale")=="85" and Graphics.antialiasing("medium",settings.forward_aa)=="4","Explicit scale and AA win over Auto")
	for i in 890:restored.sample(.03,27.)
	settings.quality_auto=false
	settings.quality="high"
	restored.configure_device(settings,retina,"Apple M1 (Apple7)",true,8,8,"metal","Apple M1",60.,"mobile")
	check(not restored.settle(settings) and settings.quality=="high","Manual selection discards a pending downgrade")
	settings.erase("gfx_scale")
	settings.erase("compatibility_aa")
	restored.apply_options(settings)
	check(Graphics.option("scale")=="" and Graphics.option("aa")=="","Manual mode removes only the machine recommendations")
	# A synced display hides faster-than-refresh rendering. Prove stability
	# before probing one step, then keep monitoring for a heavier sector.
	settings={"quality_auto":true,"quality":"high","fps":60,"vsync":true}
	restored.configure_device(settings,retina,"Apple M2",true,8,8,"metal","Apple M2",60.,"mobile")
	for i in 1520:restored.sample(1./60.,0.)
	check(restored.pending=="","No speculative upgrade from three short capped windows")
	for i in 960:restored.sample(1./60.,0.)
	check(restored.settle(settings) and restored.scale==75,"A sustained smooth cap permits one trial without GPU counters")
	for i in 2600:restored.sample(1./60.,0.)
	for i in 1050:restored.sample(.031,0.)
	check(restored.settle(settings) and restored.scale==67,"A hard late sector vetoes the earlier upgrade and rolls back a failed trial")
	for i in 2600:restored.sample(1./60.,0.)
	check(not restored.settle(settings) and restored.scale==67,"No oscillation after rollback")
	for lap in 2:
		for i in 2600:restored.sample(1./60.,0.)
		restored.settle(settings)
	check(restored.scale==75,"Three later smooth races can recover from a temporary performance ceiling")
	restored.configure_device(settings,hd,"Intel UHD Graphics 620",true,8,8,"opengl3","i5",60.,"gl_compatibility")
	for lap in 4:
		for i in 960:restored.sample(.033,29.)
		restored.settle(settings)
	check(settings.quality=="low" and restored.scale==50 and restored.aa=="0","Compatibility renderer stops at a safe floor")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.cache_path))
