shader_type spatial;
render_mode cull_disabled, fog_disabled;

uniform vec3 haze_tint : source_color = vec3(0.39, 0.51, 0.65);
uniform float haze_density = 0.00018;

varying float horizon_depth;

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	horizon_depth = length(world_position.xz);
}

void fragment() {
	float haze = clamp(1.0 - exp(-haze_density * horizon_depth), 0.0, 0.42);
	ALBEDO = mix(COLOR.rgb, haze_tint, haze);
	ROUGHNESS = 1.0;
}
