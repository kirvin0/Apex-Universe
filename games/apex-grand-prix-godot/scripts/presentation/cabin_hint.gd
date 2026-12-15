extends Label

const UI = preload("res://scripts/presentation/ui.gd")
var timeout:=0.0

func _ready() -> void:
	name="CabinHint"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size",19)
	add_theme_color_override("font_color",Color("fafaf5"))
	var plate:=UI.box(Color("101720ec"),Color("496275"),8)
	plate.content_margin_left=15
	plate.content_margin_right=15
	plate.content_margin_top=8
	plate.content_margin_bottom=8
	add_theme_stylebox_override("normal",plate)
	hide()

func point(rig,camera: Camera3D,pixel: Vector2,settings: Dictionary) -> void:
	text=rig.hint(camera,pixel,settings)
	visible=not text.is_empty()
	if not visible:return
	timeout=1.6
	reset_size()
	var p: Vector2=get_parent().get_global_transform_with_canvas().affine_inverse()*pixel
	# Keep the entire instrument stack visible while reading a gauge or
	# turning a selector. Leave room for the garage navigation and guide.
	if not rig.gauge_hits.is_empty():
		position = Vector2((1920.0-size.x)*.5, 967.0-size.y)
	else:
		position=(p+Vector2(22,25)).clamp(Vector2(15,15),Vector2(1905,1065)-size)

func _process(delta: float) -> void:
	if not visible:return
	timeout-=delta
	if timeout<=0:hide()
