class_name NativeAI
extends RefCounted

const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const DIFFICULTY := {
	"easy":{"corner":0.56,"brake":0.56,"throttle":0.78,"nerve":0.34,"precision":0.32,"reaction":0.46,"aggression":0.28,"commitment":0.92},
	"normal":{"corner":0.69,"brake":0.73,"throttle":0.9,"nerve":0.62,"precision":0.65,"reaction":0.3,"aggression":0.54,"commitment":0.97},
	"hard":{"corner":0.88,"brake":0.95,"throttle":0.99,"nerve":0.95,"precision":0.96,"reaction":0.08,"aggression":0.78,"commitment":0.95},
	"insane":{"corner":0.985,"brake":1.0,"throttle":1.0,"nerve":1.0,"precision":0.999,"reaction":0.025,"aggression":0.99,"commitment":1.0}}
const STYLES := [
	{"look":1.08,"attack":0.88,"defend":1.12,"brake":1.08},
	{"look":0.92,"attack":1.14,"defend":0.82,"brake":0.94},
	{"look":1.0,"attack":1.02,"defend":0.94,"brake":1.0},
	{"look":0.96,"attack":0.96,"defend":1.18,"brake":1.04}]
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
var nerve := 0.62
var precision := 0.65
var reaction_time := 0.3
var aggression := 0.54
var strict_limits := false
var qualifying_attack := PackedFloat64Array()
var line_bias := 0.0
var apex_shift := 0.0
var error_bias := 0.0
var noise_phase := 0.0
var noise_amp := 0.0
var drift := 0.0
var drift_target := 0.0
var drift_timer := 0.0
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
var recovery_cooldown := 0.0
var target_speed := 0.0
var steer_sm := 0.0
var anticipates_turns := false
var road_room := 0.0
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
	nerve=clampf(d.nerve-jitter+(_random()-0.5)*0.12,0.12,1.0)
	precision=clampf(d.precision-jitter+(_random()-0.5)*0.14,0.08,1.0)
	brake_use *= lerpf(.97, 1.0, _random())
	reaction_time=d.reaction*(0.75+_random()*0.6)
	aggression=float(options.get("aggression",clampf(d.aggression+(_random()-0.5)*0.3,0.0,1.0)))
	if options.has("pace"): corner=float(options.pace)
	line_bias=(_random()-0.5)*0.8*(1.0-precision)
	apex_shift=(_random()-0.5)*0.5*(1.0-precision)
	error_bias=(_random()-0.5)*0.05*(1.5-precision)
	noise_phase=seed_value*2.399
	noise_amp=(1.0-precision)*1.5
	strict_limits=bool(options.get("strict_limits",false))
	build_speed_profile()
	if strict_limits and anticipates_turns:
		var banker := speed_profile
		build_speed_profile(true)
		qualifying_attack = speed_profile
		speed_profile = banker

func _random() -> float:
	rng_state=(rng_state*1664525+1013904223)&0xffffffff
	return rng_state/4294967296.0

func build_speed_profile(flying_attempt: bool = false) -> void:
	var p: Dictionary=v.phys
	var count: int=track.n
	speed_profile = PackedFloat64Array()
	speed_profile.resize(count)
	# Every circuit tier uses the same predictive racing line; the skill tier
	# changes pace, braking, precision and nerve instead of unlocking a different
	# path-planning algorithm at the Hard cutoff.
	anticipates_turns = track.mode != "drag"
	if anticipates_turns:
		track.prepare_driver_line()
		road_room = track.driver_line_room()
	var qualifying_grip := 0.60 if v.powertrain.electric else 0.69
	if flying_attempt: qualifying_grip = lerpf(qualifying_grip,1.0,.42)
	var grip_use := clampf(corner*(qualifying_grip if strict_limits else 1.0),0.38,0.985)
	var lateral_budget: float=p.grip*2.3*grip_use
	# Cars with a loose rear need more reserve when transferring load at turn-in.
	var rear_reserve := clampf((float(p.drift)-.72)/.08,0.0,1.0)
	if anticipates_turns:
		lateral_budget *= lerpf(.94,1.05,road_room)*lerpf(1.0,lerpf(.90,.94,road_room),rear_reserve)
	var cap: float=p.top*0.995
	for i in range(count):
		var curvature := maxf((track.driver_curvature[i] if anticipates_turns else absf(track.line_curv[i])),0.000001)
		var denominator: float=curvature-lateral_budget*p.down
		var corner_speed := sqrt(lateral_budget/denominator) if denominator>0.000001 else cap
		speed_profile[i]=clampf(corner_speed,9.0,cap)
	var brake_skill := clampf(brake_use*style.brake,0.4,0.995)
	for _pass in range(3):
		for step_index in range(count):
			var i := count-1-step_index
			var next := (i+1)%count
			var next_speed := speed_profile[next]
			# Retain a margin for pressure buildup and the selected front/rear bias.
			var brake_grip := 0.62 if v.network_stock else 0.71
			var tyre_brake: float=p.grip*2.3*brake_grip*(1.0+p.down*next_speed*next_speed)
			var decel := minf(p.brake,tyre_brake)*brake_skill
			if anticipates_turns:
				# Cornering and braking share the tyres. Start braking earlier through linked bends.
				var available: float = lateral_budget*(1.0+p.down*next_speed*next_speed)
				var lateral := clampf(next_speed*next_speed*track.driver_curvature[next]/available,0.0,1.0)
				decel *= lerpf(1.0,lerpf(.92,.94,road_room),rear_reserve)*lerpf(.82,.86,road_room)*sqrt(1.0-.65*lateral*lateral)
			speed_profile[i]=minf(speed_profile[i],sqrt(next_speed*next_speed+2.0*decel*track.ds))
		for step_index in range(count):
			var i := (step_index+1)%count
			var previous := posmod(i-1,count)
			var previous_speed := speed_profile[previous]
			var accel: float=p.base*maxf(0.0,1.0-pow(previous_speed/p.top,2.0))*throttle_use
			speed_profile[i]=minf(speed_profile[i],sqrt(previous_speed*previous_speed+2.0*accel*track.ds))

func line_offset_at(i: int) -> float:
	if anticipates_turns: return track.driver_offset[i]
	return track.line_offset[i]*(0.55 if strict_limits else .82)

func wander(dt: float) -> void:
	drift_timer-=dt
	if drift_timer<=0.0:
		drift_timer=1.5+_random()*2.5
		drift_target=(_random()-0.5)*2.0*(1.0-precision)*0.8
	drift=lerpf(drift,drift_target,1.0-exp(-1.1*dt))

func read_traffic(rivals: Array) -> Dictionary:
	var own: Vehicle=v
	var position := own.pos
	var forward := own.forward
	var right := own.right
	var station: float=own.surface.s
	var lateral: float=own.surface.lateral
	var my_w: float=own.spec.body.W*0.5
	var my_l: float=own.spec.body.L*0.5
	var tr := {"ahead":null,"gap":INF,"aheadSide":0.0,"blocker":null,"blockerGap":INF,"alongside":null,"nearSide":0.0,"behind":null,"behindGap":INF,"behindSide":0.0,"nearby":[],"obstacle":null,"obstacleDistance":INF}
	var ahead_d := INF
	var blocker_d := INF
	var behind_d := INF
	for other in rivals:
		if other==own: continue
		var dx: float=other.pos.x-position.x
		var dz: float=other.pos.z-position.z
		var distance := sqrt(dx*dx+dz*dz)
		if distance>90.0: continue
		# Nearby tarmac can belong to the opposite leg of a hairpin.
		var road_delta := wrapf(float(other.surface.s)-station,-track.length*.5,track.length*.5)
		if absf(road_delta)>distance*1.8+12.0: continue
		var along: float=dx*forward.x+dz*forward.z
		var side: float=dx*right.x+dz*right.z
		var reach: float=my_l+other.spec.body.L*0.5
		if own.started and other.speed < 4.0 and absf(float(other.surface.lateral)-lateral) < 7.0:
			var road_gap: float = fposmod(float(other.surface.s)-station,track.length)
			if road_gap < 65.0 and road_gap < tr.obstacleDistance:
				tr.obstacle = other
				tr.obstacleDistance = road_gap
		if distance<55.0 and absf(side)<track.half_width*1.5 and absf(along)<48.0:
			tr.nearby.append({"car":other,"along":along,"side":side})
		if along>0.5 and absf(side)<my_w+other.spec.body.W*0.5+4.2 and distance<ahead_d:
			tr.ahead=other
			ahead_d=distance
			tr.aheadSide=side
			tr.gap=along-reach
		if along>0.5 and absf(side)<my_w+other.spec.body.W*0.5+0.45 and distance<blocker_d:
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
	# Use track-relative clearance for a parked car: steering towards the passing
	# lane changes the driver's heading before the rear axle has cleared it.
	var obstacle = pass_target if pass_target != null and pass_target.speed < 4.0 else tr.obstacle
	if obstacle != null and obstacle.speed < 4.0 and v.started:
		var along: float = fposmod(float(obstacle.surface.s)-v.surface.s+track.length*.5,track.length)-track.length*.5
		if along > -6.0 and along < 65.0 and absf(float(obstacle.surface.lateral)-v.surface.lateral) < 6.5:
			var edge: float = track.half_width-v.spec.body.W*.5-.6
			var center: float = obstacle.surface.lateral
			var clearance: float = (obstacle.spec.body.W+v.spec.body.W)*.5+2.0
			if pass_target != obstacle or pass_side == 0.0:
				pass_target = obstacle
				var left := _lane_clearance(-1.0,center,clearance,edge,tr.nearby)
				var right := _lane_clearance(1.0,center,clearance,edge,tr.nearby)
				pass_side = -1.0 if left > right else 1.0
			lane_target = clampf(center+pass_side*clearance,-edge,edge)-line_offset_at(v.surface.index)
			return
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
			var base: float = pass_target.surface.lateral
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
				lane_target=0.0
				return
			lane_target=clampf(base+pass_side*width,-edge,edge)-line_offset_at(pass_target.surface.index)
			if tr.alongside!=null and signf(tr.nearSide)==signf(pass_side): lane_target*=lerpf(0.3,0.75,aggression)
			return
	lane_target=0.0

# Meter the driver's accelerator against the available longitudinal force
# on the driven wheels. The suspension and the tyre solver remain the only
# source of grip. Human and remote inputs never pass through this controller.
func _traction_pedal(own: Vehicle, pedal: float) -> float:
	if pedal<=0.0 or own.network_stock or not own.dynamics.ready:
		return pedal
	var m:=own.powertrain
	var drive:float=Vehicle.wheel_force(m,own.driven_wheel_speed,own.gear)/m.mass
	if drive<.1:return pedal
	var split:float=1. if m.drive=="FWD" else 0. if m.drive=="RWD" else own.setup.values.frontSplit*.01
	var limit:=1.0
	for axle in 2:
		var share:=split if axle==0 else 1.-split
		if share<.01:continue
		var budget:=0.0
		var slip:=0.0
		for i in range(2*axle,2*axle+2):
			var w=own.dynamics.wheels[i]
			var lateral:=clampf(w.fy/maxf(.01,w.normal*w.mu.y),-1.,1.)
			budget+=w.normal*w.mu.x*sqrt(1.-lateral*lateral)
			slip=maxf(slip,w.kappa)
		var recovery:=1.-.83*smoothstep(.115,.34,slip)
		limit=minf(limit,budget*lerpf(.88,.97,precision)*recovery/(drive*share))
	return minf(pedal,limit)

func update(dt: float,rivals: Array,race_state: Dictionary) -> Dictionary:
	var own: Vehicle=v
	var p: Dictionary=own.phys
	var speed: float=own.speed
	var i: int=own.surface.index
	var max_steer := Vehicle.max_steer_angle(p,speed)
	if race_state.state!="racing":
		if race_state.state=="countdown":
			reaction_left=maxf(0.0,reaction_left-dt) if race_state.lights_out else reaction_time*(0.8+_random()*0.5)+0.05
			if race_state.lights_out and reaction_left<=0.0: return {"throttle":1.0}
		return {"brake":0.0 if race_state.lights_out else 1.0}
	if reaction_left>0.0:
		reaction_left=maxf(0.0,reaction_left-dt)
		return {}
	var track_yaw := atan2(-track.tx[i],track.tz[i])
	var misalign := wrapf(track_yaw-own.yaw,-PI,PI)
	recovery_cooldown = maxf(0.0,recovery_cooldown-dt)
	stuck_time=stuck_time+dt if speed<2.2 and recovery_cooldown<=0.0 else 0.0
	if (absf(misalign)>1.5 and speed<4.0 or stuck_time>lerpf(2.6,1.1,precision)) and reverse_time<=0.0 and recovery_cooldown<=0.0:
		reverse_time=1.5 if absf(misalign)>1.5 else 2.1
		recovery_cooldown = reverse_time + 2.5
		stuck_time=0.0
	if reverse_time>0.0:
		reverse_time-=dt
		return {"steer":-clampf(misalign*1.4 + pass_side,-1.0,1.0),"reverse":reverse_time>0.25,"brakeReverse":true}
	# Bank a valid qualifying time before attacking on the following attempt.
	if not qualifying_attack.is_empty() and own.valid_best > 0:
		speed_profile = qualifying_attack
		qualifying_attack = PackedFloat64Array()
	wander(dt)
	var tr := read_traffic(rivals)
	pass_plan(dt,tr,speed)
	lane=lerpf(lane,lane_target,1.0-exp(-lerpf(1.4,2.8,aggression)*dt))
	var line_sign := signf(line_offset_at(i))
	var hunted: bool=tr.behind!=null and tr.behindGap<15.0 and tr.behind.speed>speed+2.5
	var lapped: bool=tr.behind!=null and tr.behind.progress-own.progress>0.3*track.length
	if hunted and line_sign!=0.0 and (lapped or aggression<0.45):
		lane=lerpf(lane,-line_sign*2.8,1.0-exp(-1.8*dt))
	elif hunted and tr.alongside==null and aggression>0.55:
		var cover := signf(tr.behindSide)
		if cover==0.0: cover=line_sign
		lane=lerpf(lane,cover*0.7*style.defend,1.0-exp(-1.2*dt))
	var look: float=clampf(5.2+speed*0.46,6.3,22.0)*lerpf(1.0,style.look,.45)*(1.0+apex_shift*0.5)
	var prediction := 0.0
	if not own.network_stock and not anticipates_turns:
		# Allow for the steering rack and tyre response before following
		# a change of lane. Keep the low-speed recovery radius.
		look+=clampf((speed-6.)*.23,0.,10.)
	if anticipates_turns:
		prediction = .20
		look = clampf(3.0+speed*lerpf(.75,.80,road_room),5.0,45.0)*lerpf(1.0,style.look,.45)*(1.0+apex_shift*.5)
	var j: int=track.idx(own.surface.s+look+prediction*speed) if anticipates_turns else track.idx(i*track.ds+look)
	var lead: int=track.idx(own.surface.s+clampf(2.0+speed*.16,3.0,11.0))
	var cautious := minf(speed_profile[i],speed_profile[lead])
	var raw: float=(minf(cautious,speed_profile[track.idx(i*track.ds+maxf(15.0,speed*0.7))]) if strict_limits else lerpf(cautious,speed_profile[i],precision*.48))*pace_commitment
	var ceiling := INF
	var lift := 0.0
	var draft := 0.0
	if tr.blocker!=null:
		var closing: float=speed-tr.blocker.speed
		if tr.blockerGap>4.0: draft=clampf((22.0-tr.blockerGap)/18.0,0.0,1.0)
		ceiling=tr.blocker.speed+clampf((tr.blockerGap-1.4)*.92,0.0,22.0)
		# At walking pace the car must keep rolling to steer around an obstacle.
		if pass_side != 0.0 and tr.blocker.speed < 4.0 and tr.blockerGap < 17.0:
			ceiling = maxf(ceiling,3.5)
		if tr.blockerGap<9.5 and closing>2.5: lift=clampf((closing-2.5)/7.0+(9.5-tr.blockerGap)/8.0,0.0,1.0)
		if tr.blockerGap<5.0 and closing>4.0: lift=1.0
		if tr.alongside!=null and tr.blockerGap<12.0 and closing>4.0: lift=maxf(lift,0.45*(1.0-aggression*0.6))
	var noise := sin(race_state.clock*0.6+noise_phase)*noise_amp*0.35
	var assist := clampf((1.0-p.drift)*2.2/0.5,0.0,1.0)
	var corner_line := clampf(raw*lerpf(0.9,1.0,assist)*(1.0+error_bias)*clampf(1.0-own.off_track*6.0*0.12,0.6,1.0)*(1.0+draft*0.035),6.0,p.top*1.02)
	var plan := minf(corner_line,ceiling)
	target_speed=plan
	var aim_line := line_offset_at(j)+line_bias+drift+lane+noise
	if not own.network_stock and pass_target!=null and pass_side!=0.0:
		# The passing lane is relative to the rival. Reusing the racing line
		# at the lookahead point can steer back across it before clearing.
		aim_line += line_offset_at(pass_target.surface.index)-line_offset_at(j)
	var edge: float = track.half_width - own.spec.body.W * .5 - .3
	var want_offset := clampf(aim_line, -edge, edge)
	var dx: float=track.px[j]+track.rx[j]*want_offset-own.pos.x-own.vx*prediction
	var dz: float=track.pz[j]+track.rz[j]*want_offset-own.pos.z-own.vz*prediction
	var distance := maxf(0.0001,sqrt(dx*dx+dz*dz))
	var alpha := atan2(dx*own.right.x+dz*own.right.z,maxf(0.4,dx*own.forward.x+dz*own.forward.z))
	var beta := clampf(wrapf(own.yaw-atan2(-own.vx,own.vz),-PI,PI),-0.6,0.6) if speed>5.0 and own.forward_speed>2.0 else 0.0
	var desired_omega := 2.0*speed*sin(alpha+beta-own.omega*prediction*1.1)/distance
	var steer_angle := atan(desired_omega*p.wb/maxf(2.5,speed))-beta*0.85
	if anticipates_turns:
		var feedforward := clampf(.013*desired_omega*speed,-.20,.20)
		steer_angle += feedforward+.10*(desired_omega-own.omega)
	else:
		steer_angle += clampf(.0055*desired_omega*speed,-.12,.12)
		if not own.network_stock:
			steer_angle+=clampf(.085*(desired_omega-own.omega),-.12,.12)
	var steer_want := clampf(steer_angle/maxf(0.0001,max_steer),-1.0,1.0)
	steer_sm=lerpf(steer_sm,steer_want,1.0-exp(-lerpf(8.0,20.0,precision)*dt))
	var error := plan-speed
	var authority := clampf(lerpf(0.55,1.0,nerve)*brake_use*style.brake,0.9 if strict_limits else 0.0,1.0)
	var throttle := 0.0
	var brake := 0.0
	if error>0.5: throttle=clampf(error/lerpf(4.5,1.6,precision),0.18,1.0)
	elif error< -0.5: brake=clampf(-error/(2.0 if anticipates_turns else 5.5),0.15,1.0)*authority
	else: throttle=0.35
	throttle=clampf(throttle*lerpf(1.0,throttle_use,clampf((speed-7.0)/10.0,0.0,1.0))*(1.0-lift),0.0,1.0)
	if lift>0.85 and speed>12.0:
		throttle=0.0
		brake=maxf(brake,0.25)
	var steering_relief := .25 if anticipates_turns else lerpf(1.25,.55,nerve)
	brake*=clampf(1.0-steering_relief*absf(steer_sm),0.25,1.0)
	var unease := clampf((absf(own.slip)-0.12)/0.38,0.0,1.0)
	var save := lerpf(0.55,1.0,precision)
	brake*=1.0-unease*save
	throttle*=1.0-0.65*unease*save
	return {"throttle":_traction_pedal(own,throttle),"brake":brake,"steer":steer_sm,"reverse":false}
