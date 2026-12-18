shader_type spatial;
render_mode cull_disabled;

// The material follows the panel even when the airfoil is pitched.
// Fade out the weave as soon as the tow approaches sub-pixel coverage.
uniform bool wing = false;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,n);
	float rim = pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
	vec2 uv = vec2(local.x+local.y+local.z,local.x-local.y-.53*local.z)*98.;
	float visible=1.-smoothstep(.2,.8,length(fwidth(uv)));
	float tow=visible*sin(6.283*uv.x)*sin(3.142*uv.y);
	float sky=smoothstep(-.15,.66,reflected.y);
	float bevel=smoothstep(.15,.43,reflected.y)*(1.-smoothstep(.43,.88,reflected.y));
	vec3 pigment=vec3(.195,.204,.23)*(1.+.26*tow);
	vec3 bounce=vec3(.72,.80,.95)*(.018+.025*sky+.053*bevel+rim*.09);
	ALBEDO=OUTPUT_IS_SRGB?pigment:pow(pigment,vec3(2.2));
	EMISSION=OUTPUT_IS_SRGB?bounce:bounce*.074;
	METALLIC=.37;
	ROUGHNESS=(wing?.23:.33)+tow*.065;
	SPECULAR=.52;
}
