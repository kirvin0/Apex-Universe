shader_type spatial;
render_mode cull_disabled, unshaded;

uniform vec4 dry_earth : source_color = vec4(0.52, 0.46, 0.36, 1.0);
uniform vec4 short_scrub : source_color = vec4(0.43, 0.46, 0.34, 1.0);
uniform vec4 chalk : source_color = vec4(0.55, 0.56, 0.50, 1.0);
uniform bool fine_gravel = false;
varying vec3 world_position;
varying vec3 terrain_normal;

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_normal = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec2 p = world_position.xz;
	float sweep = sin(p.x * 0.038 + p.y * 0.081 + sin(p.y * 0.021));
	float mottling = sin(p.x * 0.012 - p.y * 0.017) * sin(p.y * 0.042);
	float seed = smoothstep(-0.49, 0.58, mottling + sweep * 0.26);
	vec3 ground = mix(dry_earth.rgb, short_scrub.rgb, seed);
	float bedrock = smoothstep(5.0, 60.0, world_position.y + 9.0 * sin(p.x * 0.015 - p.y * 0.008));
	ground = mix(ground, chalk.rgb, bedrock * 0.74);
	ground *= 0.96 + 0.07 * sin(p.x * 0.044 + p.y * 0.056 + world_position.y * 0.15);
	if (fine_gravel) {
		vec2 grain = p * 3.9;
		float fade = 1.0 - smoothstep(0.24, 1.1, max(fwidth(grain.x), fwidth(grain.y)));
		ground *= 1.0 + (variation(floor(grain)) - 0.5) * 0.20 * fade;
	}
	float lit = 0.75 + 0.25 * max(0.0, dot(normalize(terrain_normal), normalize(vec3(-0.15, 0.91, 0.39))));
	ALBEDO = ground * lit;
}
