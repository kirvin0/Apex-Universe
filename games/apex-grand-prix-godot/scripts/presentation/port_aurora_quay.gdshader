shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform bool fine_grain = false;
uniform vec4 concrete : source_color = vec4(0.52, 0.53, 0.51, 1.0);
uniform vec4 patch : source_color = vec4(0.40, 0.44, 0.44, 1.0);
varying vec2 world_xz;

float cell_noise(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 slab = world_xz / vec2(10.0, 8.0);
	slab.x += floor(slab.y) * 0.5;
	vec2 joint = abs(fract(slab) - 0.5);
	vec2 edge = 0.5 - joint;
	vec2 aa = max(fwidth(slab), vec2(0.001));
	vec2 seal = 1.0 - smoothstep(vec2(0.004), vec2(0.009) + aa, edge);
	float joint_strength = max(seal.x, seal.y) * (1.0 - smoothstep(0.018, 0.09, max(aa.x, aa.y)));
	vec3 tone = mix(concrete.rgb, patch.rgb, cell_noise(floor(slab)) * 0.6);
	tone *= 0.94 + 0.06 * sin(world_xz.x * 0.082 + sin(world_xz.y * 0.23));
	if (fine_grain) {
		vec2 grain = world_xz * 11.0;
		float grain_fade = 1.0 - smoothstep(0.15, 0.85, max(fwidth(grain.x), fwidth(grain.y)));
		tone *= 1.0 + (cell_noise(floor(grain)) - 0.5) * 0.12 * grain_fade;
	}
	ALBEDO = tone * (1.0 - joint_strength * 0.22);
	ROUGHNESS = 0.91;
	SPECULAR = 0.19;
}
