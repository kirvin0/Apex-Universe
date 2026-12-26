extends RefCounted
const Book=preload("res://scripts/roam/trials.gd")

static func bracket(career,car:Dictionary)->String:
	# The temporary online seat has its own engine, no garage entry.
	if car.id=="traccia":return "Club"
	var spec:Dictionary=career.car(car.id)
	var setup:Dictionary=career.active_setup(car.id)
	return preload("res://scripts/domain/native_tuning.gd").classification(spec,setup).classId

static func amount(n,cap:=999999)->int:
	return clampi(int(n),0,cap) if (n is int or n is float) and is_finite(n) else 0

static func clean(raw)->Dictionary:
	var data={"places":{},"wins":{},"best":{},"series":{},"people":{},"attempts":0,"favorite":"","quiet":false,"solo":false,"last":"","lost":""}
	if not raw is Dictionary:return data
	for k in ["favorite","last","lost"]:
		if raw.get(k) is String and Book.EVENTS.has(raw[k]):data[k]=raw[k]
	for k in ["quiet","solo"]:data[k]=raw.get(k) is bool and raw[k]
	data.attempts=amount(raw.get("attempts"))
	for k in ["places","wins","best","series","people"]:
		if not raw.get(k) is Dictionary:continue
		for key in raw[k]:
			if not key is String or key.length()>68:continue
			var value=raw[k][key]
			if k in ["series","people"]:
				if not value is Dictionary or (k=="series" and not Book.SERIES.has(key)) or (k=="people" and key not in ["0","1","2","3"]):continue
				var row:={}
				for field in ["stage","score","final","cups","met","wins","loss","lead","clean"]:
					row[field]=amount(value.get(field),2 if field=="stage" else 999999)
				data[k][key]=row
			elif Book.EVENTS.has(key.get_slice("/",0)) and amount(value,99999999)>0:
				data[k][key]=amount(value,99999999)
	return data

static func open(d:Dictionary,id:String)->bool:
	return Book.EVENTS.has(id) and (not Book.HIDDEN.has(id) or d.places.has(id))

static func code(id:String,alt:bool)->String:
	return id+("/2" if alt else "/1")

static func lap_time(ms:int)->String:
	return "%d:%02d.%03d"%[int(ms/60000),int(ms/1000)%60,ms%1000]

static func quote(id:String,alt:bool,d:Dictionary)->Vector2i:
	var cr:=roundi(Book.EVENTS[id][6]*(3.25 if alt else 2.85))
	if d.last==id:cr=roundi(cr*.76)
	return Vector2i(cr,roundi(cr*.31))

static func medal(id:String,alt:bool,d:Dictionary)->int:
	return 0 if d.wins.has(code(id,alt)) else (115 if alt else 70)

static func admit(id:String,alt:bool,d:Dictionary,car:Dictionary,tank)->String:
	if not open(d,id):return "Сначала найди это место в поездке"
	if alt and not d.wins.has(code(id,false)):return "Сначала пройди основной маршрут"
	if car.is_empty():return "Выбери машину из гаража"
	var target:float=(120. if alt else 100.) if id=="brake" else 68. if id=="roll" else 0.
	if float(car.get("forecast",{}).get("topKmh",0.))<target:return "Нужна машина быстрее %d км/ч"%roundi(target)
	if id=="grand" and tank:
		# 19.5 km at this powertrain's reference consumption, plus 25% reserve.
		var minimum:=ceilf(tank.reference*.195*1.25)
		if tank.left<minimum:return "Пополни запас до %.0f %s для полного круга"%[minimum,tank.unit]
	if not tank or tank.left<maxf(.15,Book.EVENTS[id][6]*.005):return "Пополни запас энергии перед стартом"
	return ""

static func series_stage(key:String,d:Dictionary)->String:
	return Book.SERIES[key][int(d.series.get(key,{}).get("stage",0))+1]

static func award(d:Dictionary,id:String,alt:bool,group:String,metric:int,margin:float,series:String,clean_run:bool,against_driver:=true,division:="")->Dictionary:
	var cash:=quote(id,alt,d)
	var once:=medal(id,alt,d)
	var key:=code(id,alt)
	var score_key:=key+"/"+group
	# Preserve the legacy personal best as a historical maximum. Only results
	# set with a known setup are eligible for a class or a class+car record.
	var personal:=score_key+"/"+division if division!="" else score_key
	var record:=metric<int(d.best.get(personal,999999999))
	if record:d.best[personal]=maxi(1,metric)
	d.best[score_key]=maxi(1,mini(metric,d.best.get(score_key,999999999)))
	if division!="":
		var class_key:=key+"/class/"+division
		d.best[class_key]=maxi(1,mini(metric,d.best.get(class_key,999999999)))
	d.wins[key]=int(d.wins.get(key,0))+1
	d.last=id
	if d.lost==id:d.lost=""
	if against_driver:
		var person:=str(Book.EVENTS[id][5])
		var history:Dictionary=d.people.get(person,{})
		history.met=1
		history.wins=history.get("wins",0)+1
		history.lead=maxi(history.get("lead",0),roundi(margin*1000.))
		if clean_run:history.clean=history.get("clean",0)+1
		d.people[person]=history
	var text:=""
	if series!="" and series_stage(series,d)==id:
		var s:Dictionary=d.series.get(series,{})
		s.score=s.get("score",0)+60+(25 if clean_run else 0)+clampi(roundi(margin*2.),0,15)
		s.stage=s.get("stage",0)+1
		text="Этап %d/3   ·   %d очков"%[s.stage,s.score]
		if s.stage==3:
			s.final=s.score
			s.cups=s.get("cups",0)+1
			s.stage=0
			once+=s.score/(3 if s.cups==1 else 6)
			s.score=0
		d.series[series]=s
	return {"cash":cash+Vector2i(once,roundi(once*.31)),"record":record,"bonus":once,"series":text}
