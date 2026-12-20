extends MultiMeshInstance3D
## A dense prefix of a fixed-capacity MultiMesh. Each coarse parcel predicts a
## short segment in the vertex shader. Fine chips, spray and sheets stay analytic.
const Flow=preload("res://scripts/presentation/wake_field.gd")
var cursor:=0
var last_expiry:=0.
var requested_rate:=0.
var allowance:=1.
var count:=0
var tracked:=0
var collisions:=0
var collision_us:=0
var profile:=false
var mist:=false
var clumps:=false
var chips:=false
var observer:=Vector3.ZERO
var budget_scale:=1.
var occlusion:=true
var detail:=true

class Parcel:
	var draw_pos:Vector3
	var draw_velocity:Vector3
	var pos:Vector3
	var velocity:Vector3
	var tint:Color
	var data:Color
	var birth:float
	var life:float
	var radius:float
	var next:float
	var stamp:float
	var floor_y:float
	var tracked:bool
	var bounces:int
	var buoyancy:float
	var ceiling:float

var pool:Array[Parcel]=[]

func _init(title:String,finish:ShaderMaterial,capacity:int,shape:Mesh):
	name=title
	mist=title.ends_with("Mist")
	chips=title.ends_with("Chips")
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.use_colors=true
	multimesh.mesh=shape
	material_override=finish
	multimesh.instance_count=capacity
	clear()

func clear():
	hide()
	count=0
	tracked=0
	multimesh.visible_instance_count=0
	last_expiry=0.
	requested_rate=0.
	allowance=1.
	cursor=0

func budget(dt:float,horizon:float):
	var limit:=multimesh.instance_count*budget_scale/horizon
	allowance=minf(limit/maxf(limit,requested_rate),allowance+dt*1.6)
	requested_rate=0.

func rate(requested:float,vehicle_share:float,residence:=1.)->float:
	requested_rate+=requested*residence
	return requested*minf(allowance,vehicle_share)

# Diagonal is the immutable birth, lifespan and radius. The other six
# components store world velocity, integration timestamp and contact bounds.
# INSTANCE_CUSTOM.xyz holds the swept contact span (m) for rubber smoke,
# the launch velocity (m/s) for other materials. Transport stays in the basis.
func _pose(j:int,x:Parcel):
	var basis:=Basis.from_scale(Vector3(x.birth,x.life,x.radius))
	var smoke:=mist and x.data.a<2.
	if x.tracked:
		var motion:=x.draw_velocity if smoke else x.velocity
		basis.x=Vector3(x.birth,motion.x,motion.y)
		basis.y=Vector3(motion.z,x.life,x.stamp)
		basis.z=Vector3(x.floor_y,x.ceiling,x.radius)
	multimesh.set_instance_transform(j,Transform3D(basis,x.draw_pos if smoke else x.pos))

func _put(j:int,x:Parcel):
	_pose(j,x)
	multimesh.set_instance_color(j,x.tint)
	multimesh.set_instance_custom_data(j,x.data)

func emit(at:Vector3,velocity:Vector3,birth:float,life:float,width:float,tint:Color,extra:float,span:=Vector3.ZERO):
	var index:=count
	var cap:=maxi(1,roundi(multimesh.instance_count*budget_scale))
	if count>=cap:
		index=cursor%cap
		if mist and extra<2.:
			# Removal swaps the final parcel into a hole, so cursor alone
			# is not chronological. Prefer an already fading parcel in O(1).
			var oldest:=-1.
			for k in 6:
				var j:=(cursor+k*37)%cap
				var age:=(birth-pool[j].birth)/pool[j].life
				if age>oldest:
					index=j
					oldest=age
		if pool[index].tracked:tracked-=1
	else:
		if pool.size()==count:pool.append(Parcel.new())
		count+=1
		multimesh.visible_instance_count=count
	var x:=pool[index]
	x.draw_pos=at
	x.draw_velocity=velocity
	x.pos=at
	x.floor_y=at.y
	x.ceiling=10000.
	x.velocity=velocity
	x.birth=birth
	x.stamp=birth
	x.life=life
	x.radius=width
	x.tint=tint
	var geometry:=span if mist and extra<2. else velocity
	x.data=Color(geometry.x,geometry.y,geometry.z,extra)
	x.bounces=0
	x.buoyancy=velocity.y*(.36 if extra>=2. else .66)
	x.tracked=mist or ((clumps or (chips and tint.a>.32 and tint.a<.85)) and width>=(.036 if detail else .049) and at.distance_squared_to(observer)<32.*32. and tracked<42)
	if x.tracked:tracked+=1
	x.next=birth+.009+.022*fract_seed(cursor)
	_put(index,x)
	cursor=(cursor+1)%cap
	last_expiry=maxf(last_expiry,birth+life)
	if not visible:show()

static func fract_seed(id:int)->float:
	return fposmod(id*.618033989,1.)

func _move(x:Parcel,air:Flow,now:float,dt:float,near:bool):
	var t:=now-x.birth
	var vel:=x.velocity
	var drift:=air.sample(x.pos)
	if mist:
		var dust:=x.data.a>=2.
		var settle:=.57 if x.data.a>=4. else .0
		drift.y+=x.buoyancy*exp(-.85*t)-settle*t
		var entrain:=1.-exp(-dt/(.264 if dust else .184))
		vel=vel.lerp(drift,entrain)
	else:
		vel=vel.lerp(drift,1.-exp(-dt*(.24+.32*(1.-smoothstep(.025,.062,x.radius)))))
		vel.y-=9.81*dt
	var travel:Vector3=(x.velocity+vel)*(.5*dt)
	var cost:=Time.get_ticks_usec() if profile else 0
	if occlusion and near:
		var limit:=air.sweep(x.pos,travel,.093 if mist else x.radius*.45)
		if limit!=Vector3.ZERO:
			var n:=limit.normalized()
			var restitution:=0. if mist else .14 if clumps else .32
			travel-=n*(minf(.0,n.dot(travel))*limit.length()-.007)
			vel-=n*minf(0.,vel.dot(n))*(1.+restitution)
			if not mist:vel*=.67
			collisions+=1
	x.pos+=travel
	if air.terrain and near and occlusion:
		var bounds:=air.bounds(x.pos,x.floor_y,mist)
		x.floor_y=clampf(bounds.x,x.floor_y-.62,x.floor_y+.62)
		x.ceiling=bounds.y
		if x.pos.y>x.ceiling-.11:
			x.pos.y=x.ceiling-.11
			vel.y=minf(.0,vel.y)
	else:
		if not mist:x.floor_y+=x.data.a*dt
	if x.pos.y<x.floor_y+(.046 if mist else .45*x.radius):
		x.pos.y=x.floor_y+(.046 if mist else .45*x.radius)
		if mist:vel.y=maxf(.0,vel.y)
		else:
			x.bounces+=1
			vel.y=maxf(0.,-vel.y)*(.105 if clumps else .34)
			vel.x*=.56
			vel.z*=.56
			if x.bounces>=2 or vel.y<.51:
				vel=Vector3.ZERO
				x.next=INF
				x.life=minf(x.life,t+.22)
	if profile:collision_us+=Time.get_ticks_usec()-cost
	x.velocity=vel
	x.stamp=now

func advance(air:Flow,now:float):
	if not visible:return
	collision_us=0
	if now>=last_expiry:
		clear()
		return
	var initial:=count
	var i:=0
	while i<count:
		var x:=pool[i]
		if now-x.birth>=x.life:
			if x.tracked:tracked-=1
			count-=1
			if i<count:
				pool[i]=pool[count]
				pool[count]=x
				_put(i,pool[i])
			continue
		if x.tracked and now>=x.next:
			var d2:=x.pos.distance_squared_to(observer)
			var near:=d2<(1156. if detail else 484.)
			var interval:=.064 if mist and near else .032 if near else .114
			if mist and now-x.birth>.73:interval*=1.55
			x.next=now+interval
			var remain:=minf(.22,now-x.stamp)
			var smoke:=mist and x.data.a<2.
			var prior_hits:=collisions
			if smoke:x.draw_pos+=x.draw_velocity*minf(.16,remain)
			while remain>.00001:
				var step:=minf(.102 if mist else .04,remain)
				_move(x,air,now-remain+step,step,near)
				remain-=step
			if smoke:
				# Match the previous GPU prediction and bleed its small error
				# away over the next interval. Never smooth through a wall.
				var offset:=(x.draw_pos-x.pos).limit_length(.082) if prior_hits==collisions else Vector3.ZERO
				x.draw_pos=x.pos+offset
				x.draw_velocity=x.velocity-offset/interval
			_pose(i,x)
		i+=1
	if count!=initial:
		multimesh.visible_instance_count=count
		if not count:hide()
