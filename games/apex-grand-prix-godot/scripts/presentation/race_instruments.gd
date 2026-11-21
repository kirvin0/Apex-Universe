extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const SIZE := Vector2(274,214)
const ACCENT := Color("f2d48c")
const FACE := Color("161c21f0")
const BORDER := Color("929aa568")
const DIAL_CENTER := Vector2(137,122)
const TICKS := 25

var speed := 0
var gear := "N"
var lit_ticks := 0
var face := UI.box(FACE,BORDER,14)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_readings(speed_kmh: float,gear_text: String,rpm_fraction: float) -> void:
	var new_speed := roundi(speed_kmh)
	var new_ticks := ceili(clampf(rpm_fraction,0,1)*TICKS)
	if new_speed == speed and gear_text == gear and new_ticks == lit_ticks:
		return
	speed = new_speed
	gear = gear_text
	lit_ticks = new_ticks
	queue_redraw()

func _draw() -> void:
	draw_style_box(face,Rect2(Vector2.ZERO,size))
	draw_arc(DIAL_CENTER,94,deg_to_rad(165),deg_to_rad(375),48,Color("4f5860"),1,true)
	for index in TICKS:
		var direction := Vector2.from_angle(deg_to_rad(165+index*210.0/(TICKS-1)))
		var inner := 76.0 if index%4 == 0 else 81.0
		var active := index < lit_ticks
		var color := Color("505b63")
		if active:
			color = Color("f19b81") if index >= 22 else ACCENT if index >= 17 else UI.WHITE
		draw_line(DIAL_CENTER+direction*inner,DIAL_CENTER+direction*91,color,4 if active else 2,true)
	draw_string(UI.font(650),Vector2(0,76),"ОБОРОТЫ",HORIZONTAL_ALIGNMENT_CENTER,SIZE.x,12,UI.MUTED)
	draw_string(UI.font(750),Vector2(0,130),gear,HORIZONTAL_ALIGNMENT_CENTER,SIZE.x,59,ACCENT)
	draw_line(Vector2(26,151),Vector2(248,151),Color("515a64"),1,true)
	var speed_value := str(speed)
	var font := UI.font(750)
	var reading_width := font.get_string_size(speed_value,HORIZONTAL_ALIGNMENT_LEFT,-1,43).x
	var value_x := (SIZE.x-reading_width-46)*0.5
	draw_string(font,Vector2(value_x,194),speed_value,HORIZONTAL_ALIGNMENT_LEFT,-1,43,UI.WHITE)
	draw_string(UI.font(500),Vector2(value_x+reading_width+9,193),"км/ч",HORIZONTAL_ALIGNMENT_LEFT,-1,16,UI.MUTED)
