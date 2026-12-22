extends RefCounted

# Studio paper, actions and text. White and muted stay available for photography and HUD.
const TEXT = Color("171a20")
const SECONDARY = Color("474d57")
const PRIMARY = Color("143ecb")
const ON_PRIMARY = Color.WHITE
const TILE = Color("ced1d6")
# Cool porcelain with lower peak luminance than the studio spotlights.
const PANEL = Color("e7e7e7")
const CANVAS = Color("d9dade")
const HOVER = Color("d5dbe6")
const LINE = Color("b4b8c2")
const SHEET = Color("ececea")
const WHITE = Color("f5f7fb")
const MUTED = Color("adbbcb")
const ACCENT = Color("85c8ff")
const GOLD = ACCENT
const Glyph = preload("res://scripts/presentation/menu_glyph.gd")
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
		face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):880.0}
		face.variation_transform = Transform2D(Vector2(1,.205),Vector2.DOWN,Vector2.ZERO)
		face.set_spacing(TextServer.SPACING_GLYPH,-1)
		font_cache.display = face
	return font_cache.display

static func title(text: String, font_size: int) -> Label:
	var item := label(text,font_size)
	item.add_theme_font_override("font",display_font())
	return item

static func glyph(parent: Control, symbol: String, rect: Rect2, color: Color = TEXT) -> Control:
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
	item.set_meta("menu_cue","page")
	var selected := PRIMARY if strong else Color("d4dff8")
	var ink := ON_PRIMARY if strong else PRIMARY
	var base := box(selected if active else PANEL,PRIMARY if active else LINE,9)
	var hover := box(PRIMARY.lightened(.18) if active and strong else HOVER,PRIMARY if active else Color("73849e"),9)
	var focus := box(Color.TRANSPARENT,TEXT,9,2)
	for face in [base,hover,focus]:
		face.content_margin_left = 7
		face.content_margin_right = 7
	item.add_theme_stylebox_override("normal",base)
	item.add_theme_stylebox_override("hover",hover)
	item.add_theme_stylebox_override("pressed",hover)
	item.add_theme_stylebox_override("focus",focus)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,ink if active else SECONDARY if state=="font_color" else TEXT)

# A single set of native-size icons for all screens, including pause and network dialogs.
static var _icons: Dictionary = {}

static func _icon(key: String, width: int, height: int, vector: String) -> Texture2D:
	if not _icons.has(key):
		var image:=Image.new()
		var markup:='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">%s</svg>'%[width,height,vector]
		if image.load_svg_from_string(markup,2.)!=OK:return null
		image.resize(width,height,Image.INTERPOLATE_LANCZOS)
		_icons[key]=ImageTexture.create_from_image(image)
	return _icons[key]

static func _inputs(result: Theme) -> void:
	for state in ["checked","unchecked","checked_disabled","unchecked_disabled"]:
		var active:bool=state.begins_with("checked")
		var base:="9098a7" if state.ends_with("disabled") else "143ecb" if active else "657288"
		var track:='<rect width="48" height="26" rx="13" fill="#%s"/><circle cx="%d" cy="13" r="10" fill="#fafbfd"/>'%[base,35 if active else 13]
		var mark:='<rect x="2" y="2" width="20" height="20" rx="5" stroke="#%s" stroke-width="2" fill="#%s"/>'%[base,base if active else "f4f6fb"]
		if active:mark+='<path d="M7 12l3.5 4 7-8" stroke="white" fill="none" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>'
		result.set_icon(state,"CheckButton",_icon("switch_"+state,48,26,track))
		result.set_icon(state,"CheckBox",_icon("box_"+state,24,24,mark))
	for kind in ["CheckButton","CheckBox"]:
		result.set_constant("h_separation",kind,10)
		for state in ["normal","pressed","hover","hover_pressed","disabled","focus"]:
			result.set_color("icon_"+state+"_color",kind,Color.WHITE)
			result.set_stylebox(state,kind,box(HOVER if state.begins_with("hover") else Color.TRANSPARENT,PRIMARY if state=="focus" else Color.TRANSPARENT,8,2 if state=="focus" else 0))
	result.set_icon("arrow","OptionButton",_icon("arrow",18,16,'<path d="M3 5l6 6 6-6" fill="none" stroke="#344664" stroke-linejoin="round" stroke-linecap="round" stroke-width="2.1"/>'))
	result.set_constant("arrow_margin","OptionButton",12)
	result.set_constant("modulate_arrow","OptionButton",0)
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		var edge:="8492a8" if state=="grabber_disabled" else "0e2dac" if state=="grabber_highlight" else "143ecb"
		var dot:='<circle cx="11" cy="11" r="9" stroke="#%s" stroke-width="3" fill="#fafbff"/>'%edge
		result.set_icon(state,"HSlider",_icon(state,22,22,dot))
	result.set_stylebox("focus","HSlider",box(Color.TRANSPARENT,PRIMARY,8,2))

static func raised(fill: Color = SHEET, edge: Color = LINE, radius: int = 11) -> StyleBoxFlat:
	var style := box(fill,edge,radius)
	style.shadow_color = Color("192c510f")
	style.shadow_offset = Vector2(0,2)
	style.shadow_size = 3
	return style

static func reveal(node: Control, reduced: bool, offset := Vector2.ZERO) -> void:
	if not node.is_inside_tree():return
	if node.has_meta("menu_reveal"):
		var previous:Tween=node.get_meta("menu_reveal")
		if previous.is_valid():previous.kill()
		node.modulate.a=1.
	if reduced:return
	var transition:=node.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta("menu_reveal",transition)
	transition.tween_property(node,"modulate:a",1.,.20).from(.32)
	if offset!=Vector2.ZERO:
		transition.tween_property(node,"position",node.position,.24).from(node.position+offset)

static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = font(500)
	result.default_font_size = 21
	for kind in ["Label","Button","OptionButton","LineEdit","CheckBox","CheckButton","PopupMenu","ItemList"]:
		result.set_color("font_color",kind,TEXT)
	var surface := raised()
	var hover := raised(Color("e4eafb"),Color("738ddf"))
	var focus := box(Color.TRANSPARENT,PRIMARY,9,2)
	for kind in ["Button","OptionButton","LineEdit"]:
		result.set_stylebox("normal",kind,surface)
		result.set_stylebox("hover",kind,hover)
		result.set_stylebox("pressed",kind,box(Color("cfddfa"),Color("738ddf"),10))
		result.set_stylebox("hover_pressed",kind,box(Color("d9e3fa"),PRIMARY,10))
		result.set_color("font_hover_pressed_color",kind,PRIMARY)
		result.set_stylebox("focus",kind,focus)
		result.set_stylebox("disabled",kind,box(Color("d4d8df"),Color("c8cdd8"),10))
		result.set_color("font_disabled_color",kind,Color("485260"))
		result.set_color("font_focus_color",kind,TEXT)
		result.set_color("font_hover_color",kind,TEXT)
		result.set_color("font_pressed_color",kind,PRIMARY)
	for kind in ["PanelContainer","Panel","PopupPanel","PopupMenu","TabContainer","ItemList"]:
		result.set_stylebox("panel",kind,surface)
	var field := box(Color("f0f2f6"),Color("a0a9ba"),10)
	result.set_stylebox("panel","PopupMenu",box(SHEET,LINE,10))
	result.set_stylebox("normal","LineEdit",field)
	result.set_stylebox("read_only","LineEdit",box(HOVER,LINE,10))
	result.set_color("font_placeholder_color","LineEdit",SECONDARY)
	var separator := StyleBoxLine.new()
	separator.color = LINE
	separator.thickness = 1
	result.set_stylebox("separator","HSeparator",separator)
	for kind in ["TabContainer","TabBar"]:
		result.set_stylebox("tab_selected",kind,selected_box())
		result.set_stylebox("tab_unselected",kind,surface)
		result.set_stylebox("tab_hovered",kind,hover)
		result.set_color("font_selected_color",kind,PRIMARY)
		result.set_color("font_unselected_color",kind,SECONDARY)
	for kind in ["VScrollBar","HScrollBar"]:
		result.set_stylebox("scroll",kind,rail(HOVER))
		result.set_stylebox("grabber",kind,rail(Color("647689")))
		result.set_stylebox("grabber_highlight",kind,rail(SECONDARY))
		result.set_stylebox("grabber_pressed",kind,rail(PRIMARY))
	result.set_stylebox("panel","TooltipPanel",raised(SHEET,LINE,10))
	result.set_color("font_color","TooltipLabel",TEXT)
	result.set_font_size("font_size","TooltipLabel",18)
	result.set_color("icon_normal_color","OptionButton",TEXT)
	result.set_color("icon_hover_color","OptionButton",PRIMARY)
	result.set_color("font_hover_color","PopupMenu",PRIMARY)
	result.set_color("font_disabled_color","PopupMenu",SECONDARY)
	for kind in ["CheckBox","CheckButton"]:
		for state in ["font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
			result.set_color(state,kind,PRIMARY)
		result.set_color("icon_normal_color",kind,SECONDARY)
		result.set_color("icon_pressed_color",kind,PRIMARY)
	result.set_color("caret_color","LineEdit",PRIMARY)
	result.set_color("selection_color","LineEdit",Color("c4d5ff"))
	result.set_color("font_selected_color","LineEdit",TEXT)
	result.set_constant("v_separation","PopupMenu",13)
	result.set_stylebox("hover","PopupMenu",hover)
	result.set_stylebox("background","ProgressBar",rail(Color("dce1ea")))
	result.set_stylebox("fill","ProgressBar",rail(PRIMARY))
	result.set_stylebox("slider","HSlider",rail(Color("dce1ea")))
	result.set_stylebox("grabber_area","HSlider",rail(PRIMARY))
	result.set_stylebox("grabber_area_highlight","HSlider",rail(PRIMARY.lightened(0.16)))
	_inputs(result)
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
	var style := box(Color("d4dff8"),Color("607480"),3)
	style.border_color = PRIMARY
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

static func label(text: String, font_size: int = 22, color: Color = TEXT) -> Label:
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
		item.set_meta("menu_cue","accept")
		item.add_theme_stylebox_override("normal", raised(PRIMARY, PRIMARY, 10))
		item.add_theme_stylebox_override("hover", box(PRIMARY.darkened(.13), PRIMARY.darkened(.13), 9))
		item.add_theme_stylebox_override("pressed", box(PRIMARY.darkened(.2), PRIMARY.darkened(.2), 9))
		item.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, Color("9ab7ff"), 10, 3))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			item.add_theme_color_override(state, ON_PRIMARY)
	item.pressed.connect(callback)
	return item

static func slanted(item: Button, primary: bool = false) -> void:
	item.set_meta("ribbon_primary",primary)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		item.add_theme_color_override(state,ON_PRIMARY if primary else TEXT)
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
	padding.content_margin_left = 34 if item.alignment == HORIZONTAL_ALIGNMENT_LEFT else 17
	padding.content_margin_right = 17
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		item.add_theme_stylebox_override(state,padding)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = TEXT
	focus.border_width_bottom = 3
	item.add_theme_stylebox_override("focus",focus)
	item.draw.connect(func():
		var emphasis := float(item.get_meta("studio_emphasis",0.))
		material.set_shader_parameter("extent",background.size.max(Vector2.ONE))
		material.set_shader_parameter("filled",bool(item.get_meta("ribbon_primary")) and not item.disabled)
		material.set_shader_parameter("opacity",0.52 if item.disabled else 1.0)
		material.set_shader_parameter("emphasis",0. if item.disabled else emphasis)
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

# Flat action rows and underlined tabs share the same focus treatment on all pages.
static func row_action(item:Button,icon:String,selected:bool=false,height:int=60) -> void:
	item.alignment=HORIZONTAL_ALIGNMENT_LEFT
	item.custom_minimum_size.y=height
	item.add_theme_font_size_override("font_size",22)
	for state in ["normal","hover","pressed","focus"]:
		var fill:=Color("e9eeff") if selected else Color.TRANSPARENT
		if state in ["hover","pressed"]:fill=Color("d5e0fa") if state=="pressed" else Color("e5ebfa")
		var face:=box(fill,PRIMARY if selected else Color.TRANSPARENT,10,0)
		if selected:face.border_width_left=4
		if state=="focus":
			face=box(Color.TRANSPARENT,PRIMARY,8,2)
			face.draw_center=false
		face.content_margin_left=62 if icon!="" else 18
		face.content_margin_right=12
		item.add_theme_stylebox_override(state,face)
		item.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",PRIMARY if selected or state!="normal" else TEXT)
	if not icon.is_empty():glyph(item,icon,Rect2(17,(height-28)*.5,28,28),PRIMARY if selected else TEXT)

static func tab(item:Button,active:bool,points:int=21) -> void:
	item.set_meta("menu_cue","page")
	item.add_theme_font_size_override("font_size",points)
	item.add_theme_font_override("font",font(690 if active else 535))
	for state in ["normal","hover","pressed","focus"]:
		var face:=box(Color("ecf0ff") if state in ["hover","pressed"] else Color.TRANSPARENT,PRIMARY if active else LINE,0,0)
		face.border_width_bottom=4 if active else 1
		face.content_margin_left=6
		face.content_margin_right=6
		if state=="focus":face=box(Color.TRANSPARENT,PRIMARY,6,2)
		item.add_theme_stylebox_override(state,face)
		item.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",PRIMARY if active or state!="normal" else SECONDARY)

# Interior pages use the same type scale and spacing in containers as in the studio.
static func sheet(parent: Node, gap := 12, margin := 22, fill := PANEL) -> VBoxContainer:
	var panel := PanelContainer.new()
	var face := raised(fill,Color("ffffff55"),15)
	face.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel",face)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return column(panel,gap)

static func line_of(parent: Node, value: String, points := 20, color := TEXT, weight := 540) -> Label:
	var item := label(value,points,color)
	item.add_theme_font_override("font",font(weight))
	item.clip_text = true
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item.tooltip_text = value
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(item)
	return item

static func explanation(parent: Node, value: String, points := 19, ink := SECONDARY) -> Label:
	var item := label(value,points,ink)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item

static func level_bar(parent: Node, fraction: float, ink := PRIMARY, height := 6) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.step = 0.001
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background",rail(LINE))
	bar.add_theme_stylebox_override("fill",rail(ink))
	bar.value = clampf(fraction,0.,1.)
	parent.add_child(bar)
	return bar

static func stat(parent: Node, title_text: String, value: String, points := 28) -> Label:
	var stack := column(parent,3)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line_of(stack,title_text,17,SECONDARY)
	return line_of(stack,value,points,TEXT,695)

static func action(parent: Node, id: String, caption: String, handler: Callable, strong := false, height := 52) -> Button:
	var btn := button(caption,handler,strong)
	btn.name = id
	btn.custom_minimum_size.y = height
	btn.add_theme_font_size_override("font_size",19)
	parent.add_child(btn)
	return btn
