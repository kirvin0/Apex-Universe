extends RefCounted
## Coordinates in X/Z metres. Positive local Z points towards the access road.
## A single source for buildings, signs, hit zones, recovery and both maps.
const FUEL := "fuel"
const WASH := "wash"
const SHOP := "shop"
const SITES := {
	"central":{"name":"АЗС · Центральная","kind":FUEL,"at":Vector2(116.022,615.101),"yaw":0.0},
	"alpine":{"name":"АЗС · Перевал","kind":FUEL,"at":Vector2(-764,-982),"yaw":-2.59},
	"east":{"name":"АЗС · Восточное шоссе","kind":FUEL,"at":Vector2(1824,-288),"yaw":-2.02},
	"west_wash":{"name":"Мойка · Карьерная","kind":WASH,"at":Vector2(-1350,516),"yaw":1.49},
	"lake_wash":{"name":"Мойка · У озера","kind":WASH,"at":Vector2(420,-167),"yaw":.15},
	"works_shop":{"name":"Сервис · Промзона","kind":SHOP,"at":Vector2(-782,403),"yaw":.01},
}
const WASH_MIN := 15
const WASH_MAX := 55

static func clearings(plots:Array)->Array:
	var result:=plots.duplicate()
	for id in SITES:
		if id=="central":continue
		var stop:Dictionary=SITES[id]
		for half_size:Vector2 in [Vector2(8.2,9.5),Vector2(4.5,12.5)]:
			result.append({"at":stop.at,"yaw":stop.yaw,"extent":half_size})
	return result

static func nearest(p:Vector2,kind:=FUEL)->String:
	var key:=""
	var best:=INF
	for id in SITES:
		var s:Dictionary=SITES[id]
		if s.kind!=kind:continue
		var distance:=p.distance_squared_to(s.at)
		if distance<best:
			key=id
			best=distance
	return key

static func at_car(car)->String:
	if car.airborne or car.speed>.48 or absf(car.omega)>.25:return ""
	var p:=Vector2(car.pos.x,car.pos.z)
	for id in SITES:
		var site:Dictionary=SITES[id]
		var offset:=p-Vector2(site.at)
		if offset.length_squared()>550.:continue
		var local:=offset.rotated(site.yaw).abs()
		if absf(car.ride_y-car.track.field_height(site.at))>1.5:continue
		if id=="central":
			if local.x<=21.5 and local.y<=8.2:return id
		elif local.x<=2.36 and local.y<=4.85:return id
	return ""

static func bay(id:String)->Vector3:
	var site:Dictionary=SITES[id]
	return Vector3(site.at.x,-site.yaw,site.at.y)

static func contamination(film)->float:
	var coat:float=film.soil.dot(Vector4.ONE)*.25
	return clampf(.6*coat+.25*film.soil[film.soil.max_axis_index()]+.15*film.screen,0.,1.)

static func wash_price(film)->int:
	if film.soil.length_squared()<=.00018 and film.screen<=.01:return 0
	return WASH_MIN+roundi((WASH_MAX-WASH_MIN)*sqrt(contamination(film)))
