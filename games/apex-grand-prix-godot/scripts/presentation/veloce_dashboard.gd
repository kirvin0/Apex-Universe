extends "res://scripts/presentation/cockpit_dashboard.gd"
## Veloce's wide 306 x 103 mm display. Its lower edge sits behind the
## steering rim, so the gear, warning zone and speed share the upper band.
const Thermal = preload("res://scripts/driving/native_thermal.gd")

func _draw() -> void:
	var ink := Color("fbfbf9")
	var dim := Color("b0bcca")
	var amber := Color("ffbf51")
	var red := Color("ff5141")
	var max_rpm: float=readings.get("scale_max",8000.)
	draw_rect(Rect2(0,0,512,172),Color("080b0f"))
	var origin:=Vector2(233,135)
	var start:=PI*1.036
	var arc_length:=PI*.813
	var fraction:=clampf(float(readings.rpm)/max_rpm,0,1)
	var warn:=clampf((readings.redline-450.)/max_rpm,0,1)
	var limit:=maxi(1,roundi(max_rpm*.001))
	for i in limit*5:
		var step:=i/float(limit*5)
		var a:=start+arc_length*step
		var b:=a+arc_length/float(limit*5)-.008
		var tint:=red if step>=warn else amber if step>=warn-.10 else ink
		draw_arc(origin,108,a,b,4,tint if step<fraction else tint.darkened(.68),8,true)
	for j in limit+1:
		var v:=Vector2.from_angle(start+arc_length*j/limit)
		var color:=red if j>=(limit-1) else dim
		draw_line(origin+v*116,origin+v*121,color,2,true)
		text(str(j),origin+v*91+Vector2(0,5),15,color)
	text(readings.gear,Vector2(232,123),62,red if fraction>=warn else ink)
	text(str(readings.speed),Vector2(409,109),52,ink)
	text("КМ/Ч",Vector2(410,132),14,dim)
	text("%d"%readings.rpm,Vector2(62,72),26,ink)
	text("ОБ/МИН",Vector2(62,92),13,dim)
	if fuel_fraction>=0:
		text(fuel_level(),Vector2(64,126),24,fuel_tint(ink))
		fuel_bar(19,136,92,amber,7)
		text("Ø %s л/100"%fuel_average(),Vector2(233,150),17,dim)
		text("%.1f %s"%[current,current_unit],Vector2(409,156),16,dim)
	else:
		for sensor in [["ОЖ",readings.coolant,Thermal.HOT.coolant,123],["Масло",readings.oil,Thermal.HOT.oil,147]]:
			var y: float=sensor[3]
			text(sensor[0],Vector2(19,y),13,dim,false)
			text(temperature(sensor[1]),Vector2(91,y),15,red if sensor[1]>=sensor[2] else ink)
		text("VELOCE   GT",Vector2(231,149),12,dim)
	if readings.lights:text("СВЕТ",Vector2(367,40),14,Color("79ebc8"))
	if readings.hazard:text("△",Vector2(468,43),25,red)
