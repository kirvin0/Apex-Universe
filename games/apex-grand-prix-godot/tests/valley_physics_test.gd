extends SceneTree
const Drive = preload("res://scripts/roam/drive.gd")
const Rig = preload("res://tests/valley_range.gd")
const Soil = preload("res://scripts/roam/ground.gd")
var cars: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
const GAS := {"throttle":1.0}
const DT := 1./60.
func run(car_index:=0,lane:=0,z:=-12.,speed:=0.) -> Drive:
	var sim:=Drive.new()
	var course:=Rig.new()
	course.lane=lane
	sim.open(course,cars[car_index],Vector3(0,0,z))
	sim.player.vz=speed
	return sim

var count:=0
var failures:=0
func expect(ok:bool,what:String) -> void:
	count+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize():
	var demo:=run(0,-1)
	expect(demo.state=="racing" and demo.lights_out and demo.track.gates==0 and demo.track.n==0 and demo.ai.is_empty(),"No route, grid or countdown")
	for i in Soil.NAME.size():
		var surf:=Soil.Patch.new()
		demo.track.sample(Vector2(Rig.WIDTH*i,10),surf)
		expect(surf.kind==i and surf.density>0. and surf.normal.is_normalized(),Soil.NAME[i])
	demo.pause()
	demo.step(.1,GAS)
	expect(demo.clock==0.,"Pause freezes time and terrain")
	demo.resume()
	stops()
	ground_forces()
	escape()
	tracks()
	storage()
	seepage()
	residue()
	adhesion()
	slope()
	wall_cuts()
	drift()
	render_rates()
	print("VALLEY RANGE %d checks, %d failures"%[count,failures])
	quit(1 if failures>0 else 0)

const Field=preload("res://scripts/roam/heightfield.gd")
func wall_cuts():
	var g:=Field.new()
	var n=96
	g.set_grid(n,1.)
	g.heights.resize(n*n)
	g.strata.resize(n*n*4)
	for z in n:
		for x in n:
			g.heights[z*n+x]=20. if z>n/2 else 0.
			g.strata[(z*n+x)*4+3]=160
	for idx in [0,5,7]:
		for v in [6.,12.,32.,54.]:
			var sim:=Drive.new()
			sim.open(g,cars[idx],Vector3(0,0,-12.))
			sim.player.vz=v
			var start=sim.player.ride_y
			var hi=0.
			var air=0
			var reach=-2000.
			for i in 168:
				sim.step(DT,GAS)
				hi=maxf(hi,sim.player.ride_y-start)
				air+=int(sim.player.airborne)
				reach=maxf(reach,sim.player.pos.z)
			expect(hi<.08 and air==0 and reach<-.5 and sim.collisions>0,"A cut is a wall contact for %s at %.0f m/s"%[cars[idx].id,v])

func seepage()->void:
	for lane in [Soil.ROAD,Soil.DIRT,Soil.GRAVEL,Soil.SAND,Soil.BEACH,Soil.LOAM,Soil.MUD,Soil.BOG,Soil.WATER]:
		var sim:=run(0,lane,11.,.0)
		var water:=.0
		var deep:=.0
		var datum_error:=.0
		var shift:=false
		for i in 240:
			sim.step(DT,GAS)
			for k in [2,3]:
				var w=sim.player.wheels[k]
				water=maxf(water,w.patch.water)
				deep=maxf(deep,w.patch.rut)
				if w.patch.kind==Soil.WATER:shift=true
				if lane==Soil.WATER:datum_error=maxf(datum_error,absf(w.patch.height+w.patch.water-.135))
		if lane in [Soil.MUD,Soil.BOG]:
			expect(water>.01 and water<=.0421 and deep>water and shift,"Saturated material produces only a thin wet bottom")
		elif lane==Soil.WATER:
			expect(datum_error<.0002 and deep>.001,"Waterline stays level while the underlying sand shifts")
		else:
			expect(water==0. and not shift,"Driving on %s cannot create open water"%Soil.NAME[lane])
		print("EXUDATE ",lane," %.4f m water / %.4f m cut"%[water,deep])

func residue() -> void:
	var sim:=run(0,Soil.BOG,9.,12.)
	var car=sim.player
	for i in 200:sim.step(DT,GAS)
	var amount:Vector4=car.film.soil
	expect(amount.z>amount.x and amount.x>.03 and car.film.screen>.01,"Live contamination per corner")
	sim.track.lane=Soil.WATER
	sim.place(Vector3(0,0,9))
	car.vz=12.
	for i in 60:sim.step(DT,GAS)
	expect(car.film.soil.z>0. and car.film.soil.z<amount.z-.02 and car.film.damp.x>.5,"Partial rinse")
	sim.track.lane=Soil.ROAD
	sim.place(Vector3(0,0,9))
	car.vz=20.
	for i in 600:sim.step(DT,GAS)
	var residue:Vector4=car.film.soil
	expect(car.film.damp.x<.88 and residue.z<amount.z,"Air dries the film")
	sim.change_vehicle(cars[1],Vector3.ZERO)
	expect(not sim.player.film.visible(),"No cross-car contamination")
	sim.change_vehicle(cars[0],Vector3.ZERO)
	expect(sim.player.film.soil==residue,"Switching cars retains deposits")

func adhesion() -> void:
	var dry:=run(0,Soil.SAND,8.,17.)
	var moist:=run(0,Soil.SAND,8.,17.)
	var wet:=run(0,Soil.SAND,8.,17.)
	moist.player.film.damp=Vector4.ONE
	wet.track.wet_offset=.42
	for i in 115:
		dry.step(DT,GAS)
		moist.step(DT,GAS)
		wet.step(DT,GAS)
	var a:Vector4=dry.player.film.soil
	var b:Vector4=moist.player.film.soil
	var c:Vector4=wet.player.film.soil
	print("SAND coats dry / damp panel / wet ground ",a," ",b," ",c)
	for i in 4:
		expect(a[i]>.001 and a[i]*1.3<b[i] and a[i]*1.7<c[i],"Damp panels and wet sand retain more grit (wheel %d)"%i)
	expect(dry.player.pos.is_equal_approx(moist.player.pos),"Paint dampness must not change mechanical grip")

func stops():
	var distance:=[]
	for lane in [Soil.ROAD,Soil.WET,Soil.CONCRETE,Soil.DEW]:
		var sim:=run(0,lane,5.,100./3.6)
		for i in 560:
			sim.step(DT,{"brake":1.})
			if sim.player.speed<.27:break
		distance.append(snappedf(sim.player.pos.z-5.,.1))
		expect(absf(sim.player.pos.x)<.03 and sim.player.speed<.27,"Symmetric braking stays straight")
	print("100 km/h stopping distance (road/wet/concrete/wet grass) ",distance)
	expect(distance[1]>distance[0]+1. and distance[3]>distance[1]*1.3,"Reduced lateral and braking reserve")

func ground_forces():
	var bog:=run(0,Soil.BOG,5.,12.)
	var speeds:=[]
	for i in 480:
		bog.step(DT,GAS)
		if i in [3,65,155,470]:speeds.append(snappedf(bog.player.speed_kmh,.1))
	print("Deep clay, rolling start ",speeds)
	expect(speeds[0]>speeds[1] and speeds[1]>speeds[2] and speeds[2]>speeds[3] and speeds[3]<5.,"Gradual loss of momentum in clay")
	var stuck:=run(0,Soil.BOG,5.)
	var early:=0.
	for i in 220:
		stuck.step(DT,GAS)
		if i==20:early=stuck.player.wheels[3].patch.rut
	var wheel=stuck.player.wheels[3]
	print("Deep clay from rest ",early," to ",wheel.patch.rut," belly ",stuck.player.belly)
	expect(wheel.patch.rut>early+.035 and wheel.rolling_speed>3. and stuck.player.belly>.3 and stuck.player.speed<.4,"Spinning, digging and unloading the rear contact")
	var split:=run(0,Soil.BOG,-10.,16.)
	split.track.split=true
	for i in 90:split.step(DT,GAS)
	var c=split.player
	expect(c.pos.x<-.12 and c.yaw>.015,"Greater resistance on the right pulls the car right")
	var wet:=run(0,Soil.WATER,5.,20.)
	var firm:=run(0,Soil.BEACH,5.,20.)
	var gravel:=run(0,Soil.WATER,5.,20.)
	gravel.track.under_water=Soil.GRAVEL
	for i in 42:
		wet.step(DT,GAS)
		firm.step(DT,GAS)
		gravel.step(DT,GAS)
	expect(wet.player.speed+1.5<firm.player.speed and wet.player.wheels[0].water_film>.9,"Displacing water costs energy")
	expect(absf(wet.player.wheels[0].mu.x-gravel.player.wheels[0].mu.x)>.01,"Submerged tyre still feels substrate")
	for psi in [20.,36.]:
		var s:=run(0,Soil.SAND,5.)
		s.player.setup.values.pressureR=psi
		s.player.reset_tyres()
		for i in 10:s.step(DT,{})
		expect(absf(s.player.wheels[2].pressure-psi)<1.,"Carcass pressure reaches pressure-sinkage solver")

	# Lighter pressure lengthens the patch before excavation dominates.
	# Hold mass, rubber, gear, throttle, time and the initial bed constant.
	var prior_length:=INF
	var prior_sink:=0.
	for psi in [20.,27.,36.]:
		var pull:=run(0,Soil.BOG,5.)
		var vehicle=pull.player
		vehicle.setup.values.pressureF=psi
		vehicle.setup.values.pressureR=psi
		vehicle.reset_tyres()
		for i in 21:pull.step(DT,GAS)
		var rear=vehicle.wheels[3]
		print("Footprint %.0f psi, length %.3f, pressure %.2f kPa, sink %.4f m"%[psi,rear.contact_length,rear.bearing,rear.sunk])
		expect(rear.sunk>prior_sink+.002 and rear.contact_length<prior_length-.006,"Pressure changes useful footprint and sinkage")
		prior_length=rear.contact_length
		prior_sink=rear.sunk
	# Support through the chassis and the four springs must balance the
	# static weight once the car is stationary. Do not unload it twice.
	var support:float=stuck.player.belly
	for corner in stuck.player.wheels:
		support+=corner.normal/maxf(.64,corner.patch.normal.y)/9.81
	expect(absf(support-1.)<.038,"Static support after bottoming out %.3f"%support)
	expect(wheel.footprint_y-wheel.patch.height>.009 and wheel.reach>0.,"Rounded rolling surface spans the rut shoulders")

func escape():
	var gas:=run(0,Soil.BOG,1.10)
	var rock:=run(0,Soil.BOG,1.10)
	var changes:=0
	var last:=0
	for i in 260:
		gas.step(DT,GAS)
		# The revised plate reaction gives enough grip to reverse earlier.
		# Come off reverse before leaving the lip and push forward again.
		var rev:=i>=22 and (i<60 or i>86)
		if rock.player.reverse!=rev and rock.player.speed_kmh<2.:
			rock.player.select_range(0)
			rock.player.select_range(-1 if rev else 1)
		rock.step(DT,{"brake":1.} if rock.player.reverse!=rev else {"throttle":.31 if i<22 else 1.})
		var dir:=int(signf(rock.player.forward_speed))
		if absf(rock.player.forward_speed)>.11 and dir!=last:
			changes+=1
			last=dir
	print("Marsh edge Z, buried / rocked ",gas.player.pos.z," / ",rock.player.pos.z," changes ",changes)
	expect(gas.player.speed<.6 and gas.player.pos.z>1. and rock.player.pos.z< -1.6 and changes>=4 and rock.resets==0,"Escape by actual drive/reverse inputs")

func tracks():
	var sim:=run(0,Soil.MUD,5.,12.)
	var field=sim.track.ruts
	field.capacity=10 # force several evictions within a very short drive
	var prior:=0.
	var comp:=0.
	var pace:=0.
	for attempt in 2:
		sim.place(Vector3(0,0,5))
		sim.player.vz=12.
		for i in 168:sim.step(DT,GAS)
		var sample:=Soil.Patch.new()
		sim.track.sample(Vector2(.77,9.),sample)
		print("Rut ",attempt+1," depth ",sample.rut," packing ",sample.packed," speed ",sim.player.speed_kmh)
		expect(sample.rut>prior+.002 and sample.packed>comp,"More plastic strain over repeat pass")
		expect(absf(sample.dh-field.delta(sample.at))<.00002,"Terrain height agrees with contact state")
		if attempt:expect(absf(sim.player.speed_kmh-pace)>1.,"Re-traversing displaced soil changes mobility")
		prior=sample.rut
		comp=sample.packed
		pace=sim.player.speed_kmh
	expect(field.hot.size()<=10 and field.reloads>0 and field.writes>0,"Old pages survive eviction")
	var sand:=run(0,Soil.SAND,5.)
	sand.player.driver_panel.values.tc=0.
	for i in 50:sand.step(DT,GAS)
	var peak:=0.
	var shoulder:=Vector2.ZERO
	for i in range(-14,15):
		for z in range(32,52):
			var p:=Vector2(i*.10,z*.10)
			if sand.track.height(p)>peak:
				peak=sand.track.height(p)
				shoulder=p
	sand.track.seconds+=5.
	var after:float=sand.track.height(shoulder)
	expect(peak>.005 and after>.001 and after<peak,"Displaced shoulder partially slumps")

func slope():
	var from_rest:=run(0,Soil.SAND,1.)
	var rolling:=run(0,Soil.SAND,1.,20.)
	var all_wheels:=run(7,Soil.SAND,1.)
	for sim in [from_rest,rolling,all_wheels]:
		sim.track.incline=.295
		for i in 240:
			sim.step(DT,GAS)
			if sim.player.pos.z>48.:break
	print("Sand climb ",from_rest.player.pos.z," / ",rolling.player.pos.z," / ",all_wheels.player.pos.z)
	expect(rolling.player.pos.z>44. and from_rest.player.pos.z<12.,"Momentum on a loose ascent")
	expect(all_wheels.player.pos.z>from_rest.player.pos.z+1.,"Different powertrains on same ascent")

func drift():
	for j in [0,2,7]:
		var sim:=run(j,Soil.ROAD,20.,21.)
		var car=sim.player
		var peak:=0.
		for i in 200:
			var turn:=.51 if i<32 else -.19 if i<77 else -.5 if i<104 else .16 if i<152 else 0.
			sim.step(DT,{"steer":turn,"handbrake":(i>=9 and i<27) or (i>=82 and i<98),"throttle":.42})
			peak=maxf(peak,absf(car.slip))
		print("Slide ",car.spec.id," peak ",rad_to_deg(peak)," exit ",rad_to_deg(car.slip))
		expect(peak>.145 and absf(car.slip)<.12 and car.forward_speed>5.,"Handbrake entry and countersteer exit "+car.spec.id)

# Deny temporary disk writes without changing the filesystem. The compressed
# fallback must remain readable, including when a previously saved page is
# edited. Advance the car only if an entire contact tick fits in the reserve.
const TraceGrid=preload("res://scripts/roam/ruts.gd")
class DiskFault extends TraceGrid:
	var denied:=false
	var attempts:=0
	func _store(key:Vector2i,bytes:PackedByteArray)->bool:
		attempts+=1
		return false if denied else super(key,bytes)

func storage():
	var sim:=run(0,Soil.ROAD,1.)
	var r:=DiskFault.new()
	sim.track.ruts=r
	r.capacity=6
	expect(r.prepare_storage() and r._end==0 and r.cold.is_empty() and r.writes==0,"Prime spool without simulating terrain")
	var path:=r._file.get_path_absolute()
	for i in 12:
		r.clock+=.1
		var cell:=r.page_at(Vector2i(i,0),true)
		cell.a[0]=-.03
		cell.a[r.STAMP]=r.clock
		cell.dirty=true
	expect(r.writes==6 and r.hot.size()==6 and r.pending.is_empty(),"Initial storage")
	expect(r.prepare_storage() and r._file.get_path_absolute()==path and r.cold.size()==6,"Reusing storage cannot clear existing pages")
	var anchor:=r.page_at(Vector2i.ZERO)
	expect(is_equal_approx(anchor.a[0],-.03) and is_equal_approx(anchor.last_write,.1),"Reload original page and slump clock")
	anchor.a[0]=-.17
	anchor.dirty=true
	r.denied=true
	var attempts:=r.attempts
	var i:=12
	while not r.blocked() and i<r.MAX_RESERVE_PAGES+32:
		r.clock+=.001
		var cell:=r.page_at(Vector2i(i,0),true)
		cell.a[0]=-.035
		cell.a[r.STAMP]=r.clock
		cell.dirty=true
		i+=1
	expect(r.blocked() and r.hot.size()==6 and r.pending.size()<=r.MAX_RESERVE_PAGES,"Bounded reserve on full volume")
	expect(r.attempts==attempts+1,"Back off on a failing filesystem")
	expect(is_equal_approx(r.page_at(Vector2i.ZERO).a[0],-.17),"Newer in-memory rut wins over old disk block")
	var at:=sim.clock
	sim.step(DT,GAS)
	expect(sim.clock==at and not r.retry_storage(),"No travel or charge on failed storage")
	r.denied=false
	expect(r.retry_storage() and not r.blocked(),"Retry without restarting")
	var ok:=true
	for j in i:
		r.clock+=.001
		var cell:=r.page_at(Vector2i(j,0))
		if not cell or not is_equal_approx(cell.a[0],-.17 if j==0 else -.03 if j<12 else -.035):ok=false
	expect(ok and r.pending.is_empty() and r.pending_bytes==0,"All pages drained intact, without double allocation")
	var saved:=r._file
	r._file=null
	expect(r.page_at(Vector2i.ZERO)==null and r.blocked(),"Interrupted read never substitutes virgin soil")
	r._file=saved
	expect(r.retry_storage() and is_equal_approx(r.page_at(Vector2i.ZERO).a[0],-.17),"Interrupted read can be retried")
	sim.step(DT,GAS)
	expect(sim.clock>at,"Resume on the same road")
	saved=null
	r.reset_session()
	expect(not FileAccess.file_exists(path) and r._file==null,"Temporary storage retired at session end")

func render_rates():
	var position:=Vector3.ZERO
	var rut:=0.
	for hz in [30,60,90,120,144]:
		var sim:=run(0,Soil.LOAM,5.,9.)
		for i in 2*hz:sim.step(1./hz,{"throttle":.43,"steer":.06})
		var sample:float=sim.track.ruts.delta(Vector2(-.8,8.))
		if hz>30:expect(sim.player.pos.distance_to(position)<.001 and absf(sample-rut)<.00001,"Fixed contact ticks at %d Hz"%hz)
		position=sim.player.pos
		rut=sample
		expect(absf(sim.clock-2.)<.00001 and sim.player.is_finite_state(),"Stable time base")
