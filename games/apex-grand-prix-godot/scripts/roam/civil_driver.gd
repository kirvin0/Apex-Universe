extends RefCounted
## Human preferences are sampled once per trip. Dynamics use metres, seconds,
## radians. The first six columns describe the vehicle, independent of driver.
const CARS=[
# length beam roof mass acceleration, motorway cruise m/s
	[3.88,1.76,1.50,1150.,2.8,25.6],[4.63,1.83,1.45,1490.,3.1,29.3],
	[4.83,1.86,1.52,1620.,2.6,26.2],[4.42,1.88,1.33,1430.,4.7,34.4],
	[4.58,1.89,1.71,1830.,2.8,26.5],[5.25,1.99,1.84,2220.,2.3,25.2],
	[5.52,2.06,2.50,3120.,2.1,23.7],[8.35,2.43,3.38,11200.,1.24,18.3]]
# pace, reaction, time headway, courtesy, patience, lateral confidence
const TRAITS=[
	[.95,.57,1.66,.68,2.3,.94],[.85,.78,2.06,.86,3.8,.85],
	[1.09,.46,1.38,.55,1.25,1.06],[1.12,.52,1.19,.24,.8,1.02],
	[.97,.59,1.81,.94,2.8,.96],[.88,.75,1.84,.48,3.4,.84],
	[.965,.53,1.9,.76,4.2,.92],[1.16,.38,1.27,.39,.84,1.09]]

static func make(id:int,kind:int,key:int,route:int,s:float,lane:int=0,style:int=-1)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=key
	var body:Array=CARS[kind]
	if style<0:
		style=rng.randi_range(0,5)
		if kind==7 and rng.randf()<.82:style=6
		if kind==3 and rng.randf()<.71:style=7
	var t:Array=TRAITS[style]
	var pace:float=t[0]*rng.randf_range(.942,1.053)
	var reaction:float=t[1]*rng.randf_range(.88,1.12)
	var headway:float=t[2]*rng.randf_range(.89,1.11)
	var cruise:float=body[5]*pace
	return {"id":id,"kind":kind,"seed":key,"route":route,"s":s,"lane":lane,"target":-1,"phase":0.,
		"lateral":float(lane),"steer":0.,"pitch":0.,"roll":0.,"age":0.,"lamps":0,"damage":0.,
		"length":body[0],"width":body[1],"height":body[2],"mass":body[3],"inertia":body[3]*(body[0]*body[0]+body[1]*body[1])*.08333,
		"push":body[4],"cruise":cruise,"style":style,"pace":pace,"reaction":reaction,"headway":headway,
		"courtesy":t[3]*rng.randf_range(.82,1.05),"patience":t[4]*rng.randf_range(.75,1.26),
		"corner":t[5]*rng.randf_range(.94,1.05),"power":body[4]*rng.randf_range(.63,.9)*pace,
		"decel":(1.86 if kind==7 else 2.44)*pace,"gap":rng.randf_range(1.8,3.1)+reaction,
		"change_time":clampf(2.48/pace+body[0]*.1,2.35,4.1),"rest":rng.randf_range(2.1,4.3)/pace,
		"cool":.0,"delay":.0,"horn":.0,"brake_until":.0,"last_horn":-12.,"parked":0.,"bay":"","visited":"",
		"speed":0.,"accel":0.,"demand":0.,"vel":Vector2.ZERO,"pos":Vector3.ZERO,"dir":Vector2.DOWN,
		"spin":.0,"omega":.0,"drift":Vector2.ZERO,"kick":Vector2.ZERO,"recover":.0,"stop_time":.0,
		"think":rng.randf_range(0.,.17),"update":.0,"near":false,"medium":false,"sample":{},"merge":false,
		"abort":false,"enter":.0,"left_since":.0,"slow_since":.0,"junction_time":0.,"park_for":rng.randf_range(6.,18.),
		"reroute":rng.randf_range(25.,60.),"next_turn":.0,"clock":.0,"held":0.,"wait_until":0.,"bypass":0.}

static func wanted(c:Dictionary)->float:
	var path:Dictionary=c.sample
	var slope:=maxf(0.,sin(path.pitch))
	var climb:=slope*(46. if c.kind==7 else (21. if c.kind==6 else 6.))
	var cap:=maxf(c.cruise*.54,c.cruise-climb)
	if path.lanes==1 and path.turn!=0 and c.style==5:cap*=.81
	return minf(cap,path.limit*c.corner)*(1.-.24*c.damage)

# A continuous free-speed controller with an IDM following term. Override
# normal jerk limiting only when projected stopping distance is exhausted.
static func follow(c:Dictionary,free:float,space:float,leader:float)->float:
	var v:float=c.speed
	var engine:=maxf(.42,c.power-maxf(.0,c.pitch)*5.)
	var desire:=clampf((free-v)*.92,-c.decel,engine)
	if space>=240.:return desire
	var closing:=v-leader
	var room:=maxf(.1,space-c.gap)
	var min_brake:=maxf(0.,closing)*maxf(0.,closing)/(2.*maxf(.15,room-maxf(closing,0.)*c.reaction))
	if space<c.gap+.15 and closing>-.1:
		return -8.7 if v>.2 else -1.
	if min_brake>c.decel*1.14:
		return -minf(8.7,maxf(3.35,min_brake))
	var desired:float=c.gap+maxf(.0,v*c.headway+v*closing/(2.*sqrt(engine*c.decel)))
	var idm:float=engine*(1.-pow(v/maxf(1.,free),4)-pow(desired/maxf(.1,space),2))
	return minf(desire,maxf(-c.decel*1.4,minf(idm,(room/c.headway-v)*.92)))

static func clear_to_change(c:Dictionary,front:float,ahead:float,back:float,rear:float)->bool:
	var v:float=c.speed
	var seconds:float=c.change_time*clampf(1.-c.phase,.12,1.)
	var close:=maxf(0.,v-ahead)
	var threat:=maxf(0.,rear-v)
	var forward_gap:float=c.gap+minf(v,ahead)*c.headway*.57
	var behind_gap:float=c.gap+minf(rear,v)*(.57+c.reaction*.25)
	return front>forward_gap+maxf(seconds*close,close*close/5.) and back>behind_gap+maxf(seconds*threat,threat*threat/4.6)

static func intend(c:Dictionary,target:int,allowed:bool):
	c.target=target
	c.abort=false
	c.phase=-clampf(c.reaction*1.75,.74,1.41)
	c.wait_until=c.age+4.8+c.patience
	c.merge=allowed

static func reconsider(c:Dictionary,safe:bool,stay_safe:bool)->void:
	c.merge=safe
	if safe or c.abort:return
	if c.phase<=0.:
		if c.age>=c.wait_until:
			c.target=-1
			c.cool=c.age+c.rest*.65
	elif c.phase<.48 and stay_safe:
		c.abort=true
	elif c.phase>=.48:
		c.demand=minf(c.demand,-1.2)

static func shift(c:Dictionary,dt:float)->int:
	if c.target<0:
		c.lateral=move_toward(c.lateral,c.lane,.32*dt)
		return 0
	if c.phase<0.:
		c.phase=minf(0.,c.phase+dt)
		return 0
	if not c.merge and c.phase==0.:return 0
	var rate:float=clampf(c.speed*.17,.23,1.)/c.change_time
	c.phase+=dt*rate*(-1. if c.abort else 1.)
	var t:=clampf(c.phase,0.,1.)
	c.lateral=lerpf(c.lane,c.target,t*t*(3.-2.*t))
	if t>=1. or (t<=0. and c.abort):
		c.lane=roundi(c.lateral)
		c.target=-1
		c.cool=c.age+c.rest
		c.left_since=c.age if c.lane==1 else 0.
		c.phase=0.
		return -1 if c.abort else 1
	return 0
