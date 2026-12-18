extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Energy = preload("res://scripts/engineering/race_energy.gd")
const GLASS = preload("res://scripts/presentation/race_hud_surface.gdshader")
const SIZE := Vector2(822,298)
const ACCENT := Color("ffe1b9")
const FACE := Color("142537b4")
const BORDER := Color("becbd589")
const ARC_CENTER := Vector2(435,360)
const ARC_RADII := Vector2(430,333)
const ARC_START := 3.68
const ARC_END := 5.38
const TICKS := 37

static var italic_fonts: Dictionary = {}
var tick_polygons: Array[PackedVector2Array] = []
var speed := 0
var pit_limit := false
var fuel := -1
var electric := false
var reserve := false
var gear := "N"
var engine_rpm := 0
var redline := 8000.0
var drive := ""
var transmission := ""

static func italic(weight: int = 500) -> Font:
	if not italic_fonts.has(weight):
		var font := UI.font(weight).duplicate() as FontVariation
		font.variation_transform = Transform2D(Vector2(1,0.19),Vector2.DOWN,Vector2.ZERO)
		italic_fonts[weight] = font
	return italic_fonts[weight]

static func glass(parent: Control, color: Color = FACE, shear: float = 34.0, flare: float = 0.5, arc := false, corner := 12.0) -> void:
	var surface := ColorRect.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.show_behind_parent = true
	var material := ShaderMaterial.new()
	material.shader = GLASS
	material.set_shader_parameter("glass",color)
	material.set_shader_parameter("edge",BORDER)
	material.set_shader_parameter("shear",shear)
	material.set_shader_parameter("radius",corner)
	material.set_shader_parameter("flare",flare)
	material.set_shader_parameter("arc",arc)
	material.set_shader_parameter("arc_center",ARC_CENTER)
	material.set_shader_parameter("arc_radii",ARC_RADII)
	surface.material = material
	parent.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var update_extent := func(): material.set_shader_parameter("extent",surface.size.max(Vector2.ONE))
	surface.resized.connect(update_extent)
	update_extent.call()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass(self,Color("14191ccf"),0.0,-1.0,true)
	if tick_polygons.is_empty():
		for index in TICKS:
			var from := float(index)/TICKS
			var to := float(index+1)/TICKS-0.0024
			tick_polygons.append(PackedVector2Array([_arc_point(from,10),_arc_point(to,10),_arc_point(to,23),_arc_point(from,23)]))

func show_readings(vehicle) -> void:
	var powertrain: Dictionary = vehicle.powertrain
	var new_redline := float(powertrain.redline)
	var idle := float(powertrain.idle)
	var new_speed := roundi(absf(vehicle.speed_kmh))
	var new_gear := "R" if vehicle.forward_speed < -0.3 else "N" if vehicle.gear <= 0 else str(vehicle.gear)
	# The drivetrain exposes a smoothed idle-to-redline fraction.
	var new_rpm := roundi(lerpf(idle,new_redline,clampf(vehicle.rpm,0,1.05)))
	var new_drive := str(powertrain.drive)
	var new_transmission := "EV" if powertrain.electric else "MT" if vehicle.manual else "AT"
	var panel=vehicle.get("driver_panel")
	var limited: bool=panel!=null and panel.limited
	var tank = Energy.meter(vehicle)
	var next_fuel := -1
	if tank:
		next_fuel = Energy.charge_percent(tank.fraction()) if tank.electric else roundi(10*tank.left)
		electric = tank.electric
		reserve = tank.fraction()<.13
		if not electric and tank.left<=tank.EMPTY: new_rpm=0
	if next_fuel==fuel and limited==pit_limit and new_speed == speed and new_gear == gear and new_rpm == engine_rpm and new_redline == redline and new_drive == drive and new_transmission == transmission:
		return
	fuel=next_fuel
	pit_limit=limited
	speed = new_speed
	gear = new_gear
	engine_rpm = new_rpm
	redline = new_redline
	drive = new_drive
	transmission = new_transmission
	queue_redraw()

func _arc_point(fraction: float, inset: float = 0.0) -> Vector2:
	var angle := lerpf(ARC_START,ARC_END,fraction)
	return ARC_CENTER+Vector2.from_angle(angle)*(ARC_RADII-Vector2.ONE*inset)

func _draw() -> void:
	_draw_tachometer()
	_draw_readings()
	_draw_drivetrain()

func _draw_tachometer() -> void:
	var step := maxi(1,ceili(redline / 8000.0))
	var label_count := maxi(1,ceili(redline / (1000.0 * step)))
	var maximum := float(label_count * step * 1000)
	var active_fraction := clampf(engine_rpm/maximum,0,1)
	var red_start := maxf(0.0,redline-800.0)/maximum
	for index in TICKS:
		var from := float(index)/TICKS
		var alert := from >= red_start
		var active := from < active_fraction
		var color := Color("a9a49b42")
		if alert:
			color = Color("fc6446") if active else Color("e0543b91")
		elif active:
			color = ACCENT
		var points := tick_polygons[index]
		draw_colored_polygon(points,color)
		if active:
			draw_line(points[0],points[1],Color("ffd6a457") if not alert else Color("fb695863"),3,true)
	for index in range(1,label_count+1):
		var fraction := float(index)/label_count
		var location := _arc_point(fraction,45)+Vector2(-20,8)
		var color := Color("ee654e") if fraction > red_start and index < label_count else ACCENT
		color.a = 0.92 if fraction <= active_fraction + 0.13 or fraction > red_start else 0.64
		draw_string(UI.font(510),location,str(index*step),HORIZONTAL_ALIGNMENT_CENTER,40,19,color)

func _draw_readings() -> void:
	var units := Color("e2ded4")
	draw_string(italic(520),Vector2(146,185),transmission,HORIZONTAL_ALIGNMENT_CENTER,54,20,units)
	draw_line(Vector2(206,151),Vector2(192,194),Color("d8c7aa63"),1,true)
	draw_string(italic(640),Vector2(219,189),"%03d" % speed,HORIZONTAL_ALIGNMENT_RIGHT,150,64,UI.WHITE)
	if pit_limit: draw_string(italic(700),Vector2(384,160),"PIT 60",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("ffb64a"))
	draw_string(italic(520),Vector2(384,185),"КМ/Ч",HORIZONTAL_ALIGNMENT_LEFT,-1,18,units)
	draw_line(Vector2(476,135),Vector2(455,194),Color("f6d7adbc"),1.4,true)
	draw_string(italic(640),Vector2(477,191),gear,HORIZONTAL_ALIGNMENT_CENTER,99,76,ACCENT)
	draw_line(Vector2(600,145),Vector2(584,194),Color("d8c7aa63"),1,true)
	draw_string(italic(520),Vector2(622,163),"RPM",HORIZONTAL_ALIGNMENT_LEFT,-1,16,units)
	draw_string(italic(560),Vector2(621,191),_rpm_text(),HORIZONTAL_ALIGNMENT_LEFT,-1,25,UI.WHITE)

func _rpm_text() -> String:
	if engine_rpm < 1000:
		return str(engine_rpm)
	return "%d %03d" % [floori(engine_rpm/1000.0),engine_rpm%1000]

func _draw_drivetrain() -> void:
	# Each lit axle is driven by the configured powertrain.
	if drive.is_empty():
		return
	if fuel>=0:
		var value := "%d %%"%fuel if electric else "%.1f л"%(fuel*.1)
		draw_string(italic(500),Vector2(185,257),"ЗАРЯД" if electric else "ТОПЛИВО",HORIZONTAL_ALIGNMENT_RIGHT,100,16,Color("d4dde2"))
		draw_string(italic(650),Vector2(304,258),value,HORIZONTAL_ALIGNMENT_LEFT,115,23,Color("ffb64a") if reserve else UI.WHITE)
	var center := Vector2(507,251)
	var dim := Color("e2ded478")
	draw_line(center+Vector2(0,-9),center+Vector2(0,9),dim,2,true)
	for axle in [-9,9]:
		var driven: bool = drive == "AWD" or (drive == "FWD" and axle < 0) or (drive == "RWD" and axle > 0)
		var color := ACCENT if driven else dim
		draw_line(center+Vector2(-12,axle),center+Vector2(12,axle),color,2,true)
		for side in [-12,12]:
			var point := center+Vector2(side,axle)
			draw_line(point+Vector2(0,-4),point+Vector2(0,4),color,5,true)
	draw_string(italic(520),Vector2(532,257),drive,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("e2ded4"))
