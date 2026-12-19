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

	// Three scales from one shared map make quiet olive variation, pressed
	// patches and a few soft-edged soil flecks without new textures or nodes.
	vec3 grass = mix(vec3(0.105, 0.167, 0.064), vec3(0.178, 0.231, 0.097), broad);
	float pressed = smoothstep(0.39, 0.73, broad * 0.63 + patch * 0.37);
	grass = mix(grass, grass * vec3(0.79, 0.87, 0.77), pressed * 0.29);
	float fine_tone = (fine - 0.5) * 0.11 * detail_strength;
	grass *= 1.0 + fine_tone;
	float soil_patches = smoothstep(0.57, 0.70, field) * 0.44;
	float inner_wear = (1.0 - smoothstep(9.03, 9.55, lateral)) * 0.075;
	float outer_wear = smoothstep(11.92, 12.58, lateral) * 0.095;
	float soil = clamp(soil_patches + inner_wear + outer_wear, 0.0, 0.30);
	vec3 earth = mix(vec3(0.235, 0.202, 0.143), vec3(0.302, 0.258, 0.187), patch);
	grass = mix(grass, earth, soil);
	grass *= 1.0 + (field - 0.5) * 0.12 * detail_strength;

	// Fade under the unchanged kerb edge and soften the worn shoulder seam.
	float grass_edge = smoothstep(8.86, 9.15, lateral);
	grass = mix(vec3(0.16, 0.145, 0.112), grass, grass_edge);
	ALBEDO = art_to_scene(grass);
	ROUGHNESS = 1.0;
}
