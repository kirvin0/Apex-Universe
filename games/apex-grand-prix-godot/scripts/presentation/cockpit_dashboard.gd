extends Node2D
## One512x256 instrument canvas. No geometry/text rebuilding in the race loop.
const UI=preload("res://scripts/presentation/ui.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
var readings := {"speed":0,"rpm":0,"redline":7200.0,"gear":"N","coolant":NAN,"oil":NAN,"electric":false,"lights":false,"hazard":false}
var fuel_fraction := -1.0
var litres := 0.0
var average := -1.0
var current := 0.0
var current_unit := "л/100"
var car_title:="MOTERRAIN"
var compact:=false
var nord_cluster := false
var touring_cluster := false

func configure(spec: Dictionary,wide: bool=false) -> void:
	car_title=str(spec.get("name","MOTERRAIN")).to_upper()
	compact=wide
	touring_cluster = spec.get("id","") == "aurora"
	nord_cluster = spec.get("id", "") == "nord"

static func number(vehicle,key: String,fallback: float=0.0) -> float:
	var value=vehicle.get(key)
	return float(value) if value!=null and (value is int or value is float) and is_finite(float(value)) else fallback

static func temperature(value: float) -> String:
	return "%.0f °C" % value if is_finite(value) else "—"

static func selection(vehicle) -> int:
	if vehicle is NativeVehicle:return vehicle.selected_gear()
	if vehicle.get("reverse") or number(vehicle,"forward_speed")<-.3:return -1
	return int(number(vehicle,"gear"))

static func gear_text(vehicle) -> String:
	var g:=selection(vehicle)
	return "R" if g<0 else "N" if g==0 else str(g)

func set_readings(vehicle,lights: bool=false,hazard: bool=false) -> void:
	var thermal=vehicle.get("thermal")
	var powertrain=vehicle.get("powertrain")
	readings.speed=roundi(absf(number(vehicle,"speed_kmh")))
	# NativeVehicle.rpm is the idle-to-redline fraction used by the drivetrain
	# and audio model, rather than revolutions per minute.
	readings.redline=float(powertrain.get("redline",7200.0)) if powertrain is Dictionary else 7200.0
	readings.scale_max=maxf(1000.0,ceilf(readings.redline/1000.0)*1000.0)
	var idle: float=float(powertrain.get("idle",900.0)) if powertrain is Dictionary else 900.0
	readings.rpm=roundi(idle+clampf(number(vehicle,"rpm"),0,1.05)*(readings.redline-idle))
	readings.gear=gear_text(vehicle)
	if vehicle.get("engine_running")==false:readings.rpm=0
	readings.coolant=number(thermal,"coolant",NAN) if thermal is Dictionary else NAN
	readings.oil=number(thermal,"oil",NAN) if thermal is Dictionary else NAN
	readings.motor=number(thermal,"motor",NAN) if thermal is Dictionary else NAN
	readings.inverter=number(thermal,"inverter",NAN) if thermal is Dictionary else NAN
	readings.electric=bool(powertrain.get("electric",false)) if powertrain is Dictionary else false
	var electric=vehicle.get("electric")
	readings.battery=Energy.charge_percent(Energy.charge_fraction(vehicle)) if readings.electric else 0
	readings.pack=number(electric,"packC",NAN) if electric is Dictionary else NAN
	readings.drive_kw=number(electric,"driveKw") if electric is Dictionary else 0.0
	readings.regen_kw=number(electric,"regenKw") if electric is Dictionary else 0.0
	var service = vehicle.get("service")
	var tank = service.tank if service else null
	fuel_fraction = tank.fraction() if tank and not readings.electric else -1.0
	if fuel_fraction>=0:
		litres=tank.left
		average=tank.average if tank.distance>=.1 else -1.0
		current=tank.instant if readings.speed>=10 else tank.flow
		current_unit="л/100" if readings.speed>=10 else "л/ч"
		if tank.left<=tank.EMPTY: readings.rpm=0
	readings.lights=lights
	readings.hazard=hazard
	queue_redraw()

func text(value: String,position: Vector2,size: int,color: Color,centered: bool=true) -> void:
	var font=UI.font(500)
	if centered:position.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*.5
	draw_string(font,position,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func fuel_tint(accent: Color) -> Color:
	return Color("ff5141") if fuel_fraction<.06 else Color("ffbf51") if fuel_fraction<.15 else accent

func fuel_level() -> String:
	return "%.1f л"%litres

func fuel_average() -> String:
	return "%.1f"%average if average>=0 else "—"

func fuel_bar(x: float, y: float, width: float, accent: Color, h:=4.0) -> void:
	for i in 12:
		var step:=width/12.0
		var cell:=Rect2(x+i*step,y,step-1,h)
		draw_rect(cell,Color("3e4650"))
		cell.size.x*=clampf(fuel_fraction*12-i,0,1)
		if cell.size.x>0: draw_rect(cell,fuel_tint(accent))

func small_tank(x: float, y: float, accent: Color) -> void:
	if fuel_fraction<0: return
	text(fuel_level(),Vector2(x,y),17,fuel_tint(accent))
	fuel_bar(x-35,y+4,70,accent)

func _draw() -> void:
	if touring_cluster and not compact:
		_draw_touring()
		return
	if compact:
		if nord_cluster:
			_draw_nord()
		else:
			_draw_compact()
		return
	draw_rect(Rect2(0,0,512,256),Color("080b0e"))
	var center:=Vector2(256,136)
	var first:=PI*.73
	var span:=PI*1.54
	draw_arc(center,108,first,first+span,96,Color("747d85"),2,true)
	var scale_max: float=readings.get("scale_max",8000.0)
	var red_start: float=clampf((readings.redline-400.0)/scale_max,0,1)
	draw_arc(center,101,first+span*red_start,first+span,24,Color("df493e"),5,true)
	for index in 41:
		var a:=first+span*index/40.0
		var direction:=Vector2.from_angle(a)
		draw_line(center+direction*(93 if index%5==0 else 99),center+direction*104,Color("d1d8de"),1.4,true)
		if index%5==0:
			var thousands: float=index/40.0*scale_max/1000.0
			text(str(int(thousands)) if is_equal_approx(thousands,roundf(thousands)) else "%.1f"%thousands,center+direction*80+Vector2(0,5),14,Color("ccd2d8"))
	var rpm_angle: float=first+span*clampf(readings.rpm/scale_max,0,1.0)
	draw_arc(center,101,first,rpm_angle,maxi(3,int((rpm_angle-first)*24)),Color("e8edf1"),4,true)
	text(str(readings.speed),Vector2(256,150),52,Color("f5f6f7"))
	text("КМ/Ч",Vector2(256,175),13,Color("a8b1b9"))
	text(readings.gear,Vector2(256,219),28,Color("f5f6f7"))
	text(car_title+" / MOTORSPORT",Vector2(256,25),11,Color("a0aab3"))
	for sensor in [[20,"ОХЛАЖДЕНИЕ",readings.coolant,118.0],[385,"МАСЛО",readings.oil,142.0]]:
		var hot: bool=sensor[2]>=sensor[3]
		var color:=Color("e7614e") if hot else Color("c9d2d8")
		text(sensor[1],Vector2(sensor[0],108),10,Color("9da7b0"),false)
		text(temperature(sensor[2]),Vector2(sensor[0],132),15,color,false)
		draw_rect(Rect2(sensor[0],148,104,6),Color("303941"))
		if is_finite(sensor[2]):draw_rect(Rect2(sensor[0],148,104*clampf((sensor[2]-10)/140.0,.04,1),6),color)
	if readings.lights:text("СВЕТ",Vector2(60,216),11,Color("9fcaad"))
	if readings.hazard:text("△",Vector2(439,216),18,Color("e47450"))

# The top of the steering rim masks the lower centre of the physical S1
# display. The physical centre stack has separate temperature gauges.
func _draw_touring() -> void:
	var ink := Color("fbf6e8")
	var dim := Color("a8b7c8")
	var amber := Color("ffcb41")
	var hot := Color("ff4934")
	var centre := Vector2(256,165)
	var limit: float = maxf(1,readings.redline)
	var fraction := clampf(float(readings.rpm)/limit,0,1.05)
	draw_rect(Rect2(0,0,512,256),Color("070b10"))
	# Fixed reference ticks follow the same rpm scale as the moving bar.
	draw_rect(Rect2(12,164,92,68),Color("0f1921"))
	draw_rect(Rect2(408,164,92,68),Color("0f1921"))
	draw_line(Vector2(19,163),Vector2(98,163),Color("476275"),1.5)
	draw_line(Vector2(414,163),Vector2(493,163),Color("476275"),1.5)
	var start := PI*.99
	var sweep := PI*1.02
	draw_arc(centre,146,start,start+sweep*.925,66,Color("d8b456"),2.2,true)
	draw_arc(centre,146,start+sweep*.925,start+sweep,24,Color("e2543b"),2.2,true)
	for i in 36:
		var f := (i+.5)/36.0
		var angle := start+sweep*f
		var col := hot if f>=.925 else amber
		if f>fraction: col = Color("9c3224") if f>=.925 else Color("453b28")
		var dir := Vector2.from_angle(angle)
		draw_line(centre+dir*121,centre+dir*139,col,8.0,true)
	for i in range(floori(limit/500)+1):
		var ray := Vector2.from_angle(start+sweep*i*500.0/limit)
		var major := i%2 == 0
		draw_line(centre+ray*(108 if major else 113),centre+ray*118,ink if major else dim,2.0,true)
		if major:
			text(str(i>>1),centre+ray*97+Vector2(0,6),17,ink)
	text(str(readings.gear),Vector2(256,157),88,hot if fraction>=.968 else ink)
	text(str(readings.speed),Vector2(66,114),47,ink)
	text("КМ/Ч",Vector2(66,139),15,dim)
	text(str(readings.rpm),Vector2(446,114),35,hot if fraction>=.925 else ink)
	text("ОБ/МИН",Vector2(446,139),14,dim)
	text("S1",Vector2(66,44),20,amber)
	if readings.hazard: text("△",Vector2(440,48),27,hot)
	if readings.lights: text("СВЕТ",Vector2(256,241),15,Color("98e7b5"))
	if fuel_fraction>=0:
		text("ТОПЛИВО",Vector2(58,184),14,dim)
		text(fuel_level(),Vector2(58,211),23,fuel_tint(ink))
		fuel_bar(19,220,80,amber,5)
		text("СР.  Л/100",Vector2(454,185),14,dim)
		text(fuel_average(),Vector2(454,218),27,ink)
		text("СЕЙЧАС",Vector2(256,186),14,dim)
		text("%.1f %s"%[current,current_unit],Vector2(256,213),21,ink)
		return
	for gauge in [[58,"ОЖ",readings.coolant,118.0],[454,"МАСЛО",readings.oil,142.0]]:
		text(gauge[1],Vector2(gauge[0],186),16,dim)
		text(temperature(gauge[2]),Vector2(gauge[0],218),24,hot if gauge[2]>=gauge[3] else ink)

func _draw_compact() -> void:
	draw_rect(Rect2(0,0,512,128),Color("080b0e"))
	text(car_title,Vector2(14,18),11,Color("a0aab3"),false)
	text(str(readings.speed),Vector2(76,83),51,Color("f5f6f7"))
	text("КМ/Ч",Vector2(76,108),11,Color("a8b1b9"))
	text("D" if readings.electric and readings.gear=="1" else readings.gear,Vector2(178,80),41,Color("f5f6f7"))
	var value: float=clampf(readings.rpm/readings.redline,0,1)
	draw_rect(Rect2(239,32,254,6),Color("303941"))
	draw_rect(Rect2(239,32,254*value,6),Color("df493e") if value>.93 else Color("d1d8de"))
	text("%d ОБ/МИН"%readings.rpm,Vector2(240,22),11,Color("c9d2d8"),false)
	if readings.electric:
		text("ЗАРЯД %d%%"%readings.battery,Vector2(240,64),13,Color("c9d2d8"),false)
		text("БАТАРЕЯ %.0f°C"%readings.pack,Vector2(375,64),11,Color("e7614e")if readings.pack>=53 else Color("c9d2d8"),false)
		text("МОТОР %.0f°C"%readings.motor,Vector2(240,86),13,Color("e7614e")if readings.motor>=130 else Color("c9d2d8"),false)
		text("ЭЛЕКТРОНИКА %.0f°C"%readings.inverter,Vector2(375,86),10,Color("e7614e")if readings.inverter>=105 else Color("c9d2d8"),false)
		text("ТЯГА %.0f / ВОЗВРАТ %.0f кВт"%[readings.drive_kw,readings.regen_kw],Vector2(240,111),11,Color("a8b1b9"),false)
	else:
		for sensor in [[64,"ОХЛАЖДЕНИЕ",readings.coolant,118.0],[89,"МАСЛО",readings.oil,142.0]]:
			text("%s  %s"%[sensor[1],temperature(sensor[2])],Vector2(240,sensor[0]),13,Color("e7614e")if sensor[2]>=sensor[3] else Color("c9d2d8"),false)
		if readings.lights:text("СВЕТ",Vector2(240,113),11,Color("9fcaad"),false)

func _draw_nord() -> void:
	var ink := Color("ecf3ef")
	var lime := Color("cee93e")
	var muted := Color("94a6a2")
	draw_rect(Rect2(0,0,512,128), Color("10191a"))
	var scale_max: float = readings.get("scale_max",8000.0)
	for i in 32:
		var t := float(i)/31.0
		var y := 42.0 - 26.0 * sin(t*PI*.5)
		var lit: bool = (i+.5)*scale_max/32.0 <= readings.rpm
		var col := Color("35433d")
		if lit:
			col = Color("f86846") if t*scale_max >= readings.redline-.04*scale_max else lime
		draw_rect(Rect2(164+i*10,y,8,11),col)
	text("%d"%readings.speed,Vector2(282,103),61,ink)
	text("км/ч",Vector2(349,98),16,muted)
	draw_rect(Rect2(424,55,58,50),lime,false,2)
	text(readings.gear,Vector2(453,94),35,ink)
	for row in [[36,"ОЖ",readings.coolant,118.0],[74,"МАСЛО",readings.oil,142.0]]:
		text(row[1],Vector2(12,row[0]),14,muted,false)
		text(temperature(row[2]),Vector2(78,row[0]),17,Color("ff805a") if row[2]>=row[3] else ink,false)
	draw_line(Vector2(12,91),Vector2(146,91),Color("41504e"),1)
	text("NORD  /  RS",Vector2(12,117),14,lime,false)
	text("%d об/мин"%readings.rpm,Vector2(329,124),13,muted)
	if readings.hazard: text("△",Vector2(489,122),16,Color("ff805a"))
	if readings.lights: text("СВЕТ",Vector2(193,123),11,ink)
