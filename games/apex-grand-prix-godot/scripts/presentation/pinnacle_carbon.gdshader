shader_type spatial;
render_mode cull_disabled;

// The material follows the panel even when the airfoil is pitched.
// Fade out the weave as soon as the tow approaches sub-pixel coverage.
uniform bool wing = false;
#include "res://scripts/presentation/film.gdshaderinc"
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
	// Two-tow repeat aligned with the actual carbon panels.
	vec2 p=vec2(local.x+.43*local.z,local.y+.85*local.z-.12*local.x);
	vec2 uv=vec2(p.x+p.y,p.x-p.y)*125.;
	float visible=1.-smoothstep(.40,1.65,length(fwidth(uv)));
	float warp=step(2.,mod(floor(uv.x)-floor(uv.y),4.));
	float tow=visible*((warp-.5)*1.45+sin(3.141593*mix(fract(uv.x),fract(uv.y),warp))-.63);
	float sky=smoothstep(-.15,.66,reflected.y);
	float bevel=smoothstep(.15,.43,reflected.y)*(1.-smoothstep(.43,.88,reflected.y));
	vec3 pigment=vec3(.134,.144,.16)*(1.+.37*tow);
	vec3 bounce=vec3(.72,.80,.95)*(.012+.026*sky+.084*bevel+rim*.105);
	ALBEDO=OUTPUT_IS_SRGB?pigment:pow(pigment,vec3(2.2));
	if (!wing) ALBEDO=film_paint(ALBEDO,local);
	EMISSION=OUTPUT_IS_SRGB?bounce:bounce*.074;
	METALLIC=.42;
	CLEARCOAT=.24;
	CLEARCOAT_ROUGHNESS=.23;
	ROUGHNESS=(wing?.23:.33)+tow*.065;
	SPECULAR=.52;
}
