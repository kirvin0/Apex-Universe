extends RefCounted
## The first estimate is deliberately conservative. Real frame times are
## collected only while driving. Never rebuild a scene to change a preset.
const Graphics:=preload("res://scripts/presentation/render_profile.gd")
const SCALES:=[50,67,75,85,100]
const SAMPLES:=480
const SECONDS:=8.
var cache_path:="user://machine-graphics-v2.cfg"
var signature:=""
var recommended:="high"
var scale:=100
var aa:="2"
var pending:=""
var measured:=false
var target:=60.
var _steps:Array=[]
var _index:=0
var _next:=0
var _limit:=0
var _recovery:=0
var _last_us:=0
var _view:=RID()
var _warm:=4.
var _elapsed:=0.
var _frames:=PackedFloat32Array()
var _gpu:=PackedFloat32Array()
var _total:=0
var _hot:=0
var _cool:=0
var _steady:=0
var _reduced:=false
var _windows:=0
var _cache:=ConfigFile.new()
var _loaded:=false

static func initial(adapter:String,integrated:bool,threads:int,ram:int,size:Vector2i,fps:float)->int:
	var gpu:=adapter.to_lower().replace(" ","").replace("nvidia","").replace("series","")
	var grade:=2
	if "applem" in gpu:
		grade=3 if "max" in gpu or "ultra" in gpu else 2
	elif integrated or "uhdgraphics" in gpu or "iris" in gpu or "vega8" in gpu or "vega3" in gpu:
		grade=1 if "780m" in gpu or "890m" in gpu or "arc" in gpu or "680m" in gpu else 0
	elif gpu.contains("microsoftbasic") or "llvmpipe" in gpu or "gt1030" in gpu:
		grade=0
	elif ("gtx10" in gpu and not ("1070" in gpu or "1080" in gpu)) or "gtx9" in gpu or "gtx1650" in gpu or ("rx550" in gpu and "5500" not in gpu) or ("rx560" in gpu and "5600" not in gpu):
		grade=1
	elif "rtx" in gpu or "radeonrx" in gpu:
		# String.to_int also consumes trailing digits such as '12 GB'.
		var model:=gpu.get_slice("rtx" if "rtx" in gpu else "radeonrx",1).left(4).to_int()
		if ("rtx" in gpu and model/100 in [30,40,50] and model%100>=70) or ("radeonrx" in gpu and model/100 in [68,69,77,78,79,90]):
			grade=3
	var demand:=float(size.x)*size.y/2073600.*clampf(fps/60.,.75,2.)
	if demand>1.65:grade-=1
	if demand>3.5 and grade>1:grade-=1
	if threads in [1,2] or (ram>0 and ram<6):return 0
	if threads in [3,4] or (ram>0 and ram<=8):grade=mini(grade,1)
	elif threads in [5,6] or (ram>0 and ram<12):grade=mini(grade,2)
	return clampi(grade,0,3)

static func goal(limit:int,sync:bool,hz:float)->float:
	var cap:=float(limit) if limit>0 else 60.
	if sync and hz>20.:cap=minf(cap,hz)
	return clampf(cap,24.,165.)

# The 3D scene is letterboxed. A taller Retina display still draws 16:9.
static func scene_size(size:Vector2i)->Vector2i:
	return Vector2i(mini(size.x,roundi(size.y*16./9.)),mini(size.y,roundi(size.x*9./16.)))

func _nearest(height:int,desired:int)->int:
	var percent:=100.*desired/maxi(1,height)*sqrt(60./target)
	var best:=1 # Do not start below 67%. Reserve 50% for sustained pressure.
	for i in range(2,SCALES.size()):
		if absf(SCALES[i]-percent)<absf(SCALES[best]-percent):best=i
	return best

# Only vary unpinned dimensions. Temporal reconstruction owns its own
# input resolution, so it must not spend several races on identical steps.
func _plans(settings:Dictionary,height:int,tier:int,forward:bool)->void:
	var mode:=str(settings.get("forward_aa" if forward else "compatibility_aa","auto"))
	var temporal:=forward and (mode in Graphics.FSR or mode in Graphics.FSR3 or mode in Graphics.DLSS)
	var fixed_scale:=temporal or str(settings.get("gfx_scale","auto"))!="auto"
	var base:=_nearest(height,900)
	var full:=_nearest(height,1080)
	var high:=maxi(2,full)
	_steps.clear()
	for i in range(0,base+1):
		if not fixed_scale or i==base:_steps.append(["low",SCALES[i],"0"])
	if tier==0:_index=_steps.size()-1
	for i in range(base,high+1):
		if fixed_scale and i!=full:continue
		if tier==1 and i==full:_index=_steps.size()
		_steps.append(["medium",SCALES[i],"2"])
	for i in range(high,SCALES.size()):
		if fixed_scale and i!=high:continue
		if tier==2 and i==high:_index=_steps.size()
		_steps.append(["high",SCALES[i],"2"])
	_steps.append(["cinematic",100,"2"])
	if mode=="auto":
		_steps.append(["cinematic",100,"4"])
		if not forward:_steps.append(["cinematic",100,"8"])
	_limit=_steps.size()-1
	if tier==3:_index=_limit

func _select(index:int)->void:
	_index=index
	recommended=_steps[index][0]
	scale=_steps[index][1]
	aa=_steps[index][2]

func apply_options(settings:Dictionary)->void:
	# Keep recommendations outside settings.json and cloud transfers.
	if settings.get("quality_auto",false) and not _steps.is_empty():
		Graphics.set_options(settings,str(scale),aa)
	else:Graphics.set_options(settings)

func stop():
	if _view.is_valid():
		RenderingServer.viewport_set_measure_render_time(_view,false)
		_view=RID()
	_last_us=0
	_warm=4.
	_elapsed=0.
	_total=0

func cancel():
	stop()
	_hot=0
	_cool=0
	_steady=0
	_windows=0
	pending=""

func configure(settings:Dictionary,size:Vector2i):
	if DisplayServer.get_name()=="headless" or size.x<320 or size.y<200:return
	var adapter:=RenderingServer.get_video_adapter_name()
	var cpu:=OS.get_processor_name()
	var ram:=roundi(float(OS.get_memory_info().get("physical",0))/1073741824.)
	var threads:=OS.get_processor_count()
	var integrated:=RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	var driver:=RenderingServer.get_current_rendering_driver_name()
	var hz:=DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	configure_device(settings,size,adapter,integrated,threads,ram,driver,cpu,hz,RenderingServer.get_current_rendering_method())

func configure_device(settings:Dictionary,size:Vector2i,adapter:String,integrated:bool,threads:int,ram:int,driver:String,cpu:String,hz:float,method:String):
	target=goal(int(settings.get("fps",60)),settings.get("vsync",true),hz)
	var keys:Array=[]
	for key in settings:
		if str(key).begins_with("gfx_") or key in ["forward_aa","compatibility_aa","hdr_output","adaptive","vsync","sync_mode"]:
			if str(settings[key])!="auto":keys.append(str(key)+"="+str(settings[key]))
	keys.sort()
	var id:=str([adapter,driver,method,cpu,threads,ram,size,roundi(hz),roundi(target),keys]).sha256_text().left(24)
	if id!=signature:
		cancel()
		signature=id
		if not _loaded:
			_loaded=true
			if FileAccess.file_exists(cache_path):_cache.load(cache_path)
		var scene:=scene_size(size)
		_plans(settings,scene.y,initial(adapter,integrated,threads,ram,scene,target),method=="forward_plus")
		var saved:Variant=_cache.get_value(id,"step",-1)
		var ceiling:Variant=_cache.get_value(id,"ceiling",_limit)
		measured=saved is int and ceiling is int and saved>=0 and saved<=ceiling and ceiling<=_limit
		var recovery:Variant=_cache.get_value(id,"recovery",0)
		_recovery=recovery if measured and recovery is int and recovery in [1,2] else 0
		if measured:_limit=ceiling
		_select(saved if measured else _index)
	if settings.get("quality_auto",false):settings.quality=recommended
	else:cancel()

# Measure wall-clock intervals, not a smoothed or clamped simulation delta.
# Focus changes, menus, pause and loading cannot contribute partial windows.
func drive(view:Viewport,reduced:bool):
	if signature=="" or (pending!="" and _next<_index):return
	var now:=Time.get_ticks_usec()
	var dt:=(now-_last_us)*.000001
	var first:=_last_us==0
	_last_us=now
	if first:return
	if dt<=0. or dt>.25:
		_warm=1.
		_total=0
		_elapsed=0.
		return
	if _warm>0.:
		_warm-=dt
		return
	if not _view.is_valid():
		_view=view.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_view,true)
	sample(dt,RenderingServer.viewport_get_measured_render_time_gpu(_view),reduced)

func sample(dt:float,gpu_ms:float,reduced:=false):
	if _steps.is_empty() or not is_finite(dt) or dt<=0. or dt>.25:return
	if pending!="" and _next<_index:return
	if _total==0:
		_frames.resize(SAMPLES)
		_gpu.resize(SAMPLES)
		_reduced=false
	_reduced=_reduced or reduced
	_frames[_total%SAMPLES]=dt*1000.
	_gpu[_total%SAMPLES]=gpu_ms if is_finite(gpu_ms) and gpu_ms>=0. else 0.
	_total+=1
	_elapsed+=dt
	if _elapsed<SECONDS or _total<48:return
	var count:=mini(SAMPLES,_total)
	_frames.resize(count)
	_gpu.resize(count)
	_frames.sort()
	_gpu.sort()
	var budget:=1000./target
	var typical:=_frames[count/2]
	var p90:=_frames[floori(.90*count)]
	var p95:=_frames[floori(.95*count)]
	var cost:=_gpu[count/2]
	var has_gpu:=cost>.01
	# A fast measured GPU is evidence against lowering resolution. On Metal
	# and some Compatibility drivers counters are absent. Require stronger,
	# longer evidence from delivered frames there.
	# A long present followed by a short one can still deliver 60 FPS.
	# Without counters require both repeated misses and a slower clock.
	var average:=_elapsed*1000./_total
	var late:=typical>budget*1.04 or p90>budget*1.22
	var pressure:=cost>budget*.90 if has_gpu else average>budget*1.03
	var spare:=cost<budget*.65 if has_gpu else p95<budget*.82
	_hot=_hot+1 if late and pressure else 0
	_cool=_cool+1 if not _reduced and spare and p95<budget*1.05 else 0
	# At VSync the frame rate cannot reveal unused GPU capacity. Without
	# counters, only try an upgrade after five exceptionally regular windows.
	var smooth:=not has_gpu and p95<budget*1.035 and _frames[-1]<budget*1.35
	_steady=_steady+1 if not _reduced and smooth else 0
	_windows+=1
	_total=0
	_elapsed=0.
	# Keep listening after easy sectors. A later slow sector can veto a
	# tentative increase. Only a confirmed decrease ends sampling early.
	_next=_index
	pending=""
	if _hot>=(2 if has_gpu else 3) and _index>0:
		_next-=1
		stop()
	elif _cool>=3 or _steady>=5:
		if _index<_limit:_next+=1
	elif _windows<6:return
	pending=_steps[_next][0]

func settle(settings:Dictionary)->bool:
	var accept:=pending!="" and not signature.is_empty() and bool(settings.get("quality_auto",false))
	var smooth:=_cool>=3 or _steady>=5
	cancel()
	if not accept:return false
	# A temporary load must not impose a permanent ceiling. Require three
	# independently smooth races before retrying a previously rejected step.
	if _next<_index:_limit=_next
	if _next==_index and _index==_limit and _limit<_steps.size()-1 and smooth:
		_recovery+=1
		if _recovery>=3:
			_recovery=0
			_limit+=1
			_next+=1
	else:_recovery=0
	var changed:=_index!=_next
	_select(_next)
	settings.quality=recommended
	measured=true
	if _cache.get_sections().size()>=32 and not _cache.has_section(signature):
		_cache.erase_section(_cache.get_sections()[0])
	_cache.set_value(signature,"step",_index)
	_cache.set_value(signature,"ceiling",_limit)
	_cache.set_value(signature,"recovery",_recovery)
	if _cache.save(cache_path)!=OK:push_warning("Could not cache local graphics recommendation")
	return changed
