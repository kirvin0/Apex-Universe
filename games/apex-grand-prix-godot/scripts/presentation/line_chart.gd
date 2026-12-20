extends Control
const UI = preload("res://scripts/presentation/ui.gd")
var series: Array = []
var unit := ""
var x_unit := "с"
var maximum := Vector2(1,1)
var has_trace := false

func set_series(lines: Array, value_unit: String = "", horizontal_unit: String = "с") -> void:
	series = lines
	unit = value_unit
	x_unit = horizontal_unit
	maximum = Vector2.ONE
	has_trace = false
	for line in series:
		var valid_count := 0
		for point in line.get("values",[]):
			if not is_finite(point.x) or not is_finite(point.y):
				continue
			maximum.x = maxf(maximum.x,point.x)
			maximum.y = maxf(maximum.y,point.y)
			valid_count += 1
		has_trace = has_trace or valid_count >= 2
	queue_redraw()

func _draw() -> void:
	var area := Rect2(62,58,maxf(size.x-96,20),maxf(size.y-106,20))
	var font := UI.font(500)
	if not has_trace:
		draw_line(Vector2(area.position.x,area.get_center().y-28),Vector2(area.end.x,area.get_center().y-28),UI.LINE,1)
		draw_string(font,Vector2(area.position.x,area.get_center().y+10),"Недостаточно замеров для графика",HORIZONTAL_ALIGNMENT_CENTER,area.size.x,21,UI.SECONDARY)
		return
	for step in range(5):
		var x := area.position.x + area.size.x * step / 4.0
		var value := maximum.x * step / 4.0
		var time_text := ("%.2f" % value if maximum.x < 4.0 else "%d" % roundi(value))+" "+x_unit
		draw_string(font,Vector2(x-36,area.end.y+26),time_text,HORIZONTAL_ALIGNMENT_CENTER,72,16,UI.SECONDARY)
	for index in range(5):
		var y := area.end.y-area.size.y*index/4.0
		draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("dce1ea"),1,true)
		draw_string(font,Vector2(2,y+6),"%.0f" % (maximum.y*index/4.0),HORIZONTAL_ALIGNMENT_RIGHT,45,16,UI.SECONDARY)
	draw_string(font,Vector2(4,19),unit,HORIZONTAL_ALIGNMENT_LEFT,-1,17,UI.SECONDARY)
	var legend_x := area.position.x
	for line in series:
		var points := PackedVector2Array()
		for point in line.get("values",[]):
			if is_finite(point.x) and is_finite(point.y):
				points.append(Vector2(area.position.x+point.x/maximum.x*area.size.x,area.end.y-clampf(point.y/maximum.y,0,1)*area.size.y))
		var color: Color = line.get("color",UI.PRIMARY)
		if points.size()>1:
			draw_polyline(points,color,2.5,true)
		draw_line(Vector2(legend_x,15),Vector2(legend_x+23,15),color,3,true)
		draw_string(font,Vector2(legend_x+31,21),str(line.get("name","")),HORIZONTAL_ALIGNMENT_LEFT,-1,16,UI.SECONDARY)
		legend_x += 53 + font.get_string_size(str(line.get("name","")),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
