extends SceneTree
## One process per seat, coordinated only by the loopback runner. Script the
## pilot paths to exercise simultaneous collision and seat changes. All NPC
## decisions, acknowledgements and playback go through the normal room.
const Session=preload("res://scripts/network/native_online_session.gd")
const World=preload("res://scripts/roam/blackstone.gd")
const Driver=preload("res://scripts/roam/civil_driver.gd")
const Traffic=preload("res://scripts/roam/civil_traffic.gd")
const Vehicle=preload("res://scripts/roam/valley_vehicle.gd")
const VAN:=1998
const STOP:=1997
const METRES:=742.
var root_dir:String
var index:int
var count:int
var url:String
var field=World.new()
var traffic=Traffic.new()
var session
var car
var summary:={"late":false,"density":false,"off":false,"max_peers":0,"remote_zones":false,
	"contacts":[],"transfer":false,"rejoined":false,"restored":false,"camera":[],"rtt":0.}
var initial_id:=0
var phase:=-1
var next_capture:=0.
var van_at:Dictionary

func _initialize():
	call_deferred("run")

func marker(file:String,text:String):
	var f:=FileAccess.open(root_dir+"/"+file,FileAccess.WRITE)
	f.store_string(text)
	f.close()

func marked(file:String)->bool:
	return FileAccess.file_exists(root_dir+"/"+file)

func move(p:Vector3,d:Vector2,speed:float):
	car.pos=p
	car.ride_y=p.y
	car.yaw=atan2(-d.x,d.y)
	car.refresh_frames()
	car.vx=d.x*speed
	car.vz=d.y*speed

func fixture(id:int,kind:int,s:float):
	var c:=Driver.make(id,kind,730000+id,0,s)
	c.sample=traffic.roads.sample(0,s)
	c.pos=c.sample.pos
	c.dir=c.sample.dir
	c.lamps=6
	c.parked=28.
	if id==VAN:
		c.target=1
		c.lateral=.37
		c.phase=.41
		c.parked=0.
		c.lamps=10
		c.speed=26.
		c.pos=traffic.roads.sample(0,s,c.lateral).pos
	traffic.fleet.append(c)

func find_car(id:int)->Dictionary:
	for c:Dictionary in traffic.fleet:
		if c.id==id:return c
	return {}

func update_phase(t:float):
	var segment:=0 if t<4. else (1 if t<8. else (2 if t<11.5 else 3))
	if segment==phase:return
	phase=segment
	car.set_meta("visual_placement",phase+10)
	if phase==2:
		# Use the closed runway for the simultaneous broadside test. A
		# highway passer-by can legitimately take the first contact/ACK.
		var strip:Vector3=field.spawn("strip")
		var forward:=Vector2(-sin(strip.y),cos(strip.y))
		var at:=Vector2(strip.x,strip.z)+forward*120.
		van_at.pos=Vector3(at.x,field.field_height(at),at.y)
		van_at.dir=forward
	if phase==2 and index==0:
		# Deliberate, stationary crash-test fixture, never part of gameplay.
		var van:=find_car(VAN)
		van.s=METRES
		van.pos=van_at.pos
		van.dir=van_at.dir
		van.sample=van_at
		van.target=-1
		van.lane=0
		van.lateral=0.
		van.parked=10.
		van.speed=0.
		van.vel=Vector2.ZERO
		van.kick=Vector2.ZERO
		van.drift=Vector2.ZERO
		van.omega=0.
		van.spin=0.
		van.lamps=6
		traffic._next_grid=0.
		session.net.civil._next_full=0.
	if phase==3 and index==count-1:session.link.socket.close()

func side()->int:
	if count==2:return -1 if index==0 else 1
	return {1:-1,2:1}.get(index,0)

func trajectory(t:float):
	var arm:=side()
	if phase==0:
		var at:Dictionary=traffic.roads.sample(0,528.+t*22.-(index/2)*15.,index%2)
		move(at.pos,at.dir,22.)
	elif phase==2 and arm:
		var d:Vector2=van_at.dir.orthogonal()*arm
		var distance:=3.06+clampf(10.2-t,-.064,2.2)*4.7
		move(van_at.pos-Vector3(d.x,0.,d.y)*distance,d,4.7 if t<10.264 else 0.)
	else:
		var p:=Vector2([1460.,-1460.,-1460.,1460.][index],[1420.,-1420.,1420.,-1420.][index])
		move(Vector3(p.x,field.field_height(p),p.y),Vector2.DOWN,0.)

func capture(t:float):
	var van:=find_car(VAN)
	if phase!=2 or van.is_empty() or not side() or t<8.42 or t>11.4:return
	var p:Vector3=car.pos
	var v:Vector3=van.pos
	var other:=[]
	for slot in session.net.feeds:
		var pose:Array=session.net.feeds[slot].sample(session.net.now)
		if pose.is_empty():continue
		if Vector3(pose[0],pose[1],pose[2]).distance_squared_to(v*100.)<2500000.:
			other=[pose[0]*.01,pose[1]*.01,pose[2]*.01,pose[3]*.0001]
	summary.camera.append([t,p.x,p.y,p.z,car.yaw,v.x,v.y,v.z,van.dir.x,van.dir.y,van.seed,van.damage,van.lamps,other])

func run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or not args[0].begins_with("ws://127.0.0.1:"):
		quit(2)
		return
	url=args[0]
	index=int(args[1])
	count=int(args[2])
	root_dir=args[3]
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	if not field.open(false):
		quit(2)
		return
	traffic.prepare(field,3,259481,index==0)
	van_at=traffic.roads.sample(0,METRES)
	car=Vehicle.new(catalog.cars[0],field)
	car.place_at(van_at.pos.x,van_at.pos.z,atan2(-van_at.dir.x,van_at.dir.y))
	if index==0:
		traffic.begin(car)
		fixture(VAN,6,617.)
		fixture(STOP,2,1858.)
	session=Session.new(catalog)
	var options:={"server_url":url,"mode":"roam","room":"V-CIVIL","car_id":"aurora","name":"Pilot"+str(index)}
	var until:=Time.get_ticks_msec()+65000
	if index==0:session.host(options)
	else:
		while not marked("ready"+str(index-1)) and Time.get_ticks_msec()<until:
			await create_timer(.05).timeout
		session.join(options)
	var before:=Time.get_ticks_usec()
	var begin:=-1.
	var first:=true
	var changed:=false
	var elected:=false
	var off:=false
	var accumulator:=0.
	while Time.get_ticks_msec()<until:
		var now:=Time.get_ticks_usec()
		var dt:=minf(.15,(now-before)*.000001)
		before=now
		session.step(dt)
		var net=session.net
		if index==0 and session.connected and not net.launched:session.start()
		if net.launched and net.you:
			if not initial_id:initial_id=session.link.id
			var t:=Time.get_unix_time_from_system()-begin if begin>0. else 0.
			update_phase(t)
			trajectory(maxf(0.,t))
			field.seconds=maxf(0.,t)
			net.offer(car,false)
			net.civil.tick(net,traffic,car,false,false,dt)
			if first and not find_car(STOP).is_empty() and not find_car(VAN).is_empty():
				var van:=find_car(VAN)
				summary.late=van.seed==730000+VAN and van.target==1 and absf(van.phase-.41)<.005 and find_car(STOP).parked>5.
				summary.fleet=traffic.fleet.size()
				marker("ready"+str(index),"ok")
				first=false
			if begin<0. and marked("go"):
				begin=float(FileAccess.get_file_as_string(root_dir+"/go"))
			if begin>0. and t>=0.:
				if net.role=="host":
					summary.max_peers=maxi(summary.max_peers,traffic.peers.size())
					if phase==1 and traffic.peers.size()==count-1:
						if traffic.peers.all(func(p):return car.pos.distance_to(p.pos)>2000.):
							summary.remote_zones=true
					accumulator+=dt
					while accumulator>=Traffic.STEP:
						traffic.step(car,Traffic.STEP,false)
						accumulator-=Traffic.STEP
				for impact in car._contacts:
					if impact.other==VAN and impact.j.length()>1.:
						summary.contacts.append([t,impact.other,impact.j.length(),net.last_hit])
				car._contacts.clear()
				if t>=next_capture:
					next_capture=t+.023
					capture(t)
				if t>11.9 and session.link.id!=initial_id:summary.rejoined=true
				if t>13. and index==0 and not changed:
					traffic.set_density(2)
					changed=true
				if traffic.density==2 and t>13.:summary.density=true
				if t>14.5 and index==0:break
				if t>14.5 and index>0 and net.pilots.size()==count-1 and not elected:
					summary.transfer=net.role==("host" if index==1 else "client")
					summary.restored=not find_car(VAN).is_empty() and find_car(VAN).seed==730000+VAN and traffic.fleet.size()>110
					elected=true
				if t>16. and index==1 and not off:
					traffic.set_density(0)
					off=true
				if t>16. and traffic.fleet.is_empty() and traffic.density==0:summary.off=true
				if t>17.:break
				summary.rtt=session.link.rtt
		await create_timer(.004).timeout
	summary.timeout=Time.get_ticks_msec()>=until
	summary.side=side()
	summary.slot=index
	summary.ack=session.net.last_ack
	marker("pilot"+str(index)+".json",JSON.stringify(summary))
	summary.erase("camera")
	print("CIVIL CLIENT ",JSON.stringify(summary))
	session.leave()
	quit(int(summary.timeout))
