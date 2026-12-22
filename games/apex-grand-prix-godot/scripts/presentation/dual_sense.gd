extends RefCounted
## Output only. SDL retains all input, including unmodified analog pedal travel.
const Updates=preload("res://scripts/domain/native_updates.gd")
const RESOURCE="res://windows-main/dualsense.bin"
const LEVELS=["Выкл.","Мягкие","Обычные","Плотные"]
const OFF=[0,0,0,0]
var _next_update:=0
var _next_open:=0
var _heartbeat:=0
var _device:=-1
var _process:={}
var _last:=PackedByteArray()
var _path:=""
var acknowledged:=false
var _spin_until:=0
var _abs_until:=0

static func level(settings:Dictionary)->int:
	var value=settings.get("trigger_strength",2)
	return clampi(int(value),0,3) if value is int or value is float else 2

static func supports(id:int)->bool:
	if OS.get_name()!="Windows" or id<0 or id not in Input.get_connected_joypads():return false
	var info:=Input.get_joy_info(id)
	return int(info.get("vendor_id",0))==0x054c and int(info.get("product_id",0)) in [0x0ce6,0x0df2]

func _open(device:int)->bool:
	if _path.is_empty():
		var base:=OS.get_cache_dir().path_join("MOTERRAIN/controls")
		if DirAccess.make_dir_recursive_absolute(base)!=OK:return false
		_path=Updates.cached_executable(base,RESOURCE,"MoterrainTriggers")
	if _path.is_empty():return false
	_process=OS.execute_with_pipe(_path,PackedStringArray(),false)
	if not _process.has("stdio"):return false
	_device=device
	return true

func close():
	if _device<0 and _process.is_empty():return
	if _process.has("stdio"):
		var pipe:FileAccess=_process.stdio
		if pipe.is_open():
			pipe.store_buffer(PackedByteArray(OFF))
			pipe.close()
		_process.clear()
	_device=-1
	_last.clear()
	acknowledged=false
	_spin_until=0
	_abs_until=0

func update(device:int,car,settings:Dictionary)->void:
	var now:=Time.get_ticks_msec()
	if now<_next_update:return
	_next_update=now+33
	var strength:=level(settings)
	if strength==0 or not supports(device):
		close()
		return
	if _device!=device:close()
	if _device<0:
		if now<_next_open:return
		if not _open(device):
			_next_open=now+3000
			return
	var pipe:FileAccess=_process.stdio
	if not acknowledged and pipe.get_length()>0:
		acknowledged=pipe.get_buffer(1)==PackedByteArray([1])
	var cmd:=feedback(car,strength,now)
	if cmd==_last and now<_heartbeat:return
	if not OS.is_process_running(_process.pid):
		close()
		_next_open=now+3000
		return
	pipe.store_buffer(cmd)
	_last=cmd
	_heartbeat=now+220

func feedback(car,strength:int,now:int)->PackedByteArray:
	if strength<=0:return PackedByteArray(OFF)
	var coupled:bool=car.engine_running and car.selector!=0 and not car.parking
	var throttle:int=strength if coupled else 0
	var brake:int=strength+1
	var throttle_hz:=0
	var brake_hz:=0
	if coupled and car.throttle>.12:
		var drive:String=car.powertrain.get("drive","RWD")
		var slip:=0.
		var sign_drive:float=-1. if car.selector<0 else 1.
		if car.network_stock:
			if drive!="FWD":slip=maxf(slip,car.kap_r*sign_drive)
			if drive!="RWD":slip=maxf(slip,car.kap_f*sign_drive)
		else:
			for wheel in car.dynamics.wheels:
				if wheel.normal<.15 or (wheel.front and drive=="RWD") or (not wheel.front and drive=="FWD"):continue
				var diff:float=(wheel.rolling_speed-wheel.hub_speed)*sign_drive
				slip=maxf(slip,diff/maxf(3.,absf(wheel.hub_speed)))
		if slip>.21:_spin_until=now+115
		if now<_spin_until:
			throttle_hz=14
		elif car.engine_load>.65:throttle+=1
	else:_spin_until=0
	if car.brake>.09 and car.speed>1.5:
		if car.brake_modulation>.06:_abs_until=now+125
		if now<_abs_until:
			brake=strength
			brake_hz=21
		elif car.brake_pressure>.65:brake+=1
	else:_abs_until=0
	return PackedByteArray([throttle,brake,throttle_hz,brake_hz])
