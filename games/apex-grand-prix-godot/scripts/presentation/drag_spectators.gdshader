shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The mesh stores fabric / skin / denim weights and ambient occlusion.
// INSTANCE_CUSTOM is a linear team colour and a separate complexion seed.
void vertex() {
	vec3 shirt = INSTANCE_CUSTOM.rgb;
	float seed = INSTANCE_CUSTOM.a;
	vec3 skin = mix(vec3(.155,.058,.032),vec3(.88,.53,.315),seed);
	vec3 denim = mix(vec3(.014,.019,.032),vec3(.102,.15,.208),fract(seed*6.37));
	vec3 hair = mix(vec3(.019,.011,.008),vec3(.24,.119,.052),pow(fract(seed*4.82),4.));
	vec3 part = COLOR.rgb;
	vec3 cloth = shirt*part.r + skin*part.g + denim*part.b;
	cloth += hair * max(0.,1.0-dot(part,vec3(1.)));
	vec3 result = cloth * COLOR.a;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	result = pow(result,vec3(.4545));
#endif
	COLOR = vec4(result,1.);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .92;
}
