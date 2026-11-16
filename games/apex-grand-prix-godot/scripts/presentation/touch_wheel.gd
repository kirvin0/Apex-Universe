extends Control
signal steered(value: float)
var finger := -1
var turning := false
var angle := 0.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and finger<0:
			finger = event.index
			turning = true
		elif event.index==finger and not event.pressed:
			_release()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		turning = event.pressed
		if not turning: _release()
	if turning and (event is InputEventMouseMotion or event is InputEventScreenDrag or event is InputEventScreenTouch):
		if event is InputEventScreenDrag and event.index!=finger: return
		var direction: Vector2 = event.position-size*0.5
		angle = clampf(direction.angle()+PI*0.5,-2.1,2.1)
		steered.emit(-angle/2.1)
		queue_redraw()
	accept_event()

func _release() -> void:
	finger = -1
	turning = false
	angle = 0.0
	steered.emit(0.0)
	queue_redraw()

func _draw() -> void:
	var center := size*0.5
	var radius := size.x*0.42
	draw_circle(center,radius,Color(0.05,0.07,0.1,0.7))
	draw_arc(center,radius,0,TAU,64,Color("f4dab0"),5,true)
	for spoke in [0.0,PI,PI*0.5]:
		var direction := Vector2.from_angle(angle+spoke)
		draw_line(center+direction*24,center+direction*(radius-10),Color("a9b0ba"),9,true)
	draw_circle(center,25,Color("f4dab0"))
