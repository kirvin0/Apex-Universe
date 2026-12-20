extends RefCounted

const FINISH = preload("res://scripts/presentation/race_photo.gdshader")

# The loading card is short-lived. Keep just the selected full-size still on it.
static func loading_background(card: Control, photo: Texture2D) -> void:
	if not photo: return
	var still := TextureRect.new()
	still.name = "VenuePhoto"
	still.texture = photo
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	still.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(still)
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("08101b87"),Color("08101b09"),Color("08101bd7"),Color("07101bfc")])
	gradient.offsets = PackedFloat32Array([0.0,0.37,0.78,1.0])
	var cover := GradientTexture2D.new()
	cover.gradient = gradient
	cover.fill_from = Vector2.ZERO
	cover.fill_to = Vector2.DOWN
	var shade := TextureRect.new()
	shade.texture = cover
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func atlas(track: String, car: String) -> Texture2D:
	var path := "res://assets/cars/showcase/%s/%s.webp" % [track,car]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func bind(picture: TextureRect, app, track: String, car: String = "") -> void:
	if car.is_empty(): car = app.selected_car
	var source := atlas(track,car)
	if not source: return
	# Let the standard cover/fit logic see just the 16:9 upper frame.
	var frame := AtlasTexture.new()
	frame.atlas = source
	frame.region = Rect2(Vector2.ZERO,source.get_size()*Vector2(1.0,0.5))
	picture.texture = frame
	var finish := ShaderMaterial.new()
	finish.shader = FINISH
	finish.set_shader_parameter("venue",source)
	finish.set_shader_parameter("swatch",app.paint_index(car))
	picture.material = finish
