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
var defend_time := 0.0
var defend_offset := 0.0
var defense_used := false
var launch_lane := 0.
var launch_elapsed := 0.
var in_lap_time := 0.
var lane_min := -INF
var lane_max := INF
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
var agility := 0.0
# Small private notes per section. The next lap responds to this driver's
# own grip and mistakes, never to the human driver's position or lap time.
var section_limits := PackedFloat32Array()
var section_index := -1
var clean_section := false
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
	# Silver and Gold share the hard reward tier. Gold drivers brake
	# closer to the limit and carry more speed, without extra engine power.
	if tier=="hard" and options.get("league","")=="gold":
		corner = lerpf(corner,DIFFICULTY.insane.corner,.46)
		pace_commitment = lerpf(pace_commitment,1.,.51)
		brake_use = lerpf(brake_use,1.,.42)
		reaction_time *= .7
		aggression = lerpf(aggression,.99,.42)
	if options.has("pace"): corner=float(options.pace)
	line_bias=(_random()-0.5)*0.8*(1.0-precision)
	apex_shift=(_random()-0.5)*0.5*(1.0-precision)
	error_bias=(_random()-0.5)*0.05*(1.5-precision)
	noise_phase=seed_value*2.399
	noise_amp=(1.0-precision)*1.5
	strict_limits=bool(options.get("strict_limits",false))
	build_speed_profile()
	section_limits.resize(ceili(track.length/36.))
	section_limits.fill(1.)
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
	# A long preview cuts across the inside kerb in a high-grip car.
	agility = smoothstep(6.1,7.65,p.grip)
	var qualifying_grip := 0.60 if v.powertrain.electric else 0.69
	if flying_attempt: qualifying_grip = lerpf(qualifying_grip,1.0,lerpf(.42,.90,precision))
	var grip_use := clampf(corner*(qualifying_grip if strict_limits else 1.0),0.38,0.985)
	var lateral_budget: float=p.grip*2.3*grip_use
	# Cars with a loose rear need more reserve when transferring load at turn-in.
	var rear_reserve := clampf((float(p.drift)-.72)/.08,0.0,1.0)
	if anticipates_turns:
		lateral_budget *= lerpf(.94,1.05,road_room)*lerpf(1.0,lerpf(.90,.94,road_room),rear_reserve)
	# A skilled driver meters the pedal on exit and needs a smaller
		# reserve with a loose rear. Keep the braking margin on faster entries.
		if tier=="insane" and not strict_limits:
			lateral_budget *= 1.0 + lerpf(.03,.085,rear_reserve)*(1.-agility)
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
		# For a hot lap let the real engine, ratios and driven tyres determine
		# acceleration out of a bend. The backward pass still owns the braking point.
		if tier=="insane" and not strict_limits: continue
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
	var station: float=own.surface.s
	var lateral: float=own.surface.lateral
	var tr := {"ahead":null,"gap":INF,"blocker":null,"blockerGap":INF,"blockerSpeed":0.0,
		"behind":null,"behindGap":INF,"behindSide":0.0,"nearby":[]}
	var edge: float = track.half_width - own.spec.body.W*.5 - .35
	lane_min = -edge
	lane_max = edge
	for other in rivals:
		if other==own: continue
		var distance_sq := own.pos.distance_squared_to(other.pos)
		if distance_sq>90.*90.: continue
		# Compare stations, not headings. The inside of a bend, a different
		# leg of a hairpin and the finish-line seam all matter in a pack.
		var along := wrapf(float(other.surface.s)-station,-track.length*.5,track.length*.5)
		if absf(along)>sqrt(distance_sq)*1.8+12. or along < -42.: continue
		var side := float(other.surface.lateral)-lateral
		var reach: float=(own.spec.body.L+other.spec.body.L)*.5
		var width: float=(own.spec.body.W+other.spec.body.W)*.5
		var j: int=other.surface.index
		var forward: float = other.vx*track.tx[j]+other.vz*track.tz[j]
		var closing: float = own.speed-forward
		var crossing: float = other.vx*track.rx[j]+other.vz*track.rz[j]
		var gap := along-reach
		var overlap := absf(along)<reach+1.6
		var converge := absf(along-closing*.85)<reach+1.6
		if (overlap or converge) and absf(side)>width*.65:
			# Leave racing room on *both* sides, including while being passed.
			var predicted := clampf(crossing*.45,-1.2,1.2)
			if side>0.:lane_max=minf(lane_max,other.surface.lateral+minf(0.,predicted)-width-.85)
			else:lane_min=maxf(lane_min,other.surface.lateral+maxf(0.,predicted)+width+.85)
		if along<72.:
			tr.nearby.append({"car":other,"along":along,"side":side,"reach":reach,"width":width,
				"closing":closing,"across":crossing,"forward":forward})
		if along>0. and absf(side)<width+4.:
			if gap<tr.gap and (not overlap or absf(side)<width+.6):
				tr.ahead=other
				tr.gap=gap
			var cut_in := gap>0. and closing>.5 and gap<closing*1.35 and absf(side+clampf(crossing*.46,-1.5,1.5))<width+.35
			if gap<tr.blockerGap and (absf(side)<width+.35 or cut_in):
				tr.blocker=other
				tr.blockerSpeed=maxf(0.,forward)
				tr.blockerGap=gap
		if along<0. and absf(side)<width+4. and -along-reach<tr.behindGap:
			tr.behind=other
			tr.behindGap=-along-reach
			tr.behindSide=side
	if lane_min>lane_max:
		lane_min = lateral
		lane_max = lateral
	return tr

func _record_for(nearby: Array,car) -> Dictionary:
	for record in nearby:
		if record.car==car: return record
	return {}

func _inside(speed: float) -> float:
	var i: int = v.surface.index
	var j: int = track.idx(v.surface.s+clampf(1.45*speed,18.,85.))
	var bend: float = track.rx[i]*track.tx[j]+track.rz[i]*track.tz[j]
	return signf(bend) if absf(bend)>.115 else 0.

func _lane_score(side: float, record: Dictionary, width: float, edge: float, nearby: Array, inside: float) -> float:
	var base: float = record.car.surface.lateral
	var want := clampf(base+side*width,-edge,edge)
	var current: float = v.surface.lateral
	# A stationary car cannot yield. Require a full safety margin between
	# it and the track edge even when the narrow side means less steering.
	var safety := 1.65 if record.forward<4. else .8
	if (want-base)*side < record.width+safety: return -INF
	# Reject a lane if another car will occupy it during the manoeuvre.
	# In particular, check the blind spot and faster traffic coming from behind.
	var horizon := lerpf(.55,1.35,precision)
	var free := minf(2.5,edge-absf(want))
	for other in nearby:
		if other.car==record.car: continue
		var projected: float = other.along-other.closing*horizon
		if minf(other.along,projected)>other.reach+7. or maxf(other.along,projected)<-other.reach-2.: continue
		var side_now: float=other.car.surface.lateral
		var future := side_now+clampf(other.across*horizon,-1.7,1.7)
		var room: float = minf(absf(want-side_now),absf(want-future))-other.width-.55
		if room<0. or (side_now-current)*(side_now-want)<0.:return -INF
		free=minf(free,room)
	return free*.55-absf(want-current)*.38+inside*side*aggression*.72

func _end_attack() -> void:
	pass_target=null
	pass_side=0.
	pass_hold=0.

func pass_plan(dt: float, tr: Dictionary, speed: float) -> void:
	lane_target=0.
	pass_hold=maxf(0.,pass_hold-dt)
	var edge: float = track.half_width-v.spec.body.W*.5-.65
	var held := _record_for(tr.nearby,pass_target) if pass_target!=null else {}
	if not held.is_empty():
		var clear: bool = held.along < -held.reach-2.2
		var aborted: bool = pass_hold<=0. and held.along>held.reach+1.5 and (held.closing<-.6 or held.along>40.)
		if clear or aborted or (tr.blocker!=null and tr.blocker!=pass_target and tr.blockerGap<held.along-held.reach-2.):
			held={}
	if held.is_empty():
		_end_attack()
		if tr.ahead==null or speed<2.:return
		held=_record_for(tr.nearby,tr.ahead)
		if held.is_empty():return
		var parked: bool = held.forward<4. and (v.started or launch_elapsed>3.)
		var gap: float = held.along-held.reach
		var reach := clampf(7.+speed*.23+maxf(0.,held.closing)*lerpf(.95,1.75,precision),9.,60.)
		if not parked:
			if speed<9. or gap>reach*style.attack or (gap>1. and held.closing<-.35):return
			# Stay on line until a genuine run develops or an opportunity
			# opens on the brakes. No automatic weaving behind a faster car.
			if gap>4. and held.closing<lerpf(2.,.25,aggression):return
		elif gap>clampf(speed*1.65,14.,66.):return
		var width: float = held.width+(1.95 if parked else lerpf(1.65,1.23,precision))
		var inside := _inside(speed)
		var left := _lane_score(-1.,held,width,edge,tr.nearby,inside)
		var right := _lane_score(1.,held,width,edge,tr.nearby,inside)
		if not is_finite(maxf(left,right)): return
		pass_target=held.car
		pass_side= -1. if left>right else 1.
		pass_hold=lerpf(.60,1.18,precision)
	var target: float = held.car.surface.lateral
	var shift := clampf(held.across*.55,-1.45,1.45)
	target+=pass_side*maxf(0.,pass_side*shift)
	var separation: float = held.width+(1.95 if held.forward<4. else lerpf(1.65,1.23,precision))
	var want := clampf(target+pass_side*separation,-edge,edge)
	# If the door closes ahead, fall back instead of diving across the car.
	if (want-target)*pass_side<held.width+(1.45 if held.forward<4. else .32) and held.along>held.reach+2.:
		_end_attack()
		return
	lane_target=want-line_offset_at(held.car.surface.index)

func _defend(dt: float, tr: Dictionary, speed: float) -> void:
	defend_time=maxf(0.,defend_time-dt)
	if tr.behind==null or tr.behindGap>34.:
		defense_used=false
		defend_time=0.
		return
	if pass_target!=null or tr.behindGap<2. or speed<14. or strict_limits:
		defend_time=0.
		return
	if not defense_used and tr.behindGap>6. and tr.behindGap<24. and tr.behind.speed>speed+.8:
		var lapped: bool=tr.behind.progress-v.progress>track.length*.6
		var inside := _inside(speed)
		if lapped:
			defend_offset=-signf(line_offset_at(v.surface.index))*1.65
		elif aggression>.50 and inside!=0.:
			defend_offset=inside*lerpf(.8,2.1,aggression)*style.defend
		else: return
		defense_used=true
		defend_time=1.35
	if defend_time>0.:lane_target=defend_offset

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

func _learn_section(own: Vehicle, speed: float) -> float:
	var section := clampi(int(own.surface.s/36.),0,section_limits.size()-1)
	if section_index!=section:
		if section_index>=0 and clean_section and section==posmod(section_index+1,section_limits.size()):
			# A small extra margin is usable only with sufficient tyre grip.
			var gain := (.011 if tier=="insane" else .004)*smoothstep(5.8,7.2,own.phys.grip)
			section_limits[section_index]=minf(1.+gain,section_limits[section_index]+gain)
		clean_section=true
		section_index=section
	if pass_target!=null or own.finished or speed<15. or absf(lane)>.7:clean_section=false
	if own.off_track>.13 or absf(own.slip)>.23:
		clean_section=false
		# Ease the approach next time as well as the apex.
		if speed>15. and pass_target==null:
			var prev := posmod(section-1,section_limits.size())
			section_limits[prev]=minf(section_limits[prev],.973)
			section_limits[section]=minf(section_limits[section],.975)
	return section_limits[section]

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
	if launch_elapsed==0. and speed<1.:launch_lane=own.surface.lateral
	launch_elapsed+=dt
	var tr := read_traffic(rivals)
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
		if tr.behind!=null and tr.behindGap<maxf(2.,tr.behind.speed*.65) and absf(tr.behindSide)<2.45:
			return {"brake":1.0}
		return {"steer":-clampf(misalign*1.4 + pass_side,-1.0,1.0),"reverse":reverse_time>0.25,"brakeReverse":true}
	# Bank a valid qualifying time before attacking on the following attempt.
	if not qualifying_attack.is_empty() and own.valid_best > 0:
		speed_profile = qualifying_attack
		qualifying_attack = PackedFloat64Array()
	wander(dt)
	pass_plan(dt,tr,speed)
	if own.finished:
		in_lap_time+=dt
		if pass_target==null or pass_target.speed>=4.:
			_end_attack()
			lane_target=0.
	else:
		_defend(dt,tr,speed)
	var look: float=clampf(5.2+speed*0.46,6.3,22.0)*lerpf(1.0,style.look,.45)*(1.0+apex_shift*0.5)
	var prediction := 0.0
	if not own.network_stock and not anticipates_turns:
		# Allow for the steering rack and tyre response before following
		# a change of lane. Keep the low-speed recovery radius.
		look+=clampf((speed-6.)*.23,0.,10.)
	if anticipates_turns:
		prediction = .20
		look = clampf(3.0+speed*lerpf(.75,.80,road_room),5.0,45.0)*lerpf(1.0,style.look,.45)*(1.0+apex_shift*.5)
		look *= lerpf(.93,.78,agility)
	var j: int=track.idx(own.surface.s+look+prediction*speed) if anticipates_turns else track.idx(i*track.ds+look)
	var lead: int=track.idx(own.surface.s+clampf(2.0+speed*.16,3.0,11.0))
	var cautious := minf(speed_profile[i],speed_profile[lead])
	var banker: bool = strict_limits and own.valid_best<=0.
	var raw := minf(cautious,speed_profile[track.idx(i*track.ds+maxf(15.0,speed*0.7))]) if banker else lerpf(cautious,speed_profile[i],precision*.48)
	raw*=pace_commitment
	if tier in ["hard","insane"] and anticipates_turns:
		raw*=_learn_section(own,speed)
	var ceiling := INF
	var lift := 0.0
	if tr.blocker!=null:
		var gap: float=tr.blockerGap
		var other_speed: float=tr.blockerSpeed
		var closing := speed-other_speed
		var buffer := lerpf(3.,1.15,precision)
		var room := maxf(0.,gap-buffer)
		# Bound closing speed by the available braking distance. Once there
		# is actual lateral clearance, the normal racing profile takes over.
		var braking := minf(p.brake,p.grip*1.52)*lerpf(.5,.83,brake_use)
		var follow := minf(room*lerpf(.50,1.10,precision),sqrt(2.*braking*room))
		ceiling=other_speed+follow
		if pass_side!=0. and other_speed<4. and gap<17.:ceiling=maxf(ceiling,3.5)
		if closing>2. and gap<maxf(5.,closing*.75):
			lift=smoothstep(.55,1.15,closing/maxf(gap,.5))
	var noise := sin(race_state.clock*0.6+noise_phase)*noise_amp*0.35
	var assist := clampf((1.0-p.drift)*2.2/0.5,0.0,1.0)
	if tier=="insane": assist = 1.
	var corner_line := clampf(raw*lerpf(0.9,1.0,assist)*(1.0+error_bias)*clampf(1.0-own.off_track*6.0*0.12,0.6,1.0),6.0,p.top*1.02)
	# Side by side in a bend: budget for the tighter radius and for
	# steering across the rubbered-in line, not a fictional slipstream boost.
	var contested := maxf(absf(lane),maxf(lane_min-line_offset_at(j),line_offset_at(j)-lane_max))
	if contested>0.:
		var severity := smoothstep(.001,.009,track.driver_curvature[j]) if anticipates_turns else 0.
		corner_line*=1.-.095*smoothstep(.15,3.8,contested)*severity
	if own.finished:
		corner_line*=lerpf(1.,.72,smoothstep(.8,6.,in_lap_time))
		if pass_target==null and not tr.nearby.is_empty():
			# Leave the preferred line free for drivers still on a timed lap.
			lane_target=-clampf(line_offset_at(j)*1.32,-5.,5.)*smoothstep(.85,3.8,in_lap_time)
	var plan := minf(corner_line,ceiling)
	target_speed=plan
	var line := line_offset_at(j)
	if pass_target!=null:
		lane_target+=line_offset_at(pass_target.surface.index)-line
	lane=lerpf(lane,lane_target,1.-exp(-lerpf(2.,4.7,precision)*dt))
	var aim := line+line_bias+drift+lane+noise
	if launch_elapsed<4.2 and launch_lane!=0. and pass_target==null and not tr.nearby.is_empty():
		aim=lerpf(launch_lane,aim,smoothstep(1.65,4.2,launch_elapsed))
	var want_offset := clampf(aim,lane_min,lane_max)
	var dx: float=track.px[j]+track.rx[j]*want_offset-own.pos.x-own.vx*prediction
	var dz: float=track.pz[j]+track.rz[j]*want_offset-own.pos.z-own.vz*prediction
	var distance := maxf(0.0001,sqrt(dx*dx+dz*dz))
	var alpha := atan2(dx*own.right.x+dz*own.right.z,maxf(0.4,dx*own.forward.x+dz*own.forward.z))
	var beta := clampf(wrapf(own.yaw-atan2(-own.vx,own.vz),-PI,PI),-0.6,0.6) if speed>5.0 and own.forward_speed>2.0 else 0.0
	var desired_omega := 2.0*speed*sin(alpha+beta-own.omega*prediction*1.1)/distance
	var steer_angle := atan(desired_omega*p.wb/maxf(2.5,speed))-beta*0.85
	if anticipates_turns:
		var feedforward := clampf(lerpf(.0114,.008,agility)*desired_omega*speed,-.20,.20)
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
