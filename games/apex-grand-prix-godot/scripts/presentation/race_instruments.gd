extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Energy = preload("res://scripts/engineering/race_energy.gd")
const GLASS = preload("res://scripts/presentation/race_hud_surface.gdshader")
const SIZE := Vector2(488,186)
const ACCENT := UI.PRIMARY
# Keep driving data over the scene. The starting lights alone use a backing.
const WARNING := Color("ff967d")
const LOW := Color("ffc47f")
const LIGHT := Color("dfe7ef")
const COOL := Color("cbd9e5")
const GUIDE := Color("8fc8fa")
const RIM := Color("071323b7")
const BORDER := Color("ccd0df8a")
const TICKS := 37

# Shared safe areas for the 1920 × 1080 reference canvas, before display scaling.
# Both driving modes use the same compact footprint in the cockpit.
# Auto preserves each camera's original layout. A manual corner takes priority.
const EDGE := Vector2(40,30)
const RIGHT := 1920.0-EDGE.x
const BOTTOM := 1080.0-EDGE.y
const MAP_CABIN := Vector2(228,132)

static func fit_map(panel: Control, cabin: bool, factor: float) -> Vector2:
	var zoom := clampf(factor,.8,1.3)
	if cabin:
		zoom = minf(zoom,minf(MAP_CABIN.x/panel.size.x,MAP_CABIN.y/panel.size.y))
	panel.scale = Vector2.ONE*zoom
	return panel.size*zoom

static func place_map(panel: Control, cabin: bool, touch: bool, factor: float, top_reserved := 0.0, bottom_reserved := 0.0, corner := "auto", valley := false) -> void:
	var extent := fit_map(panel,cabin,factor)
	if corner=="auto":
		corner="top_right" if (cabin and not valley) or (touch and not cabin) else "bottom_left"
	if corner=="top_right":
		panel.position = Vector2(RIGHT-extent.x,EDGE.y+top_reserved)
	elif touch:
		# Fit between the steering arrows, the centred cluster and the pedals.
		var limit:=224. if corner=="bottom_right" else 252.
		if extent.x>limit:
			panel.scale=Vector2.ONE*(limit/panel.size.x)
			extent=panel.size*panel.scale
		panel.position=Vector2(1518.-extent.x if corner=="bottom_right" else 370.,BOTTOM-extent.y)
	elif corner=="bottom_right":
		var instruments_height:=0. if cabin else SIZE.y*factor+16.
		panel.position=Vector2(RIGHT-extent.x,BOTTOM-instruments_height-extent.y)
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

static func floating(parent: Control, rect: Rect2) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(layer,parent,rect)
	return layer

static func ink(item: Label, color: Color = LIGHT) -> void:
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	item.add_theme_color_override("font_color",color)
	item.add_theme_color_override("font_outline_color",RIM)
	item.add_theme_constant_override("outline_size",4)
	item.add_theme_color_override("font_shadow_color",Color("06111fc0"))
	item.add_theme_constant_override("shadow_offset_x",0)
	item.add_theme_constant_override("shadow_offset_y",2)
	item.add_theme_constant_override("shadow_outline_size",3)

# Keep the hit area and focus feedback without inheriting the studio's paper.
static func action(item: Button, left := false) -> void:
	var empty:=StyleBoxEmpty.new()
	for state in ["normal","disabled","focus","pressed","hover","hover_pressed"]:
		item.add_theme_stylebox_override(state,empty)
	item.add_theme_font_override("font",UI.font(695))
	item.add_theme_constant_override("outline_size",5)
	item.add_theme_color_override("font_outline_color",Color("061221e8"))
	item.add_theme_color_override("font_color",LIGHT)
	item.add_theme_color_override("font_disabled_color",COOL)
	for state in ["hover","focus","hover_pressed","pressed"]:
		item.add_theme_color_override("font_"+state+"_color",GUIDE if state!="pressed" else LOW)
	if left:
		item.alignment=HORIZONTAL_ALIGNMENT_LEFT
		item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		item.focus_mode=Control.FOCUS_NONE

static func pointer(parent: Control, at: Vector2) -> Polygon2D:
	var arrow := Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0,-14),Vector2(-10,11),Vector2(0,6),Vector2(10,11)])
	arrow.position = at
	arrow.color = GUIDE
	arrow.antialiased = true
	var rim := Line2D.new()
	rim.points = arrow.polygon
	rim.closed = true
	rim.joint_mode = Line2D.LINE_JOINT_ROUND
	rim.width = 3.5
	rim.default_color = RIM
	rim.antialiased = true
	rim.show_behind_parent = true
	arrow.add_child(rim)
	parent.add_child(arrow)
	return arrow

static func surface(parent: Control, color: Color, shear: float = 20.0) -> void:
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

var strokes := PackedVector2Array()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in TICKS:
		var tick := Vector2(73.+i*11.,22.)
		strokes.append(tick)
		strokes.append(tick+Vector2(3.,-9.))


func show_readings(vehicle) -> void:
	var powertrain: Dictionary = vehicle.powertrain
	var new_redline := float(powertrain.redline)
	var idle := float(powertrain.idle)
	var new_speed := roundi(absf(vehicle.speed_kmh))
	var new_gear := preload("res://scripts/presentation/cockpit_dashboard.gd").gear_text(vehicle)
	# The drivetrain exposes a smoothed idle-to-redline fraction.
	var new_rpm := roundi(lerpf(idle,new_redline,clampf(vehicle.rpm,0,1.05)))
	if vehicle.get("engine_running")==false:new_rpm=0
	var new_drive := str(powertrain.drive)
	var new_transmission := "EV" if powertrain.electric else "MT" if vehicle.manual else "AT"
	if vehicle.get("parking"):new_transmission="(P)"
	elif vehicle.get("engine_running")==false:new_transmission="OFF"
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

# Outline the individual characters and strokes, including their counters.
# No screen read, blur, box or opacity change when the road passes under the HUD.
func _text(face: Font, at: Vector2, value: String, width: float, point: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(face,at+Vector2(0,1.5),value,align,width,point,5,Color("030d1a96"))
	draw_string_outline(face,at,value,align,width,point,4,RIM)
	draw_string(face,at,value,align,width,point,tint)

func _stroke(a: Vector2, b: Vector2, tone: Color, thickness := 2.) -> void:
	draw_line(a,b,RIM,thickness+2.6,true)
	draw_line(a,b,tone,thickness,true)

func _draw() -> void:
	var maximum := maxf(1000.,ceilf(redline/1000.)*1000.)
	var fraction := clampf(engine_rpm/maximum,0.,1.)
	var limit := maxf(.72,redline*.925/maximum)
	var shift := fraction>=limit and not electric
	# All ticks share one dark under-stroke, with gaps for the road to show through.
	draw_multiline(strokes,Color("061221bc"),9.6,true)
	for i in TICKS:
		var ratio := float(i)/TICKS
		var active := ratio < fraction
		var tint := GUIDE if active else Color("afc0d0a6")
		if not electric and ratio>=limit:
			tint = WARNING if active else Color("e6968ebf")
		draw_line(strokes[2*i],strokes[2*i+1],tint,7.,true)
	var step := maxi(1,ceili(maximum/8000.))
	for k in range(0,int(maximum*.001)+1,step):
		var x := 74.0 + k*1000./maximum*((TICKS-1)*11.)
		_text(UI.font(670),Vector2(x-16,42),str(k),32,15,COOL,HORIZONTAL_ALIGNMENT_CENTER)
	# Speed and gear have fixed baselines and never displace the units or RPM.
	_text(italic(815),Vector2(35,119),str(speed),170,77,LIGHT,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(UI.font(690),Vector2(219,116),"км/ч",60,19,COOL)
	if pit_limit:
		_text(UI.font(790),Vector2(214,83),"PIT 60",72,17,LOW)
	_stroke(Vector2(281,121),Vector2(300,62),Color("b8d5ede0"),2.)
	_text(italic(820),Vector2(300,116),gear,74,60,WARNING if shift else GUIDE,HORIZONTAL_ALIGNMENT_CENTER)
	_text(UI.font(650),Vector2(376,80),"об/мин",100,17,COOL,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(italic(735),Vector2(364,115),_rpm_text(),112,27,LIGHT,HORIZONTAL_ALIGNMENT_RIGHT)
	# Maintain the same positions for charge, fuel, automatic and manual cars.
	if fuel>=0:
		var value := "%d %%"%fuel if electric else "%.1f л"%(fuel*.1)
		_text(UI.font(625),Vector2(68,160),"Заряд" if electric else "Топливо",91,18,COOL)
		_text(UI.font(750),Vector2(160 if not electric else 139,160),value,110,21,LOW if reserve else LIGHT)
	_text(UI.font(735),Vector2(297,160),transmission,70,19,LIGHT,HORIZONTAL_ALIGNMENT_CENTER)
	if not drive.is_empty():
		var center := Vector2(396,153)
		_stroke(center+Vector2(0,-7),center+Vector2(0,7),COOL)
		for axle in [-7,7]:
			var driven: bool = drive=="AWD" or (drive=="FWD" and axle<0) or (drive=="RWD" and axle>0)
			var color := GUIDE if driven else Color("a4b4c3")
			_stroke(center+Vector2(-10,axle),center+Vector2(10,axle),color)
			for side in [-10,10]:
				var point := center+Vector2(side,axle)
				_stroke(point+Vector2(0,-4),point+Vector2(0,4),color,4.)
		_text(UI.font(710),Vector2(418,160),drive,59,19,LIGHT,HORIZONTAL_ALIGNMENT_RIGHT)

func _rpm_text() -> String:
	if engine_rpm < 1000:
		return str(engine_rpm)
	return "%d %03d" % [floori(engine_rpm/1000.0),engine_rpm%1000]
