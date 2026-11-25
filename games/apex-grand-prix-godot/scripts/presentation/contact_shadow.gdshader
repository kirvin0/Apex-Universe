shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

void fragment() {
	vec2 offset = abs(UV * 2.0 - 1.0);
	vec2 squared = offset * offset;
	float footprint = dot(squared, squared);
	ALBEDO = vec3(0.006, 0.009, 0.014);
	ALPHA = (1.0 - smoothstep(0.24, 1.25, footprint)) * 0.61;
}
