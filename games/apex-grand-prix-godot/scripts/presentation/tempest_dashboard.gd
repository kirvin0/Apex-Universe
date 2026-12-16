extends "res://scripts/presentation/cockpit_dashboard.gd"

const Tuning = preload("res://scripts/domain/native_tuning.gd")
const GOLD := Color("efbf42")
const INK := Color("121315")
const WHITE := Color("f4f2ed")
var series:=false
var wheel_hp := 0.0

func set_readings(vehicle, lights: bool = false, hazard: bool = false) -> void:
	super.set_readings(vehicle, lights, hazard)
	wheel_hp = number(vehicle, "delivered_wheel_kw") / Tuning.KW_PER_METRIC_HP

func _series() -> void:
	draw_rect(Rect2(0,0,512,178),Color("08090c"))
	var center:=Vector2(252,132)
	var limit:=float(readings.get("scale_max",9000.))
	var red:=float(readings.redline)
	var needle:=clampf(readings.rpm/limit,0,1)
	var angle:=PI*1.03
	var sweep:=PI*.94
	for i in 60:
		var tint:=Color("303037")
		if float(i)/60.0<needle:tint=GOLD
		if i*limit/60>=red-350:tint=Color("f64536")
		draw_arc(center,117,angle+sweep*i/60.,angle+sweep*(i+.83)/60.,3,tint,7,true)
	for i in range(int(limit/1000)+1):
		var dir:=Vector2.from_angle(angle+sweep*i*1000./limit)
		draw_line(center+dir*105,center+dir*111,WHITE,2,true)
		text(str(i),center+dir*93+Vector2(0,5),15,WHITE)
	var pointer:=Vector2.from_angle(angle+sweep*needle)
	draw_line(center+pointer*102,center+pointer*124,WHITE,3,true)
	text("%03d"%readings.speed,Vector2(252,113),68,WHITE)
	text("КМ/Ч",Vector2(252,134),15,WHITE)
	text("%d об/мин"%readings.rpm,Vector2(252,160),17,GOLD)
	text(readings.gear,Vector2(429,111),74,WHITE)
	text("%d л.с."%roundi(wheel_hp),Vector2(429,149),18,GOLD)
	if fuel_fraction>=0:
		text(fuel_level(),Vector2(78,75),25,fuel_tint(WHITE))
		fuel_bar(32,85,92,GOLD,8)
		text("%.1f %s"%[current,current_unit],Vector2(78,117),16,WHITE)
		text("Ø "+fuel_average(),Vector2(78,145),17,GOLD)
	else:text("TEMPEST X",Vector2(80,90),16,GOLD)
	if readings.lights:text("СВЕТ",Vector2(81,41),16,GOLD)
	if readings.hazard:text("△",Vector2(429,39),25,Color("ff4833"))

func _draw() -> void:
	if series:
		_series()
		return
	draw_rect(Rect2(0, 0, 512, 128), INK)
	var center := Vector2(256, 110)
	var start := PI * 1.03
	var span := PI * .94
	var scale_max: float = readings.get("scale_max", 9000.0)
	var fraction := clampf(readings.rpm / scale_max, 0, 1)
	draw_arc(center, 103, start, start + span, 64, Color("454649"), 5, true)
	draw_arc(center, 103, start, start + span * fraction, 64, GOLD, 5, true)
	var red_start := clampf((float(readings.redline) - 350) / scale_max, 0, 1)
	draw_arc(center, 103, start + span * red_start, start + span, 16, Color("df5349"), 5, true)
	for i in range(int(scale_max / 1000) + 1):
		var direction := Vector2.from_angle(start + span * i * 1000 / scale_max)
		draw_line(center + direction * 93, center + direction * 99, WHITE, 2, true)
		text(str(i), center + direction * 82 + Vector2(0, 4), 12, WHITE)
	text(readings.gear, Vector2(256, 97), 52, WHITE)
	if fuel_fraction>=0: small_tank(256,118,GOLD)
	else: text("TEMPEST X", Vector2(256, 121), 12, GOLD)
	text(str(readings.speed), Vector2(80, 76), 36, WHITE)
	text("КМ/Ч", Vector2(80, 97), 13, WHITE)
	text(str(roundi(wheel_hp)), Vector2(435, 76), 32, WHITE)
	text("Л.С. НА КОЛЁСАХ", Vector2(435, 97), 12, WHITE)
	if readings.lights: text("СВЕТ", Vector2(45, 23), 11, GOLD)
	if readings.hazard: text("△", Vector2(466, 25), 19, Color("ee644c"))
