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
		if airborne and count>0 and landed==0:landed=count
		airborne=c.airborne
		if i>=200:
			settle=maxf(settle,absf(loads+c.intrusion_force-9.81))
			bounce=maxf(bounce,absf(c.ride_velocity))
	lab.rows[name]={"min_N":drop,"peak_N":force,"belly_mps2":belly,"air":air,"first_landing":landed,
		"max_util":ratio,"last_bounce":bounce,"last_force_error":settle}
	lab.expect(drop>=0. and ratio<=1.0001 and c.is_finite_state(),name+" limits")
	if name=="plate":lab.expect(belly>0. and settle<.15,"shared belly load")
	if name=="jump":lab.expect(air>0 and landed>0,"jump and landing")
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
	for i in range(-1,7):road.insert(Vector2(-1.1,2.4*i),Vector2(.1,1.20),Rig.Obstacles.RAIL)
	var c=lab.create("aurora",road,19.)
	c.vx=-.42
	var starts:=0
	var end_count:=0
	var first_slide:=0
	var peak:=0.
	var max_pen:=0.
	for i in 45:
		c.dynamics.begin(c,DT)
		Sweep.advance(c,DT)
		c._resolve_wall(DT)
		c.dynamics.finish(c)
		starts+=c.dynamics.begins.size()
		first_slide+=c.dynamics.sliding.size()
		end_count+=c.dynamics.ends.size()
		peak=maxf(peak,absf(c.omega))
		max_pen=maxf(max_pen,-1.-c.pos.x+c.dynamics.shell.width)
	lab.rows.seam=[starts,first_slide,end_count,c.pos.z,c.vz,peak,max_pen]
	lab.expect(c.vz>17. and starts==1 and max_pen<.012,"rail seam")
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

func run():
	equilibrium()
	for name in ["plate","kerb","wash","diagonal","jump"]:feature(name)
	seam()
	telemetry()
	air_steer()
	rollover()
	group(true)
	group(false)
	lab.finish(self)
