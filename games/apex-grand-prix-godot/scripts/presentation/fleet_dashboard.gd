extends "res://scripts/presentation/pinnacle_dashboard.gd"

var style: String
var accent: Color
var shift_at := INF
var sr_cluster := false
var gtr_cluster := false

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

func _stratos_panel() -> void:
	draw_rect(Rect2(0,0,512,240), Color("090a10"))
	var ceiling:float=readings.get("scale_max",9000.)
	var hub:=Vector2(256,169)
	var warn:=Color("ffbb39")
	for i in 61:
		var t:=float(i)/60.
		var dir:=Vector2.from_angle(PI+.11+(PI-.22)*t)
		var point:=hub+dir*Vector2(171,144)
		var end:=hub+dir*Vector2(151,123)
		var ink:=RED if t*ceiling>=shift_at else (warn if t>.5 else IVORY)
		if t*ceiling>readings.rpm:ink=ink.darkened(.56)
		draw_line(point,end,ink,6.6,true)
	for j in range(1,int(ceiling/1000.)+1):
		var dir:=Vector2.from_angle(PI+.11+(PI-.22)*(1000.*j/ceiling))
		text(str(j),hub+Vector2(136,102)*dir+Vector2(0,7),20,SILVER)
	text(readings.gear,Vector2(256,178),110,RED if readings.rpm>=shift_at else IVORY)
	text(str(readings.speed),Vector2(64,58),45,IVORY)
	text("КМ/Ч",Vector2(64,82),18,SILVER)
	text("%d"%readings.rpm,Vector2(449,57),35,IVORY)
	text("ОБ/МИН",Vector2(449,81),16,SILVER)
	draw_line(Vector2(24,192),Vector2(488,192),Color("44414f"),2.)
	if fuel_fraction>=0:
		text(fuel_level(),Vector2(71,222),23,fuel_tint(IVORY))
		fuel_bar(135,207,166,accent,11.)
	if readings.lights:text("СВЕТ",Vector2(368,222),19,accent)
	if readings.hazard:text("△",Vector2(455,224),26,RED)
	if readings.rpm>=shift_at:draw_rect(Rect2(1,1,510,238),RED,false,5)

func _gtr_panel() -> void:
	draw_rect(Rect2(0,0,512,240), Color("08090a"))
	var amber:=Color("ffd126")
	var ceiling:float=readings.get("scale_max",9000.)
	var hub:=Vector2(256,165)
	# Scale the shift strip to the installed transmission's shift point.
	for i in 11:
		var tint:=Color("a7ff39") if i<4 else amber if i<8 else RED
		var point:=Vector2(121+27*i,17)
		var lit:bool=readings.rpm>=shift_at*(.61+.039*i)
		if lit:draw_circle(point,13,Color(tint,.21),true,-1,true)
		draw_circle(point,8.5,tint if lit else tint.darkened(.84),true,-1,true)
	for j in 81:
		var t:=j/80.
		var dir:=Vector2.from_angle(PI+.11+(PI-.22)*t)
		var ink:=RED if t*ceiling>=shift_at else amber
		if t*ceiling>readings.rpm:ink=ink.darkened(.59)
		draw_line(hub+dir*Vector2(137,113),hub+dir*Vector2(123,99),ink,4.7,true)
	for i in range(1,int(ceiling/1000.)+1):
		var dir:=Vector2.from_angle(PI+.11+(PI-.22)*(1000.*i/ceiling))
		text(str(i),hub+Vector2(107,85)*dir+Vector2(0,6),17,SILVER)
	text(readings.gear,Vector2(256,179),100,RED if readings.rpm>=shift_at else IVORY)
	text(str(readings.speed),Vector2(62,107),43,IVORY)
	text("КМ/Ч",Vector2(62,132),18,amber)
	text("%d"%readings.rpm,Vector2(452,106),34,IVORY)
	text("ОБ/МИН",Vector2(452,132),17,amber)
	draw_line(Vector2(24,192),Vector2(488,192),Color("494532"),2.)
	if fuel_fraction>=0:
		text(fuel_level(),Vector2(71,222),23,fuel_tint(IVORY))
		fuel_bar(135,207,166,amber,11.)
	if readings.lights:text("СВЕТ",Vector2(368,222),19,accent)
	if readings.hazard:text("△",Vector2(455,224),26,RED)
	if readings.rpm>=shift_at:draw_rect(Rect2(1,1,510,238),RED,false,5)

func _draw() -> void:
	if gtr_cluster:
		_gtr_panel()
		return
	if sr_cluster:
		_stratos_panel()
		return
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
		var ink:=Color("c4f46f")
		for i in 32:
			var rpm:float=ceiling*(i+.5)/32.
			var shade:=RED if rpm>=shift_at else Color("ffc367") if rpm>=shift_at*.86 else ink
			draw_rect(Rect2(10+i*15.45,7,12.5,15),shade if rpm<=readings.rpm else shade.darkened(.76))
		draw_rect(Rect2(197,31,114,90),RED if readings.rpm>=shift_at else ink)
		var bold:=UI.font(700)
		draw_string(bold,Vector2(198,107),readings.gear,HORIZONTAL_ALIGNMENT_CENTER,112,81,Color("101720"))
		draw_string(bold,Vector2(5,92),str(readings.speed),HORIZONTAL_ALIGNMENT_CENTER,183,74,IVORY)
		text("КМ/Ч",Vector2(96,116),19,SILVER)
		draw_string(bold,Vector2(319,65),str(int(readings.rpm)),HORIZONTAL_ALIGNMENT_CENTER,116,38,IVORY)
		text("RPM",Vector2(464,62),20,SILVER)
		if fuel_fraction>=0:
			text(fuel_level(),Vector2(401,97),25,fuel_tint(ink))
			fuel_bar(333,106,155,ink,8.)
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
		"kerbside": pass
		_: small_tank(302,97,accent)
	if readings.rpm >= shift_at:
		draw_rect(Rect2(0,0,512,128),accent,false,4)
