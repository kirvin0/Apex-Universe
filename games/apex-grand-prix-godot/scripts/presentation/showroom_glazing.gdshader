shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D venue : source_color, filter_linear_mipmap;

void fragment() {
	vec2 uv = mix(vec2(0.025, 0.04), vec2(0.94, 0.66), UV);
	vec3 scene = textureLod(venue, uv, 2.3).rgb;
	float luminance = dot(scene, vec3(0.21, 0.71, 0.08));
	scene = mix(scene, vec3(luminance), 0.46);
	float darken = mix(0.48, 0.83, 1.0 - UV.y);
	ALBEDO = scene * vec3(0.72, 0.91, 1.08) * darken + vec3(0.018, 0.035, 0.061);
}
