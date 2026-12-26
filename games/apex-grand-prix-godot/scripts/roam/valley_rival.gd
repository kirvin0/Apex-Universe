extends "res://scripts/roam/line_driver.gd"
## Blackstone rivals have the same physics as the player. Prepare the grid
## once. Only steering, throttle and brakes change during a duel.
const Field=preload("res://scripts/driving/rival_field.gd")
const DUELS=["grand","deck","chase","shore","roll","catch","draft"]
const LEVELS=["easy","normal","hard","insane"]
const LABELS=["Новички","Средний","Быстрые","Эксперты"]
var event:=""
var cruising:=false
var skill:=0.
var pass_side:=0.
var clear_time:=0.
var check_in:=0.
var room:=false
var chase_index:=0
var approach_speed:=INF
var yield_time:=0.

static func level(setting:String)->int:
	var index:=LEVELS.find(setting)
	return index if index>=0 else 1

# Snapshotted entries only. No local setup or list of nearby spectators
# may influence a room objective. Use the lower median of the starters.
static func room_reference(catalog:Dictionary,match_state:Dictionary)->Dictionary:
	var starters:Array=[]
	for row in match_state.get("rows",{}).values():
		var id:String=row.get("car","")
		for stock in catalog.cars:
			if stock.id==id:
				starters.append(stock)
				break
	if starters.is_empty():return {}
	starters.sort_custom(func(a,b):return a.forecast.topKmh<b.forecast.topKmh if a.forecast.topKmh!=b.forecast.topKmh else a.id<b.id)
	return starters[(starters.size()-1)/2]

# Inspect the garage once on mount/swap, never in the contact tick that
# spawns an ambient driver. Each pool belongs to just one prepared car.
static func shortlist(catalog:Dictionary,player:Dictionary,sprint:bool)->Array:
	if player.id=="traccia":
		# The special online seat is not a production rival.
		return catalog.cars.filter(func(spec):return spec.id=="nord").map(func(spec):return {"car":spec,"gap":0.})
	var candidates:=Field.roster(catalog,player,{"id":"blackstone-valley","mode":"drag" if sprint else "circuit"})
	var target:float=Field.Tuning.forecast(player,player.setup).topKmh
	var entries:Array=[]
	for spec in candidates:
		if spec.id==player.id:continue
		var top:float=Field.Tuning.forecast(spec,spec.setup).topKmh
		var difference:=absf(top/maxf(1.,target)-1.)
		if difference<=(.065 if sprint else .15):entries.append({"car":spec,"gap":difference})
	return entries

static func grid(catalog:Dictionary,player:Dictionary,key:String,preferred:Dictionary,pools:Dictionary={})->Dictionary:
	# A one-make duel is fairer than an out-of-class stand-in. The vehicle
	# constructor owns its own copy, including the complete tuning setup.
	var sprint:=key in ["roll","catch","draft"]
	var candidates:Array=pools[sprint] if pools.has(sprint) else shortlist(catalog,player,sprint)
	var best:=INF
	var match_car:=player
	for i in candidates.size():
		var entry:Dictionary=candidates[i]
		if key=="grand" and entry.gap>.095:continue
		var score:float=entry.gap
		if key=="shore":
			# Similar speed on paper need not mean similar progress on sand.
			# Prefer a light car with usable tyre grip within the same bracket.
			var chassis:Dictionary=entry.car.phys
			score+=clampf((chassis.mass-1.)*.3+(6.-chassis.grip)*.04-chassis.offroad*.11,-.09,.10)
		else:score+=.025*i # Preserve the circuit ranking only on paved roads.
		if entry.car.id==preferred.id:score-=.02
		if score<best:
			best=score
			match_car=entry.car
	return match_car

func prepare(line:PackedVector2Array,spec:Dictionary,key:String,setting:String,mastery:bool,practice:bool):
	event=key
	cruising=practice
	stop_at_end=practice
	var tier:=level(setting)
	skill=minf(1.,float([0.,.40,.73,1.][tier])+(.09 if mastery else 0.))
	var top:float=spec.phys.top if practice else Field.Tuning.forecast(spec,spec.setup).topKmh/3.6
	var lateral:=lerpf(3.35,7.65,skill)*sqrt(float(spec.phys.grip)/6.4)
	braking=lerpf(3.2,7.1,skill)*clampf(spec.phys.brake/12.5,.9,1.13)
	aggression=lerpf(.63,1.,minf(1.,1.24*skill))
	var speed:=top*lerpf(.65,1.015,skill)
	if practice:
		speed=minf(speed,lerpf(15.,26.,skill))
		lateral=minf(lateral,5.)
	elif key=="grand":
		# Save the highest sustained tyre demand for the two fast levels.
		speed=top*lerpf(.59,1.015,pow(skill,1.45))
		lateral*=lerpf(.83,1.,skill)
	elif key=="deck":
		var technique:=skill*skill
		speed=lerpf(12.4,22.,technique)
		lateral=minf(lateral,lerpf(3.05,6.25,technique))
		braking=lerpf(3.1,5.25,technique)
	elif key in ["catch","chase","draft"]:
		# A rolling head start is already worth several lengths.
		speed*=.94
		aggression*=.95
		if key=="catch":
			aggression*=.92
			# Leave a braking opportunity at the tight exit after the
			# initial 20 m head start, especially on the short slip road.
			braking=minf(braking,5.1 if mastery else 5.85)
			lateral*=.91
	elif key=="shore":
		# The two shores differ by over 800 m. Pace the short soft-ground
		# route against the longer highway and protect the boardwalk entry.
		if not mastery:
			speed=lerpf(14.,25.,skill)
			lateral=minf(lateral,5.)
		braking=minf(braking,4.4)
	lay(line,speed,lateral)
	if key=="shore" and not practice:
		if mastery:
			# Highway approach, then the narrow section of reed-gate.
			for i in range(218,line.size()):
				speeds[i]=minf(speeds[i],lerpf(10.,20.,skill) if i<259 else 10.)
		else:
			# Leave river-road at low speed. On the bank recover pace
			# before the tight U-turn at the start of reed-gate.
			for i in range(98,mini(138,line.size())):
				speeds[i]=minf(speeds[i],12.)
			for i in range(154,mini(160,line.size())):speeds[i]=minf(speeds[i],4.6)
		plan_braking()
	if not practice and key in ["grand","draft"]:lane_offset=2.3

# In a switchback a car on the previous leg can be physically in front
# of the leader. Compare progress down the shared road, not camera yaw.
func lead_at(p:Vector2)->float:
	var best:=INF
	var mark:=0.
	var reset:=p.distance_squared_to(route[chase_index])>40.*40.
	var first:=0 if reset else maxi(0,chase_index-3)
	var end:=route.size()-1 if reset else mini(route.size()-1,chase_index+5)
	for i in range(first,end):
		var q:=Geometry2D.get_closest_point_to_segment(p,route[i],route[i+1])
		var d:=q.distance_squared_to(p)
		if d<best:
			chase_index=i
			best=d
			mark=distance[i]+q.distance_to(route[i])
	if mark==0.:mark=minf(0.,(p-route[0]).dot(route[0].direction_to(route[1])))
	return mark-along

func traffic(car,other,dt:float):
	approach_speed=INF
	var p:=Vector2(car.pos.x,car.pos.z)
	var gap:=Vector2(other.pos.x,other.pos.z)-p
	var f:=Vector2(car.forward.x,car.forward.z)
	var reach:=clampf(10.+car.speed*.85,16.,42.)
	var ahead:=gap.dot(f)
	var side:=gap.dot(f.orthogonal())
	var nearby:=absf(car.ride_y-other.ride_y)<2.6 and gap.length_squared()<reach*reach and absf(side)<7.
	var wide:=event in ["grand","chase","catch","draft"] and not cruising
	check_in-=dt
	if nearby and wide:
		# Commit to the unoccupied side until both rear axles are clear.
		# Check the planned lane, not just the current centre of the road.
		if pass_side==0.:
			var other_offset:float=(p+gap-sample(along+ahead)).dot(f.orthogonal())
			pass_side=-1. if other_offset>.65 else 1.
			check_in=0.
		clear_time=.7
		if check_in<=0.:
			check_in=.15
			room=true
			for step in [4.,maxf(9.,car.speed*.5),reach]:
				var at:=sample(along+step)
				var axis:=at.direction_to(sample(along+step+4.))
				if f.dot(axis)<.72 or not car.track.obstacles.available(at+axis.orthogonal()*pass_side*2.85,car.ride_y,1.24):
					room=false
					break
	else:
		clear_time=maxf(0.,clear_time-dt)
		if clear_time==0.:pass_side=0.
	if wide:
		var target:=pass_side*2.85 if room or (nearby and absf(ahead)<6.) else 0.
		lane_offset=move_toward(lane_offset,target,dt*lerpf(1.7,3.8,skill))
	# Blind merge below the single-lane ramp. Test both vehicles at
	# the same future time, before the other car enters our lane.
	yield_time=maxf(0.,yield_time-dt)
	if event=="deck" and ahead>1. and absf(car.ride_y-other.ride_y)<2.6 and gap.length_squared()<484. and absf(side)>2. and other.speed>1.:
		var v_other:=Vector2(other.vx,other.vz)
		for step:float in [.45,.85,1.25,1.6,2.1]:
			var future:=p+gap+v_other*step
			if future.distance_squared_to(sample(along+step*car.speed))<34.:
				yield_time=.85
				break
	if yield_time>0.:approach_speed=2.
	if not nearby or ahead<=0. or absf(side)>2.35:return
	var v:=maxf(0.,Vector2(other.vx,other.vz).dot(f))
	var closing:=maxf(0.,car.speed-v)
	var buffer:=5.6+closing*.28+closing*closing/(2.*braking)
	if ahead<buffer+5.:
		approach_speed=minf(approach_speed,maxf(0.,v+(ahead-buffer)*1.25))

func drive(car,other,dt:float,stage:int)->Dictionary:
	traffic(car,other,dt)
	var steer:=track_line(car)
	# Interpolate kinetic energy between samples. A sparse route must not
	# command one instantaneous brake application per waypoint.
	var at:=minf(total,along+car.speed*lerpf(.24,.11,skill))
	var i:=clampi(distance.bsearch(at),1,route.size()-1)
	var t:=(at-distance[i-1])/maxf(.001,distance[i]-distance[i-1])
	var desired:=sqrt(lerpf(speeds[i-1]*speeds[i-1],speeds[i]*speeds[i],t))
	if event=="draft" and stage<2 and not cruising:
		desired=minf(desired,lerpf(23.,33.,skill))
	# Keep some longitudinal grip for recovery instead of accelerating
	# across the road after a nudge. No distance-to-player speed bonus.
	var drift:=absf(car.lateral_speed)/maxf(6.,car.speed)
	desired*=1.-.48*smoothstep(.10,.39,drift)
	desired=minf(desired,approach_speed)
	var delta:float=desired-car.speed
	var gas:=clampf(.17+.27*delta-car.g_pitch*.92,0.,aggression)
	var brake:=clampf(-.34*(delta+.35)+car.g_pitch*.54,0.,1.)
	if drift>.24:gas=minf(gas,.27)
	return {"steer":steer,"throttle":gas if brake<.02 else 0.,"brake":brake}
