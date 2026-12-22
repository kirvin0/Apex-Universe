extends SceneTree
# Passive impacts: do not call step(). No engine, aerodynamic, tyre or steering forces.
const Rig=preload("res://tests/physics_06a/rig.gd")
const DT=Rig.DT
var lab:=Rig.new()

func _initialize():
	call_deferred("run")

func energy(car)->float:
	var mass:float=car.powertrain.mass
	var inertia:float=mass*.36*car.phys.wb*car.phys.wb
	var extra:=0.
	if car.get("dynamics"):
		var d=car.dynamics
		inertia=d.yaw_inertia
		extra=d.roll_inertia*d.roll_rate*d.roll_rate+d.pitch_inertia*d.pitch_rate*d.pitch_rate+mass*d.vertical*d.vertical
	return .5*(mass*(car.vx*car.vx+car.vz*car.vz)+inertia*car.omega*car.omega+extra)

func momentum(car)->Vector2:
	return Vector2(car.vx,car.vz)*car.powertrain.mass

func advance(c,dt:=DT):
	if c.get("dynamics"):
		c.dynamics.begin(c,dt)
		c.Sweeps.advance(c,dt)
		return
	c.pos.x+=c.vx*dt
	c.pos.z+=c.vz*dt
	c.yaw=wrapf(c.yaw+c.omega*dt,-PI,PI)
	c.refresh_frames()

func hit_count(car)->int:
	return car.dynamics.begins.size() if car.get("dynamics") else int(car.wall_impact>.01)

func plane(id:String,kph:float,angle:float,side:float,material:="concrete")->Dictionary:
	var road=Rig.Strip.new()
	road.apron=10.
	road.half_width=6.
	road.material=material
	var c=lab.create(id,road,kph/3.6,deg_to_rad(90.-angle)*side)
	var w:float=c.spec.body.W*.5
	var half:float=c.spec.body.L*.5
	var support:=half*absf(c.forward.x)+w*absf(c.right.x)
	c.pos.x=-side*(road.apron-support-.012)
	var start:=energy(c)
	var closing:float=-c.vx*side
	var initial_z:float=c.vz
	var hit:=0
	var peak_yaw:=0.
	var start_speed:float=c.speed
	var restitution:=0.
	var at_hit:=-1
	var path_after:=0.
	var before:=momentum(c)
	var recovery:=-1.
	var peak_delta:=0.
	var snap:=0.
	var impulse:=Vector2.ZERO
	for i in range(ceili((support+.2)/maxf(.08,closing)/DT)+45):
		advance(c)
		var prev:=energy(c)
		var yaw_before:float=c.yaw
		var incoming:float=c.vx
		c._resolve_wall(DT)
		snap=maxf(snap,absf(angle_difference(yaw_before,c.yaw)))
		# The old wall_impact is a fading envelope, not a series of hits.
		hit+=(int(absf(c.vx-incoming)>.00001) if lab.baseline else hit_count(c))
		if hit and at_hit<0:at_hit=i
		if c.get("dynamics"):
			for e in c.dynamics.begins:impulse+=e.impulse_xz
			for e in c.dynamics.sliding:impulse+=e.impulse_xz
		peak_delta=maxf(peak_delta,energy(c)-prev)
		peak_yaw=maxf(peak_yaw,absf(c.omega))
		restitution=maxf(restitution,c.vx*side/closing)
		if at_hit>=0:path_after+=absf(c.vz)*DT
		if at_hit>=0 and i-at_hit>=40:break
	var after:=momentum(c)
	var result:={"hit":hit,"pose_jump_rad":snap,"peak_yaw":peak_yaw,"yaw":c.omega,"bounce":restitution,"speed_loss":start_speed-c.speed,
		"tangent_initial":initial_z,"tangent_final":c.vz,"along":c.pos.z,"along_contact":path_after,"work":energy(c)-start,"max_injection":peak_delta,
		"external_x":after.x-before.x,"external_z":after.y-before.y,"impulse_error":(after-before-impulse).length() if c.get("dynamics") else null}
	if not lab.baseline:
		lab.expect(hit>0 and c.is_finite_state(),id+" wall reached %.1f/%.1f"%[kph,angle])
		lab.expect(peak_delta<maxf(.2,start*.00003) and snap<.00001,id+" wall passive")
		lab.expect(result.impulse_error<.6,id+" wall impulse")
		if angle==85.:lab.expect(c.vz>.8*initial_z,id+" glancing loss")
		if angle==0.:lab.expect(peak_yaw<.03 and restitution<=.26,id+" centred")
	# Separate post-impact controlled run. Recovery is a measured criterion,
	# never a command to set yaw or rotate velocity.
	for i in 240:
		c.step(DT,{"steer":-.3*side if i<50 else 0.,"throttle":.35})
		if c.wall_impact<.03 and absf(c.omega)<.45 and absf(c.slip)<.2 and c.forward_speed>1.:
			recovery=(i+1)*DT
			break
	result.recovery_s=recovery
	# A blocked, head-on car may be asking for torque into a wall. Keep
	# the failed forward-only attempt, then command an actual back-out.
	if recovery<0.:
		var released:=-1.
		for i in 180:
			if lab.baseline:c.step(DT,{"brake":1.,"reverse":true})
			else:
				c.is_player=true
				if not c.reverse and c.speed<.8:
					c.select_range(0)
					c.select_range(-1)
				c.step(DT,{"throttle":1.} if c.reverse else {"brake":1.})
			if c.forward_speed<-.7 and c.vx*side>.15:
				released=(i+1)*DT
				break
		result.reverse_s=released
		if not lab.baseline:lab.expect(released>0.,id+" reverse out %.0f/%.0f"%[kph,angle])
	return result

func pair(label:String,offset:float,v:float,u:float,yaw:=0.,second:="cinder",spin:=0.)->Dictionary:
	var road=Rig.Strip.new()
	var a=lab.create("aurora",road,v)
	var b=lab.create(second,road,-u if is_equal_approx(yaw,PI) else u,yaw)
	b.nid=2
	b.pos.z=(a.spec.body.L+b.spec.body.L)*.5+.09 if absf(sin(yaw))<.01 else a.spec.body.L*.5+b.spec.body.W*.5+.09
	b.pos.x=offset
	b.omega=spin
	var r=Rig.Race.new()
	r.cars=[a,b]
	r.player=a
	var initial:=momentum(a)+momentum(b)
	var start:=energy(a)+energy(b)
	var peak:=0.
	var err:=0.
	var hit:=0
	var yaw_a:=0.
	var yaw_b:=0.
	for i in 36:
		advance(a)
		advance(b)
		var before:=energy(a)+energy(b)
		r.resolve_collisions()
		peak=maxf(peak,energy(a)+energy(b)-before)
		err=maxf(err,(initial-momentum(a)-momentum(b)).length())
		if a.get("dynamics"):hit+=hit_count(a)
		if absf(a.omega)>absf(yaw_a):yaw_a=a.omega
		if absf(b.omega)>absf(yaw_b):yaw_b=b.omega
	if not lab.baseline:
		lab.expect(a.is_finite_state() and b.is_finite_state(),label+" finite")
		lab.expect(err<.12 and peak<maxf(.1,start*.00003),label+" passive")
		lab.expect(hit>0 and a.vz<v,label+" collision")
		if label.begins_with("offset"):lab.expect(absf(yaw_a)>.01,label+" torque")
	return {"delta_a":a.vz-v,"vx_a":a.vx,"yaw_a":yaw_a,"yaw_b":yaw_b,"speed_b":b.speed,
		"err_p":err,"max_gain":peak,"energy_start":start,"energy_end":energy(a)+energy(b),"hits":hit}

func post(id:String,reverse:bool,spin:float,kind:=Rig.Obstacles.PIER):
	var road=Rig.Yard.new()
	var speed:float=lab.fleet[id].phys.top
	var sign_dir:float=-1. if reverse else 1.
	road.insert(Vector2(.27,5.*sign_dir),Vector2(3. if kind==Rig.Obstacles.RAIL else .035,.035),kind)
	var c=lab.create(id,road,speed*sign_dir)
	c.omega=spin
	var start:=energy(c)
	var hit:=0
	for i in 10:
		advance(c)
		c._resolve_wall(DT)
		hit+=hit_count(c)
	var tag:String=("/post/" if kind==Rig.Obstacles.PIER else "/tree/" if kind==Rig.Obstacles.TREE else "/rail/")
	if not lab.baseline:lab.expect(hit>0 and energy(c)<=start*1.00003 and c.is_finite_state() and c.pos.z*sign_dir<5.,id+tag)
	lab.rows[id+tag+str(reverse)]=[speed*3.6,hit,c.pos.z,c.omega,energy(c)-start]

func run():
	for id in (["aurora"] if lab.quick else ["aurora","cinder","pinnacle"]):
		for speed in ([60] if lab.quick else [5,30,60,100]):
			for angle in [0,30,60,85]:
				var key:String="%s/%d/%d"%[id,speed,angle]
				var a:=plane(id,speed,angle,1.)
				var b:=plane(id,speed,angle,-1.)
				lab.rows[key]=a
				lab.expect(absf(a.yaw+b.yaw)<.003 and absf(a.along-b.along)<.01,key+" mirror")
		post(id,false,0.)
		post(id,true,1.3)
		for kind in [Rig.Obstacles.TREE,Rig.Obstacles.RAIL]:
			post(id,false,1.3,kind)
			post(id,true,-1.3,kind)
	for e in [["parked",0.,16.67,0.],["catch",0.,27.778,18.],["head",0.,27.778,-27.778,PI],
			["offset_l",.92,16.67,0.],["offset_r",-.92,16.67,0.],["door",0.,14.,0.,PI*.5],
			["nose",1.14,14.,0.,PI*.5],["rear",-1.14,14.,0.,PI*.5],["turn",.75,18.,2.,PI*.5,"nord",.7],
			["wheels",1.68,27.78,19.,0.,"pinnacle"],["closing_max",.1,49.444,-79.167,PI,"pinnacle"]]:
		lab.rows[e[0]]=pair.callv(e)
	lab.expect(absf(lab.rows.offset_l.yaw_a+lab.rows.offset_r.yaw_a)<.002,"pair mirror")
	if not lab.baseline:lab.expect(lab.rows.nose.yaw_b*lab.rows.rear.yaw_b<0.,"opposite moments")
	for mat in ["metal","rail","tyres","wood","soil"]:
		lab.rows[mat]=plane("aurora",30,0,1.,mat)
	lab.finish(self)
