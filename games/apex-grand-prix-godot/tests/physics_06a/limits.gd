extends SceneTree
# Contact and suspension invariants specific to the four-patch path.
const Rig=preload("res://tests/physics_06a/rig.gd")
const Race=Rig.Race
const DT=Rig.DT
const Sweep=preload("res://scripts/driving/physics/sweep.gd")
const Impact=preload("res://scripts/driving/physics/impact.gd")
var lab:=Rig.new()

func _initialize():
	call_deferred("run")

func energy(car)->float:
	var d=car.dynamics
	return .5*(d.mass*(car.speed*car.speed+d.vertical*d.vertical)+d.yaw_inertia*car.omega*car.omega+
		d.pitch_inertia*d.pitch_rate*d.pitch_rate+d.roll_inertia*d.roll_rate*d.roll_rate)

func motion(c):
	return Vector2(c.vx,c.vz)*c.powertrain.mass

func passive(r):
	for c in r.cars:
		c.dynamics.begin(c,DT)
		Sweep.advance(c,DT)
	r.resolve_collisions()

func group(pin:bool)->void:
	var r=Race.new()
	var road=Rig.Strip.new()
	var initial:=Vector2.ZERO
	var before:=0.
	for i in 3:
		var car=lab.create(["cinder","aurora","pinnacle"][i],road,[26.,0.,-20. if pin else 0.][i])
		car.nid=i+1
		car.pos.z=4.72*i
		initial+=motion(car)
		before+=energy(car)
		r.cars.append(car)
	r.player=r.cars[1]
	var sides:={}
	var residual:=0.
	var growth:=0.
	for i in 75:
		passive(r)
		var total:=Vector2.ZERO
		var after:=0.
		for c in r.cars:
			total+=motion(c)
			after+=energy(c)
		growth=maxf(growth,after-before)
		residual=maxf(residual,(total-initial).length())
		before=after
		for e in r.player.dynamics.begins:sides[e.b]=true
	var label:="pin" if pin else "chain"
	lab.rows[label]=[sides.size(),residual,growth]
	lab.expect(residual<.2 and growth<1. and sides.size()==2,label)

func feature(name:String)->void:
	var road=Rig.Yard.new()
	road.feature=name
	var c=lab.create("aurora",road,16. if name in ["wash","jump","kerb"] else 0.)
	if name=="diagonal" or name=="plate":
		c.ride_y=0.
		c.g_pitch=0.
		c.g_roll=0.
	var drop:=INF
	var force:=0.
	var belly:=0.
	var air:=0
	var landed:=0
	var airborne:=false
	var landings:=[]
	var ratio:=0.
	var settle:=0.
	var bounce:=0.
	for i in 230:
		c.step(DT,{})
		var loads:=0.
		var count:=0
		for w in c.wheels:
			if w.normal>.0:count+=1
			var demand:=Vector2(w.fx/maxf(.00001,w.mu.x*w.normal),w.fy/maxf(.00001,w.mu.y*w.normal))
			ratio=maxf(ratio,demand.length())
			drop=minf(drop,w.load_n)
			loads+=w.normal
			force=maxf(force,w.load_n)
		belly=maxf(belly,c.intrusion_force)
		if c.airborne:air+=1
		if airborne and count>0:
			landings.append([i,count,c.pos.z,c.ride_velocity,c.g_roll,c.g_pitch])
			if landed==0 and c.ride_velocity<0.:landed=count
		airborne=c.airborne
		if i>=200:
			settle=maxf(settle,absf(loads+c.intrusion_force-9.81))
			bounce=maxf(bounce,absf(c.ride_velocity))
	lab.rows[name]={"min_N":drop,"peak_N":force,"belly_mps2":belly,"air":air,"first_descending_landing":landed,"landings":landings,
		"max_util":ratio,"last_bounce":bounce,"last_force_error":settle}
	lab.expect(drop>=0. and ratio<=1.0001 and c.is_finite_state(),name+" limits")
	if name=="plate":lab.expect(belly>0. and settle<.15,"shared belly load")
	if name=="jump":lab.expect(air>0 and landed==1,"one-wheel landing")
	if name=="diagonal":lab.expect(drop<1.,"diagonal unload")
	if name=="wash":lab.expect(bounce<.05,"damped oscillation")

func air_steer():
	var c=lab.create("nord",Rig.Yard.new(),8.)
	c.ride_y=3.
	c.omega=.81
	var initial:float=c.omega
	var max_force:=0.
	var scale:=0.
	for i in 23:
		c.step(DT,{"throttle":1.,"steer":1.})
		for w in c.wheels:
			max_force=maxf(max_force,absf(w.fx)+absf(w.fy)+w.normal)
		scale=maxf(scale,c.wheels[0].rolling_speed)
	lab.rows.flight=[max_force,c.omega-initial,scale,c.vx]
	lab.expect(max_force<.0001 and absf(c.omega-initial)<.00001 and scale>10.,"no airborne steering")

func rollover():
	var c=lab.create("kerbside",Rig.Yard.new(),15.)
	# A passive side impact below the CG, no prescribed roll rate.
	c.dynamics.begin(c,DT)
	c.vx=19.
	var p:=Impact.centre(c)+Vector2(c.dynamics.shell.width,0.)
	Impact.solve(c,null,{"p":p,"n":Vector2.LEFT,"depth":.001},"concrete",.12,"roll")
	c.roll_rate=c.dynamics.roll_rate
	c.pitch_rate=c.dynamics.pitch_rate
	var max_angle:=0.
	var roof_ticks:=0
	var normal:=0.
	var speed_when_inverted:=-1.
	for i in 360:
		c.step(DT,{})
		max_angle=maxf(max_angle,absf(c.g_roll))
		if absf(c.g_roll)>2.6:
			roof_ticks+=1
			if speed_when_inverted<0.:speed_when_inverted=c.speed
			normal=maxf(normal,c.dynamics.tyre_support)
	lab.rows.rollover=[max_angle,roof_ticks,normal,speed_when_inverted,c.speed,c.g_roll]
	lab.expect(roof_ticks>0 and normal<.001 and c.is_finite_state(),"roof slide")
	c.place_at(0.,0.,0.)
	lab.expect(absf(c.g_roll)<.01 and c.roll_rate==0. and c.dynamics.roll_rate==0.,"manual return")

func seam():
	var road=Rig.Yard.new()
	for i in range(-1,14):road.insert(Vector2(-1.1,2.4*i),Vector2(.1,1.20),Rig.Obstacles.RAIL)
	var c=lab.create("aurora",road,19.)
	c.vx=-.42
	var starts:=0
	var end_count:=0
	var first_slide:=0
	var peak:=0.
	var max_pen:=0.
	var detail:=[]
	for i in 90:
		c.dynamics.begin(c,DT)
		Sweep.advance(c,DT)
		c._resolve_wall(DT)
		c.dynamics.finish(c)
		for e in c.dynamics.begins+c.dynamics.ends:detail.append([i,e.phase,c.pos.x,c.pos.z,c.vx,c.omega,e.local])
		starts+=c.dynamics.begins.size()
		first_slide+=c.dynamics.sliding.size()
		end_count+=c.dynamics.ends.size()
		peak=maxf(peak,absf(c.omega))
		max_pen=maxf(max_pen,-1.-c.pos.x+c.dynamics.shell.width)
	lab.rows.seam=[starts,first_slide,end_count,c.pos.z,c.vz,peak,max_pen,detail]
	lab.expect(c.vz>17. and starts==1 and max_pen<.012 and peak<.02 and first_slide>29 and end_count==0,"rail seam")
	# Reset via normal API. A low block lifts the tyre and must not also
	# generate a bumper impulse in the same step.
	road=Rig.Yard.new()
	road.insert(Vector2(.77,2.5),Vector2(.21,.45),Rig.Obstacles.BOX,.07)
	c=lab.create("aurora",road,5.)
	var travel:=0.
	var contacts:=0
	for i in 45:
		c.step(DT,{})
		travel=maxf(travel,c.wheels[0].deflection)
		contacts+=c.dynamics.begins.size()
	lab.rows.step=[travel,contacts]
	lab.expect(travel>.02 and contacts==0,"tyre vs sill")

func corners():
	var road:=Rig.Yard.new()
	road.insert(Vector2(-1.1,0.),Vector2(.1,6.),Rig.Obstacles.RAIL)
	road.insert(Vector2(0.,2.36),Vector2(5.,.1),Rig.Obstacles.MASONRY)
	var c=lab.create("aurora",road,16.)
	c.vx=-8.
	var initial:=energy(c)
	var contacts:=[]
	var n:=0
	for i in 12:
		c.dynamics.begin(c,DT)
		Sweep.advance(c,DT)
		c._resolve_wall(DT)
		c.dynamics.finish(c)
		n=maxi(n,c.dynamics.begins.size())
		for e in c.dynamics.begins:contacts.append(e.surface)
	lab.rows.corner=[contacts,n,energy(c)-initial]
	lab.expect(n==2 and contacts.has("rail") and contacts.has("concrete") and energy(c)<=initial+.1,"two independent walls")
	# Same closing speed, ride height above the roof vs a real low beam.
	for gap:float in [1.73,1.30]:
		var roof:=Rig.Yard.new()
		roof.insert(Vector2(0.,3.2),Vector2(4.,.04),Rig.Obstacles.MASONRY,2.)
		roof.obstacles.shapes[4]=gap
		c=lab.create("aurora",roof,27.)
		var hits:=0
		for i in 13:
			c.dynamics.begin(c,DT)
			Sweep.advance(c,DT)
			c._resolve_wall(DT)
			hits+=c.dynamics.begins.size()
		lab.rows["beam/"+str(gap)]=[hits,c.pos.z,c.vz]
		lab.expect((hits>0)==(gap<1.5),"vertical clearance")
	var r=Race.new()
	var strip=Rig.Strip.new()
	var a=lab.create("aurora",strip,100./3.6)
	var b=lab.create("aurora",strip,100./3.6)
	b.nid=2
	b.pos=Vector3(-1.82,0.,2.50)
	a.vx=-3.
	r.player=a
	r.cars=[a,b]
	var centre:Vector2=motion(a)+motion(b)
	var e0:=energy(a)+energy(b)
	passive(r)
	lab.expect(a.dynamics.begins.size()==1 and a.dynamics.begins[0].surface=="rubber","side tyre contact")
	lab.rows.wheel_side=[a.omega,b.omega,(centre-motion(a)-motion(b)).length(),energy(a)+energy(b)-e0]
	lab.expect(lab.rows.wheel_side[2]<.1 and lab.rows.wheel_side[3]<0.,"side swipe passive")
	# An untouched ghost cannot be displaced, even with the locally owned
	# car second in the list. Only that car gets an impact event.
	b.place_at(0.,4.18,0.)
	a.place_at(0.,0.,0.)
	a.vz=12.
	b.ghost=true
	r.cars=[b,a]
	var old_pos:Vector3=b.pos
	passive(r)
	lab.expect(b.pos==old_pos and b.speed==0. and a.vz<1. and a.dynamics.begins.size()==1,"ghost kinematic")

func telemetry():
	var r=Race.new()
	var road=Rig.Strip.new()
	var c=lab.create("volt",road,15.)
	var b=lab.create("aurora",road,0.)
	b.nid=2
	b.pos.z=4.41
	r.cars=[c,b]
	r.player=c
	c.dynamics.trace.enable(8)
	var impacts:=[]
	var events:=[]
	var phases:=[]
	r.body_contact.connect(func(e):
		phases.append([e.tick,e.phase])
		if e.phase=="begin":events.append(e))
	r.player_contact.connect(func(strength,point):impacts.append([strength,point]))
	for i in 40:
		c.step(DT,{})
		b.step(DT,{})
		r.resolve_collisions()
	var rows:Array=c.dynamics.trace.rows()
	lab.expect(rows.size()==8 and rows[0].tick==33 and rows[-1].patches.size()==4,"bounded log")
	# After separation a spinning, undriven axle may produce a real second
	# light touch. The existing audio listener rejects strengths below .08.
	var audible:=impacts.filter(func(e):return e[0]>=.08).size()
	var touching:=false
	for phase in phases:
		if phase[1]=="begin":lab.expect(not touching,"duplicate onset")
		touching=phase[1]!="end"
	lab.expect(audible==1 and events.size()==impacts.size() and events[0].closing_mps>14.,"single audible onset")
	lab.expect(rows[-1].rpm>100.,"rpm units")
	lab.rows.capture=[rows.size(),impacts.size(),rows[-1].tick,audible,phases]

func equilibrium():
	for id in lab.fleet:
		var c=lab.create(id,Rig.Strip.new())
		for i in 100:c.step(DT,{})
		var d=c.dynamics
		var front:float=d.wheels[0].load_n+d.wheels[1].load_n
		var total:float=front+d.wheels[2].load_n+d.wheels[3].load_n
		lab.expect(absf(total-d.mass*9.81)<1. and absf(front/total-c.lr/c.phys.wb)<.0003,id+" static")
		lab.rows[id]=[front,total,d.shell.cg,d.yaw_inertia,d.pitch_inertia,d.roll_inertia]
	var road=Rig.Strip.new()
	road.belt=Vector3(0.,0.,7.)
	var car=lab.create("aurora",road,7.)
	car.step(DT,{})
	lab.rows.belt=car.dynamics.wheels[0].hub_speed
	lab.expect(absf(lab.rows.belt)<.1,"relative hub velocity")

func controls():
	var estimates:=[]
	for magnitude:float in [.35,1.]:
		var c=lab.create("aurora",Rig.Strip.new())
		var max_rate:=0.
		var previous:=0.
		var held:=0.
		var counter:=0.
		for tick in 95:
			c.step(DT,{"steer":magnitude if tick<30 else -magnitude if tick<55 else 0.})
			max_rate=maxf(max_rate,absf(c.steer-previous)/DT)
			previous=c.steer
			if tick==29:held=c.steer
			if tick==30:counter=c.steer
		lab.expect(counter<held and max_rate<=6.8001 and absf(c.steer)<.0001,"rack and release")
		estimates.append([held,max_rate,c.steer])
	lab.expect(absf(estimates[0][0]/estimates[1][0]-.35)<.01,"analogue rack")
	lab.rows.steering=estimates
	var pavement:=Rig.Strip.new()
	pavement.half_width=5.
	pavement.apron=8.
	var centre=lab.create("aurora",pavement,17.)
	var edge=lab.create("aurora",pavement,17.)
	edge.pos.x=5.4
	for c in [centre,edge]:
		c.step(DT,{"throttle":.8})
	var wet=edge.dynamics.wheels[0]
	var dry=edge.dynamics.wheels[1]
	lab.expect(wet.mu.x<dry.mu.x and wet.patch.kind!=dry.patch.kind,"individual shoulder")
	lab.expect(absf(centre.tyre_context.drive-edge.tyre_context.drive)<.001,"no common shoulder penalty")
	lab.rows.shoulder=[wet.mu.x,dry.mu.x,centre.tyre_context.drive,edge.tyre_context.drive]
	var ghost=lab.create("volt",Rig.Yard.new())
	ghost.ghost=true
	ghost.wheels[2].kappa=.21
	ghost.wheels[2].alpha=.13
	lab.expect(ghost.patch_slip(2).is_equal_approx(Vector2(.21,.13)),"convoy sample")

func run():
	equilibrium()
	controls()
	for name in ["plate","kerb","wash","diagonal","jump"]:feature(name)
	seam()
	corners()
	telemetry()
	air_steer()
	rollover()
	group(true)
	group(false)
	lab.finish(self)
