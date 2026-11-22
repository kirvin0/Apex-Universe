extends Control
const UI = preload("res://scripts/presentation/ui.gd")
const RaceInstruments = preload("res://scripts/presentation/race_instruments.gd")

var vehicles: Array = []
var followed_car
var points := PackedVector2Array()
var projected := PackedVector2Array()
var projected_size := Vector2.ZERO
var minimum := Vector2.ZERO
var extent := Vector2.ONE
var timer := 0.0

func configure(track_data: Dictionary,cars: Array,focus = null) -> void:
	vehicles = cars
	followed_car = focus
	points.clear()
	projected.clear()
	projected_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if track_data.px.is_empty():
		queue_redraw()
		return
	for index in range(0,track_data.px.size(),8):
		points.append(Vector2(track_data.px[index],track_data.pz[index]))
	if track_data.get("mode","circuit") == "circuit":
		points.append(points[0])
	else:
		points.append(Vector2(track_data.px.back(),track_data.pz.back()))
	minimum = points[0]
	var maximum := minimum
	for point in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	extent = maximum-minimum
	queue_redraw()

func _point(point: Vector2) -> Vector2:
	var usable := (size - Vector2(22,22)).max(Vector2.ONE)
	var factor := minf(usable.x/maxf(extent.x,1),usable.y/maxf(extent.y,1))
	return (size - extent*factor)*0.5+(point-minimum)*factor

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	timer += delta
	if timer>=0.1:
		timer = 0
		queue_redraw()

func _draw() -> void:
	if points.size() < 2:
		return
	if size != projected_size:
		projected.clear()
		for point in points:
			projected.append(_point(point))
		projected_size = size
	draw_polyline(projected,Color("12182147"),10,true)
	draw_polyline(projected,Color("12182185"),6,true)
	draw_polyline(projected,Color("fff0d5"),2.8,true)
	_finish_marker(projected[0])
	for car in vehicles:
		if car != followed_car:
			_marker(car,false)
	if followed_car != null:
		_marker(followed_car,true)

func _finish_marker(point: Vector2) -> void:
	draw_rect(Rect2(point-Vector2(8,8),Vector2(16,16)),Color("16212c"))
	for row in 4:
		for column in 4:
			var cell := Rect2(point-Vector2(6,6)+Vector2(column,row)*3.0,Vector2(3,3))
			draw_rect(cell,Color("fff5e2") if (row+column)%2 == 0 else Color("323a43"))

func _marker(car,focused: bool) -> void:
	var point := _point(Vector2(car.pos.x,car.pos.z)).clamp(Vector2(8,8),size-Vector2(8,8))
	if focused:
		draw_circle(point,10,Color("f3ae6a38"),true,-1,true)
		draw_circle(point,7,Color("f6b177"),true,-1,true)
		draw_circle(point,4.5,Color("fff4e5"),true,-1,true)
	else:
		draw_circle(point,3.8,Color("12192195"),true,-1,true)
		draw_circle(point,2.4,Color("e9edf0c9"),true,-1,true)
