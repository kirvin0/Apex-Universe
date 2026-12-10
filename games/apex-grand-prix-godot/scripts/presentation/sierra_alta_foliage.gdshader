shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform float wind_rate = 0.74;
uniform float wind_strength = 0.085;
varying vec3 foliage_color;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float height_weight = smoothstep(0.45, 10.5, VERTEX.y);
	float phase = TIME * wind_rate + world_origin.x * 0.097 + world_origin.z * 0.071 + VERTEX.y * 0.24;
	float gust = sin(phase) * 0.74 + sin(phase * 0.57 + 1.8) * 0.26;
	VERTEX.x += gust * wind_strength * height_weight;
	VERTEX.z += cos(phase * 0.83) * wind_strength * 0.33 * height_weight;
	foliage_color = COLOR.rgb;
}

void fragment() {
	float light_variation = 0.97 + 0.035 * sin(VERTEX.y * 1.73 + VERTEX.x * 0.91);
	ALBEDO = foliage_color * light_variation;
	ROUGHNESS = 0.91;
}
