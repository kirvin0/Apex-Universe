shader_type canvas_item;
render_mode unshaded;

uniform int stage = -1;

void fragment() {
	vec3 ink = vec3(0.030, 0.057, 0.077);
	float alpha = 1.0;
	if (stage == 0) {
		float reading_area = 1.0 - smoothstep(0.16, 0.48, UV.x);
		float floor_fade = smoothstep(0.68, 0.99, UV.y);
		alpha = max(0.94 * reading_area, 0.37 * floor_fade);
	} else if (stage == 1) {
		float right = smoothstep(0.65, 0.84, UV.x);
		float top = 1.0 - smoothstep(0.12, 0.34, UV.y);
		alpha = max(0.94 * right, max(0.63 * top, 0.85 * smoothstep(0.68, 0.92, UV.y)));
	} else if (stage == 2) {
		float sides = smoothstep(0.17, 0.30, abs(UV.x - 0.50));
		float top = 1.0 - smoothstep(0.24, 0.41, UV.y);
		alpha = mix(0.12, 0.97, max(sides, max(top, smoothstep(0.50, 0.71, UV.y))));
	} else {
		float light = 1.0 - smoothstep(0.0, 0.95, distance(UV * vec2(0.84, 1.0), vec2(0.62, 0.10)));
		ink = mix(ink, vec3(0.10, 0.15, 0.18), light);
	}
	COLOR = vec4(ink, alpha);
}
