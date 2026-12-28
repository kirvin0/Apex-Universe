extends RefCounted
## A wallet is scoped to one profile and one live car. The profile remains
## the single source of ownership, hardware, setup, fuel and wear.
const Stops=preload("res://scripts/roam/roadside.gd")
const Ledger=preload("res://scripts/roam/ledger.gd")
const Slide=preload("res://scripts/roam/slide.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Tune=preload("res://scripts/domain/native_tuning.gd")
const Career=preload("res://scripts/domain/native_career.gd")
const SAVE_INTERVAL:=24.
var store
var career
var records:Dictionary={}
var drift:=Slide.new()
var jobs:=Jobs.new()
var tour
var echo:=preload("res://scripts/roam/echo_trail.gd").new()
var session_credits:=0
var session_xp:=0
var alerts:Array[Dictionary]=[]
var last_chain:Dictionary={}
var last_job:Dictionary={}
var overdue:=false
var issue:=""
var energy:Energy
var _entry_left:=0.
var _generation:=0
var _time:=0.
var _odometer:=0.
var _earned:=Vector2i.ZERO
var _active:=""
var _dirty:=false
var _cooldown:=0.
var _flags:=0

static func prepare(c,car_id:String)->Dictionary:
	if car_id=="traccia" or not c or car_id not in c.profile.get("ownedCars",[]):return {}
	var spec:Dictionary=c.car(car_id)
	if spec.is_empty() or not Energy.FLEET.has(car_id):return {}
	var setup:Dictionary=c.active_setup(car_id)
	var tuned:=Tune.tuned_car(spec,setup.installed)
	tuned.setup=setup
	tuned.powertrain=Tune.drivetrain(tuned,setup)
	return tuned

func _init(profile,c,world)->void:
	store=profile
	career=c
	records=Ledger.read(store.data)
	tour=preload("res://scripts/roam/tour.gd").new(world,records)
	_generation=records.generation
	jobs.survey(world)

func mount(car)->void:
	_active=car.spec.id
	energy=Energy.new(_active,store.data)
	_entry_left=energy.left
	car.begin_service(store.data.get("service",{}),energy)
	plan(energy,car.powertrain.ecu)
	_flags=0
	_cooldown=0.

static func plan(tank:Energy,ecu:float)->void:
	# Use the same per-car consumption, round-off credit and emergency-aid
	# policy as a circuit. The team supports a short, nine-km outing.
	tank.plan({"id":"blackstone-valley","length":9000.},1,ecu)

func fuel_offer(car)->Energy:
	var t:=Energy.new(_active,store.data)
	var site:=stop_key(car)
	if site in Energy.Market.SITES:t.station_id=site
	plan(t,car.powertrain.ecu)
	return t

func stop_key(car)->String:
	if car.spec.id!=_active or not car.is_player or not car.service or car.service.tank!=energy:return ""
	return Stops.at_car(car)

func _can_pay(car,kind:String)->bool:
	var id:=stop_key(car)
	if id=="" or Stops.SITES[id].kind!=kind or not settle(car):return false
	if not is_same(career.profile,store.data):return false
	if int(store.data.get("native",{}).get("valley",{}).get("generation",0))!=_generation:return false
	var check:=Energy.new(_active,store.data)
	return check.spent==energy.spent and absf(check.left-energy.left)<.000001

func wash(car,quoted:int)->bool:
	if quoted<=0 or not _can_pay(car,Stops.WASH):return false
	if quoted!=Stops.wash_price(car.film) or store.data.credits<quoted:return false
	# Commit the clean car and the charge together, even if the driver
	# closes the game before the next simulation tick.
	var updated:=records.duplicate(true)
	updated.coats.erase(_active)
	updated.generation=_generation+1
	if not store.transact(func():
		if not store.data.has("native"):store.data.native={}
		store.data.native.valley=updated
		store.data.credits-=quoted
		return true):return false
	_generation+=1
	records.generation=_generation
	records.coats.erase(_active)
	car.film.clean()
	return true

func repair(car,keys:Array,quoted:int)->bool:
	if keys.is_empty() or not _can_pay(car,Stops.SHOP):return false
	var total:=0
	for key in keys:
		if not car.service.items.has(key) or car.service.loss[key]<=0.:return false
		total+=car.service.price(key)
	if total!=quoted:return false
	return car.service.replace_fitted(store,car,keys)

func refuel(car,to:float,aid:=false,offer:Energy=null)->bool:
	if not _can_pay(car,Stops.FUEL):return false
	# Keep the displayed slot across a price change. Recheck the bay, car,
	# allowance and saved balance at checkout, never accept a client total.
	var tank:=fuel_offer(car)
	if tank.station_id=="":return false
	if offer!=null:
		if offer.delivery or offer.id!=_active or offer.station_id!=tank.station_id:return false
		if not offer._same(store.data) or offer.recommended!=tank.recommended:return false
		tank.market_slot=offer.market_slot
	if not tank.purchase(store,to,aid):return false
	energy=fuel_offer(car)
	_entry_left=energy.left
	energy.bind(car)
	car.service.tank=energy
	jobs.last_energy=energy.left
	_flags=0
	return true

func push(label:String,detail:="",cr:=0,xp:=0)->void:
	if alerts.size()>7:alerts.pop_front()
	alerts.append({"title":label,"detail":detail,"credits":cr,"xp":xp})

func preview(id:String,pro:=false)->Dictionary:
	return Jobs.quote(id,pro,_active,records)

func request(car,id:String,pro:=false)->bool:
	if tour.id!="":return false
	if not jobs.accept(id,pro,car,records):return false
	tour.clear()
	if id=="night":drift.reset()
	push(jobs.offer.title,jobs.clue(drift))
	return true

func cancel()->void:
	if jobs.id.is_empty():return
	jobs.cancel()
	push("Задание отменено","Можно продолжать поездку")

func recover(car,destination:Vector3)->void:
	var source:=Vector3(car.pos.x,car.pos.y,car.pos.z)
	echo.reset()
	drift.reset()
	if tour.id!="":
		var delay:float=tour.recover(destination,source)
		push("Эвакуация","Заезд продолжается   ·   штраф +%.0f с"%delay)
	elif not jobs.id.is_empty():
		var jump:=Vector2(source.x,source.z).distance_to(Vector2(destination.x,destination.z))
		var delay:float=jobs.recover(jump)
		push("Эвакуация","Задание продолжается   ·   время +%.0f с"%delay)

func relocate()->void:
	tour.clear()
	echo.reset()
	drift.reset()
	jobs.discovery=0
	if jobs.running:
		var result:=jobs.fail("Возвращение на дорогу")
		push(result.name,"Заезд прерван. Можно начать снова")

func _prize(title:String,detail:String,credits:int,xp:int)->void:
	_earned+=Vector2i(credits,xp)
	records.credits+=credits
	records.xp+=xp
	session_credits+=credits
	session_xp+=xp
	push(title,detail,credits,xp)
	_dirty=true

func _finish_chain(chain:Dictionary)->void:
	if chain.is_empty():return
	if chain.has("lost"):
		if _cooldown<=0.:
			push("Занос прерван",chain.text)
			_cooldown=5.
		return
	last_chain=chain
	records.chains+=1
	records.best=maxi(records.best,chain.merit)
	records.sliding+=chain.distance
	records.longest=maxi(records.longest,roundi(chain.distance))
	records.changes+=chain.changes
	records.districts.append(chain.attempt)
	if records.districts.size()>Ledger.MEMORY:records.districts.pop_front()
	var label:="Чистый выход  ·  %d м"%roundi(chain.distance)
	var stats:="%d°   ·   %d км/ч"%[roundi(chain.angle),roundi(chain.speed)]
	if chain.changes>0:stats+="   ·   Перекладки  %d"%chain.changes
	if chain.factor<.8:stats="Повтор дуги  ·  попробуй другой поворот"
	_prize(label,stats,chain.credits,chain.xp)

func _finish_job(result:Dictionary)->void:
	if result.is_empty():return
	if result.has("began"):
		drift.reset()
		push(jobs.offer.title,jobs.clue(drift))
	elif result.has("lost"):
		push(result.name,result.text)
	else:
		last_job=result
		var code:String=result.code
		records.wins[code]=int(records.wins.get(code,0))+1
		records.recent.append(result.id)
		if records.recent.size()>Ledger.RECENT:records.recent.pop_front()
		_prize(result.title,"Готово  ·  %.2f км   ·   %.1f с"%[result.metres*.001,result.seconds],result.credits,result.xp)

func tick(car,dt:float)->void:
	_time+=dt
	var d:float=car.speed*dt
	records.seconds+=dt
	records.metres+=d
	_odometer+=d
	_cooldown=maxf(0.,_cooldown-dt)
	_dirty=true
	var hit:bool=car.wall_impact>.01
	var chain:=drift.step(car,dt,hit,jobs.running and jobs.id=="night",records.districts)
	if tour.id=="":_finish_chain(chain)
	tour.tick(self,car,dt)
	var job:=jobs.step(car,dt,hit,chain)
	_finish_job(job)
	if echo.step(Vector2(car.pos.x,car.pos.z),dt,car.airborne) and not records.signal_found:
		records.signal_found=true
		_prize("Сигнал 00","Диспетчеру. Вижу две машины с моим номером.",404,101)
	if not records.found and not car.airborne and jobs.scout(Vector2(car.pos.x,car.pos.z)):
		records.found=true
		_prize("Путь к озеру открыт","Просека теперь видна на карте",Jobs.DISCOVERY.x,Jobs.DISCOVERY.y)
	if energy.left<=Energy.EMPTY and _flags<2:
		_flags=2
		push("Заряд исчерпан" if energy.electric else "Бак пуст","В паузе доступна эвакуация к ближайшей АЗС")
	elif energy.fraction()<.1 and _flags<1:
		_flags=1
		push("Осталось "+energy.display(),"В паузе выбери «К АЗС», чтобы проложить маршрут")
	if _earned!=Vector2i.ZERO or _time>=SAVE_INTERVAL or (energy.left==0. and _entry_left>0.):
		settle(car)

func measurement_changed():
	# Part of the ordinary guarded trip transaction. No payout or new save.
	_dirty=true

func settle(car)->bool:
	if not _dirty:return true
	if car.spec.id!=_active or not car.service or not is_same(career.profile,store.data):return false
	# Hold the live trip open (including its mean fuel consumption). The
	# temporary snapshot below settles the delta exactly once. Failure to
	# write leaves the car, the earnings and the old generation retryable.
	var updated:=records.duplicate(true)
	updated.generation=_generation+1
	var coat:String=car.film.snapshot()
	if coat.is_empty():updated.coats.erase(_active)
	else:updated.coats[_active]=coat
	var before:=Career.level(store.data.xp)
	var saved:bool=store.transact(func():
		var data:Dictionary=store.data
		if _active!="traccia" and _active not in data.ownedCars:return false
		if int(data.get("native",{}).get("valley",{}).get("generation",0))!=_generation:return false
		var t:=Energy.new(_active,data)
		if absf(t.opening-_entry_left)>.000001 or t.spent!=energy.spent:return false
		t.left=energy.left
		t.used=t.opening-t.left
		t.distance=_odometer*.001
		if t.distance>0.:t.average=t.used*100./t.distance
		if not t.store_trip(data):return false
		car.service.write_losses(data)
		if not data.has("native"):data.native={}
		data.native.valley=updated
		data.distanceKm+=_odometer*.001
		data.credits+=_earned.x
		data.xp+=_earned.y
		return true)
	overdue=not saved
	if not saved:
		issue=store.last_error if not store.last_error.is_empty() else "Сохранение изменилось"
		return false
	issue=""
	_time=0.
	_odometer=0.
	_entry_left=energy.left
	_earned=Vector2i.ZERO
	_generation+=1
	records.generation=_generation
	records.coats=updated.coats.duplicate()
	_dirty=false
	var now:=Career.level(store.data.xp)
	if now>before:
		var unlock:=""
		for model in store.catalog.cars:
			var status:Dictionary=career.car_status(model.id)
			if status.get("level",0)>before and status.level<=now and not status.owned:unlock=model.name
		push("Уровень пилота  %d"%now,"В продаже  ·  "+unlock if unlock!="" else "Новый уровень")
	return true
