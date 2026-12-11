shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

// The ribbon follows the road in world metres. Slight breaks in the deposit
// follow both the contact patch and the aggregate underneath it.
varying vec2 road_position;
float hash_2d(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise_2d(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_2d(cell), hash_2d(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_2d(cell + vec2(0.0, 1.0)), hash_2d(cell + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	road_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float patch = noise_2d(vec2(UV.x * 4.1, UV.y * 1.7));
	float streak = noise_2d(vec2(UV.x * 15.0, UV.y * 0.9));
	float grain = noise_2d(road_position * 46.0);
	float resolved = 1.0 - smoothstep(0.35, 1.5, max(fwidth(road_position.x), fwidth(road_position.y)) * 46.0);
	grain = mix(0.5, grain, resolved);
	float edge = min(UV.x, 1.0 - UV.x) + 0.10 * (patch - 0.5);
	float shoulder = smoothstep(0.012, 0.19, edge);
	float coverage = smoothstep(0.14, 0.76, 0.48 * streak + 0.30 * patch + 0.22 * grain + COLOR.a * 0.25);
	ALBEDO = vec3(0.022, 0.023, 0.024);
	ROUGHNESS = 0.96;
	ALPHA = COLOR.a * shoulder * coverage;
}
