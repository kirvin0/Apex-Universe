// The same dither in the two opaque passes hands silhouettes from one
// mesh to the other without a transparent draw or a changing random seed.
float needle_rank(vec2 px) {
	return fract(52.982*.9993*fract(dot(floor(px),vec2(.06711056,.00583715))));
}

float crown_mix(float d,float limit,float seed){
	return smoothstep(.845,1.072,d/(limit*(.78+.22*seed)));
}

// Separate light transmitted by a needle from the diffuse lobe of bark.
// Drier exposed slopes and young growth shift towards amber, far shadowed
// branches pick up more of the hemisphere than of the solar disc.
vec3 canopy_hue(vec3 base,float seed,float tissue){
	float light=dot(base,vec3(.236,.644,.12));
	vec3 cold=vec3(.904,1.,1.126);
	vec3 sun=vec3(1.235,1.056,.933);
	vec3 tint=mix(cold,sun,smoothstep(.04,.94,seed));
	vec3 leaves=mix(base,vec3(light),.242)*tint;
	return mix(leaves,base,smoothstep(.26,.88,tissue));
}

vec3 leaf_bounce(vec3 base,vec3 n,vec3 eye,float tissue,float light){
	float edge=clamp(dot(eye,vec3(.691,.328,.645)),.0,1.);
	float scatter=clamp(.238+.762*n.y,.0,1.);
	float through=(.13+.28*edge*edge*edge)*tissue*scatter;
	// The constant bounce was authored in the dark toe of sRGB. Its
	// linear equivalent leaves room for actual shade beneath the canopy.
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	vec3 fill=vec3(.000867,.001169,.001370);
#else
	vec3 fill=vec3(.0112,.0151,.0177);
#endif
	return base*(through+.123)*vec3(.94,1.,1.11)+fill*light;
}
