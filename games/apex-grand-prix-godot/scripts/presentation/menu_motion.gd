extends Node
## Central input feedback, including dynamically rebuilt pages and modal actions.
## Never scale or translate a button. Its hit area and focus neighbours stay fixed.
var app
var canvas: Control

func attach(owner_app) -> void:
	app = owner_app
	canvas = app.canvas
	app.add_child(self)
	get_tree().node_added.connect(_watch)

func _watch(node: Node) -> void:
	if not node is BaseButton or not canvas.is_ancestor_of(node):return
	var button := node as BaseButton
	if button.draw.is_connected(_paint.bind(button)):return
	button.draw.connect(_paint.bind(button))
	button.mouse_entered.connect(_highlight.bind(button))
	button.mouse_exited.connect(_highlight.bind(button))
	button.focus_entered.connect(_highlight.bind(button))
	button.focus_exited.connect(_highlight.bind(button))
	button.button_down.connect(_highlight.bind(button))
	button.button_up.connect(_highlight.bind(button))

func _set_amount(amount: float, button: BaseButton) -> void:
	button.set_meta("studio_emphasis",amount)
	button.queue_redraw()

func _highlight(button: BaseButton) -> void:
	if not button.is_inside_tree() or button.is_queued_for_deletion():return
	var target := 1. if not button.disabled and (button.is_hovered() or button.has_focus()) else 0.
	var old: Tween = button.get_meta("studio_tween") if button.has_meta("studio_tween") else null
	if old and old.is_valid():old.kill()
	var amount := float(button.get_meta("studio_emphasis",0.))
	if app.settings.get("reduced_motion",false) or is_equal_approx(amount,target):
		_set_amount(target,button)
		return
	var transition := button.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	button.set_meta("studio_tween",transition)
	transition.tween_method(_set_amount.bind(button),amount,target,.21 if target>0. else .14)

func _paint(button: BaseButton) -> void:
	if button.disabled or button.has_meta("ribbon_primary") or button is CheckButton or button is CheckBox:return
	var amount := float(button.get_meta("studio_emphasis",0.))
	if amount<=0.:return
	if button.has_meta("car_thumbnail"):
		var edge:=Color("143ecb")
		edge.a=amount
		button.draw_line(Vector2(8,94),Vector2(8+(button.size.x-16)*amount,94),edge,3.,true)
		return
	if button.size.x<62. or button.size.y<40.:return
	# On a filled action use a light highlight; on a text link, a blue stroke.
	var ink := "font_pressed_color" if button.button_pressed else "font_color"
	var color := Color("244fe0") if button.get_theme_color(ink).get_luminance()<.65 else Color("ddeaff")
	var width := minf(62.,button.size.x*.37)*amount
	var start := Vector2((button.size.x-width)*.5,button.size.y-5.)
	color.a = .84*amount
	button.draw_line(start,start+Vector2(width,0.),color,2.,true)
