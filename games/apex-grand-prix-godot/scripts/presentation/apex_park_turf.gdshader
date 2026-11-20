shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 low_ground : source_color = vec3(0.102, 0.141, 0.081);
uniform vec3 grass : source_color = vec3(0.151, 0.224, 0.089);
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 field = world_position.xz;
	float aggregate = texture(turf_detail, field / 5.2).r;
	float pasture = texture(turf_detail, field / 375.0).r;
	float swept = sin(field.x * 0.017 + field.y * 0.073 + sin(field.x * 0.04));
	float crown = smoothstep(-25.0, -2.0, world_position.y);
	vec3 palette = mix(low_ground, grass, crown);
	float variation = (aggregate - 0.85) * 0.44 + (pasture - 0.83) * 1.32 + swept * 0.016;
	ALBEDO = palette * (1.0 + variation);
	// Legacy terrain ribbons can fold where their broad shoulders meet. Blend
	// their lighting toward the same upward normal as the adjoining meadow.
	vec3 ground_normal = normalize(world_normal);
	if (ground_normal.y < 0.0) {
		ground_normal = -ground_normal;
	}
	ground_normal = normalize(mix(vec3(0.0, 1.0, 0.0), ground_normal, 0.36));
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
