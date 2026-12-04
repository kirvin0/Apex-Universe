extends Control

const DEFAULT_DRAG_DISTANCE_M := 402.336
const ROUTE_COLOR := Color("fff0d5")

var vehicles: Array = []
var followed_car
var points := PackedVector2Array()
var drag_leg := PackedVector2Array()
var start_point := Vector2.ZERO
var finish_point := Vector2.ZERO
var projected := PackedVector2Array()
var projected_size := Vector2.ZERO
var minimum := Vector2.ZERO
var extent := Vector2.ONE
var timer := 0.0
var markers: Control

func _ready() -> void:
	markers = Control.new()
	markers.name = "LiveCarMarkers"
	markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(markers)
	markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	markers.draw.connect(_draw_markers)
	resized.connect(_redraw_route)

func _redraw_route() -> void:
	queue_redraw()
	if is_instance_valid(markers):
		markers.queue_redraw()

func configure(track_data: Dictionary,cars: Array,focus = null,drag_distance_m := DEFAULT_DRAG_DISTANCE_M) -> void:
	vehicles = cars
	followed_car = focus
	points.clear()
	drag_leg.clear()
	projected.clear()
	projected_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := mini(track_data.get("px", []).size(),track_data.get("pz", []).size())
	if count < 2:
		_redraw_route()
		return
	if track_data.get("mode","circuit") == "drag":
		var spacing := maxf(.01,float(track_data.get("ds",1.0)))
		var last_s := float(count-1)*spacing
		var start_s := clampf(float(track_data.get("dragStartS",0.0)),0,last_s)
		var finish_s := clampf(start_s+maxf(1.0,drag_distance_m),start_s,last_s)
		# The sampling data wraps back on an unrendered service road. Only the
		# race segment and the visible staging/braking area belong on this map.
		var visible_end := clampf(float(track_data.get("renderLength",finish_s)),finish_s,last_s)
		points = _sample_leg(track_data,0.0,visible_end,spacing,count)
		drag_leg = _sample_leg(track_data,start_s,finish_s,spacing,count)
		start_point = drag_leg[0]
		finish_point = drag_leg[-1]
	else:
		for index in range(0,count,8):
			points.append(Vector2(track_data.px[index],track_data.pz[index]))
		points.append(points[0])
		start_point = points[0]
		finish_point = start_point
	minimum = points[0]
	var maximum := minimum
	for point in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	extent = maximum-minimum
	_redraw_route()

func _sample_leg(track_data: Dictionary,from_s: float,to_s: float,spacing: float,count: int) -> PackedVector2Array:
	var samples := PackedVector2Array()
	var steps := maxi(1,ceili((to_s-from_s)/(spacing*8.0)))
	for i in range(steps+1):
		var sample := lerpf(from_s,to_s,float(i)/steps)/spacing
		var a := mini(floori(sample),count-1)
		var b := mini(a+1,count-1)
		var first := Vector2(track_data.px[a],track_data.pz[a])
		var second := Vector2(track_data.px[b],track_data.pz[b])
		samples.append(first.lerp(second,sample-a))
	return samples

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
		markers.queue_redraw()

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
	if drag_leg.is_empty():
		draw_polyline(projected,ROUTE_COLOR,2.8,true)
	else:
		draw_polyline(projected,Color("b0bdc4a0"),2.8,true)
		var race_segment := PackedVector2Array()
		for point in drag_leg:
			race_segment.append(_point(point))
		draw_polyline(race_segment,ROUTE_COLOR,3.8,true)
		var start := race_segment[0]
		var normal := (race_segment[1]-start).normalized().orthogonal()*7.0
		draw_line(start-normal,start+normal,Color("121821"),5.0,true)
		draw_line(start-normal,start+normal,Color("82dfc4"),2.5,true)
	_finish_marker(_point(finish_point))

func _draw_markers() -> void:
	if points.size() < 2:
		return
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
		markers.draw_circle(point,10,Color("f3ae6a38"),true,-1,true)
		markers.draw_circle(point,7,Color("f6b177"),true,-1,true)
		markers.draw_circle(point,4.5,Color("fff4e5"),true,-1,true)
	else:
		markers.draw_circle(point,3.8,Color("12192195"),true,-1,true)
		markers.draw_circle(point,2.4,Color("e9edf0c9"),true,-1,true)
