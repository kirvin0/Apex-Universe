shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool detailed = true;
varying vec3 world_p;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = UV.x;
	float station = UV.y;
	float grain = detailed ? texture(grain_map, world_p.xz * 0.54).r : 0.28;
	float mottling = sin(world_p.x * 0.073) * sin(world_p.z * 0.067);
	vec3 concrete = vec3(0.225, 0.245, 0.245)
		* (0.985 + 0.018 * mottling + 0.17 * (grain - 0.28));

	// Large, staggered slabs read as a maintained port verge at driving speed.
	float panel_phase = mod(across, 2.15);
	float panel_joint = 1.0 - smoothstep(0.025, 0.060, min(panel_phase, 2.15 - panel_phase));
	float expansion_phase = mod(station + floor(across / 2.15) * 1.08, 9.0);
	float expansion_joint = 1.0 - smoothstep(0.035, 0.075, min(expansion_phase, 9.0 - expansion_phase));
	float joint = clamp(panel_joint * 0.075 + expansion_joint * 0.17, 0.0, 0.22);
	ALBEDO = concrete * (1.0 - joint);
	ROUGHNESS = 0.97;
	SPECULAR = 0.08;
}
