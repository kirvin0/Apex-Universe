shader_type canvas_item;
uniform sampler2D venue : source_color, filter_linear_mipmap, repeat_disable;
#include "race_photo.gdshaderinc"

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// TextureRect handles cover cropping on an AtlasTexture of the top half.
	vec2 uv = UV * vec2(1.0, 2.0);
	float footprint = length(dFdx(UV) * vec2(textureSize(venue, 0)));
	float lod = clamp(log2(max(footprint, 1.0)), 0.0, 3.0);
	COLOR = vec4(race_photo(venue, uv, lod), 1.0) * tint;
}
