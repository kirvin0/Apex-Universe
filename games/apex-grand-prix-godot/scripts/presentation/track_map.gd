extends Control

const DEFAULT_DRAG_DISTANCE_M := 402.336
const UI = preload("res://scripts/presentation/ui.gd")
const MiniCamera = preload("res://scripts/presentation/minimap_camera.gd")
const ROUTE_COLOR := Color("c9d6e1")
var lens := MiniCamera.new()
var navigating := false
var _origin := Vector2.ZERO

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
	if followed_car != focus:lens.last=Vector2.INF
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

# Only the live HUD follows a driver. Loading, pause and results share the
# same route data but always retain the complete north-up track.
func navigation(settings:Dictionary) -> void:
	lens.preferences(settings)
	navigating = followed_car != null and (lens.rotating or lens.automatic)
	clip_contents = navigating
	projected_size = Vector2.ZERO
	if navigating:_follow(0.)
	_redraw_route()

func _follow(delta:float) -> void:
	var car = followed_car
	_origin = Vector2(car.pos.x,car.pos.z)
	lens.advance(_origin,atan2(car.forward.x,-car.forward.z),Vector2(car.vx,car.vz),delta)

func _scale_m() -> float:
	# Circuit straights are several hundred metres long. Keep the next
	# braking zone and bend in view even before the car reaches full pace.
	return lerpf(.345,.145,lens.zoom_out) if drag_leg.is_empty() else lerpf(.28,.155,lens.zoom_out)

func _anchor() -> Vector2:
	return size*Vector2(.5,.67 if lens.rotating else .5)

func _point(point: Vector2) -> Vector2:
	if navigating:
		return (point-_origin).rotated(-lens.heading)*_scale_m()+_anchor()
	var usable := (size - Vector2(34,34)).max(Vector2.ONE)
	var factor := minf(usable.x/maxf(extent.x,1),usable.y/maxf(extent.y,1))
	return (size - extent*factor)*0.5+(point-minimum)*factor

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	timer += delta
	if navigating:
		if timer>=1./125.:
			var previous:=_origin
			var previous_course:=lens.heading
			var previous_zoom:=lens.zoom_out
			_follow(timer)
			timer=0.
			if previous!=_origin or previous_course!=lens.heading or previous_zoom!=lens.zoom_out:
				queue_redraw()
			markers.queue_redraw()
		return
	if timer>=.05:
		timer = 0
		markers.queue_redraw()

func _draw() -> void:
	if points.size() < 2:
		return
	if navigating:
		var view:=lens.projection(_origin,_anchor(),_scale_m())
		projected=view*points
	elif size != projected_size:
		projected.clear()
		for point in points:
			projected.append(_point(point))
		projected_size = size
	draw_polyline(projected,Color("0c122456"),11,true)
	draw_polyline(projected,Color("0c1224dd"),7,true)
	if drag_leg.is_empty():
		draw_polyline(projected,ROUTE_COLOR,3.55,true)
	else:
		draw_polyline(projected,Color("b0bdc4a0"),2.8,true)
		var race_segment := PackedVector2Array()
		for point in drag_leg:
			race_segment.append(_point(point))
		draw_polyline(race_segment,ROUTE_COLOR,3.8,true)
		var start := race_segment[0]
		var normal := (race_segment[1]-start).normalized().orthogonal()*7.0
		draw_line(start-normal,start+normal,Color("121821"),5.0,true)
		draw_line(start-normal,start+normal,UI.PRIMARY,2.5,true)
	var finish:=_point(finish_point)
	if navigating and not drag_leg.is_empty():
		finish=MiniCamera.edge_point(finish-size*.5,size*.5,10.)
	_finish_marker(finish)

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
			draw_rect(cell,UI.ON_PRIMARY if (row+column)%2 == 0 else Color("323a43"))

func _rival_point(point:Vector2) -> Vector2:
	if not navigating:return point
	# Keep the closest cars visible around the arrow. Leave distant cars
	# at their true positions and keep the bearing of each neighbour.
	var offset:=point-_anchor()
	if offset.length_squared()>=22.*22.:return point
	return _anchor()+(offset.normalized() if offset.length_squared()>.00001 else Vector2.DOWN)*22.

func _marker(car,focused: bool) -> void:
	var point := _point(Vector2(car.pos.x,car.pos.z))
	if focused:
		var bearing := atan2(car.forward.x,-car.forward.z)
		draw_heading(markers,_anchor() if navigating else point,bearing-lens.heading if navigating else bearing)
	else:
		point=_rival_point(point)
		var edge:=MiniCamera.edge_point(point-size*.5,size*.5,8.)
		var distant:=not edge.is_equal_approx(point)
		markers.draw_circle(edge,4. if distant else 5.6,Color("111218"),true,-1,true)
		markers.draw_circle(edge,2.4 if distant else 3.45,Color("a4b7ca") if distant else ROUTE_COLOR,true,-1,true)

static func draw_heading(layer:Control, point:Vector2, bearing:float) -> void:
	# A broad nose and cut-out tail remain directional on a cockpit-size map.
	layer.draw_circle(point,19.,Color("679af837"),true,-1.,true)
	var arrow := PackedVector2Array()
	for vertex in [Vector2(0,-14.5),Vector2(-10.2,10.2),Vector2(0,5.5),Vector2(10.2,10.2)]:
		arrow.append(point+vertex.rotated(bearing))
	arrow.append(arrow[0])
	layer.draw_polyline(arrow,Color("071120f2"),7.,true)
	layer.draw_polyline(arrow,Color("d4ecff"),3.3,true)
	arrow.resize(4)
	layer.draw_colored_polygon(arrow,Color("447cff"))
