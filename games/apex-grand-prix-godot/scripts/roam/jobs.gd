extends RefCounted
## Voluntary drives. Enter a start area at will, choose the approach and
## continue from the same world pose on success, failure or cancellation.
const Ledger=preload("res://scripts/roam/ledger.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Slide=preload("res://scripts/roam/slide.gd")
const JOBS=Ledger.JOBS
const TITLE:={"night":"Ночная смена","pit":"Через карьер","range":"На последнем литре","forest":"Разведка долины"}
const BEGIN:={"night":"night","pit":"lower","range":"air","forest":"camp"}
const SITE:={"night":"factory","pit":"pit","range":"strip","forest":"grove"}
const MEDALS:={"night":[158,50,301,104],"pit":[324,105,549,179],
	"range":[983,309,1395,434],"forest":[276,91,439,150]}
const DISCOVERY:=Vector2i(190,74)
const EASY:={"night":"Первый занос","pit":"Любой темп","range":"Экономичный ход","forest":"По ориентирам"}
const PRO:={"night":"Связка","pit":"Ходом","range":"Точный расчёт","forest":"Чистая линия"}
var id:=""
var pro:=false
var running:=false
var offer:Dictionary={}
var distance:=0.
var seconds:=0.
var stage:=0
var discovery:=0
var spent:=0.
var last_energy:=0.
var slow:=0.
var anchors:Dictionary={}

func survey(world)->void:
	var atlas=world.get("atlas")
	if atlas is Dictionary:anchors=atlas.get("points",{})

static func quote(job:String,advanced:bool,car_id:String,records:Dictionary)->Dictionary:
	if not job in JOBS or not car_id in Energy.FLEET:return {}
	var spec:Array=Energy.FLEET[car_id]
	var target:=snappedf(float(spec[2])*(.046 if advanced else .091),.05)
	var unit:="кВт·ч" if car_id=="volt" else "л"
	var detail:=""
	var entry:=""
	var name:String=PRO[job] if advanced else EASY[job]
	match job:
		"night":
			entry="Южные ворота завода"
			detail="Свяжи 3 поворота в один занос с перекладкой. Набери 40 м боком и плавно выровняй машину." if advanced else "Свяжи 2 поворота в одну серию. Набери 16 м в заносе и плавно выровняй машину."
			detail+=" Не касайся ограждений."
		"pit":
			entry="Дно карьера"
			detail="Доберись до верхнего уступа. Напрямую по песку нужен разгон, по плотной дороге путь длиннее."
			detail+=" После разгона держи больше 10 км/ч и избегай ударов." if advanced else " Без эвакуации."
		"range":
			entry="Дальний торец ВПП"
			detail="От аэродрома до смотровой на перевале. Потрать не больше %.2f %s. Выбирай маршрут и темп."%[target,unit]
			if advanced:detail+=" Избегай ударов."
		"forest":
			entry="Лесная делянка"
			detail="Ищи развилку у двух сросшихся сосен, затем мшистый валун. По скрытой просеке выезжай на берег озера."
			if advanced:detail+=" Уложись в 1,25 км без ударов."
	var recent:Array=records.recent
	var count:=recent.count(job)
	var repeated:bool=not recent.is_empty() and recent.back()==job
	var scale:=1.
	if repeated:
		# A drift exercise at the gate takes seconds; repeating it must
		# not out-earn a long run or a grid of opponents.
		var curve:=[1.,.38,.13,.052,.025] if job=="night" else [1.,.72,.41,.26,.18]
		scale=curve[mini(count,4)]
	elif count>1:scale=.51 if job=="night" else .79
	var key:=job+("+" if advanced else "")
	var offset:=2 if advanced else 0
	return {"id":job,"pro":advanced,"title":TITLE[job],"origin":BEGIN[job],"site":SITE[job],
		"description":detail,"level":("Сложно" if advanced else "Базовый"),"style":name,"start":entry,
		"credits":roundi(MEDALS[job][offset]*scale),"xp":roundi(MEDALS[job][offset+1]*scale),
		"bonus":job=="forest" and not records.found,"efficiency":scale,"goal":target,"unit":unit,
		"code":key,"wins":int(records.wins.get(key,0))}

func accept(job:String,advanced:bool,vehicle,state:Dictionary)->bool:
	if not id.is_empty() or not job in BEGIN or not anchors.has(BEGIN[job]):return false
	offer=quote(job,advanced,vehicle.spec.id,state)
	if offer.is_empty():return false
	id=job
	pro=advanced
	running=here(BEGIN[job],Vector2(vehicle.pos.x,vehicle.pos.z))
	distance=0.
	seconds=0.
	spent=0.
	slow=0.
	stage=0
	last_energy=vehicle.service.tank.left
	return true

func recover(distance:float)->float:
	if id.is_empty():return 0.
	var base:float={"night":12.,"pit":16.,"range":20.,"forest":24.}.get(id,14.)
	var delay:=base+clampf(distance/24.,0.,18.)
	seconds+=delay
	return delay

func cancel()->void:
	id=""
	pro=false
	offer={}
	running=false
	stage=0

func here(key:String,p:Vector2)->bool:
	if not anchors.has(key):return false
	var a:Array=anchors[key]
	return p.distance_squared_to(Vector2(a[0],a[1]))<=a[2]*a[2]

func target_id()->String:
	if id=="":return ""
	if not running:return BEGIN[id]
	match id:
		"range":return "vista"
		"pit":return "upper"
		# The two clues aren't marked as checkpoint pins. Read the terrain.
		"forest":return "beach" if stage>=2 else ""
		_:return ""

func clue(slide:Slide)->String:
	if id.is_empty():return ""
	if not running:return "К старту  ·  "+offer.start
	match id:
		"night":
			if not slide.industrial:return "Начни новую серию в промзоне"
			if slide.turns>=(3 if pro else 2) and slide.distance>=(40. if pro else 16.):
				if pro and slide.transfers==0:return "Смени направление заноса"
				return "Выровняй машину и продолжай ехать"
			return "Повороты  %d / %d    ·    %d / %d м в заносе"%[slide.turns,3 if pro else 2,int(slide.distance),40 if pro else 16]
		"pit":return "На верхний уступ  ·  держи выше 10 км/ч" if pro else "К верхней площадке  ·  без эвакуации"
		"range":return "К смотровой  ·  осталось %.2f %s"%[maxf(0.,offer.goal-spent),offer.unit]
		"forest":
			var line:String=["Едь на север. На развилке ищи двойную сосну","За соснами найди валун со мхом","Мимо валуна к озеру"][stage]
			return line+("  ·  %d м"%maxi(0,1250-roundi(distance)) if pro else "")
	return ""

func fail(message:String)->Dictionary:
	var name:String=TITLE[id]
	cancel()
	return {"lost":true,"text":message,"name":name}

func complete()->Dictionary:
	var result:=offer.duplicate()
	result.metres=distance
	result.seconds=seconds
	result.spent=spent
	cancel()
	return result

func step(car,dt:float,hit:bool,chain:Dictionary)->Dictionary:
	if id.is_empty():return {}
	var p:=Vector2(car.pos.x,car.pos.z)
	if not running:
		if here(BEGIN[id],p):
			running=true
			last_energy=car.service.tank.left
			return {"began":true}
		return {}
	seconds+=dt
	distance+=car.speed*dt
	spent=maxf(0.,spent+last_energy-car.service.tank.left)
	last_energy=car.service.tank.left
	if hit and (id=="night" or pro):return fail("Контакт с препятствием")
	match id:
		"night":
			if not chain.get("industrial",false):return {}
			if chain.turns>=(3 if pro else 2) and chain.distance>=(40. if pro else 16.) and (not pro or chain.changes>0):
				return complete()
		"pit":
			if pro and distance>95.:
				slow=slow+dt if car.speed<10./3.6 else 0.
				if slow>.45:return fail("Скорость упала ниже 10 км/ч")
			if here("upper",p) and car.ride_y>=78. and distance>418. and not car.airborne:return complete()
		"range":
			if spent>offer.goal:return fail("Бюджет на поездку исчерпан")
			if here("vista",p) and distance>3100. and car.ride_y>306. and not car.airborne:return complete()
		"forest":
			if pro and distance>1250.:return fail("Маршрут длиннее 1,25 км")
			if stage==0 and here("scar",p):stage=1
			if stage==1 and here("ford",p):stage=2
			if stage==2 and here("beach",p) and not car.airborne:return complete()
	return {}

func scout(p:Vector2)->bool:
	if discovery==0 and here("scar",p):discovery=1
	elif discovery==1 and here("ford",p):discovery=2
	elif discovery==2 and here("beach",p):
		discovery=0
		return true
	return false
