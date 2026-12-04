shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool detailed = true;
varying vec3 world_p;
varying vec3 world_n;
void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec3 p = world_p;
	float fleck = sin(p.x*.174 + p.z*.113)*sin(p.z*.218-p.x*.084);
	float fissure = smoothstep(.59,.93,sin(p.x*.115-p.z*.061+p.y*.55));
	float steep = 1.0 - smoothstep(.42,.89,abs(normalize(world_n).y));
	vec3 base = mix(COLOR.rgb, vec3(.24,.234,.207)*(.89+.21*fissure), steep*.43);
	float grain = detailed ? texture(grain_map, p.xz*.52).r : .28;
	ALBEDO = base * (.96+.105*fleck+.51*(grain-.28));
	ROUGHNESS = .96;
}
