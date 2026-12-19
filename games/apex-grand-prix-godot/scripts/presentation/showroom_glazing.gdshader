shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode unshaded, cull_disabled;

uniform sampler2D venue : source_color, filter_linear_mipmap, repeat_disable, hint_default_black;
#include "race_photo.gdshaderinc"

void fragment() {
	// The long window faces away from the studio. The monitor faces inwards
	// and takes a narrower crop of the same photograph, without stretching it.
	vec2 uv = FRONT_FACING ? vec2(0.5 + (UV.x - 0.5) * 0.902, UV.y)
		: vec2(1.0 - UV.x, 0.267 + UV.y * 0.494);
	vec3 scene = race_photo(venue, uv, FRONT_FACING ? 2.0 : 0.65);
	float luminance = dot(scene, vec3(0.21, 0.71, 0.08));
	scene = mix(scene, vec3(luminance), 0.17);
	float darken = mix(0.58, 0.86, 1.0 - UV.y);
	ALBEDO = scene * art_to_scene(vec3(0.92, 0.97, 1.02)*darken) + art_to_scene(vec3(0.018, 0.035, 0.061));
}
