extends SceneTree
const Routes=preload("res://tests/valley_routes.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Journey=preload("res://scripts/roam/journey.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Ledger=preload("res://scripts/roam/ledger.gd")
const Course=preload("res://scripts/driving/native_race.gd")
const DT:=1./60.
var world:=Map.new()
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var store:=NativeProfile.new(catalog)
var career:=NativeCareer.new(catalog,store.data)
var drive:=Drive.new()
var count:=0
var failures:=0
var path:="user://tests/valley-profile-"+str(Time.get_ticks_usec())+".json"
func check(ok:bool,what:String):
	count+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize():
	if not world.open(false):quit(1);return
	store.path=path
	ownership()
	surface_jobs()
	drift()
	atomic()
	recovery()
	fleet()
	night_gate(false)
	night_gate(true)
	print("VALLEY WALLET ",count," checks, ",failures," failures")
	quit(1 if failures>0 else 0)

func ownership():
	var start:=world.spawn("strip")
	check(store.data.ownedCars==["aurora"] and store.data.credits==900 and store.data.xp==0,"One starter")
	for spec in catalog.cars:
		if spec.id!="aurora":
			check(not drive.start_profile(world,store,career,spec.id,start),"Locked "+spec.id)
	check(drive.start_profile(world,store,career,"aurora",start),"Own starter")
	var j:=drive.journey
	check(drive.request_job("range") and j.jobs.running,"Runway start")
	for i in 300:drive.step(DT,{"throttle":1.})
	var remaining:=j.energy.left
	check(remaining<45. and j.jobs.spent>0.,"Burnt actual fuel")
	var used:float=j.jobs.spent
	var target:=remaining+.02
	check(not j.refuel(drive.player,target),"No remote fuel on the runway")
	drive.place(Journey.Stops.bay("central"))
	check(j.refuel(drive.player,target) and absf(used-j.jobs.spent)<.00001,"Top-up cannot erase efficiency history")
	check(store.data.credits==899 and absf(j.energy.left-target)<1.e-6,"Paid top-up")
	drive.respawn()
	drive.restart()
	check(j.jobs.id=="" and j.energy.left==target,"Reset and restart cannot refund")
	check(not drive.swap("veloce"),"An unbought model cannot be used at pause")
	check(store.load_from(path) and absf(store.data.tanks.aurora.left-target)<1.e-6,"Same tank after restart")
	check(Drive.new().start_profile(world,store,career,"aurora",start),"Reopen")
	check(float(store.data.service.aurora.values().max())>0,"Live wear reached the garage")

func surface_jobs():
	for id in Jobs.JOBS:
		for pro in [false,true]:
			var q:=drive.journey.preview(id,pro)
			check(not q.description.is_empty() and q.credits>0 and q.xp>0 and not q.level.is_empty(),"Offer "+id)
			check(drive.travel(world.spawn(q.site)),"Site "+q.site)
			check(drive.request_job(id,pro) and drive.journey.jobs.running,"Starts on the signed site")
			var position=drive.player.pos
			var balance=store.data.credits
			drive.journey.cancel()
			check(drive.player.pos==position and store.data.credits==balance and drive.state=="racing","No teleport or penalty")
	check(drive.travel(world.spawn("pit")) and drive.request_job("pit"),"Request climb")
	var previous_time:float=drive.journey.jobs.seconds
	drive.respawn()
	check(drive.journey.jobs.id=="pit" and drive.journey.jobs.seconds>previous_time,"Rescue keeps the climb with a time penalty")
	check(drive.journey.records.wins.is_empty(),"No rescue reward")
	drive.journey.cancel()
	check(drive.request_job("forest") and not drive.journey.jobs.running and drive.journey.jobs.target_id()=="camp","Approach en route")
	drive.journey.cancel()
	var advanced:=drive.journey.preview("range",true)
	check(Jobs.quote("range",true,"volt",drive.journey.records).unit=="кВт·ч" and advanced.goal<drive.journey.preview("range").goal,"EV and combustion budget")

# Keep the payout / retry fixture on a clean line with the current Aurora.
# The shorter steering reversal in the route benchmark clips a barrier.
func wallet_pilot():
	var pilot:=Routes.Slalom.new()
	pilot.period=48
	pilot.tug=15
	pilot.magnitude=1.
	pilot.power=.8
	return pilot

func drift():
	var j:=drive.journey
	var start:=world.spawn("factory")
	check(drive.travel(start),"Factory")
	var cr:=float(store.data.credits)
	var xp:=float(store.data.xp)
	var pilot=wallet_pilot()
	for i in 1100:
		drive.step(DT,pilot.controls(drive.player))
		if j.records.chains>0:break
	var gain:=j.session_credits
	print("Free chain: ",j.last_chain)
	check(gain>0 and store.data.credits==cr+gain and store.data.xp>xp and not j.last_chain.is_empty(),"Free drift paid while driving")
	check(drive.request_job("range"),"Optional task after drift")
	var pose:Vector3=drive.player.pos
	j.cancel()
	check(store.data.credits==cr+gain and pose==drive.player.pos and drive.state=="racing","Abandon doesn't revoke drift")
	check(store.load_from(path) and drive.save_drive() and store.data.credits==cr+gain and Ledger.read(store.data).chains==1,"Reload without duplicate")
	for i in 6:
		drive.travel(start)
		pilot=wallet_pilot()
		var old:=int(j.records.chains)
		for k in 850:
			drive.step(DT,pilot.controls(drive.player))
			if j.records.chains>old:break
	check(j.session_credits<gain*3.4,"One short line yields diminishing returns")
	var prior:=j.session_credits
	drive.travel(world.spawn("strip"))
	for i in 410:drive.step(DT,{"handbrake":true,"throttle":1.})
	check(j.session_credits==prior,"Stationary spin does not pay")
	drive.travel(start)
	drive.request_job("night")
	drive.step(DT,{"reset":true})
	check(j.jobs.id=="night" and j.jobs.seconds>=12. and not j.drift.entered and j.records.wins.is_empty(),"Reset clears the slide but keeps the job and adds time")
	j.cancel()

class FailingProfile extends NativeProfile:
	var refuse:=false
	func save()->bool:
		if refuse:
			last_error="deliberate test fault"
			return false
		return super()

func atomic():
	check(drive.save_drive(),"Settle on leave")
	var fresh:=FailingProfile.new(catalog)
	var c:=NativeCareer.new(catalog,fresh.data)
	fresh.path=path+".fault"
	var active:=Drive.new()
	var old:=Drive.new()
	var start:=world.spawn("factory")
	check(active.start_profile(world,fresh,c,"aurora",start) and old.start_profile(world,fresh,c,"aurora",start),"Open fault rig")
	fresh.refuse=true
	var pilot=wallet_pilot()
	for i in 930:
		active.step(DT,pilot.controls(active.player))
		if active.journey.overdue:break
	var before:=float(fresh.data.credits)
	var cr:=active.journey.session_credits
	check(active.journey.overdue and cr>0 and before==900 and not fresh.data.has("tanks"),"Atomic rollback")
	fresh.refuse=false
	check(active.save_drive() and active.save_drive() and fresh.data.credits==before+cr and fresh.data.tanks.aurora.left<45.,"Retry only once")
	old.step(DT,{"throttle":1.})
	check(not old.save_drive() and fresh.data.credits==before+cr,"Reject stale generation")
	var rp:=NativeProfile.new(catalog)
	rp.path=path+".copy"
	check(rp.import_legacy(fresh.data) and rp.load_from(rp.path) and Ledger.read(rp.data).credits==cr,"Export/import keeps receipts")
	var bad:=Ledger.normalize({"recent":["a",true,"pit","range",-1],"found":1,"credits":-100,"generation":-5,"wins":{"other":33,"pit":2},"districts":[-5,8000,false,2,[2,2,9000]]})
	check(bad.recent==["pit","range"] and not bad.found and bad.credits==0 and bad.generation==0 and bad.wins=={"pit":2} and bad.districts==[[2]],"Sanitise invalid records")

func recovery():
	var p:=NativeProfile.new(catalog)
	p.path=path+".empty"
	p.data.tanks={"aurora":{"left":0.}}
	p.data.credits=0
	var c:=NativeCareer.new(catalog,p.data)
	var trip:=Drive.new()
	check(trip.start_profile(world,p,c,"aurora",world.spawn("strip")),"Dry tank")
	for i in 50:trip.step(DT,{"throttle":1.})
	check(trip.player.speed<.1 and trip.journey.energy.left==0.,"Cannot drive on an empty tank")
	check(not trip.journey.refuel(trip.player,1.),"Delivery is unavailable on the road")
	check(trip.tow_to_fuel() and trip.journey.energy.left==0.,"Tow moves the car, not the fuel")
	var t:=trip.journey.fuel_offer(trip.player)
	check(not trip.journey.refuel(trip.player,t.capacity,true),"No free full tank")
	check(trip.journey.refuel(trip.player,t.recommended,true) and p.data.tanks.aurora.sponsored>0.,"Team advance")
	# Running dry cuts the engine. Restart with the throttle released.
	trip.step(DT,{"ignition":true})
	for i in 60:trip.step(DT,{})
	check(trip.player.engine_running,"Restart after emergency refuelling")
	for i in 120:trip.step(DT,{"throttle":1.})
	check(trip.player.speed>1. and trip.save_drive() and p.data.tanks.aurora.sponsored<t.recommended and p.data.credits==0,"Drive out without profile reset")

func fleet():
	# Boundary fixtures. The separate progression trial starts penniless
	# beyond the stock 900 and earns the actual unlock by driving.
	store.data.xp=1440
	store.data.credits=6200
	var at:=world.spawn("strip")
	check(career.car_status("veloce").canBuy and not drive.swap("veloce"),"Unlock is not ownership")
	check(store.transact(func():return career.purchase_car("veloce")) and store.data.credits==1700,"Common car purchase")
	check(store.transact(func():return career.purchase_upgrade("veloce","engine")),"Upgrade ownership")
	var setup:=career.active_setup("veloce")
	setup.installed.engine=1
	setup.values.pressureF=26.
	check(store.transact(func():return career.update_setup("veloce",setup)) and store.load_from(path),"Fit and reload setup")
	check(drive.swap("veloce") and drive.travel(at) and drive.player.setup.values.pressureF==26. and drive.player.setup.installed.engine==1,"Road car receives upgrades")
	var start:=drive.journey.energy.opening
	for n in 180:drive.step(DT,{"throttle":1.})
	check(drive.swap("aurora") and drive.swap("veloce") and drive.journey.energy.left<start,"No free fuel at vehicle change")
	var remaining:=drive.journey.energy.left
	var reference:=Journey.prepare(career,"veloce")
	var race=Course.create(reference,catalog.tracks[0],{"laps":2,"opponents":2})
	race.player.enable_driver_panel()
	race.player.begin_service(store.data.service,Energy.new("veloce",store.data))
	check(race.player.setup.values.pressureF==26. and race.player.phys.base==drive.player.phys.base and race.player.service.tank.left==remaining,"Race sees new car, upgrades and fuel")
	race.begin_racing()
	for i in 90:race.step(DT,{"throttle":1.})
	check(race.player.service.save_run(store) and store.load_from(path),"Circuit debits")
	var resumed:=Drive.new()
	check(resumed.start_profile(world,store,career,"veloce",at) and resumed.journey.energy.left<remaining,"Open after race")
	for spec in catalog.cars:
		if spec.id not in store.data.ownedCars:store.data.ownedCars.append(spec.id)
		check(resumed.swap(spec.id) and resumed.travel(at),"Garage swap "+spec.id)
		var left:=resumed.journey.energy.left
		for i in 120:resumed.step(DT,{"throttle":1.})
		check(resumed.player.speed>1. and resumed.journey.energy.left<left,"Service and propulsion "+spec.id)
		var charge:=resumed.journey.energy.left
		resumed.respawn()
		resumed.restart()
		check(resumed.save_drive() and absf(store.data.tanks[spec.id].left-charge)<.00001,"Tank stable "+spec.id)

# Both linked turns and the clean exit must fit between the loading yard
# and the south gate. A free-drift payout alone is not a completed job.
func night_gate(advanced:bool):
	var code:="night+" if advanced else "night"
	var pilot:=Routes.Slalom.new()
	if advanced:pilot.legs=9
	var guest:=NativeProfile.new(catalog)
	guest.path="user://tests/gate-%s-%d.json"%[code,Time.get_ticks_usec()]
	var garage:=NativeCareer.new(catalog,guest.data)
	var trip:=Drive.new()
	var ready:=trip.start_profile(world,guest,garage,"aurora",world.spawn(Jobs.SITE.night))
	check(ready and trip.request_job("night",advanced),"South gate start "+code)
	if not ready:return
	check(trip.journey.jobs.running,"No approach required "+code)
	if not trip.journey.jobs.running:return
	for i in 18*60:
		trip.step(DT,pilot.controls(trip.player))
		if trip.journey.jobs.id.is_empty():break
	var j:=trip.journey
	var chain:Dictionary=j.last_chain
	var posted:bool=j.last_job.get("code","")==code and j.records.wins.get(code,0)==1
	print("NIGHT GATE ",code," ",chain," contacts ",trip.collisions," success ",posted)
	check(posted and trip.collisions==0 and trip.resets==0,"Cleanly complete "+code)
	check(chain.get("distance",0.)>=(40. if advanced else 16.) and chain.get("turns",0)>=(3 if advanced else 2) and (not advanced or chain.get("changes",0)>0),"Full slide "+code)
	var money:int=guest.data.credits
	check(trip.save_drive() and trip.save_drive() and guest.data.credits==money,"Single settlement "+code)
