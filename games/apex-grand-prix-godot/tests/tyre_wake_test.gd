extends SceneTree
# Black-box regression of the same observer connected by RaceView. No GPU,
# scores, remote account, or save-game access required.
const Flow=preload("res://scripts/presentation/wake_field.gd")
const Source=preload("res://scripts/presentation/tyre_source.gd")
const Rig=preload("res://tests/valley_range.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Spray=preload("res://scripts/roam/spray.gd")
const Ground=preload("res://scripts/roam/ground.gd")
const Codec=preload("res://scripts/network/valley_motion.gd")
const Vehicle=preload("res://scripts/roam/valley_vehicle.gd")
var specs:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
var checks:=0
var failures:=0
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		push_error(message)
		failures+=1

func power():
	for tuple in [[0.,0.,0.,0.,0.],[8.,0.,-2200.,0.,17600.],[-7.,0.,1900.,0.,13300.],[0.,-6.,0.,2100.,12600.],[3.,0.,2800.,0.,0.]]:
		var s:=Source.new()
		s.load_n=3100.
		s.slip_v=Vector2(tuple[0],tuple[1])
		s.force=Vector2(tuple[2],tuple[3])
		for i in 60:s.integrate(1./60.,tuple[0]*-.15,tuple[1]*-.05,1.,false)
		check(is_equal_approx(s.watts,tuple[4]) and absf(s.joules-s.watts)<.01,"power in SI")
		check((s.rubber>.1)==(s.watts>0.),"zero hub speed, spin in either direction, lateral scrub")
		s.load_n=0.
		s.integrate(.016,.6,.4,1.,false)
		check(s.watts==0. and s.rubber==0. and s.mark==0.,"unloaded contact cuts emission immediately")

func smoke_response():
	# Same contact work, different chassis motion. Steering scrub may mark
	# the road without immediately laying a cloud at every direction change.
	for hz:int in [30,60,120]:
		var dt:=1./hz
		var s:=Source.new()
		s.load_n=3300.
		s.temperature=78.
		s.hub=Vector2(24.,4.7)
		s.slip_v=Vector2(0.,4.7)
		s.force=Vector2(0.,-3800.)
		for i in roundi(.2*hz):s.integrate(dt,0.,.19,1.,false,.05)
		check(s.mark>.45 and s.rubber<Spray.SMOKE_MIN,"short front scrub at %d Hz"%hz)
		for i in hz:s.integrate(dt,0.,.19,1.,false,.3)
		check(s.rubber>.65 and s.plume>.8,"sustained loaded slide")
		var heat:=s.plume
		s.slip_v=Vector2.ZERO
		for i in roundi(.1*hz):s.integrate(dt,0.,0.,1.,false,0.)
		check(s.rubber==0. and s.plume<heat and s.plume>.6,"no new smoke across brief grip")
		s.slip_v=Vector2(0.,-4.7)
		s.force=Vector2(0.,3800.)
		for i in roundi(.1*hz):s.integrate(dt,0.,-.19,1.,false,.3)
		check(s.rubber>.6 and s.plume>.6,"hot transition reverses direction")
		s.hard=0.
		s.integrate(dt,0.,-.19,1.,false,.3)
		check(s.rubber==0. and s.mark==0.,"no rubber plume over loose ground")
		for i in 3*hz:s.release(dt)
		check(s.plume<.01 and s.rubber==0.,"detached wheel cools")

func manoeuvres():
	var g:=Rig.new()
	g.lane=Ground.ROAD
	var fx:=Spray.new(g)
	root.add_child(fx)
	for id in ["aurora","tempest","volt"]:
		var spec:Dictionary=specs.filter(func(x):return x.id==id)[0]
		for drift in [false,true]:
			fx.reset_session()
			var sim:=Drive.new()
			sim.open(g,spec,Vector3.ZERO)
			sim.player.vz=25.
			var rigs:=[{}]
			sim.contacts_sampled.connect(fx.fixed_tick.bind(sim.cars,rigs,sim.player,0))
			for i in 192:
				var steer:=1. if i%34<17 else -1.
				if drift:steer=.88 if i<38 else -.33 if i<65 else .56
				sim.step(1./60.,{"steer":steer if i>=12 else 0.,"throttle":1. if drift and i>=12 else .36,"handbrake":drift and i>=18 and i<45})
			if not drift:
				check(fx.batches[0].cursor==0 and fx.emitted_total<.02,id+" alternating steering, no tyre cloud")
				continue
			check(fx.emitted_total>3. and fx.batches[0].count>40,id+" sustained breakaway")
			var dose:=fx.emitted_total
			for i in 156:fx.advance(1./60.)
			check(fx.emitted_total==dose and fx.weighted_center().w>1.,id+" detached tail still present after 2.6 s")
			for i in 180:fx.advance(1./60.)
			check(fx.batches[0].count==0,id+" tail clears")
	fx.free()

func drive(hz:int,quality:String,soil:int)->Array:
	var g:=Rig.new()
	g.lane=soil
	g.from_z=18.
	g.split=true
	var sim:=Drive.new()
	sim.open(g,specs[0],Vector3.ZERO)
	var fx:=Spray.new(g)
	root.add_child(fx)
	fx.configure(quality)
	var rigs:=[{}]
	var sample:=fx.fixed_tick.bind(sim.cars,rigs,sim.player,0)
	if quality!="off":sim.contacts_sampled.connect(sample)
	var car=sim.player
	car.vz=13.
	for i in 4*hz:
		var action:={"throttle":.87 if i<hz*3 else .0,"handbrake":i>=hz and i<hz*1.5,"steer":.22 if i<hz else -.14}
		sim.step(1./hz,action)
	var previous:=fx.steps
	sim.pause()
	sim.step(1.,{"brake":1.})
	check(previous==fx.steps,"pause")
	var peak:=0.
	for wheel in car.wheels:peak=maxf(peak,wheel.trench)
	var result:=[car.pos,car.wheel_tyre_temp.duplicate(),peak,g.ruts.cut_m3,g.ruts.bank_m3,g.ruts.ejected_m3,g.ruts.packed_m3,fx.emitted_total]
	print("FIXED ",hz," ",quality," ",soil," ",result," peak ",fx.peak_drawn)
	fx.reset_session()
	check(fx.sources.is_empty() and fx.air.bodies.is_empty() and fx.batches.all(func(b):return b.count==0),"session teardown")
	fx.free()
	return result

func peer():
	var g:=Rig.new()
	var a:=Drive.new()
	a.open(g,specs[0],Vector3.ZERO)
	var c=a.player
	var peer:=Vehicle.new(specs[1],g)
	peer.remote=true
	var sender:=Vehicle.new(specs[1],g)
	sender.place_at(2.,2.,0.)
	var fx:=Spray.new(g)
	root.add_child(fx)
	var rigs:=[{},{}]
	var feed:=Codec.new()
	var cars:=[c,peer]
	for i in 80:
		var t:=.04*i
		sender.pos.z=2.+t*9.
		sender.vz=9.
		for w in sender.wheels:
			w.normal=w.rest
			w.rolling_speed=0. if w.index==2 else 9.
			w.slip_speed=w.rolling_speed-9.
			w.kappa=w.slip_speed/9.
		var packet:=Codec.pack(sender,false)
		feed.push(i+1,t,packet)
		check(not feed.push(i+1,t+.002,packet),"duplicate rejected")
		if i<18:continue
		feed.pose(peer,feed.sample(t),.04)
		fx.fixed_tick(1./60.,cars,rigs,c,0)
	var other=rigs[1].contact_fx
	check(fx.sources.size()==2 and other.patches[2].input.rubber>.1 and other.patches[3].input.rubber==0.,"late join, unique remote patch")
	check(rigs[0].contact_fx.patches[2].intensity==0.,"local wheel unaffected")
	var old:=fx.batches[0].count
	peer.place_at(0.,-46.,0.)
	peer.remote_parked=true
	fx.fixed_tick(1./60.,cars,rigs,c,0)
	check(old>0 and not rigs[1].contact_fx and fx.batches[0].count>0,"parked driver disconnects, old cloud remains")
	fx.free()

func _initialize():
	call_deferred("run")
func run():
	power()
	smoke_response()
	manoeuvres()
	check(Flow.hit(Vector3.ZERO,Vector3(0,0,4),Vector3(0,0,2),Vector3.RIGHT,Vector3(1.,2.,.01)).z<-.49,"thin wall")
	check(Flow.hit(Vector3.ZERO,Vector3(0,0,4),Vector3(0,4,2),Vector3.RIGHT,Vector3(1.,2.,.01))==Vector3.ZERO,"under bridge")
	for soil in [Ground.SAND,Ground.MUD]:
		var expected:=drive(60,"off",soil)
		var total:=-1.
		for hz in [30,60,120]:
			for quality in ["low","cinematic"]:
				var values:=drive(hz,quality,soil)
				check(values.slice(0,7)==expected.slice(0,7),"physics with observer on/off")
				if total<0.:total=values[7]
				check(total>0. and is_equal_approx(total,values[7]),"same integrated emission before LOD")
	peer()
	print("TYRE WAKE ",checks," checks, ",failures," failures")
	quit(int(failures!=0))
