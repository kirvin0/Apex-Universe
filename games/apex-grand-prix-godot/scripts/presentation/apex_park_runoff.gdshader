shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 ground = world_position.xz;
	vec2 broad_uv = vec2(dot(ground, vec2(.071, .041)), dot(ground, vec2(-.041, .071))) + vec2(.37, .14);
	vec2 patch_uv = vec2(dot(ground, vec2(.21, -.13)), dot(ground, vec2(.13, .21))) + vec2(.09, .62);
	float broad = texture(turf_detail, broad_uv).r;
	float patch = texture(turf_detail, patch_uv).r;
	float fine = texture(turf_detail, ground * 1.05).r;
	vec3 grass = mix(vec3(.105, .166, .062), vec3(.187, .247, .105), broad);
	float pressed = smoothstep(.39, .73, broad * .63 + patch * .37);
	grass = mix(grass, grass * vec3(.79, .88, .75), pressed * .27);
	grass *= 1.0 + (fine - .5) * .075;
	grass *= 1.0 + (patch - .5) * .055;
	ALBEDO = grass;
	ROUGHNESS = 1.0;
}
