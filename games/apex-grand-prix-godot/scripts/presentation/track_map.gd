extends Control
var track: Dictionary
var vehicles: Array = []
var points := PackedVector2Array()
var minimum := Vector2.ZERO
var extent := Vector2.ONE
var timer := 0.0

func configure(track_data: Dictionary,cars: Array) -> void:
	track = track_data
	vehicles = cars
	minimum = Vector2(INF,INF)
	var maximum := Vector2(-INF,-INF)
	for index in range(0,track.px.size(),8):
		var point := Vector2(track.px[index],track.pz[index])
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	extent = maximum-minimum
	for index in range(0,track.px.size(),8):
		points.append(_point(Vector2(track.px[index],track.pz[index])))
	if points.size()>0:
		points.append(points[0])
	queue_redraw()

func _point(point: Vector2) -> Vector2:
	var factor := minf(220/maxf(extent.x,1),145/maxf(extent.y,1))
	return Vector2(20,20)+(point-minimum)*factor

func _process(delta: float) -> void:
	timer += delta
	if timer>=0.1:
		timer = 0
		queue_redraw()

func _draw() -> void:
	draw_style_box(_background(),Rect2(Vector2.ZERO,Vector2(260,185)))
	if points.size()>1:
		draw_polyline(points,Color("aeb7c2"),2.0,true)
	for index in vehicles.size():
		var car = vehicles[index]
		var point := _point(Vector2(car.pos.x,car.pos.z))
		draw_circle(point,4.5 if index==0 else 2.5,Color("f4dab0") if index==0 else Color("8494a6"))

func _background() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04,0.06,0.09,0.8)
	style.set_corner_radius_all(10)
	return style
