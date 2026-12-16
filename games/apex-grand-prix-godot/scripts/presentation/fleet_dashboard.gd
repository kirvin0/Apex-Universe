extends "res://scripts/presentation/pinnacle_dashboard.gd"

var style: String
var accent: Color
var shift_at := INF

func configure(spec: Dictionary, wide: bool = true) -> void:
	super.configure(spec, wide)
	style = spec.id
	accent = Color({"kerbside":"a6e069","cinder":"f6ad78","stratos":"cfb5ff","apex-gt":"dfef58"}[style])

func set_readings(vehicle, lights: bool = false, hazard: bool = false) -> void:
	super.set_readings(vehicle, lights, hazard)
	shift_at = number(vehicle.powertrain, "shiftRpm", readings.redline)

func _draw() -> void:
	draw_rect(Rect2(0,0,512,128), Color("0b1013"))
	var ceiling: float = readings.get("scale_max",8000.0)
	if style == "cinder":
		dial(Vector2(85,65),57,readings.speed,300,6,"км/ч",1,INF)
		dial(Vector2(427,65),57,readings.rpm,ceiling,int(ceiling/1000),"×1000",1000,readings.redline)
		text(str(readings.speed),Vector2(243,73),48,IVORY)
		text("КМ/Ч",Vector2(243,95),13,SILVER)
		text(readings.gear,Vector2(301,72),32,accent)
	elif style == "stratos":
		dial(Vector2(256,66),60,readings.rpm,ceiling,int(ceiling/1000),"×1000",1000,readings.redline)
		text(str(readings.speed),Vector2(100,78),48,IVORY)
		text("КМ/Ч",Vector2(100,100),14,SILVER)
		text(readings.gear,Vector2(413,83),54,accent)
	else:
		var rally := style == "kerbside"
		var slots := 18 if rally else 32
		for i in slots:
			var threshold := ceiling*(i+.5)/slots
			var color := Color("343b3e")
			if readings.rpm >= threshold:
				color = RED if threshold >= shift_at else accent
			draw_rect(Rect2(14+i*484.0/slots,8,484.0/slots-2,10),color)
		text(readings.gear,Vector2(77 if rally else 420,97),70,accent)
		text(str(readings.speed),Vector2(280 if rally else 154,94),65,IVORY)
		text("КМ/Ч",Vector2(280 if rally else 154,117),14,SILVER)
		text("%d об/мин"%readings.rpm,Vector2(432 if rally else 299,65),16,SILVER)
	match style:
		"cinder": small_tank(251,114,accent)
		"stratos": small_tank(413,109,accent)
		"kerbside": small_tank(432,97,accent)
		_: small_tank(302,97,accent)
	if readings.rpm >= shift_at:
		draw_rect(Rect2(0,0,512,128),accent,false,4)
