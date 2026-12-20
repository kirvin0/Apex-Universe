extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Energy = preload("res://scripts/engineering/race_energy.gd")
const GLASS = preload("res://scripts/presentation/race_hud_surface.gdshader")
const SIZE := Vector2(488,186)
const ACCENT := UI.PRIMARY
const FACE := Color("fbfbfcef")
const BORDER := Color("ccd0df8a")
const TICKS := 37

# Shared safe areas for the 1920 × 1080 reference canvas, before display scaling.
# In a cockpit the upper corner lies on the sun visor, away from mirrors, gauges
# and the vanishing point. Outside, leave room for steering and pedal buttons.
const EDGE := Vector2(40,30)
const RIGHT := 1920.0-EDGE.x
const BOTTOM := 1080.0-EDGE.y
const MAP_CABIN := Vector2(228,132)

static func place_map(panel: Control, cabin: bool, touch: bool, factor: float, top_reserved := 0.0, bottom_reserved := 0.0) -> void:
	var zoom := clampf(factor,.8,1.3)
	if cabin:
		zoom = minf(zoom,minf(MAP_CABIN.x/panel.size.x,MAP_CABIN.y/panel.size.y))
	panel.scale = Vector2.ONE*zoom
	var extent := panel.size*zoom
	if cabin:
		panel.position = Vector2(RIGHT-extent.x,EDGE.y)
	elif touch:
		panel.position = Vector2(RIGHT-extent.x,EDGE.y+top_reserved)
	else:
		panel.position = Vector2(EDGE.x,BOTTOM-bottom_reserved-extent.y)
	panel.position = panel.position.round()

func arrange(cabin: bool, touch: bool, factor: float) -> void:
	visible = not cabin
	scale = Vector2.ONE*clampf(factor,.8,1.3)
	position = Vector2(RIGHT,BOTTOM)-size*scale
	if touch:
		position.x = (1920.0-size.x*scale.x)*.5
	position = position.round()

static var italic_fonts: Dictionary = {}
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

static func surface(parent: Control, color: Color = FACE, shear: float = 20.0) -> void:
	var panel := ColorRect.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.show_behind_parent = true
	var material := ShaderMaterial.new()
	material.shader = GLASS
	material.set_shader_parameter("paper",color)
	material.set_shader_parameter("edge",BORDER)
	material.set_shader_parameter("shear",shear)
	panel.material = material
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var update_extent := func(): material.set_shader_parameter("extent",panel.size.max(Vector2.ONE))
	panel.resized.connect(update_extent)
	update_extent.call()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface(self,FACE,28.)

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
	var next_electric := bool(powertrain.electric)
	var next_reserve := false
	if tank:
		next_fuel = Energy.charge_percent(tank.fraction()) if tank.electric else roundi(10*tank.left)
		next_electric = tank.electric
		next_reserve = tank.fraction()<.13
		if not next_electric and tank.left<=tank.EMPTY: new_rpm=0
	if electric==next_electric and reserve==next_reserve and next_fuel==fuel and limited==pit_limit and new_speed == speed and new_gear == gear and new_rpm == engine_rpm and new_redline == redline and new_drive == drive and new_transmission == transmission:
		return
	electric=next_electric
	reserve=next_reserve
	fuel=next_fuel
	pit_limit=limited
	speed = new_speed
	gear = new_gear
	engine_rpm = new_rpm
	redline = new_redline
	drive = new_drive
	transmission = new_transmission
	queue_redraw()

func _draw() -> void:
	# Both needle and red zone use the current powertrain's rpm scale.
	var maximum := maxf(1000.,ceilf(redline/1000.)*1000.)
	var fraction := clampf(engine_rpm/maximum,0.,1.)
	var limit := maxf(.72,redline*.925/maximum)
	var shift := fraction>=limit and not electric
	for i in TICKS:
		var ratio := float(i)/TICKS
		var active := ratio < fraction
		var tint := ACCENT if active else Color("c9ceda")
		if not electric and ratio>=limit:
			tint = Color("e13027") if active else Color("f6c2bf")
		draw_rect(Rect2(36+i*11,18,9,10),tint)
	var step := maxi(1,ceili(maximum/8000.))
	for k in range(0,int(maximum*.001)+1,step):
		var x := 42.0 + k*1000./maximum*(TICKS*11.-8.)
		draw_string(UI.font(670),Vector2(x-16,48),str(k),HORIZONTAL_ALIGNMENT_CENTER,32,14,UI.SECONDARY)
	draw_string(italic(845),Vector2(12,121),str(speed),HORIZONTAL_ALIGNMENT_RIGHT,161,79,UI.TEXT)
	draw_string(UI.font(665),Vector2(188,119),"км/ч",HORIZONTAL_ALIGNMENT_LEFT,58,18,UI.SECONDARY)
	if pit_limit:
		draw_string(UI.font(770),Vector2(182,87),"PIT 60",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("ae3705"))
	draw_colored_polygon(PackedVector2Array([Vector2(274,59),Vector2(354,59),Vector2(338,130),Vector2(258,130)]),Color("c12b22") if shift else ACCENT)
	draw_string(italic(800),Vector2(267,115),gear,HORIZONTAL_ALIGNMENT_CENTER,76,58,UI.ON_PRIMARY)
	draw_string(UI.font(590),Vector2(370,83),"об/мин",HORIZONTAL_ALIGNMENT_LEFT,90,16,UI.SECONDARY)
	draw_string(italic(740),Vector2(354,117),_rpm_text(),HORIZONTAL_ALIGNMENT_RIGHT,90,25,UI.TEXT)
	draw_line(Vector2(24,141),Vector2(443,141),UI.LINE,1.)
	if fuel>=0:
		var value := "%d %%"%fuel if electric else "%.1f л"%(fuel*.1)
		draw_string(UI.font(585),Vector2(28,169),"Заряд" if electric else "Топливо",HORIZONTAL_ALIGNMENT_LEFT,91,17,UI.SECONDARY)
		draw_string(UI.font(720),Vector2(116,169),value,HORIZONTAL_ALIGNMENT_LEFT,120,19,Color("b3370b") if reserve else UI.TEXT)
	draw_string(UI.font(700),Vector2(243,169),transmission,HORIZONTAL_ALIGNMENT_RIGHT,56,17,UI.TEXT)
	if not drive.is_empty():
		var center := Vector2(351,162)
		draw_line(center+Vector2(0,-7),center+Vector2(0,7),UI.SECONDARY,1.8,true)
		for axle in [-7,7]:
			var driven: bool = drive=="AWD" or (drive=="FWD" and axle<0) or (drive=="RWD" and axle>0)
			var color := ACCENT if driven else Color("9b9faa")
			draw_line(center+Vector2(-10,axle),center+Vector2(10,axle),color,2,true)
			for side in [-10,10]:
				var point := center+Vector2(side,axle)
				draw_line(point+Vector2(0,-4),point+Vector2(0,4),color,4,true)
		draw_string(UI.font(700),Vector2(378,169),drive,HORIZONTAL_ALIGNMENT_LEFT,-1,17,UI.TEXT)

func _rpm_text() -> String:
	if engine_rpm < 1000:
		return str(engine_rpm)
	return "%d %03d" % [floori(engine_rpm/1000.0),engine_rpm%1000]
