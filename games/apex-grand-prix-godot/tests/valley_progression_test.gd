extends SceneTree
const Routes=preload("res://tests/valley_routes.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Journey=preload("res://scripts/roam/journey.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Wear=preload("res://scripts/engineering/part_wear.gd")
var g:=Map.new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var p:=NativeProfile.new(catalog)
var c:=NativeCareer.new(catalog,p.data)
var sim:=Drive.new()
const DT=1./60.
var elapsed:=0.
var total_used:=0.
var runs:=0
var count:=0
var errors:=0
func expect(ok:bool,msg:String)->void:
	count+=1
	if not ok:
		push_error(msg)
		errors+=1

func trial(job:String,advanced:bool,other:bool=false,speed:float=17.,lat:=3.8):
	var start:=g.spawn(Jobs.SITE[job])
	var before:Dictionary=p.data.duplicate(true)
	var cash:=float(before.credits)
	var xp:=float(before.xp)
	if not sim.player:
		expect(sim.start_profile(g,p,c,"aurora",start),"Open drive from the shared garage")
	else:
		expect(sim.travel(start),"Drive from the next site")
	var last_used:float=sim.journey.energy.left
	var pilot=Routes.Slalom.new() if job=="night" else Routes.run(g,job,other,speed,lat)
	var offered:=sim.journey.preview(job,advanced)
	var hit:=sim.collisions
	expect(sim.request_job(job,advanced),"Start "+job)
	var duration:=0.
	var moving:=0.
	var nsteps:=int(18./DT) if job=="night" else int((pilot.total/4.+30.)/DT)
	for i in nsteps:
		sim.step(DT,pilot.controls(sim.player))
		duration+=DT
		if sim.player.speed>1.3:moving=duration
		if sim.journey.jobs.id.is_empty() or duration-moving>8.:break
		if job!="night" and (pilot.offset>18. or pilot.along+2.>=pilot.total):break
	elapsed+=duration
	runs+=1
	expect(sim.save_drive(),"End of mission checkpoint")
	var spent:float=last_used-sim.journey.energy.left
	total_used+=spent
	var credit_delta:int=p.data.credits-cash
	var xp_delta:int=p.data.xp-xp
	var good:bool=credit_delta>=offered.credits and xp_delta>=offered.xp
	print("%d %s %s %.1fs energy %.3f cr %d xp %d total %.1fs %dCR %dXP hits %d result %s"%[runs,job,advanced,duration,spent,credit_delta,xp_delta,elapsed,p.data.credits,p.data.xp,sim.collisions-hit,good])
	if not good: print("diag ",sim.journey.jobs.clue(sim.journey.drift),sim.journey.alerts.slice(-2),sim.player.pos)
	var saved:=NativeProfile.new(catalog)
	expect(saved.load_from(p.path) and saved.data.credits==p.data.credits and saved.data.xp==p.data.xp and abs(saved.data.tanks.aurora.left-sim.journey.energy.left)<1.e-6,"Reload wallet and tank")
	expect(sim.save_drive() and p.data.credits==cash+credit_delta and p.data.xp==xp+xp_delta,"No repeated travel or payout")
	return good

const Race=preload("res://scripts/driving/native_race.gd")

func _initialize():
	p.path="user://tests/valley-progress-%s.json"%Time.get_ticks_usec()
	if not g.open(false):quit(1);return
	var id:="veloce"
	for lap in 3:
		if lap>1 and c.car_status(id).canBuy:break
		trial("night",true)
		# Keep the approach clear of the tree at the first wooded bend.
		expect(trial("forest",true,false,8.6,1.8),"A forest drive")
		if lap==0:expect(sim.journey.records.found,"First discovery")
		expect(trial("pit",true,true,14.4,2.4),"A hill climb")
		expect(trial("range",true,true,13.2,2.4),"Fuel challenge")
	sim.place(preload("res://scripts/roam/roadside.gd").bay("central"))
	var fees:=sim.journey.energy.capacity
	expect(sim.journey.refuel(sim.player,fees),"Pay for all consumed fuel")
	expect(c.car_status(id).canBuy and p.data.races==0,"Valley-only promotion")
	expect(not sim.swap(id),"Unlocked, still not owned")
	var balance:float=p.data.credits
	expect(p.transact(func():return c.purchase_car(id)) and p.data.credits==balance-4500,"Buy from earnings")
	var engine_cost:float=c.upgrade_status(id,"engine").cost
	expect(p.transact(func():
		if not c.purchase_upgrade(id,"engine"):return false
		var setup:=c.active_setup(id)
		setup.installed.engine=1
		return c.update_setup(id,setup)
	),"Install a part")
	expect(p.data.credits==balance-4500-engine_cost,"No double debit")
	var check:=NativeProfile.new(catalog)
	expect(check.load_from(p.path),"Reopen")
	var market:=NativeCareer.new(catalog,check.data)
	var start:=g.spawn("strip")
	var next:=Drive.new()
	expect(next.start_profile(g,check,market,id,start),"Owned after restart")
	if not next.player:quit(1);return
	var power:=float(next.player.spec.phys.base)
	expect(power>market.car(id).phys.base,"Installed power")
	for i in 810:next.step(DT,{"throttle":1.})
	expect(next.save_drive() and next.player.speed>10.,"Drive, then leave")
	var remaining:=next.journey.energy.left
	var after:=check.data.credits as float
	var rank:=check.data.xp as float
	var entry:=Journey.prepare(market,id)
	var layout:Dictionary=catalog.tracks[0]
	var circuit=Race.create(entry,layout,{"laps":2,"opponents":2,"opponent_specs":catalog.cars})
	var tank:=Energy.new(id,check.data)
	tank.plan(layout,circuit.laps,entry.powertrain.ecu)
	circuit.player.begin_service(check.data.service,tank)
	expect(is_equal_approx(tank.left,remaining) and is_equal_approx(power,circuit.player.spec.phys.base),"Race inherits garage and tank")
	for i in 850:circuit.step(DT,{"throttle":1.})
	expect(circuit.state=="racing" and tank.left<remaining and circuit.player.service.save_run(check),"Back to a race")
	expect(check.load_from(check.path) and check.data.credits==after and check.data.xp==rank,"No fictitious win")
	expect(next.start_profile(g,check,market,id,start) and absf(tank.left-next.journey.energy.left)<.00001,"Tank persists in both directions")
	print("VALLEY TO CAREER ",count," checks, ",errors," failures")
	quit(1 if errors>0 else 0)
