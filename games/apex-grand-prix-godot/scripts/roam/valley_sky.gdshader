shader_type sky;
#include "res://scripts/roam/sunlight.gdshaderinc"
void sky() {
	vec3 d=normalize(EYEDIR);
	vec3 c=day_radiance(d,0.);
	if(AT_CUBEMAP_PASS) c=mix(vec3(.065,.065,.056),min(c,vec3(3.2)),smoothstep(-.21,.06,d.y));
	if (!AT_CUBEMAP_PASS) {
		float mu=dot(d,normalize(vec3(.690841,.328207,.644220)));
		float disc=smoothstep(.999983,.999994,mu);
		c+=vec3(5.1,4.14,3.04)*disc;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// RGBE panorama is linear, the GL sky entrypoint accepts sRGB.
	c=mix(12.92*c,1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c));
#endif
	COLOR=c;
}
