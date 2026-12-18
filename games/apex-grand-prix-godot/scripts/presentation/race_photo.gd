extends RefCounted

const FINISH = preload("res://scripts/presentation/race_photo.gdshader")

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
