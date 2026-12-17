// The substrate and its dielectric clear layer share one normal field.
// Camera rotation does not move the shoulder of an otherwise flat panel.
vec3 panel_normal(vec3 n,vec3 up,float shoulder,float rocker,float roll) {
	float flank=1.-abs(dot(n,up));
	float crown=shoulder*1.28-rocker*.84-.39;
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

// Saturated paint must keep its hue when one channel reaches the shoulder.
// Leave room for the direct solar lobe on top of the tinted metal.
vec3 base_pigment(vec3 dye,float fresnel){
	vec3 c=to_scene(dye);
	float peak=max(c.r,max(c.g,c.b));
	float y=dot(c,vec3(.2126,.7152,.0722));
	float gain=1./(1.+.33*peak+.36*smoothstep(.33,1.,y));
	return c*gain*(1.-.52*fresnel);
}
vec3 coating_light(vec3 radiance,float up,float pale){
	vec3 c=to_scene(radiance);
	float y=dot(c,vec3(.2126,.7152,.0722));
	// Keep the black level in a tree line and roll off sunlit sky.
	c*=1.34/(1.+.77*y);
	return c*mix(.43,1.,smoothstep(-.85,.04,up))*(1.-.25*pale);
}
