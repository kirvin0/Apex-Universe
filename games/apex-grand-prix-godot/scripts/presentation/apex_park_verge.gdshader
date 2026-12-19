shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, specular_disabled;

uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_strength = 1.0;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The source verge UVs encode distance from the road centre in metres.
	// The two verge meshes use mirrored ranges, so the absolute value keeps
	// their edge treatment identical without modifying either mesh.
	float lateral = abs(UV.x * 11.0 - 12.6);
	vec2 ground = world_position.xz;
	vec2 broad_uv = vec2(dot(ground, vec2(.071,.041)), dot(ground, vec2(-.041,.071))) + vec2(.37,.14);
	vec2 patch_uv = vec2(dot(ground, vec2(.21,-.13)), dot(ground, vec2(.13,.21))) + vec2(.09,.62);
	float broad = clamp((texture(turf_detail, broad_uv).r - .76) * 4.7, 0.0, 1.0);
	float patch = clamp((texture(turf_detail, patch_uv).r - .77) * 4.8, 0.0, 1.0);
	float fine = clamp((texture(turf_detail, ground * 1.05).r - .77) * 4.8, 0.0, 1.0);
	float field = broad * 0.58 + patch * 0.32 + fine * 0.10;

	// Keep every surface tone in the grass palette; wear is pressed greenery,
	// so the shoulder never reads as bare earth or sand.
	vec3 grass = mix(vec3(0.103, 0.169, 0.062), vec3(0.181, 0.247, 0.101), broad);
	float pressed = smoothstep(0.39, 0.73, broad * 0.63 + patch * 0.37);
	grass = mix(grass, grass * vec3(0.78, 0.88, 0.76), pressed * 0.29);
	float fine_tone = (fine - 0.5) * 0.11 * detail_strength;
	grass *= 1.0 + fine_tone;
	grass *= 1.0 + (field - 0.5) * 0.12 * detail_strength;

	// Fade under the unchanged kerb edge with a dark green seam.
	float grass_edge = smoothstep(8.86, 9.15, lateral);
	grass = mix(vec3(0.078, 0.128, 0.047), grass, grass_edge);
	ALBEDO = art_to_scene(grass);
	ROUGHNESS = 1.0;
}
