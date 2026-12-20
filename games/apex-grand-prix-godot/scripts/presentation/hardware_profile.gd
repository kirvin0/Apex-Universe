extends RefCounted
## The first estimate is deliberately conservative. Real frame times are
## collected only while driving. Never rebuild a scene to change a preset.
const LEVELS:=["low","medium","high","cinematic"]
const PATH:="user://machine-graphics-v1.cfg"
const SAMPLES:=384
const SECONDS:=8.
var signature:=""
var recommended:="high"
var pending:=""
var measured:=false
var target:=60.
var _view:=RID()
var _warm:=4.
var _elapsed:=0.
var _frames:=PackedFloat32Array()
var _gpu:=PackedFloat32Array()
var _total:=0
var _hot:=0
var _cool:=0
var _windows:=0
var _cache:=ConfigFile.new()
var _loaded:=false
var _limit:=3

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

func stop():
	if _view.is_valid():
		RenderingServer.viewport_set_measure_render_time(_view,false)
		_view=RID()
	_warm=4.
	_elapsed=0.
	_total=0

func cancel():
	stop()
	_hot=0
	_cool=0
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
	target=goal(int(settings.get("fps",60)),settings.get("vsync",true),hz)
	var keys:Array=[]
	for key in settings:
		if str(key).begins_with("gfx_") or key in ["forward_aa","compatibility_aa","hdr_output","adaptive"]:
			keys.append(str(key)+"="+str(settings[key]))
	keys.sort()
	var id:=str([adapter,driver,cpu,threads,ram,size,roundi(target),keys]).sha256_text().left(24)
	if id!=signature:
		cancel()
		signature=id
		if not _loaded:
			_loaded=true
			if FileAccess.file_exists(PATH):_cache.load(PATH)
		var tier:=initial(adapter,integrated,threads,ram,size,target)
		var cached:=str(_cache.get_value(id,"quality",""))
		measured=cached in LEVELS
		recommended=cached if measured else LEVELS[tier]
		_limit=clampi(int(_cache.get_value(id,"ceiling",3)),0,3)
	if settings.get("quality_auto",false):settings.quality=recommended
	elif _view.is_valid() or pending!="":cancel()

func drive(view:Viewport,dt:float):
	if pending!="" or signature=="" or _windows>=6:return
	if not is_finite(dt) or dt<=0. or dt>.25:
		_warm=maxf(1.,_warm)
		return
	if _warm>0.:
		_warm-=dt
		return
	if not _view.is_valid():
		_view=view.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_view,true)
		return
	sample(dt,RenderingServer.viewport_get_measured_render_time_gpu(_view))

func sample(dt:float,gpu_ms:float):
	if not is_finite(dt) or dt<=0. or dt>.25:return
	if _total==0:
		_frames.resize(SAMPLES)
		_gpu.resize(SAMPLES)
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
	var p80:=_frames[floori(.8*count)]
	var typical:=_frames[count/2]
	var cost:=_gpu[count/2]
	var level:=LEVELS.find(recommended)
	# A CPU-limited race cannot be fixed by turning down image quality.
	# Don't guess the cause of long frames if the driver lacks counters.
	var pressure:=cost>budget*.92
	_hot=_hot+1 if pressure and typical>budget*1.11 and p80>budget*1.19 else 0
	_cool=_cool+1 if cost>.01 and cost<budget*.48 and p80<budget*1.045 else 0
	_windows+=1
	_total=0
	_elapsed=0.
	if _hot>=2 and level>0:
		pending=LEVELS[level-1]
	elif _cool>=3 and level<_limit:
		pending=LEVELS[level+1]
	elif _windows>=6:pending=recommended
	if pending!="":stop()

func settle(settings:Dictionary)->bool:
	stop()
	_hot=0
	_cool=0
	if pending=="" or signature.is_empty() or not settings.get("quality_auto",false):
		pending=""
		return false
	var changed:bool=settings.quality!=pending
	if LEVELS.find(pending)<LEVELS.find(recommended):_limit=LEVELS.find(pending)
	settings.quality=pending
	recommended=pending
	pending=""
	measured=true
	_windows=0
	if _cache.get_sections().size()>=32 and not _cache.has_section(signature):
		_cache.erase_section(_cache.get_sections()[0])
	_cache.set_value(signature,"quality",recommended)
	_cache.set_value(signature,"ceiling",_limit)
	if _cache.save(PATH)!=OK:push_warning("Could not cache local graphics recommendation")
	return changed
