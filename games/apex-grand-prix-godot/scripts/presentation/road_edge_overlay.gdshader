shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
#include "res://scripts/presentation/road_edge_paint.gdshaderinc"

uniform float half_width = 7.4;

void fragment() {
	vec4 paint = road_edge(UV * 6.0, half_width);
	if (paint.a <= 0.0) {
		discard;
	}
	ALBEDO = paint.rgb;
	ROUGHNESS = 0.9;
	ALPHA = paint.a;
}
