shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://scripts/presentation/vehicle_reflection.gdshaderinc"

uniform vec4 paint_color : source_color = vec4(1.0);
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_base_map = false;
uniform bool detailed = true;
varying vec3 light_position_world;

void vertex() {
	light_position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	NORMAL = n;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float coat = .085 + .60 * edge * edge * edge;
	vec3 base = paint_color.rgb;
	if (has_base_map) { base *= texture(base_map, UV).rgb; }
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	vec3 radiance = reflected_venue(ray, light_position_world, detailed ? 1.15 : 2.8);
	ALBEDO = base * (1.0 - coat);
	METALLIC = .34;
	ROUGHNESS = detailed ? .235 : .30;
	SPECULAR = .47;
	EMISSION = radiance * (coat + base * .16);
}
