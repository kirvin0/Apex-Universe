extends SceneTree
func _initialize() -> void:
	var font = load("res://assets/fonts/Inter.ttf")
	print("FONT: ",font.get_font_name()," axes=",font.get_supported_variation_list())
	var ui = load("res://scripts/presentation/ui.gd")
	print("FONT_WIDTHS: ",ui.font(500).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100)," / ",ui.font(750).get_string_size("Aurora S1",HORIZONTAL_ALIGNMENT_LEFT,-1,100))
	for value in ClassDB.class_get_integer_constant_list("Environment"):
		if "REFLECT" in value or "AMBIENT" in value or "TONE_MAPPER" in value:
			print(value," = ",ClassDB.class_get_integer_constant("Environment",value))
	quit()
