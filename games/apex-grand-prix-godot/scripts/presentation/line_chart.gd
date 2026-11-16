extends Control
const UI = preload("res://scripts/presentation/ui.gd")
var series: Array = []
var unit := ""
var x_unit := "с"
var maximum := Vector2(1,1)

func set_series(lines: Array, value_unit: String = "", horizontal_unit: String = "с") -> void:
	series = lines
	unit = value_unit
	x_unit = horizontal_unit
	maximum = Vector2.ONE
	for line in series:
		for point in line.get("values",[]):
			maximum.x = maxf(maximum.x,point.x)
			maximum.y = maxf(maximum.y,point.y)
	queue_redraw()

func _draw() -> void:
	var area := Rect2(65,35,maxf(size.x-95,20),maxf(size.y-88,20))
	var font := UI.font(500)
	for index in range(5):
		var y := area.end.y-area.size.y*index/4.0
		draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("303946"),1,true)
		draw_string(font,Vector2(2,y+6),"%.0f" % (maximum.y*index/4.0),HORIZONTAL_ALIGNMENT_LEFT,-1,16,UI.MUTED)
	draw_string(font,Vector2(4,19),unit,HORIZONTAL_ALIGNMENT_LEFT,-1,17,UI.MUTED)
	draw_string(font,Vector2(area.end.x-80,area.end.y+28),"%.0f %s" % [maximum.x,x_unit],HORIZONTAL_ALIGNMENT_RIGHT,80,17,UI.MUTED)
	var legend_x := area.position.x
	for line in series:
		var points := PackedVector2Array()
		for point in line.get("values",[]):
			if is_finite(point.x) and is_finite(point.y):
				points.append(Vector2(area.position.x+point.x/maximum.x*area.size.x,area.end.y-clampf(point.y/maximum.y,0,1)*area.size.y))
		var color: Color = line.get("color",UI.GOLD)
		if points.size()>1:
			draw_polyline(points,color,2.5,true)
		draw_line(Vector2(legend_x,15),Vector2(legend_x+23,15),color,3,true)
		draw_string(font,Vector2(legend_x+31,21),str(line.get("name","")),HORIZONTAL_ALIGNMENT_LEFT,-1,16,UI.MUTED)
		legend_x += 235
