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

func gauge(center: Vector2, fraction: float, color: Color) -> void:
	for i in 24:
		var angle := PI * (.72 + 1.56 * i / 24.0)
		var tint := color if i < roundi(clampf(fraction, 0, 1)*24) else Color("2d424b")
		draw_arc(center, 47, angle, angle+.15, 4, tint, 5, true)
	draw_arc(center, 53, PI*.72, PI*2.28, 48, Color("4e6972"), 1, true)

func _draw() -> void:
	draw_rect(Rect2(0,0,512,128), Color("081117"))
	var battery := float(readings.get("battery", 0))
	var recovery := float(readings.get("regen_kw", 0))
	var drive := float(readings.get("drive_kw", 0))
	var regen := recovery > drive and recovery > .1
	var power := recovery if regen else drive
	gauge(Vector2(85,61), battery / 100, AQUA)
	gauge(Vector2(427,61), power / limit_kw, Color("8ddf99") if regen else AQUA)
	text("%d%%" % roundi(battery), Vector2(85,66), 25, INK)
	text("ЗАРЯД", Vector2(85,82), 10, MUTED)
	text("%.0f" % power, Vector2(427,66), 25, INK)
	text("ВОЗВРАТ · кВт" if regen else "ТЯГА · кВт", Vector2(427,82), 10, MUTED)
	text("VOLT E-RS", Vector2(256,17), 12, AQUA)
	text(str(readings.speed), Vector2(250,77), 58, INK)
	text("КМ/Ч", Vector2(256,94), 11, MUTED)
	text("D" if readings.gear=="1" else str(readings.gear), Vector2(256,119), 21, AQUA)
	text("%.0f °C" % float(readings.get("pack",0)), Vector2(85,118), 14, MUTED)
	if readings.lights: text("СВЕТ", Vector2(163,112), 12, AQUA)
	if readings.hazard: text("△", Vector2(347,112), 16, Color("ffad63"))
