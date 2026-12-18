extends "res://scripts/presentation/cockpit_dashboard.gd"

const AQUA := Color("54e5dc")
const INK := Color("edf9fa")
const MUTED := Color("9ab6bc")
var limit_kw := 1.0

func set_readings(vehicle, lights: bool=false, hazard: bool=false) -> void:
	super.set_readings(vehicle, lights, hazard)
	var electric = vehicle.get("electric")
	if electric is Dictionary:
		limit_kw = maxf(1.0, number(electric, "limitKw", 1.0))

func _draw() -> void:
	draw_rect(Rect2(0,0,512,128), Color("06141b"))
	var battery := float(readings.get("battery", 0))
	var recovery := float(readings.get("regen_kw", 0))
	var drive := float(readings.get("drive_kw", 0))
	var regen := recovery > drive and recovery > .1
	var power := recovery if regen else drive
	var mode: String="D" if readings.gear=="1" else str(readings.gear)
	var teal:=Color("6bf4b2") if regen else AQUA
	text(str(readings.speed),Vector2(103,82),65,INK)
	text("КМ/Ч",Vector2(103,105),14,MUTED)
	text(mode,Vector2(407,83),61,INK)
	text("РЕЖИМ",Vector2(407,105),13,MUTED)
	for k in 27:
		var a:=PI*(1.04+.92*k/27.)
		var live:=k<roundi(clampf(power/limit_kw,0,1)*27)
		draw_arc(Vector2(256,94),67,a,a+.082,4,teal if live else Color("19414b"),6,true)
	text("ВОЗВРАТ" if regen else "ТЯГА",Vector2(256,60),13,teal)
	text("%.0f кВт"%power,Vector2(256,85),21,INK)
	draw_rect(Rect2(181,108,150,4),Color("2e4653"))
	draw_rect(Rect2(181,108,1.5*battery,4),AQUA if battery>=15 else Color("ff9a42"))
	text("%.0f%%"%battery,Vector2(256,105),15,INK)
	if readings.lights:text("СВЕТ",Vector2(103,21),14,AQUA)
	if readings.hazard:text("△",Vector2(407,22),19,Color("ffad63"))
