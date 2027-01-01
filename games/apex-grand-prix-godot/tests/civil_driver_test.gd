extends SceneTree
# Fixtures specify only initial conditions. No hooks into the driver, traffic
# controls or lane decisions. All poses and velocities are SI in the XZ frame.
const World=preload("res://scripts/roam/blackstone.gd")
const Sim=preload("res://scripts/roam/civil_traffic.gd")
const Contact=Sim.Contact
const Driver=Sim.Driver
var world:=World.new()
var failures:=0
var checks:=0
var sim:=Sim.new()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func actor(id:int,kind:int,s:float,lane:int,v:float,style:int)->Dictionary:
	var c:=Driver.make(id,kind,52001+id,0,s,lane,style)
	var a:=sim.roads.sample(0,s,lane)
	c.pos=a.pos
	c.dir=a.dir
	c.sample=a
	c.speed=v
	c.vel=c.dir*v
	return c

func scene(speed:float)->float:
	var van:=actor(1002,6,1140.,0,24.,2)
	var truck:=actor(1001,7,1194.,0,17.,6)
	var coupe:=actor(1003,3,1098.,1,38.,7)
	sim.time=0.
	sim._next_grid=0.
	sim._next_fill=90.
	sim.fleet=[truck,van,coupe]
	var driver={"spec":{"id":"aurora","body":{"W":1.79,"L":4.09}},"dynamics":{"mass":1250.,"yaw_inertia":1800.},
		"pos":Vector3.ZERO,"forward":Vector3.FORWARD,"vx":.0,"vz":.0,"omega":.0}
	var blink:=-1.
	var begin:=-1.
	var finish:=-1.
	var observed:=false
	var series:=[]
	for frame in 60*15:
		var p:=sim.roads.sample(0,1043.+speed*frame/60.,1.)
		driver.pos=p.pos
		driver.forward=Vector3(p.dir.x,0.,p.dir.y)
		driver.vx=speed*p.dir.x
		driver.vz=speed*p.dir.y
		sim.step(driver,1./60.,false)
		if blink<0. and van.lamps&2:blink=sim.time
		if van.lamps&2 and coupe.s<van.s and van.lateral==0.:observed=true
		if begin<0. and van.lateral>.005:
			begin=sim.time
			check(coupe.s>van.s+6.,"Coupe has not cleared")
		if frame%6==0:
			series.append([frame/60.,van.s,van.lateral,van.lamps,truck.s,truck.lateral,coupe.s,coupe.lateral,1043.+speed*frame/60.])
		if finish<0. and van.lane==1:finish=sim.time
	if "--trace" in OS.get_cmdline_user_args():print("REPLAY ",JSON.stringify(series))
	print("VAN player=",speed,"m/s intent=",blink," move=",begin," finish=",finish," waited=",observed," contacts=",sim.impacts)
	check(observed,"blink before coupe has passed")
	check(begin-blink>=.7 and finish>begin,"pre-blink then pass")
	return begin

func body(id:int,p:Vector2,v:Vector2,yaw:=.0)->Dictionary:
	var c:=Driver.make(id,1,1,0,0.)
	c.pos=Vector3(p.x,0.,p.y)
	c.dir=Vector2.RIGHT.rotated(yaw)
	c.vel=v
	return c

func contacts():
	var a:=body(1,Vector2.ZERO,Vector2(35.,0.))
	var b:=body(1001,Vector2(4.5,0.),Vector2(15.,0.))
	var rear:=Contact.sweep(a,b,1./60.)
	check(not rear.is_empty() and rear.j.x<0. and rear.speed>19.9,"rear-end impulse")
	check(absf(rear.before.dot(rear.n)+20.)<.01,"relative closing speed")
	var packet:=Contact.packet(a,b,rear)
	check(packet.v.size()==10 and packet.offset>0 and packet.offset<=550,"client impulse")
	Contact.knock(b,-rear.j,rear.rb,-rear.n,rear.depth*.5)
	check(b.kick.x>0. and b.damage>0. and b.recover>0.,"reaction")
	b=body(1001,Vector2(1.,1.855),Vector2.RIGHT*12.)
	check(Contact.sweep(a,b,1./60.).is_empty(),"25 mm free")
	a.vel=Vector2(15.,3.)
	b.pos.z=1.81
	var side:=Contact.sweep(a,b,1./60.)
	check(not side.is_empty() and side.j.y<0. and absf(side.ra.cross(side.j))>1.,"side swipe torque")
	b.pos.y=6.
	check(Contact.sweep(a,b,1./60.).is_empty(),"overpass")
	b=body(1001,Vector2(3.2,1.3),Vector2(-13.,-2.),.6)
	var angle:=Contact.sweep(a,b,1./60.)
	check(not angle.is_empty() and angle.j.length()>100.,"angled hit")
	b=body(1001,Vector2(-5.3,0.),Vector2(-56.,0.))
	a.vel=Vector2(98.,0.)
	check(not Contact.sweep(a,b,.07).is_empty(),"swept pass")
	for yaw in [.0,.93,1.57,PI]:
		var obstacle:=body(2,Vector2(20.,0.),Vector2.ZERO,yaw)
		var c:=actor(1002,6,1420.,0,22.,1)
		obstacle.solid=true
		obstacle.pos=sim.roads.pos_only(0,1440.)
		sim._seats=[obstacle]
		var pair:=sim._human(c,0,Vector4(999.,0.,999.,0.))
		check(pair.x<21. and Driver.follow(c,24.,pair.x,pair.y)<-4.,"stationary obstacle / skid / facing traffic")
		obstacle.pos=sim.roads.pos_only(0,1406.)
		pair=sim._human(c,0,Vector4(999.,0.,999.,0.))
		check(pair.x>150.,"already passed")
	var test:=actor(1004,0,1200.,0,25.,3)
	check(not Driver.clear_to_change(test,90.,35.,38.,44.),"fast rear")
	check(Driver.clear_to_change(test,90.,35.,38.,25.),"safe rear")
	check(not Driver.clear_to_change(test,5.,24.,6.,22.),"two trucks")
	Driver.intend(test,1,true)
	test.phase=.21
	Driver.reconsider(test,false,true)
	for i in 120:Driver.shift(test,1./60.)
	check(test.target==-1 and test.lane==0 and test.lateral==0.,"settled abort")

func body_response():
	var drive=preload("res://scripts/roam/drive.gd").new()
	var book=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var profile=preload("res://scripts/domain/native_profile.gd").new(book)
	var career=preload("res://scripts/domain/native_career.gd").new(book,profile.data)
	var p:=sim.roads.sample(0,630.)
	var site:=Vector3(p.pos.x,atan2(-p.dir.x,p.dir.y),p.pos.z)
	drive.open(world,career.car("aurora"),site)
	var m:=Sim.new()
	m.roads=sim.roads
	m._next_fill=120.
	drive.civil=m
	var car=drive.player
	# Single controlled rear-end setup. No impairment of normal vehicle forces.
	var b:=actor(1009,6,634.68,0,3.,0)
	m.fleet=[b]
	car.vx=p.dir.x*20.
	car.vz=p.dir.y*20.
	drive.step(1./60.,{})
	check(m.impacts==1 and car.impact>.25 and drive.session_stats.collisions==1,"native impact notification")
	check(car.dynamics.begins.size()==1 and absf(car.dynamics.begins[0].closing_mps-17.)<.1,"relative impact energy")
	var now:float=Vector2(car.vx,car.vz).dot(p.dir)
	check(now<19. and b.kick.dot(p.dir)>1. and b.damage>0.,"momentum and damage")
	for i in 12:drive.step(1./60.,{"brake":1.})
	check(m.impacts==1,"no duplicate impulse")
	check(b.drift.length()>.12,"no snap to guide curve")
	for i in 420:drive.step(1./60.,{"brake":1.})
	check(b.drift.length()<.15 and b.recover<=0.,"return after recovery")
	var struck:=actor(1010,0,b.s+3.,0,0.,0)
	b.vel=b.dir*8.
	m.fleet=[b,struck]
	m._rebuild()
	var n:=m.crashes
	m._bump(b)
	check(m.crashes==n+1 and struck.kick.length()>.01,"secondary impulse")
	print("NATIVE contact ",now," m/s impact events ",m.impacts," secondary ",m.crashes)

func _initialize():
	if not world.open(false):quit(2);return
	sim.prepare(world,3,88213)
	contacts()
	body_response()
	var slow:=scene(22.)
	var fast:=scene(35.)
	check(fast>slow+.2,"player speed must change decision")
	for style in 8:
		var c:=actor(1002,6,1180.,0,18.,style)
		print("STYLE ",style," van ",Driver.wanted(c)," m/s headway ",c.headway," reaction ",c.reaction)
	print("DRIVER ",checks," failures ",failures)
	quit(1 if failures else 0)
