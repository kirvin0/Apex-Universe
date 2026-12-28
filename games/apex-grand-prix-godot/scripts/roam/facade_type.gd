extends RefCounted
## Outside lettering only. All sizes on site drawings are the usable panel in metres.
const FACE: FontFile = preload("res://assets/fonts/Exo2-ExtraBold.ttf")
const TYPE_SIZE := 160
const CAP := .69 # cap height in em
const Profile = preload("res://scripts/presentation/render_profile.gd")

var standard := _style(9)
var spaced := _style(16)

static func _style(tracking: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FACE
	f.set_spacing(TextServer.SPACING_GLYPH, tracking)
	return f

func make(spec: Array) -> Label3D:
	var text: String = spec[2]
	var panel: Vector2 = spec[3]
	var font: FontVariation = spaced if text.length() <= 10 else standard
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TYPE_SIZE).x
	var cap_height := TYPE_SIZE * CAP
	# Leave headroom for Й/Ё and descenders. Do not distort wide Cyrillic letters.
	# Uppercase breve/diaeresis and Cyrillic tails reach beyond the cap line.
	var rise := .214 if "Й" in text or "Ё" in text else (.047 if "Ф" in text else 0.)
	var drop := .151 if "Д" in text or "Ц" in text or "Щ" in text else (.076 if "/" in text else 0.)
	var ink_height := TYPE_SIZE * (CAP + rise + drop)
	var scale := minf(panel.x * .87 / width, panel.y * .57 / cap_height)
	scale = minf(scale, panel.y * .70 / ink_height)
	var sign := Label3D.new()
	sign.text = text
	sign.font = font
	sign.font_size = TYPE_SIZE
	sign.pixel_size = scale
	sign.offset.y = font.get_ascent(TYPE_SIZE) - (font.get_height(TYPE_SIZE) + cap_height) * .5
	sign.offset.y += TYPE_SIZE * (drop - rise) * .5
	sign.modulate = Color("ebe9dd")
	sign.shaded = true
	sign.outline_size = 0
	sign.double_sided = false
	sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sign.position = spec[0]
	sign.rotation.y = spec[1]
	sign.visibility_range_end = 108.
	Profile.soften_scenery(sign)
	return sign
