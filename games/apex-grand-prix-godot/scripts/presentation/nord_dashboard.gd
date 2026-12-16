extends "res://scripts/presentation/cockpit_dashboard.gd"
## 03/B. Actual native RPM and temperatures on a 260 x 85 mm driver display.
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const INK := Color("fbfbfb")
const DIM := Color("a6b0bd")
const ALERT := Color("ff4231")
const LIME := Color("e2ff33")
var shift_rpm := 0.0

func set_readings(vehicle,lights: bool=false,hazard: bool=false) -> void:
	super.set_readings(vehicle,lights,hazard)
	var engine=vehicle.get("powertrain")
	var thermal=vehicle.get("thermal")
	shift_rpm=number(engine,"shiftRpm",.94*readings.redline) if engine is Dictionary else .94*readings.redline
	readings.brakes=number(thermal,"brakes",NAN) if thermal is Dictionary else NAN

func _draw() -> void:
	draw_rect(Rect2(0,0,512,168),Color("060709"))
	var target:=maxf(1,shift_rpm)
	var lit:=clampi(floori(10.0*(float(readings.rpm)/target-.50)*2.0),0,10)
	for i in 10:
		var col:=LIME if i<6 else (Color("ffb429") if i<8 else ALERT)
		var point:=Vector2(140+i*25,19)
		if i<lit:draw_circle(point,12,Color(col,.24),true,-1,true)
		draw_circle(point,8.5,col if i<lit else col.darkened(.78),true,-1,true)
	var gear: String=readings.gear
	text(gear,Vector2(255,118),101,ALERT if lit==10 else INK)
	text(str(readings.speed),Vector2(127,87),53,INK)
	text("КМ/Ч",Vector2(126,110),16,DIM)
	text("%d"%readings.rpm,Vector2(389,82),39,INK)
	text("ОБ/МИН",Vector2(389,108),16,DIM)
	for i in 3:
		var id: String=["coolant","oil","brakes"][i]
		var value: float=readings.get(id,NAN)
		var x:=float(21+163*i)
		draw_line(Vector2(x,126),Vector2(x+144,126),Color("42474d"),1.5)
		text(["ОЖ","Масло","Тормоза"][i],Vector2(x,149),15,DIM,false)
		text(temperature(value),Vector2(x+109,150),18,ALERT if value>=Thermal.HOT[id] else INK)
	if fuel_fraction>=0:
		text(fuel_level(),Vector2(447,25),21,fuel_tint(INK))
		fuel_bar(407,31,82,LIME,5)
		if not readings.lights and not readings.hazard:
			text("Ø %s л/100"%fuel_average(),Vector2(64,17),15,DIM)
			text("%.1f %s"%[current,current_unit],Vector2(64,38),17,INK)
	if readings.lights:text("СВЕТ",Vector2(54,26),15,Color("80e8b3"))
	if readings.hazard:text("△",Vector2(99,28),23,ALERT)
