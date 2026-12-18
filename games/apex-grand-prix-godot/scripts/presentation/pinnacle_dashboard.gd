extends "res://scripts/presentation/cockpit_dashboard.gd"

const SILVER := Color("b7bbc1")
const IVORY := Color("f4f0de")
const RED := Color("f34037")

func dial(center: Vector2, radius: float, value: float, maximum: float, divisions: int, caption: String, scale_factor: float, danger: float) -> void:
	draw_circle(center, radius, SILVER, true, -1, true)
	draw_circle(center, radius - 2, Color("111315"), true, -1, true)
	var start := PI * .72
	var sweep := PI * 1.56
	for tick in range(divisions * 4 + 1):
		var t := float(tick) / (divisions * 4)
		var radial := Vector2.from_angle(start + t * sweep)
		var major := tick % 4 == 0
		var color := RED if t * maximum >= danger else IVORY
		draw_line(center + radial * radius * (.80 if major else .89), center + radial * radius * .95, color, 2 if major else 1, true)
		if major:
			text(str(roundi(t * maximum / scale_factor)), center + radial * radius * .67 + Vector2(0,4), 13 if radius > 50 else 10, color)
	text(caption, center + Vector2(0,radius*.42), 10, SILVER)
	if not is_finite(value):
		text("—",center,14,IVORY)
		return
	var direction := Vector2.from_angle(start + sweep * clampf(value / maximum, 0, 1))
	draw_line(center - direction * 5, center + direction * radius * .81, RED, 3, true)
	draw_circle(center, 4, Color("64666a"), true, -1, true)

var series:=false

func _series_cluster() -> void:
	draw_rect(Rect2(0,0,512,160),Color("05080b"))
	var teal:=Color("39e4d7")
	var rpm: float=clampf(readings.rpm/readings.redline,0,1)
	var c:=Vector2(256,126)
	for i in 61:
		var t:=i/60.
		var a:=PI*(1.027+.946*t)
		var d:=Vector2(cos(a),sin(a))
		var pos:=c+d*Vector2(213,115)
		var shade:=RED if t>.903 else Color("f7c85a") if t>.794 else teal
		draw_line(pos,pos-d*(14 if i%5==0 else 9),shade if t<=rpm else shade.darkened(.63),4.,true)
	for i in 10:
		var a:=PI*(1.034+.932*i/9.)
		text(str(i),c+Vector2(182*cos(a),87*sin(a))+Vector2(0,6),14,IVORY if i<8 else RED)
	text(readings.gear,Vector2(256,110),76,RED if rpm>.966 else IVORY)
	text("%d"%readings.speed,Vector2(141,110),39,IVORY)
	text("КМ/Ч",Vector2(141,132),14,SILVER)
	text("%d"%readings.rpm,Vector2(370,108),28,IVORY)
	text("ОБ/МИН",Vector2(370,130),14,SILVER)
	small_tank(256,138,teal)
	if readings.lights:text("СВЕТ",Vector2(58,138),14,teal)
	if readings.hazard:text("△",Vector2(452,138),18,RED)

func _draw() -> void:
	if series:
		_series_cluster()
		return
	draw_rect(Rect2(0,0,512,128), Color("090a0b"))
	dial(Vector2(256,65), 60, readings.rpm, readings.get("scale_max", 9000.0), 9, "RPM × 1000", 1000.0, readings.redline - 400.0)
	dial(Vector2(126,75), 39, readings.coolant, 150.0, 3, "°C", 1.0, 115.0)
	dial(Vector2(385,75), 39, readings.oil, 160.0, 4, "OIL °C", 1.0, 140.0)
	text("%d"%readings.speed, Vector2(46,74), 28, IVORY)
	text("КМ/Ч", Vector2(46,92), 11, SILVER)
	text(readings.gear, Vector2(463,82), 28, IVORY)
	small_tank(383,21,IVORY)
	if readings.lights:text("СВЕТ",Vector2(44,26),11,Color("5bcbb5"))
	if readings.hazard:text("△",Vector2(466,27),18,RED)
