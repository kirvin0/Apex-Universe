extends Control
## Painted directly on the driving HUD. Only the station labels accept clicks.
const UI = preload("res://scripts/presentation/ui.gd")
const Keys = preload("res://scripts/presentation/cabin_bindings.gd")
const Radio = preload("res://scripts/audio/car_radio.gd")
const NAMES := ["ВЫКЛ", "BLUE MILE", "TAPE DECK", "REDLINE"]
const GENRES := ["", "JAZZ", "LO-FI", "ELECTRONIC"]
const TINT := [Color("eef4fc"), Color("80ddff"), Color("ffda8b"), Color("ff907c")]
const WIDTH := 560.
const STEP := WIDTH/4.
const LIFE := 3.8
const SHADE := Color("051020b0")
var deck: Radio
var _age := 0.
var _motion := true
var _needle := 0.
var _from := 0.
var _mix := 1.
var _caption := ""
var _old := ""
var _hint := ""
var _rest := Vector2.ZERO
var cockpit := false
var _hover := -1
var _wave := 0.

func present(receiver: Radio, pad := false) -> void:
	var fresh := not visible or not deck
	deck = receiver
	_motion = not deck.settings.get("reduced_motion",false)
	# A second key press moves the existing needle, never flashes another HUD.
	if fresh:
		_needle = deck.station
		_age = 0.
		_hover = -1
		_caption = ""
	else:
		_age = minf(_age,.32)
	var title := deck.title() if not deck.air or deck.air.locked else "Подключаемся к эфиру"
	if title!=_caption:
		_old = _caption
		_caption = title
		_from = _needle
		_mix = 1. if fresh or not _motion else 0.
	if not _motion: _needle = deck.station
	var keys := Keys.bindings(deck.settings)
	var hints := PackedStringArray()
	if not deck.can_tune():
		hints.append("Общий эфир" if deck.air.automatic else "Станцию выбирает ведущий")
	else:
		if pad or keys.radio_station: hints.append(("R3 + ← →" if pad else Keys.legend(keys.radio_station))+"   Станция")
		if deck.station and (pad or keys.radio_next):
			hints.append(("R3 + ↑" if pad else Keys.legend(keys.radio_next))+"   Далее")
	if deck.settings.radio<=0. or deck.settings.master<=0.: hints.append("Без звука")
	_hint = "      ·      ".join(hints)
	var factor := clampf(deck.settings.get("hud_scale",1.),.9,1.08)
	var touch: bool = DisplayServer.is_touchscreen_available() or deck.settings.get("touch",false)==true
	scale = Vector2.ONE*factor
	size = Vector2(WIDTH,48)
	# In the cabin keep the wheel and physical dash clear.
	place_for_camera(cockpit,touch)
	mouse_filter = MOUSE_FILTER_STOP if deck.can_tune() else MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	show()
	set_process(true)
	_process(0.)

func place_for_camera(inside: bool, touch: bool) -> void:
	cockpit = inside
	var x := 1870.-WIDTH*scale.x if inside and not touch else 960.-WIDTH*scale.x*.5
	if inside and not touch and deck and deck.settings.get("map_corner","auto")=="bottom_right" and deck.settings.get("map",true) and deck.settings.get("hud","full")!="minimal":
		x-=246.
	_rest = Vector2(x,(715. if touch else 980.)-30.*scale.y).round()
	position = _rest

func _notification(what: int) -> void:
	if what==NOTIFICATION_MOUSE_EXIT:
		_hover = -1
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not deck or not deck.can_tune(): return
	if event is InputEventMouseMotion:
		_hover = clampi(int(event.position.x/STEP),0,3)
		queue_redraw()
		_age = minf(_age,1.)
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		deck.select(clampi(int(event.position.x/STEP),0,3))
		present(deck)
		accept_event()

func _process(dt: float) -> void:
	_age += dt
	if _age>=LIFE or not is_instance_valid(deck) or not deck.driving:
		hide()
		set_process(false)
		return
	_wave += dt
	_mix = minf(1.,_mix+dt/.32)
	_needle = lerpf(_from,float(deck.station),1.-pow(1.-_mix,4.))
	var enter := smoothstep(0.,.26,_age)
	var leave := smoothstep(LIFE-.39,LIFE,_age)
	position = _rest+Vector2(0.,(1.-enter)*22.+leave*10.) if _motion else _rest
	modulate.a = (enter*(1.-leave)) if _motion else 1.
	if _motion or dt==0.: queue_redraw()

func _text(value: String, center: Vector2, face: Font, px: int, color: Color) -> void:
	var origin := (center-Vector2(face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,0)).round()
	draw_string_outline(face,origin+Vector2.DOWN,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,5,Color(SHADE,color.a*.64))
	draw_string(face,origin,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _stroke(a: Vector2,b: Vector2,width: float,color: Color) -> void:
	draw_line(a+Vector2.DOWN,b+Vector2.DOWN,Color(SHADE,color.a*.52),width+2.,true)
	draw_line(a,b,color,width,true)

func _draw() -> void:
	if not is_instance_valid(deck): return
	var ink: Color = TINT[deck.station]
	var genre: String = GENRES[deck.station]
	if deck.air: genre = "ОБЩИЙ ЭФИР" if genre.is_empty() else "ОБЩИЙ ЭФИР    /    "+genre
	if not genre.is_empty():
		var w := UI.font(750).get_string_size(genre,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		_text(genre,Vector2(299,-61),UI.font(750),16,ink)
		for j in 5:
			var h := 4.+absf(sin((_wave*5.7 if _motion else 0.)+j*1.14))*11.
			var pt := Vector2(266.-w*.5+j*5.,-67.)
			_stroke(pt-Vector2(0,h*.5),pt+Vector2(0,h*.5),3.,ink)
	var blend := smoothstep(.3,.88,_mix)
	var fade := smoothstep(0.,.45,_mix)
	if fade<1.: _text(_old,Vector2(280,-19-14*fade),UI.display_font(),37,Color(Color.WHITE,1.-fade))
	_text(_caption,Vector2(280,-19+15*(1.-blend)),UI.display_font(),37,Color(Color.WHITE,blend))
	var cursor := STEP*(_needle+.5)
	for j in 65:
		var x := j*WIDTH/64.
		var strength := maxf(0.,1.-absf(cursor-x)/52.)
		var h := (8. if j%4==0 else 4.)+strength*6.
		var mark := Color(1.,1.,1.,minf(.7,x/58.)*minf(1.,(WIDTH-x)/54.))
		_stroke(Vector2(x,5.-h*.5),Vector2(x,5.+h*.5),1.6,mark.lerp(ink,strength))
	_stroke(Vector2(cursor,-5),Vector2(cursor,15),3.5,ink)
	for i in NAMES.size():
		var active := maxf(0.,1.-absf(i-_needle))
		var color := Color(1.,1.,1.,1. if i==_hover else .8).lerp(TINT[i],active)
		_text(NAMES[i],Vector2(STEP*(i+.5),40),UI.font(820),20,color)
	if not _hint.is_empty(): _text(_hint,Vector2(280,76),UI.font(650),18,Color("f2f6fc"))
