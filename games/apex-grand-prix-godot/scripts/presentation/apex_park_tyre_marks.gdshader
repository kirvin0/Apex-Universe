shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

void vertex() {
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float shoulder = smoothstep(0.0, 0.16, UV.x) * smoothstep(0.0, 0.16, 1.0 - UV.x);
	float tread = 0.85 + 0.15 * smoothstep(-0.72, -0.18, sin(UV.x * 24.5));
	float deposits = 0.91 + 0.09 * sin(UV.y * 9.0 + UV.x * 5.0) * sin(UV.y * 25.0);
	ALBEDO = vec3(0.010, 0.008, 0.006);
	ROUGHNESS = 1.0;
	ALPHA = shoulder * tread * deposits * COLOR.a;
}
