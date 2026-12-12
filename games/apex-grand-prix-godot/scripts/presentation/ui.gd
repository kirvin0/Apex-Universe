extends RefCounted

const WHITE = Color("f5f7fb")
const MUTED = Color("adbbcb")
const ACCENT = Color("c6fa48")
const GOLD = ACCENT
const INK = Color("0d1119")
const TILE = Color("202936")
const Glyph = preload("res://scripts/presentation/menu_glyph.gd")
const PANEL = Color("191f29f7")
const LINE = Color("46526699")
const RIBBON = preload("res://scripts/presentation/ribbon.gdshader")
static var font_cache: Dictionary = {}

class LockIcon extends Control:
	func _draw() -> void:
		var color := Color("8b939f")
		draw_arc(Vector2(10,9),5,PI,TAU,16,color,2,true)
		draw_rect(Rect2(3,9,14,12),color)
		draw_circle(Vector2(10,14),1.4,Color("17212e"))
		draw_line(Vector2(10,14),Vector2(10,18),Color("17212e"),2)

static func font(weight: int = 500) -> Font:
	if not font_cache.has(weight):
		var variation := FontVariation.new()
		variation.base_font = load("res://assets/fonts/Inter.ttf")
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):float(weight)}
		font_cache[weight] = variation
	return font_cache[weight]


static func display_font() -> Font:
	if not font_cache.has("display"):
		var face := FontVariation.new()
		face.base_font = load("res://assets/fonts/Inter.ttf")
		face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):805.0}
		face.variation_transform = Transform2D(Vector2(1,.15),Vector2.DOWN,Vector2.ZERO)
		face.set_spacing(TextServer.SPACING_GLYPH,-1)
		font_cache.display = face
	return font_cache.display

static func title(text: String, font_size: int) -> Label:
	var item := label(text,font_size)
	item.add_theme_font_override("font",display_font())
	return item

static func glyph(parent: Control, symbol: String, rect: Rect2, color: Color = WHITE) -> Control:
	var icon := Glyph.new()
	icon.symbol = symbol
	icon.ink = color
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return place(icon,parent,rect)

static func plate(parent: Control, rect: Rect2, fill: Color = PANEL, outline: Color = LINE, radius: int = 14) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",box(fill,outline,radius))
	place(panel,parent,rect)
	return panel

static func segment(item: Button, active: bool, strong: bool = false) -> void:
	var selected := ACCENT if strong else Color("313f348f")
	var ink := INK if strong else ACCENT
	var base := box(selected if active else Color("181f29dc"),ACCENT if active else LINE,9)
	var hover := box(ACCENT.lightened(.18) if active and strong else Color("2c3949"),ACCENT if active else Color("73849e"),9)
	var focus := box(Color.TRANSPARENT,WHITE,9,2)
	for face in [base,hover,focus]:
		face.content_margin_left = 7
		face.content_margin_right = 7
	item.add_theme_stylebox_override("normal",base)
	item.add_theme_stylebox_override("hover",hover)
	item.add_theme_stylebox_override("pressed",hover)
	item.add_theme_stylebox_override("focus",focus)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,ink if active else MUTED if state=="font_color" else WHITE)

static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = font(500)
	result.default_font_size = 21
	for kind in ["Label","Button","OptionButton","LineEdit","CheckBox","CheckButton","PopupMenu","ItemList"]:
		result.set_color("font_color",kind,WHITE)
	var surface := box(PANEL, LINE, 10)
	var hover := box(Color("2d3849"), Color("75879d"), 10)
	var focus := box(Color.TRANSPARENT,GOLD,9,2)
	for kind in ["Button","OptionButton","LineEdit"]:
		result.set_stylebox("normal",kind,surface)
		result.set_stylebox("hover",kind,hover)
		result.set_stylebox("pressed",kind,selected_box())
		result.set_stylebox("focus",kind,focus)
		result.set_stylebox("disabled",kind,box(Color("191f28"),Color("303846"),3))
		result.set_color("font_disabled_color",kind,Color("8b99a9"))
		result.set_color("font_focus_color",kind,WHITE)
		result.set_color("font_hover_color",kind,WHITE)
		result.set_color("font_pressed_color",kind,GOLD)
	for kind in ["PanelContainer","Panel","PopupPanel","PopupMenu","TabContainer","ItemList"]:
		result.set_stylebox("panel",kind,surface)
	var field := box(Color("0e141ed9"),LINE,5)
	result.set_stylebox("panel","PopupMenu",box(Color("181f29"),Color("424f62"),6))
	result.set_stylebox("normal","LineEdit",field)
	result.set_stylebox("read_only","LineEdit",box(Color("212832"),LINE,3))
	result.set_color("font_placeholder_color","LineEdit",MUTED)
	var separator := StyleBoxLine.new()
	separator.color = LINE
	separator.thickness = 1
	result.set_stylebox("separator","HSeparator",separator)
	for kind in ["TabContainer","TabBar"]:
		result.set_stylebox("tab_selected",kind,selected_box())
		result.set_stylebox("tab_unselected",kind,surface)
		result.set_stylebox("tab_hovered",kind,hover)
		result.set_color("font_selected_color",kind,GOLD)
		result.set_color("font_unselected_color",kind,MUTED)
	for kind in ["VScrollBar","HScrollBar"]:
		result.set_stylebox("scroll",kind,rail(Color("202937")))
		result.set_stylebox("grabber",kind,rail(Color("647689")))
		result.set_stylebox("grabber_highlight",kind,rail(MUTED))
		result.set_stylebox("grabber_pressed",kind,rail(GOLD))
	result.set_stylebox("panel","TooltipPanel",box(Color("1d2634"),LINE,9))
	result.set_color("font_color","TooltipLabel",WHITE)
	result.set_font_size("font_size","TooltipLabel",18)
	result.set_color("caret_color","LineEdit",GOLD)
	result.set_color("selection_color","LineEdit",Color("44576a"))
	result.set_constant("v_separation","PopupMenu",10)
	result.set_stylebox("hover","PopupMenu",hover)
	result.set_stylebox("background","ProgressBar",rail(Color("313c4b")))
	result.set_stylebox("fill","ProgressBar",rail(GOLD))
	result.set_stylebox("slider","HSlider",rail(Color("3a4558")))
	result.set_stylebox("grabber_area","HSlider",rail(GOLD))
	result.set_stylebox("grabber_area_highlight","HSlider",rail(GOLD.lightened(0.16)))
	return result

static func rail(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	style.content_margin_left = 3
	style.content_margin_right = 3
	return style

static func selected_box() -> StyleBoxFlat:
	var style := box(Color("354432df"),Color("607480"),3)
	style.border_color = GOLD
	style.set_border_width_all(0)
	style.border_width_bottom = 3
	return style

static func rule(parent: Node, rect: Rect2, color: Color = LINE) -> void:
	var line := ColorRect.new()
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(line,parent,rect)

static func box(color: Color, border: Color = Color(0,0,0,0), radius: int = 0, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

static func label(text: String, font_size: int = 22, color: Color = WHITE) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_font_override("font",font(750 if font_size>=30 else 500))
	item.add_theme_color_override("font_color", color)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return item

static func button(text: String, callback: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = text
	item.add_theme_font_override("font",font(620))
	item.custom_minimum_size.y = 44
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		item.add_theme_stylebox_override("normal", box(GOLD, GOLD, 9))
		item.add_theme_stylebox_override("hover", box(WHITE, WHITE, 9))
		item.add_theme_stylebox_override("pressed", box(Color("a4dc29"), Color("a4dc29"), 9))
		item.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, Color("f4ffce"), 9, 3))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			item.add_theme_color_override(state, Color("111703"))
	item.pressed.connect(callback)
	return item

static func slanted(item: Button, primary: bool = false) -> void:
	item.set_meta("ribbon_primary",primary)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,Color("111703") if primary else WHITE)
	if item.has_meta("ribbon_background"):
		item.queue_redraw()
		return
	var background := ColorRect.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.show_behind_parent = true
	var material := ShaderMaterial.new()
	material.shader = RIBBON
	background.material = material
	item.add_child(background)
	item.set_meta("ribbon_background",true)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var padding := StyleBoxEmpty.new()
	padding.content_margin_left = 17
	padding.content_margin_right = 17
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		item.add_theme_stylebox_override(state,padding)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = GOLD
	focus.border_width_bottom = 2
	item.add_theme_stylebox_override("focus",focus)
	item.draw.connect(func():
		var mode := item.get_draw_mode()
		material.set_shader_parameter("extent",background.size.max(Vector2.ONE))
		material.set_shader_parameter("filled",bool(item.get_meta("ribbon_primary")) and not item.disabled)
		material.set_shader_parameter("opacity",0.52 if item.disabled else 1.0)
		material.set_shader_parameter("emphasis",1.0 if mode in [BaseButton.DRAW_HOVER,BaseButton.DRAW_PRESSED,BaseButton.DRAW_HOVER_PRESSED] else 0.0)
	)

static func place(node: Control, parent: Node, rect: Rect2) -> Control:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size
	return node

static func column(parent: Node, separation: int = 16) -> VBoxContainer:
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", separation)
	parent.add_child(item)
	return item

static func row(parent: Node, separation: int = 14) -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", separation)
	parent.add_child(item)
	return item

static func penalty_seconds(milliseconds: int) -> String:
	if milliseconds % 1000 == 0:
		return str(roundi(milliseconds/1000.0))
	return String.num(milliseconds/1000.0,3).replace(".",",")

static func drift_progress(seconds: float, required: float) -> String:
	# Flooring keeps a near miss (17.99 s) from looking like a completed goal.
	var measured := ("%.1f" % (floorf(maxf(seconds,0.0)*10.0)/10.0)).replace(".",",")
	return "%s / %s с" % [measured,penalty_seconds(roundi(required*1000.0))]

static func pilot_level_hint(progress: Dictionary, xp: float) -> String:
	if int(progress.level) >= NativeCareer.MAX_PILOT_LEVEL:
		return "Макс. уровень"
	return "До ур. %d: %d XP" % [int(progress.level)+1,maxi(0,ceili(float(progress.next)-xp))]

static func pilot_level_fraction(progress: Dictionary) -> float:
	return 1.0 if int(progress.level) >= NativeCareer.MAX_PILOT_LEVEL else clampf(float(progress.progress),0.0,1.0)

static func format_time(milliseconds: float) -> String:
	if milliseconds <= 0 or not is_finite(milliseconds):
		return "—"
	var total := int(round(milliseconds))
	return "%d:%02d.%03d" % [total / 60000, (total / 1000) % 60, total % 1000]

static func money(amount: float) -> String:
	var source := str(int(round(amount)))
	var result := ""
	for i in source.length():
		if i > 0 and (source.length() - i) % 3 == 0:
			result += " "
		result += source[i]
	return result + " CR"
