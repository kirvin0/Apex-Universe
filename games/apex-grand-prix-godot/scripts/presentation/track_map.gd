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
var start_direction := Vector2.RIGHT
var timer := 0.0
var face := UI.box(Color("182027df"),RaceInstruments.BORDER,9)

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
	var next := mini(track_data.px.size()-1,4)
	start_direction = points[0].direction_to(Vector2(track_data.px[next],track_data.pz[next]))
	queue_redraw()

func _point(point: Vector2) -> Vector2:
	var usable := (size - Vector2(50,43)).max(Vector2.ONE)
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
	draw_style_box(face,Rect2(Vector2.ZERO,size))
	if points.size() < 2:
		return
	if size != projected_size:
		projected.clear()
		for point in points:
			projected.append(_point(point))
		projected_size = size
	draw_polyline(projected,Color("070c12"),7,true)
	draw_polyline(projected,Color("a6b1be"),2.5,true)
	var start := projected[0]
	var across := start_direction.orthogonal()*7
	draw_line(start-across,start+across,Color("121921"),6,true)
	draw_line(start-across,start+across,UI.WHITE,2.5,true)
	for car in vehicles:
		if car != followed_car:
			_marker(car,false)
	if followed_car != null:
		_marker(followed_car,true)

func _marker(car,focused: bool) -> void:
	var point := _point(Vector2(car.pos.x,car.pos.z)).clamp(Vector2(10,10),size-Vector2(10,10))
	draw_circle(point,8 if focused else 4,Color("121921"),true,-1,true)
	if focused:
		draw_arc(point,8,0,TAU,20,RaceInstruments.ACCENT,1.25,true)
	draw_circle(point,4 if focused else 2.4,RaceInstruments.ACCENT if focused else Color("e4e8ed"),true,-1,true)
