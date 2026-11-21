extends Control
const UI = preload("res://scripts/presentation/ui.gd")
var track: Dictionary
var vehicles: Array = []
var points := PackedVector2Array()
var projected := PackedVector2Array()
var projected_size := Vector2.ZERO
var minimum := Vector2.ZERO
var extent := Vector2.ONE
var timer := 0.0

func configure(track_data: Dictionary,cars: Array) -> void:
	track = track_data
	vehicles = cars
	points.clear()
	projected_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimum = Vector2(INF,INF)
	var maximum := Vector2(-INF,-INF)
	for index in range(0,track.px.size(),8):
		var point := Vector2(track.px[index],track.pz[index])
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	extent = maximum-minimum
	for index in range(0,track.px.size(),8):
		points.append(Vector2(track.px[index],track.pz[index]))
	if points.size()>0 and track.get("mode","circuit") == "circuit":
		points.append(points[0])
	elif not track.px.is_empty():
		points.append(Vector2(track.px.back(),track.pz.back()))
	queue_redraw()

func _point(point: Vector2) -> Vector2:
	var usable := (size - Vector2(38,32)).max(Vector2.ONE)
	var factor := minf(usable.x/maxf(extent.x,1),usable.y/maxf(extent.y,1))
	return (size - extent*factor)*0.5+(point-minimum)*factor

func _process(delta: float) -> void:
	timer += delta
	if timer>=0.1:
		timer = 0
		queue_redraw()

func _draw() -> void:
	# Draw the circuit directly on the road view; the dark stroke keeps it legible against sky and asphalt.
	if points.size()>1:
		if size != projected_size:
			projected.clear()
			for point in points:
				projected.append(_point(point))
			projected_size = size
		if projected.is_empty():
			return
		draw_polyline(projected,Color("10151de6"),7,true)
		draw_polyline(projected,Color("d8dfe7"),2.5,true)
	for index in range(vehicles.size()-1,-1,-1):
		var car = vehicles[index]
		var point := _point(Vector2(car.pos.x,car.pos.z))
		draw_circle(point,7.5 if index==0 else 4.5,Color("13171c"),true,-1,true)
		draw_circle(point,5.5 if index==0 else 2.8,UI.GOLD if index==0 else Color("eef1f5"),true,-1,true)
