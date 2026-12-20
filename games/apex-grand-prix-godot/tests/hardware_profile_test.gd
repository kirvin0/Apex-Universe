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
	p.signature="fixture"
	var options:={"quality":"high","quality_auto":true,"gfx_scale":"100","forward_aa":"4"}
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
	for i in 720:p.sample(1.,99.)
	check(p.pending=="" and p._windows==0,"Loading stalls and pauses")
	for key in Graphics.FSR:
		check(Graphics.render_scale(key)==Graphics.FSR[key],"FSR ratio "+key)
	if not Graphics.supports_fsr3():
		check(Graphics.antialiasing("high","fsr3")=="2","Missing FSR3 fails back to native")
	if not Graphics.dlss_provider():
		check(Graphics.antialiasing("high","dlss_q")=="2","Missing DLSS fails back to native")
	print("HARDWARE PROFILE ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)
