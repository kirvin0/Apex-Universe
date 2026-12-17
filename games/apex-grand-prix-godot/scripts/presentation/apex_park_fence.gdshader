shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

void fragment() {
	// The export uses a repeat every 1.5 m of rail and one repeat up the panel.
	vec2 rail = UV * vec2(13.0, 23.4);
	vec2 wire = vec2(rail.x + rail.y, rail.x - rail.y);
	vec2 thickness = abs(fract(wire) - 0.5);
	vec2 footprint = fwidth(wire);
	vec2 antialias = clamp(footprint * 0.50, vec2(0.015), vec2(0.19));
	vec2 coverage = 1.0 - smoothstep(vec2(0.031) - antialias, vec2(0.045) + antialias, thickness);
	float braid = max(coverage.x, coverage.y);
	float visibility = 1.0 - smoothstep(0.15, 0.47, max(footprint.x, footprint.y));
	if (braid * visibility < 0.02) {
		discard;
	}
	ALBEDO = mix(vec3(0.19, 0.22, 0.23), vec3(0.39, 0.42, 0.43), coverage.x * 0.40 + coverage.y * 0.16);
	// The crossing wire catches a narrower highlight.
	ROUGHNESS = .69 - .13 * coverage.x;
	METALLIC = .26;
	ALPHA = braid * visibility * 0.73;
}
