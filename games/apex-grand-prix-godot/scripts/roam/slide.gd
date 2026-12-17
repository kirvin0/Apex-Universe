extends RefCounted
## Runs at the fixed vehicle tick. A slide is sideways translation of a
## loaded, moving car, not throttle, RPM, a handbrake flag or a HUD event.
const MIN_DISTANCE:=8.
const MIN_SPEED:=6.0
const START:=.126
const HOLD:=.087
var distance:=0.
var duration:=0.
var turns:=0
var transfers:=0
var speed_peak:=0.
var angle_peak:=0.
var points:=0.
var clean_turns:=0
var grace:=0.
var balance:=0.
var entered:=false
var shifting:=false
var industrial:=true
var _angle_sign:=0.
var _sweep:=0.
var _exit:=0.
var _last_beta:=0.
var _last_origin:=Vector2.ZERO
var _turn_length:=0.
var _turn_curve:=0.
var _turn_done:=false
var _paid_m:=0.
var _bins:Dictionary={}
var _districts:Dictionary={}
var _first:=Vector2.ZERO
var _last:=Vector2.ZERO
var _direction_change:=0.
var _frozen:=0.
var _cooldown:=0.
var reason:=""

func reset(message:="")->void:
	reason=message
	distance=0.
	duration=0.
	turns=0
	transfers=0
	points=0.
	speed_peak=0.
	angle_peak=0.
	clean_turns=0
	grace=0.
	balance=0.
	entered=false
	shifting=false
	industrial=true
	_angle_sign=0.
	_sweep=0.
	_exit=0.
	_turn_length=0.
	_turn_curve=0.
	_turn_done=false
	_paid_m=0.
	_bins.clear()
	_districts.clear()
	_direction_change=0.
	_frozen=0.
	_cooldown=0.

func _end(message:String)->Dictionary:
	var show:=distance>=MIN_DISTANCE
	reset(message)
	_cooldown=.48
	return {"lost":true,"text":message} if show else {}

static func _sector(p:Vector2)->int:
	return clampi(floori((p.x+2048.)/96.),0,63)*64+clampi(floori((p.y+2048.)/96.),0,63)

func step(car,dt:float,hit:bool,working_yard:bool,history:Array)->Dictionary:
	var p:=Vector2(car.pos.x,car.pos.z)
	var vf:float=car.forward_speed
	var v:float=car.speed
	var beta:=atan2(car.lateral_speed,maxf(.1,vf))
	var yaw:float=car.omega
	var magnitude:=absf(beta)
	var rate:=absf(beta-_last_beta)/dt
	_last_beta=beta
	_cooldown=maxf(0.,_cooldown-dt)
	if hit:return _end("Контакт")
	if _cooldown>0.:return {}
	if magnitude>1.17 or absf(yaw)>2.49 or vf<1.6:
		if entered:return _end("Разворот" if v>5. else "Машина остановилась")
		return {}
	var friction:float=maxf(absf(car.ar_rel),absf(car.af_rel)*.57)
	var qualified:bool=vf>MIN_SPEED and magnitude>(HOLD if entered else START) and friction>.073 and not car.airborne and car.belly<.26
	if not qualified and not entered:return {}
	if not entered:
		_first=p
		_last=p
		_last_origin=p
		_angle_sign=signf(beta)
		reason=""
		entered=true
	duration+=dt
	var metres:=p.distance_to(_last)
	if metres>maxf(v*dt*1.3,1.9):return _end("Серия прервана")
	_last=p
	_sweep+=yaw*dt
	_frozen=_frozen+dt if v<MIN_SPEED else 0.
	if _frozen>.44:return _end("Слишком медленно")
	# Tight continuous rotations and doing repeated eights within a few
	# metres cannot bank any points, even when crossing a grid boundary.
	if absf(_sweep)>TAU*.94 and p.distance_to(_first)<47.:return _end("Попробуй другую дугу")
	if not qualified:
		grace+=dt
		if vf>MIN_SPEED and magnitude<HOLD and absf(yaw)<.57:
			_exit+=dt
		else:_exit=0.
		if grace<(3.6 if working_yard and industrial else 1.26):return {}
		if _exit<.46:return _end("Нужен чистый выход")
		if _paid_m<MIN_DISTANCE or distance<MIN_DISTANCE or turns<1:
			reset()
			return {}
		var reward:=_finish(history)
		reset()
		return reward
	var heading:=signf(beta)
	# Count a transfer only once its new side is established. An abrupt
	# snap through zero isn't worth as much as a gentle change of arc.
	if heading!=_angle_sign:
		_direction_change+=dt
		if _direction_change<.087:return {}
		shifting=_turn_done and grace<1.13
		_angle_sign=heading
		_last_origin=p
		_turn_length=0.
		_turn_curve=0.
		_turn_done=false
		_direction_change=0.
	elif _turn_done and grace>.32 and p.distance_to(_last_origin)>21.:
		shifting=false
		_last_origin=p
		_turn_length=0.
		_turn_curve=0.
		_turn_done=false
	else:_direction_change=0.
	grace=0.
	_exit=0.
	_turn_length+=metres
	_turn_curve+=absf(yaw)*dt
	if not _turn_done and _turn_length>=3.7 and _turn_curve>.12 and p.distance_to(_last_origin)>=3.4:
		if shifting:
			transfers+=1
			balance+=1.-smoothstep(.72,2.4,rate)
		turns+=1
		if rate<1.65:clean_turns+=1
		shifting=false
		_turn_done=true
	distance+=metres
	speed_peak=maxf(speed_peak,v)
	angle_peak=maxf(angle_peak,magnitude)
	var cell:=Vector2i((p/9.).floor())
	var seen:float=_bins.get(cell,0.)
	_bins[cell]=seen+metres
	var fresh:=1.-smoothstep(10.,19.,seen)
	if fresh<.05 and distance>55. and _paid_m<distance*.47:return _end("Повтор траектории")
	if _bins.size()>384:_bins.erase(_bins.keys()[0])
	var sector:=_sector(p)
	_districts[sector]=_districts.get(sector,0.)+metres*fresh
	# A private industrial task must be earned in its own streets.
	if not in_yard(p):industrial=false
	var style:=.61+.52*smoothstep(.115,.54,magnitude)-.51*smoothstep(.84,1.17,magnitude)
	var pace:=.67+.40*smoothstep(7.,26.,v)
	var smoothness:=1.-.33*smoothstep(1.45,3.8,rate)
	var surface:=1.-.40*clampf(car.off_track,0.,1.)
	_paid_m+=metres*fresh
	points+=metres*style*pace*smoothness*surface*fresh
	return {}

static func in_yard(p:Vector2) -> bool:
	return p.x>-1324. and p.x<240. and p.y>-46. and p.y<747.

func _finish(history:Array)->Dictionary:
	var covered:=_districts.keys()
	covered.sort_custom(func(a,b):return _districts[a]>_districts[b])
	# Retain a compact footprint per paid chain, including bends which
	# straddle two sectors. The same turn in reverse still overlaps.
	if covered.size()>16:covered.resize(16)
	var variety:=0.
	for key in _districts:
		var amount:float=_districts[key]
		var recent:=0
		for visited in history:
			if key in visited:recent+=1
		variety+=amount*([1.,.71,.38,.16,.055,.0][mini(5,recent)])
	var repeat:=clampf(variety/maxf(.1,_paid_m),0.,1.)
	var multiplier:=1.13+minf(.75,transfers*.065+balance*.13)+minf(.21,.053*clean_turns)
	var merit:=minf(points*multiplier,duration*17.)
	# Small, clean runs remain useful; a tight repeated line does not rival
	# race income. Longer varied sections recover their own tyre costs.
	var cash:=roundi(merit*.415*repeat)
	var xp:=roundi(merit*.154*repeat)
	return {"distance":distance,"merit":roundi(merit*10.),"attempt":covered,"factor":repeat,
		"turns":turns,"changes":transfers,"credits":cash,"xp":xp,"industrial":industrial,
		"angle":rad_to_deg(angle_peak),"speed":speed_peak*3.6,"quality":balance}
