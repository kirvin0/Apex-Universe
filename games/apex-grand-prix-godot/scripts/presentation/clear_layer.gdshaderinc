// The substrate and its dielectric clear layer share one normal field.
// Camera rotation does not move the shoulder of an otherwise flat panel.
vec3 panel_normal(vec3 n,vec3 up,float shoulder,float rocker,float roll) {
	float flank=1.-abs(dot(n,up));
	float crown=shoulder*1.28-rocker*.84-.39;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// A pressed panel rolls fastest near the belt line. Reflect the same
	// bend in the environment and in the local, depth-tested pass.
	crown+=.51*shoulder*shoulder-.19*(1.-shoulder)-.22*rocker;
#endif
	return normalize(n+up*crown*flank*roll);
}

vec3 to_scene(vec3 c){
	c=max(c,vec3(.0));
	return OUTPUT_IS_SRGB?mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c)):c;
}

vec3 from_scene(vec3 c){
	c=max(c,vec3(.0));
	return OUTPUT_IS_SRGB?mix(c*12.92,1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c)):c;
}

// Only the circuit sector atlases were saved after the Filmic shoulder
// (bake white 5.8). The valley survey and live opaque hits are linear.
// Reconstruct the bright side of the response, rolling off clipped lamps.
vec3 capture_light(vec3 sample_rgb) {
#ifndef LOCAL_BORE
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	if (sector_position>=0.) {
		const float W=5.8;
		const float RESPONSE=(W*(.88*W+.06)+.002)/(W*(.88*W+.6)+.06)-1./30.;
		vec3 y=sample_rgb*RESPONSE+1./30.;
		vec3 a=.88*(1.-y), b=.06-.6*y, c=.002-.06*y;
		return max(vec3(0.),(sqrt(max(vec3(.0),b*b-4.*a*c))-b)/(2.*a));
	}
#endif
#endif
	return sample_rgb;
}

// Saturated paint must keep its hue when one channel reaches the shoulder.
// Leave room for the direct solar lobe on top of the tinted metal.
vec3 base_pigment(vec3 dye,float fresnel){
	vec3 c=to_scene(dye);
	float peak=max(c.r,max(c.g,c.b));
	float y=dot(c,vec3(.2126,.7152,.0722));
	float gain=1./(1.+.33*peak+.36*smoothstep(.33,1.,y));
#ifndef LOCAL_BORE
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The linear render target already feeds the Filmic shoulder.
	gain=1./(1.+.055*peak+.16*smoothstep(.33,1.,y));
#endif
#endif
	return c*gain*(1.-.52*fresnel);
}
vec3 coating_light(vec3 radiance,float up,float pale){
	vec3 c=to_scene(radiance);
	float y=dot(c,vec3(.2126,.7152,.0722));
	// Keep the black level in a tree line and roll off sunlit sky.
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Directional, linear radiance. Keep the sky brighter than nearby
	// foliage, while compressing hot tunnel lamps without changing hue.
	float shoulder=smoothstep(.04,.77,y);
	c*=(1.03+.86*shoulder)/(1.+.19*y);
#else
	c*=1.34/(1.+.77*y);
#endif
	return c*mix(.43,1.,smoothstep(-.85,.04,up))*(1.-.25*pale);
}
