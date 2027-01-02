extends SceneTree
## Real fixed-step Blackstone drive. Only the starting poses and velocities
## are prescribed. Check separation throughout the impact, not just its FX.
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Traffic=preload("res://scripts/roam/civil_traffic.gd")
const Contact=Traffic.Contact
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const DT:=1./60.
var world:=World.new()
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var profile:=Profile.new(catalog)
var career:=Career.new(catalog,profile.data)
var roads:=Traffic.Roads.new()
var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func fixture(kind:int,speed:float,gap:float,parked:bool,side:=false,oncoming:=.0):
	var traffic:=Traffic.new()
	traffic.roads=roads
	traffic._next_fill=120.
	var b:=Traffic.Driver.make(1001,kind,57165,0,630.)
	b.sample=roads.sample(0,b.s)
	b.pos=b.sample.pos
	b.dir=b.sample.dir
	b.parked=60. if parked else 0.
	var f:Vector2=b.dir.orthogonal() if side else b.dir
	if oncoming>0.:
		f=-f
		b.speed=oncoming
		b.vel=b.dir*oncoming
	var p:Vector3=b.pos-Vector3(f.x,0.,f.y)*(2.05+Contact.support(b,f)+gap)
	var drive:=Drive.new()
	drive.open(world,career.car("aurora"),Vector3(p.x,atan2(-f.x,f.y),p.z))
	drive.civil=traffic
	traffic.fleet=[b]
	drive.player.vx=f.x*speed
	drive.player.vz=f.y*speed
	return drive

func impact(label:String,kind:int,speed:float,gap:float,parked:bool,side:=false,oncoming:=.0):
	var drive=fixture(kind,speed,gap,parked,side,oncoming)
	var car=drive.player
	var b:Dictionary=drive.civil.fleet[0]
	var f:Vector2=Contact.flat(car.forward)
	var closest:=INF
	var after:=INF
	for tick in 60:
		drive.step(DT,{"throttle":1.} if speed>0. else {"brake":1.})
		var a:=Contact.player(car,true)
		var clearance:=Contact.flat(b.pos-a.pos).dot(f)-Contact.support(a,f)-Contact.support(b,f)
		closest=minf(closest,clearance)
		if drive.civil.impacts and is_inf(after):after=a.vel.dot(f)
	print(label," speed after ",after," min gap ",closest," impacts ",drive.civil.impacts)
	check(closest>-.08,label+" crossed the body")
	check(after<speed*.9,label+" no braking impulse")
	check(drive.civil.impacts==1 and drive.session_stats.collisions==1,label+" missing or repeated collision")
	check(b.damage>.0,label+" missing traffic damage")

func repeat_and_protection():
	var drive=fixture(6,23.,.01,true)
	var car=drive.player
	var traffic=drive.civil
	var origin:Vector3=car.pos
	var f:=Contact.flat(car.forward)
	for i in 30:drive.step(DT,{"throttle":1.})
	check(traffic.impacts==1,"continuous push")
	var back:=origin-Vector3(f.x,0.,f.y)*5.
	car.place_at(back.x,back.z,atan2(-f.x,f.y))
	for i in 12:drive.step(DT,{"brake":1.})
	car.vx=f.x*20.
	car.vz=f.y*20.
	for i in 25:drive.step(DT,{})
	check(traffic.impacts==2,"second independent impact")
	for guest in [false,true]:
		drive=fixture(1,28.,.01,true)
		drive.civil.authoritative=not guest
		drive.civil_event=true
		drive.step(DT,{})
		drive.civil_event=false
		drive.step(DT,{})
		check(drive.civil.resume_grace>0. and drive.civil.impacts==0 and drive.player.speed>24.,"trial and safe exit")

func guest_contact(confirmed:bool):
	const Codec=preload("res://scripts/roam/civil_codec.gd")
	var drive=fixture(6,46.,.12,true)
	var traffic=drive.civil
	var b:Dictionary=traffic.fleet[0]
	var car=drive.player
	var f:=Contact.flat(car.forward)
	var a:=Contact.player(car,true)
	a.q=12
	var hit:=Contact.packet(a,b,Contact.sweep(a,b,DT,DT))
	traffic.authoritative=false
	traffic.fleet=Codec.decode(Codec.encode([b],true),true,{},.0).cars.values()
	var before:Array=traffic.fleet.duplicate(true)
	var closest:=INF
	for tick in 35:
		if tick==4 and confirmed:check(car.accept_contact(hit),"guest rejected host confirmation")
		drive.step(DT,{"throttle":1.})
		a=Contact.player(car,true)
		closest=minf(closest,Contact.flat(b.pos-a.pos).dot(f)-Contact.support(a,f)-Contact.support(b,f))
	print("guest confirmed=",confirmed," min gap ",closest," events ",drive.session_stats.collisions)
	check(closest>-.04 and absf(a.vel.dot(f))<1.,"guest boundary")
	check(traffic.fleet==before and traffic.hits.is_empty() and traffic.impacts==0,"guest mutated host state")
	check(drive.session_stats.collisions==int(confirmed),"guest fabricated or duplicated crash")

func _initialize():
	if not world.open(false):quit(2);return
	roads.build(world)
	impact("truck",7,91.,12.,false)
	impact("parked",1,35.,3.,true)
	impact("side",6,80.,2.,true,true)
	impact("bumper",0,15.,.006,true)
	impact("head on",7,78.,8.,false,false,24.)
	impact("stopped player",6,.0,.08,false,false,18.)
	repeat_and_protection()
	guest_contact(true)
	guest_contact(false)
	print("CIVIL CONTACT ",checks," failures ",failures)
	quit(1 if failures else 0)
