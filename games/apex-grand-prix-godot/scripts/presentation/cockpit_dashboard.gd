extends Node2D
## One512x256 instrument canvas. No geometry/text rebuilding in the race loop.
const UI=preload("res://scripts/presentation/ui.gd")
var readings := {"speed":0,"rpm":0,"redline":7200.0,"gear":"N","coolant":25.0,"oil":25.0,"lights":false,"hazard":false}

static func number(vehicle,key: String,fallback: float=0.0) -> float:
	var value=vehicle.get(key)
	return float(value) if value!=null and (value is int or value is float) and is_finite(float(value)) else fallback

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
	readings.gear="R" if number(vehicle,"forward_speed")<-.3 else "N" if number(vehicle,"gear")<=0 else str(int(number(vehicle,"gear")))
	readings.coolant=float(thermal.get("coolant",25.0)) if thermal is Dictionary else 25.0
	readings.oil=float(thermal.get("oil",25.0)) if thermal is Dictionary else 25.0
	readings.lights=lights
	readings.hazard=hazard
	queue_redraw()

func text(value: String,position: Vector2,size: int,color: Color,centered: bool=true) -> void:
	var font=UI.font(500)
	if centered:position.x-=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*.5
	draw_string(font,position,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _draw() -> void:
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
	text("AURORA / MOTORSPORT",Vector2(256,25),11,Color("a0aab3"))
	for sensor in [[20,"ОХЛАЖДЕНИЕ",readings.coolant,118.0],[385,"МАСЛО",readings.oil,142.0]]:
		var hot: bool=sensor[2]>=sensor[3]
		var color:=Color("e7614e") if hot else Color("c9d2d8")
		text(sensor[1],Vector2(sensor[0],108),10,Color("9da7b0"),false)
		text("%.0f°C"%sensor[2],Vector2(sensor[0],132),15,color,false)
		draw_rect(Rect2(sensor[0],148,104,6),Color("303941"))
		draw_rect(Rect2(sensor[0],148,104*clampf((sensor[2]-10)/140.0,.04,1),6),color)
	if readings.lights:text("СВЕТ",Vector2(60,216),11,Color("9fcaad"))
	if readings.hazard:text("△",Vector2(439,216),18,Color("e47450"))
