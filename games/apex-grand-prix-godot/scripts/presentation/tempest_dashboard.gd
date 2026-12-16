extends "res://scripts/presentation/cockpit_dashboard.gd"

const Tuning = preload("res://scripts/domain/native_tuning.gd")
const GOLD := Color("efbf42")
const INK := Color("121315")
const WHITE := Color("f4f2ed")
var wheel_hp := 0.0

func set_readings(vehicle, lights: bool = false, hazard: bool = false) -> void:
	super.set_readings(vehicle, lights, hazard)
	wheel_hp = number(vehicle, "delivered_wheel_kw") / Tuning.KW_PER_METRIC_HP

func _draw() -> void:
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
