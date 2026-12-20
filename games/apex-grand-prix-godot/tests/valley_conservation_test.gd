extends SceneTree
const Ground=preload("res://scripts/roam/ground.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Rig=preload("res://tests/valley_range.gd")
const Basin=preload("res://scripts/roam/shallow_water.gd")
var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
const DT:=1./60.
var failed:=0
var checks:=0

class Pond extends Rig:
	var dry:=false
	func base_height(p:Vector2)->float:
		return minf(.30,.021*p.length_squared()+.015*sin(p.x*3.1)*cos(p.y*1.35))
	func base_material(p:Vector2,m:Ground.Patch)->void:
		m.material(Ground.SAND,Ground.SAND,.0,.0,1.,.0 if dry else maxf(.0,.148-base_height(p)))

class FixedPond extends Pond:
	func static_water_bed(p:Vector2)->bool:
		return p.x<.0
	func exposure(p:Vector2)->float:
		return .014 if p.y>0. else .0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		push_error(label)
		failed+=1

func pond(dry:bool):
	var world:=Pond.new()
	world.dry=dry
	var water:=Basin.new()
	water.shift(world,Vector2.ZERO)
	var volume:=water.volume()
	var original:=water.cells[300].depth
	for t in 36:water.solve(world,Vector2.ZERO)
	var still:=.0
	for c in water.cells:still=maxf(still,absf(c.correction))
	check(still<.000001,"Hydrostatic equilibrium")
	var vehicle=Drive.new()
	vehicle.open(world,cars[0],Vector3(0,0,-1.25))
	vehicle.player.vz=4.
	for t in 56:
		vehicle.step(DT,{"throttle":.65})
		if t%2==0:water.solve(world,Vector2.ZERO)
	var low:=INF
	var noise:=0.
	var final:=.0
	for t in 200:
		if t==0 and not dry:water.pulse(Vector2.ZERO,Vector2.LEFT,.7,.84)
		water.solve(world,Vector2.ZERO)
		var total:=0.
		for c in water.cells:
			low=minf(low,c.depth)
			total+=absf(c.dx)+absf(c.dz)
		if t<15:noise=maxf(noise,total)
		final=total
	print("POND dry=",dry," volume m3 ",volume," -> ",water.volume()," static error ",still," min ",low," flow ",noise," -> ",final," centre ",original," -> ",water.cells[300].depth)
	check(low>=.0 and absf(water.volume()-volume)<.00001,"No negative cells or mass source")
	check((dry and noise==0.) or (not dry and final<noise*.06),"Wake settles without self excitation")
	var c:=water.cells[300]
	water.shift(world,Vector2(.79,.81))
	check(water.cells[250]==c,"World-locked grid remap")
	check(absf(water.volume()-water.influx+water.runoff)<.00001,"Boundary flux ledger")

func soil():
	var world:=Rig.new()
	world.lane=Ground.SAND
	var car:=Drive.new()
	car.open(world,cars[0],Vector3(2.42,0,6.4))
	for t in 155:car.step(DT,{"throttle":1.,"steer":.18 if t>80 else 0.})
	var r=world.ruts
	var dv:=0.
	for page in r.hot.values():
		for i in page.ink:
			dv+=r.relief(page.a,i,r.clock+9.)*.01
	print("SOIL m3 ",r.cut_m3," compacted ",r.packed_m3," sides ",r.bank_m3," bow ",r.front_m3," ejecta ",r.ejected_m3," integrated residual ",dv+r.packed_m3)
	check(absf(r.cut_m3-r.packed_m3-r.bank_m3-r.front_m3-r.ejected_m3)<.00001,"Soil ledger")
	check(absf(dv+r.packed_m3)<.00001,"Paired slump")
	var a:=Rig.new()
	var b:=Rig.new()
	var wheels:Array=car.player.wheels.duplicate()
	a.lane=Ground.SAND
	b.lane=Ground.SAND
	var phases:=wheels.map(func(wheel):return wheel.slip_m)
	a.ruts.pass_wheels(wheels,DT,a)
	for j in 4:wheels[j].slip_m=phases[j]
	wheels.reverse()
	b.ruts.pass_wheels(wheels,DT,b)
	check(is_equal_approx(a.ruts.cut_m3,b.ruts.cut_m3),"Corner order")
	var w=wheels[0]
	w.load_n=.0
	var edits=a.ruts.edited
	a.ruts.imprint(w,DT,a)
	check(a.ruts.edited==edits,"Unloaded tyre")
	var p:Vector2=w.patch.at
	car.place(Vector3(200.,PI*.5,234.))
	car.step(DT,{})
	check(world.ruts.delta((p+Vector2(200.,234.))*.5)==0.,"No teleport trace")
	var stop:=Drive.new()
	stop.open(Rig.new(),cars[0],Vector3(0.,0.,-15.))
	for t in 210:stop.step(DT,{})
	var response:float=stop.player.intrusion_force
	for wheel in stop.player.wheels:response+=wheel.normal
	print("Rest reaction / mass ",response)
	check(absf(response-9.81)<.1,"Rest force balance")

func survey():
	var world:=FixedPond.new()
	var water:=Basin.new()
	water.shift(world,Vector2.ZERO)
	var vehicle=Drive.new()
	vehicle.open(world,cars[0],Vector3(-1.,0.,-1.25))
	vehicle.player.vz=4.
	var exact:=true
	var changed:=0
	var exposed:=0
	for tick in 78:
		vehicle.step(DT,{"throttle":.85})
		if tick%8==0: water.shift(world,Vector2(-1.,tick*.03))
		if tick%6!=0:continue
		for c in water.cells:
			var current:float=water._surface(world,c)
			exact=exact and current==world.height(c.at) and c.fixed_survey==(c.at.x<0.)
			if c.fixed_survey and current<c.bed:changed+=1
			if c.fixed_survey and c.outcrop>0.:exposed+=1
	check(exact and changed>0 and exposed>0,"Cached bathymetry tracks rut cuts and exposed rocks during grid shifts")

func approach():
	var full:=Ground.Patch.new()
	var bed:=Ground.BedSample.new()
	for a in Ground.SURFACE.size():
		for b in Ground.SURFACE.size():
			full.material(a,b,.367,.2,1.23,.053)
			bed.material(a,b,.367,.2,1.23,.053)
			check(full.depth==bed.depth and full.water==bed.water,"Survey matches blended contact")
	var world:=FixedPond.new()
	var first:=Basin.new()
	var direct:=Basin.new()
	var velocity:=Vector2(4.,0.)
	for row in Basin.N/2:
		first._approach(world,-velocity*.38,velocity)
		check(first._survey.size()<=(row+1)*Basin.N*2,"Bounded survey")
	check(first._survey.size()==Basin.N*Basin.N/2 and not first.active,"Only fixed beds are cached")
	# Dig a fresh rut after the approach. A cached bed must not freeze it.
	var drive=Drive.new()
	drive.open(world,cars[0],Vector3(-1.,0.,-1.25))
	for tick in 18:drive.step(DT,{"throttle":.81})
	for centre in [Vector2.ZERO,Vector2(.44,-.9),Vector2(-1.3,1.1)]:
		for water in [first,direct]:
			water.shift(world,centre)
			water.pulse(centre,Vector2.LEFT,.32,.5)
			water.solve(world,centre)
		check(first.pixels==direct.pixels and first.influx==direct.influx and first.runoff==direct.runoff and first.volume()==direct.volume(),"Cached entry preserves flux and depth")
	first.reset()
	check(first._survey.is_empty() and not first.active,"Reset clears approach")

func _initialize():
	approach()
	survey()
	pond(false)
	pond(true)
	soil()
	print("CONSERVATION ",checks," checks ",failed," failures")
	quit(1 if failed>0 else 0)
