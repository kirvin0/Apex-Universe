shader_type sky;
#include "res://scripts/roam/sunlight.gdshaderinc"
void sky() {
	vec3 d=normalize(EYEDIR);
	vec3 c=day_radiance(d,0.);
	if(AT_CUBEMAP_PASS) c=mix(vec3(.065,.065,.056),min(c,vec3(3.2)),smoothstep(-.21,.06,d.y));
	if (!AT_CUBEMAP_PASS) {
		float mu=dot(d,normalize(vec3(.690841,.328207,.644220)));
		float disc=smoothstep(.999983,.999994,mu);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		// The atlas masks out the photographed sun for reflections. Blend the
		// visible sky into a warm aureole so the mask cannot form a dark ring.
		// The forward sky is already linear. Keep the angular gradient of
		// the late-afternoon light rather than tinting the opposite horizon.
		c *= mix(vec3(1.),vec3(1.056,.843,.632),smoothstep(.71,.985,mu));
		c=mix(c,vec3(4.23,2.84,1.67),smoothstep(.987,.99998,mu));
#endif
		c+=vec3(5.1,4.14,3.04)*disc;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// RGBE panorama is linear, the GL sky entrypoint accepts sRGB.
	c=mix(12.92*c,1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c));
#endif
	COLOR=c;
}
