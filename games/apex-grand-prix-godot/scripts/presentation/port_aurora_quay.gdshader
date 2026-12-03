shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform bool fine_grain = false;
uniform vec4 concrete : source_color = vec4(0.52, 0.53, 0.51, 1.0);
uniform vec4 patch : source_color = vec4(0.40, 0.44, 0.44, 1.0);
varying vec2 world_xz;
varying vec3 world_normal;
varying float quay_height;

float cell_noise(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	quay_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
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
	// The loading quay, east stack yard, fuel apron and customs end have
	// slightly different slab ages and pigments, without painted race cues.
	float dock = smoothstep(128.0, 248.0, world_xz.y);
	float yard = smoothstep(280.0, 425.0, world_xz.x) * (1.0 - dock);
	float fuel = (1.0 - smoothstep(-225.0, -135.0, world_xz.y)) * (1.0 - yard);
	tone *= mix(vec3(0.86, 0.91, 0.96), vec3(1.03, 1.00, 0.93), dock);
	tone = mix(tone, tone * vec3(1.14, 0.94, 0.78), yard * 0.74);
	tone = mix(tone, tone * vec3(0.76, 0.91, 0.94), fuel * 0.78);
	// Lower wall darkening reads as tidal staining, not a second plane.
	float vertical = 1.0 - abs(normalize(world_normal).y);
	float tide = 1.0 - smoothstep(-1.6, 0.8, quay_height);
	tone = mix(tone, tone * vec3(0.68, 0.82, 0.81), vertical * tide * 0.53);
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
