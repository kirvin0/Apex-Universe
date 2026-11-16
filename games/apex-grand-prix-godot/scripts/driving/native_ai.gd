class_name NativeAI
extends RefCounted

const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const DIFFICULTY := {
	"easy":{"corner":0.56,"brake":0.56,"throttle":0.78,"nerve":0.34,"precision":0.32,"blunder":0.62,"reaction":0.46,"aggression":0.28,"drift":0.08,"commitment":0.92,"look":0.9},
	"normal":{"corner":0.69,"brake":0.73,"throttle":0.9,"nerve":0.62,"precision":0.65,"blunder":0.28,"reaction":0.3,"aggression":0.54,"drift":0.22,"commitment":1.0,"look":1.0},
	"hard":{"corner":0.88,"brake":0.95,"throttle":0.99,"nerve":0.95,"precision":0.96,"blunder":0.035,"reaction":0.08,"aggression":0.86,"drift":0.44,"commitment":1.0,"look":1.16},
	"insane":{"corner":0.985,"brake":1.0,"throttle":1.0,"nerve":1.0,"precision":0.999,"blunder":0.004,"reaction":0.025,"aggression":0.99,"drift":0.62,"commitment":1.0,"look":1.32}}
const STYLES := [
	{"look":1.08,"attack":0.88,"defend":1.12,"brake":1.08,"drift":0.14},
	{"look":0.92,"attack":1.14,"defend":0.82,"brake":0.94,"drift":0.88},
	{"look":1.0,"attack":1.02,"defend":0.94,"brake":1.0,"drift":0.38},
	{"look":0.96,"attack":0.96,"defend":1.18,"brake":1.04,"drift":0.58}]
var _vehicle_ref: WeakRef
var v:
	get: return _vehicle_ref.get_ref() if _vehicle_ref!=null else null
var track
var tier := "normal"
var style: Dictionary
var rng_state := 1
var corner := 0.69
var brake_use := 0.73
var throttle_use := 0.9
var pace_commitment := 1.0
var look_ahead := 1.0
var nerve := 0.62
var precision := 0.65
var blunder_rate := 0.28
var reaction_time := 0.3
var aggression := 0.54
var drift_skill := 0.22
var strict_limits := false
var line_bias := 0.0
var apex_shift := 0.0
var error_bias := 0.0
var noise_phase := 0.0
var noise_amp := 0.0
var drift := 0.0
var drift_target := 0.0
var drift_timer := 0.0
var drift_hold := 0.0
var drift_cooldown := 1.2
var drift_corner_used := false
var blunder_left := 0.0
var blunder_next := 4.0
var blunder_kind := 0
var wide_pull := 0.0
var wide_side := 1.0
var lane := 0.0
var lane_target := 0.0
var pass_side := 0.0
var pass_hold := 0.0
var _pass_target_ref: WeakRef
var pass_target:
	get: return _pass_target_ref.get_ref() if _pass_target_ref!=null else null
	set(value): _pass_target_ref=weakref(value) if value!=null else null
var reaction_left := 0.0
var stuck_time := 0.0
var reverse_time := 0.0
var target_speed := 0.0
var steer_sm := 0.0
var speed_profile := PackedFloat64Array()

func _init(vehicle,track_data,options: Dictionary = {}) -> void:
	_vehicle_ref=weakref(vehicle)
	track=track_data
	tier=str(options.get("tier","normal"))
	var seed_value := int(options.get("seed",1))
	var d: Dictionary=DIFFICULTY.get(tier,DIFFICULTY.normal)
	var jitter := float(options.get("jitter",0.0))
	rng_state=((seed_value*7919+11)*2654435761)&0xffffffff
	style=STYLES[posmod(seed_value,STYLES.size())]
	corner=d.corner*(1.0-jitter*0.6)+(_random()-0.5)*0.02
	brake_use=d.brake
	throttle_use=d.throttle
	pace_commitment=d.commitment*(0.99+_random()*0.02)
	look_ahead=d.look
	nerve=clampf(d.nerve-jitter+(_random()-0.5)*0.12,0.12,1.0)
	precision=clampf(d.precision-jitter+(_random()-0.5)*0.14,0.08,1.0)
	blunder_rate=d.blunder*(0.55+_random()*0.9)
	reaction_time=d.reaction*(0.75+_random()*0.6)
	aggression=float(options.get("aggression",clampf(d.aggression+(_random()-0.5)*0.3,0.0,1.0)))
	drift_skill=clampf(d.drift+(style.drift-0.5)*0.24+(v.phys.offroad-0.5)*0.12,0.0,1.0)
	if options.has("pace"): corner=float(options.pace)
	line_bias=(_random()-0.5)*0.8*(1.0-precision)
	apex_shift=(_random()-0.5)*0.5*(1.0-precision)
	error_bias=(_random()-0.5)*0.05*(1.5-precision)
	noise_phase=seed_value*2.399
	noise_amp=(1.0-precision)*1.5
	drift_cooldown=1.2+_random()*1.4
	blunder_next=4.0+_random()*10.0
	strict_limits=bool(options.get("strict_limits",false))
	build_speed_profile()

func _random() -> float:
	rng_state=(rng_state*1664525+1013904223)&0xffffffff
	return rng_state/4294967296.0

func build_speed_profile() -> void:
	var p: Dictionary=v.phys
	var count: int=track.n
	speed_profile.resize(count)
	var grip_use := clampf(corner*((0.60 if v.powertrain.electric else 0.69) if strict_limits else 1.0),0.38,0.985)
	var lateral_budget: float=p.grip*2.3*grip_use
	var cap: float=p.top*0.995
	for i in range(count):
		var curvature := maxf(absf(track.line_curv[i]),0.000001)
		var denominator: float=curvature-lateral_budget*p.down
		var corner_speed := sqrt(lateral_budget/denominator) if denominator>0.000001 else cap
		speed_profile[i]=clampf(corner_speed,9.0,cap)
	var brake_skill := clampf(brake_use*style.brake,0.4,0.995)
	for _pass in range(3):
		for step_index in range(count):
			var i := count-1-step_index
			var next := (i+1)%count
			var next_speed := speed_profile[next]
			var tyre_brake: float=p.grip*2.3*0.62*(1.0+p.down*next_speed*next_speed)
			var decel := minf(p.brake,tyre_brake)*brake_skill
			speed_profile[i]=minf(speed_profile[i],sqrt(next_speed*next_speed+2.0*decel*track.ds))
		for step_index in range(count):
			var i := (step_index+1)%count
			var previous := posmod(i-1,count)
			var previous_speed := speed_profile[previous]
			var accel: float=p.base*maxf(0.0,1.0-pow(previous_speed/p.top,2.0))*throttle_use
			speed_profile[i]=minf(speed_profile[i],sqrt(previous_speed*previous_speed+2.0*accel*track.ds))

func line_offset_at(i: int) -> float:
	return track.line_offset[i]*(0.55 if strict_limits else 1.0)

func wander(dt: float) -> void:
	drift_timer-=dt
	if drift_timer<=0.0:
		drift_timer=1.5+_random()*2.5
		drift_target=(_random()-0.5)*2.0*(1.0-precision)*0.8
	drift=lerpf(drift,drift_target,1.0-exp(-1.1*dt))

func mood(dt: float,at_corner: bool,side: float) -> int:
	blunder_left=maxf(0.0,blunder_left-dt)
	var pull_to := 1.0 if blunder_left>0.0 and blunder_kind==1 else 0.0
	if pull_to>0.0: wide_side=side
	wide_pull=lerpf(wide_pull,pull_to,1.0-exp(-(2.4 if pull_to>0.0 else 1.0)*dt))
	blunder_next-=dt
	if blunder_next<=0.0:
		blunder_next=8.0+_random()*14.0
		if at_corner and blunder_rate>0.0 and _random()<blunder_rate*0.4:
			blunder_left=0.6+_random()*1.1
			blunder_kind=1 if _random()<0.6 else 2
	return blunder_kind if blunder_left>0.0 else 0

func read_traffic(rivals: Array) -> Dictionary:
	var my_w: float=v.spec.body.W*0.5
	var my_l: float=v.spec.body.L*0.5
	var tr := {"ahead":null,"gap":INF,"aheadSide":0.0,"blocker":null,"blockerGap":INF,"alongside":null,"nearSide":0.0,"behind":null,"behindGap":INF,"behindSide":0.0,"nearby":[]}
	var ahead_d := INF
	var blocker_d := INF
	var behind_d := INF
	for other in rivals:
		if other==v: continue
		var dx: float=other.pos.x-v.pos.x
		var dz: float=other.pos.z-v.pos.z
		var distance := sqrt(dx*dx+dz*dz)
		if distance>90.0: continue
		var along: float=dx*v.forward.x+dz*v.forward.z
		var side: float=dx*v.right.x+dz*v.right.z
		var reach: float=my_l+other.spec.body.L*0.5
		if distance<55.0 and absf(side)<track.half_width*1.5 and absf(along)<48.0:
			tr.nearby.append({"car":other,"along":along,"side":side})
		if along>0.5 and absf(side)<my_w+other.spec.body.W*0.5+4.2 and distance<ahead_d:
			tr.ahead=other
			ahead_d=distance
			tr.aheadSide=side
			tr.gap=along-reach
		if along>0.5 and absf(side)<my_w+other.spec.body.W*0.5+1.35 and distance<blocker_d:
			tr.blocker=other
			blocker_d=distance
			tr.blockerGap=along-reach
		if absf(along)<reach*1.25 and absf(side)<my_w+other.spec.body.W*0.5+0.4 and (tr.alongside==null or absf(side)<absf(tr.nearSide)):
			tr.alongside=other
			tr.nearSide=side
		if along< -0.5 and absf(side)<my_w+other.spec.body.W*0.5+4.2 and distance<behind_d:
			tr.behind=other
			behind_d=distance
			tr.behindGap=-along-reach
			tr.behindSide=side
	return tr

func _record_for(nearby: Array,car) -> Dictionary:
	for record in nearby:
		if record.car==car: return record
	return {}

func _lane_clearance(side: float,base: float,width: float,edge: float,nearby: Array) -> float:
	var want_lane := clampf(base+side*width,-edge,edge)
	var free := edge-absf(want_lane)
	for record in nearby:
		if record.car==pass_target or record.along< -5.0 or record.along>26.0: continue
		var need: float=v.spec.body.W*0.5+record.car.spec.body.W*0.5+0.65
		free=minf(free,absf(record.car.surface.lateral-want_lane)-need)
	return free

func pass_plan(dt: float,tr: Dictionary,speed: float) -> void:
	pass_hold=maxf(0.0,pass_hold-dt)
	var held := _record_for(tr.nearby,pass_target) if pass_target!=null else {}
	if not held.is_empty():
		var clear_length: float=(v.spec.body.L+pass_target.spec.body.L)*0.5+2.2
		if held.along< -clear_length:
			pass_target=null
			pass_side=0.0
			pass_hold=0.0
			held={}
	if pass_target!=null and held.is_empty():
		pass_target=null
		pass_side=0.0
	var target=held.get("car",tr.ahead)
	if target==null or speed<10.0:
		if not held.is_empty() and pass_side!=0.0:
			lane_target=pass_side*(2.3+aggression*0.9)
			return
		pass_target=null
		pass_side=0.0
		lane_target=0.0
		return
	var record := _record_for(tr.nearby,target)
	var along := float(record.get("along",tr.gap))
	var gap: float=along-(v.spec.body.L+target.spec.body.L)*0.5
	var pass_start: float=26.0+aggression*9.0*style.attack
	if pass_target==null and gap<pass_start and speed>18.0: pass_target=target
	if pass_target!=null:
		var pass_record := _record_for(tr.nearby,pass_target)
		if pass_record.is_empty():
			pass_target=null
			pass_side=0.0
		else:
			var base := line_offset_at(pass_target.surface.index)
			var width := 2.5+aggression*0.9
			var edge: float=track.half_width-v.spec.body.W*0.5-0.7
			var left := _lane_clearance(-1.0,base,width,edge,tr.nearby)
			var right_free := _lane_clearance(1.0,base,width,edge,tr.nearby)
			var preferred := -signf(pass_record.side) if absf(pass_record.side)>0.8 else 0.0
			var best := -1.0 if left+(0.45 if preferred<0.0 else 0.0)>=right_free+(0.45 if preferred>0.0 else 0.0) else 1.0
			var best_free := left if best<0.0 else right_free
			if pass_side==0.0 or _lane_clearance(pass_side,base,width,edge,tr.nearby)< -0.15:
				pass_side=best if best_free>0.2 else 0.0
				pass_hold=0.45
			if pass_side!=0.0 and pass_hold<=0.0 and gap>pass_start+12.0:
				pass_target=null
				pass_side=0.0
			lane_target=clampf(base+pass_side*width,-edge,edge)-base
			if tr.alongside!=null and signf(tr.nearSide)==signf(pass_side): lane_target*=lerpf(0.3,0.75,aggression)
			return
	lane_target=0.0

func update(dt: float,rivals: Array,race_state: Dictionary) -> Dictionary:
	var p: Dictionary=v.phys
	var speed: float=v.speed
	var i: int=v.surface.index
	var max_steer := Vehicle.max_steer_angle(p,speed)
	if race_state.state!="racing":
		drift_hold=0.0
		if race_state.state=="countdown":
			reaction_left=maxf(0.0,reaction_left-dt) if race_state.lights_out else reaction_time*(0.8+_random()*0.5)+0.05
			if race_state.lights_out and reaction_left<=0.0: return {"throttle":1.0}
		return {"brake":0.0 if race_state.lights_out else 1.0}
	if reaction_left>0.0:
		reaction_left=maxf(0.0,reaction_left-dt)
		return {}
	drift_hold=maxf(0.0,drift_hold-dt)
	drift_cooldown=maxf(0.0,drift_cooldown-dt)
	var track_yaw := atan2(-track.tx[i],track.tz[i])
	var misalign := wrapf(track_yaw-v.yaw,-PI,PI)
	stuck_time=stuck_time+dt if speed<2.2 else 0.0
	if (absf(misalign)>1.5 or stuck_time>lerpf(2.6,1.1,precision)) and reverse_time<=0.0:
		reverse_time=0.9 if absf(misalign)>1.5 else 0.5
		stuck_time=0.0
	if reverse_time>0.0:
		reverse_time-=dt
		return {"steer":clampf(misalign*1.4,-1.0,1.0)*(-1.0 if reverse_time>0.25 else 1.0),"reverse":reverse_time>0.25,"brakeReverse":true}
	wander(dt)
	var bend := 0.0
	for k in range(7): bend=maxf(bend,absf(track.line_curv[(i+k*4)%track.n]))
	if bend<0.0062 and drift_hold<=0.0: drift_corner_used=false
	var side := -signf(line_offset_at(i))
	var mistake := 0 if strict_limits else mood(dt,bend>0.0055,side if side!=0.0 else 1.0)
	var tr := read_traffic(rivals)
	pass_plan(dt,tr,speed)
	lane=lerpf(lane,lane_target,1.0-exp(-lerpf(1.4,2.8,aggression)*dt))
	var line_sign := signf(line_offset_at(i))
	var hunted: bool=tr.behind!=null and tr.behindGap<15.0 and tr.behind.speed>speed+2.5
	var lapped: bool=tr.behind!=null and tr.behind.progress-v.progress>0.3*track.length
	if hunted and line_sign!=0.0 and (lapped or aggression<0.45):
		lane=lerpf(lane,-line_sign*2.8,1.0-exp(-1.8*dt))
	elif hunted and tr.alongside==null and aggression>0.55:
		var cover := signf(tr.behindSide)
		if cover==0.0: cover=line_sign
		lane=lerpf(lane,cover*0.7*style.defend,1.0-exp(-1.2*dt))
	var look: float=clampf(5.5+speed*0.62,6.5,26.0)*style.look*look_ahead*(1.0+apex_shift*0.5)
	var j: int=track.idx(i*track.ds+look)
	var lead: int=track.idx(i*track.ds+clampf(3.0+speed*0.3,3.0,15.0))
	var cautious := minf(speed_profile[i],speed_profile[lead])
	var raw: float=(minf(cautious,speed_profile[track.idx(i*track.ds+maxf(15.0,speed*0.7))]) if strict_limits else lerpf(cautious,speed_profile[i],precision))*pace_commitment
	var ceiling := INF
	var lift := 0.0
	var draft := 0.0
	if tr.blocker!=null:
		var closing: float=speed-tr.blocker.speed
		if tr.blockerGap>4.0: draft=clampf((22.0-tr.blockerGap)/18.0,0.0,1.0)
		ceiling=tr.blocker.speed+clampf((tr.blockerGap-7.0)*1.1,0.0,16.0)
		if tr.blockerGap<9.5 and closing>2.5: lift=clampf((closing-2.5)/7.0+(9.5-tr.blockerGap)/8.0,0.0,1.0)
		if tr.blockerGap<5.0 and closing>4.0: lift=1.0
		if tr.alongside!=null and tr.blockerGap<12.0 and closing>4.0: lift=maxf(lift,0.45*(1.0-aggression*0.6))
	var noise := sin(race_state.clock*0.6+noise_phase)*noise_amp*0.35
	var assist := clampf((1.0-p.drift)*2.2/0.5,0.0,1.0)
	var nerve_factor := 1.0+0.15*(1.0-precision) if mistake==1 else 0.9 if mistake==2 else 1.0
	var corner_line := clampf(raw*nerve_factor*lerpf(0.9,1.0,assist)*(1.0+error_bias)*clampf(1.0-v.off_track*6.0*0.12,0.6,1.0)*(1.0+draft*0.035),6.0,p.top*1.02)
	var plan := minf(corner_line,ceiling)
	target_speed=plan
	var aim_line := line_offset_at(j)+line_bias+drift+lane+noise
	var run_wide_to: float=wide_side*(track.half_width+0.5+(1.0-precision)*4.5)
	var want_offset := clampf(lerpf(aim_line,run_wide_to,wide_pull) if wide_pull>0.01 else aim_line,-track.half_width-2.6,track.half_width+2.6)
	var dx: float=track.px[j]+track.rx[j]*want_offset-v.pos.x
	var dz: float=track.pz[j]+track.rz[j]*want_offset-v.pos.z
	var distance := maxf(0.0001,sqrt(dx*dx+dz*dz))
	var alpha := atan2(dx*v.right.x+dz*v.right.z,maxf(0.4,dx*v.forward.x+dz*v.forward.z))
	var beta := clampf(wrapf(v.yaw-atan2(-v.vx,v.vz),-PI,PI),-0.6,0.6) if speed>5.0 and v.forward_speed>2.0 else 0.0
	var desired_omega := 2.0*speed*sin(alpha+beta)/distance
	var steer_angle := atan(desired_omega*p.wb/maxf(2.5,speed))-beta*0.85+clampf(0.0055*desired_omega*speed,-0.12,0.12)
	var steer_want := clampf(steer_angle/maxf(0.0001,max_steer),-1.0,1.0)
	steer_sm=lerpf(steer_sm,steer_want,1.0-exp(-lerpf(8.0,20.0,precision)*dt))
	var error := plan-speed
	var authority := clampf(lerpf(0.55,1.0,nerve)*brake_use*style.brake*(0.8 if mistake==1 else 1.0),0.9 if strict_limits else 0.0,1.0)
	var throttle := 0.0
	var brake := 0.0
	if error>0.5: throttle=clampf(error/4.5,0.12,1.0)
	elif error< -0.5: brake=clampf(-error/5.5,0.15,1.0)*authority
	else: throttle=0.35
	throttle=clampf(throttle*lerpf(1.0,throttle_use,clampf((speed-7.0)/10.0,0.0,1.0))*(1.0-lift),0.0,1.0)
	if lift>0.85 and speed>12.0:
		throttle=0.0
		brake=maxf(brake,0.25)
	brake*=clampf(1.0-lerpf(1.25,0.55,nerve)*absf(steer_sm),0.25,1.0)
	var unease := clampf((absf(v.slip)-0.12)/0.38,0.0,1.0)
	var save := lerpf(0.55,1.0,precision)
	brake*=1.0-unease*save
	throttle*=1.0-0.65*unease*save
	var drift_opportunity: bool=not strict_limits and drift_skill>=0.35 and bend>0.0072 and speed>14.0 and speed<(42.0 if p.offroad>=0.8 else 38.0) and plan<(47.0 if p.offroad>=0.8 else 42.0) and absf(steer_sm)>0.20 and brake<0.32 and absf(v.slip)<0.28 and v.off_track<0.08 and tr.alongside==null and (tr.blocker==null or tr.blockerGap>12.0)
	if drift_opportunity and not drift_corner_used and drift_cooldown<=0.0 and drift_hold<=0.0:
		drift_corner_used=true
		if _random()<drift_skill:
			drift_hold=(0.22+drift_skill*(0.36 if p.offroad>=0.8 else 0.25))*(0.9+_random()*0.2)
			drift_cooldown=3.2+_random()*1.2
	var handbrake := drift_hold>0.0
	if handbrake:
		brake=0.0
		throttle=maxf(throttle,0.52+drift_skill*0.18)
	return {"throttle":throttle,"brake":brake,"steer":steer_sm,"handbrake":handbrake,"reverse":false}
