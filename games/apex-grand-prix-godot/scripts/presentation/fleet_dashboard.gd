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

# Correct the pixel aspect of the 07/B display glass (the fleet viewport
# is wider than its physical housing). Leave the other cars' fonts at 1:1.
func _fastback_text(value: String, p: Vector2, height: int, color: Color) -> void:
	draw_set_transform(p,0.,Vector2(1.38,1.))
	text(value,Vector2.ZERO,height,color)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0,0,512,128), Color("0b1013"))
	var ceiling: float = readings.get("scale_max",8000.0)
	if style == "cinder":
		var hub:=Vector2(256,112)
		for i in 57:
			var f:=i/56.0
			var v:=Vector2.from_angle(PI+.06+(PI-.12)*f)
			var ink:=RED if f*ceiling>=shift_at else Color("ffc132")
			if f*ceiling>readings.rpm:ink=ink.darkened(.56)
			draw_line(hub+v*Vector2(107,83),hub+v*Vector2(119,96),ink,4.7,true)
		for i in range(1,int(ceiling/1000)+1):
			var dir:=Vector2.from_angle(PI+.06+(PI-.12)*i*1000./ceiling)
			_fastback_text(str(i),hub+dir*Vector2(92,70)+Vector2(0,5),14,IVORY)
		_fastback_text(readings.gear,Vector2(256,108),58,IVORY)
		_fastback_text(str(readings.speed),Vector2(70,79),45,IVORY)
		_fastback_text("КМ/Ч",Vector2(70,102),15,SILVER)
		_fastback_text(str(int(readings.rpm)),Vector2(442,51),31,IVORY)
		_fastback_text("ОБ/МИН",Vector2(442,69),13,SILVER)
	elif style == "stratos":
		dial(Vector2(256,66),60,readings.rpm,ceiling,int(ceiling/1000),"×1000",1000,readings.redline)
		text(str(readings.speed),Vector2(100,78),48,IVORY)
		text("КМ/Ч",Vector2(100,100),14,SILVER)
		text(readings.gear,Vector2(413,83),54,accent)
	elif style == "kerbside":
		var centre:=Vector2(256,113)
		for i in 53:
			var f:=i/52.0
			var v:=Vector2.from_angle(PI+.06+(PI-.12)*f)
			var col:=RED if f*ceiling>=shift_at else accent
			if f*ceiling>readings.rpm:col=col.darkened(.72)
			draw_line(centre+v*88,centre+v*103,col,4.0,true)
		for i in range(1,int(ceiling/1000)+1):
			var dir:=Vector2.from_angle(PI+.06+(PI-.12)*i*1000./ceiling)
			text(str(i),centre+dir*75+Vector2(0,5),14,IVORY)
		text(readings.gear,Vector2(256,110),63,IVORY)
		text(str(readings.speed),Vector2(70,80),52,IVORY)
		text("КМ/Ч",Vector2(70,105),15,SILVER)
		text(str(int(readings.rpm)),Vector2(437,54),31,accent)
		text("ОБ/МИН",Vector2(437,72),13,SILVER)
	else:
		var slots:=32
		for i in slots:
			var threshold := ceiling*(i+.5)/slots
			var color := Color("343b3e")
			if readings.rpm >= threshold:
				color = RED if threshold >= shift_at else accent
			draw_rect(Rect2(14+i*484.0/slots,8,484.0/slots-2,10),color)
		text(readings.gear,Vector2(420,97),70,accent)
		text(str(readings.speed),Vector2(154,94),65,IVORY)
		text("КМ/Ч",Vector2(154,117),14,SILVER)
		text("%d об/мин"%readings.rpm,Vector2(299,65),16,SILVER)
	match style:
		"cinder":
			if fuel_fraction>=0:
				_fastback_text(fuel_level(),Vector2(442,96),18,fuel_tint(accent))
				fuel_bar(400,101,84,accent,5.)
		"stratos": small_tank(413,109,accent)
		"kerbside": small_tank(432,97,accent)
		_: small_tank(302,97,accent)
	if readings.rpm >= shift_at:
		draw_rect(Rect2(0,0,512,128),accent,false,4)
