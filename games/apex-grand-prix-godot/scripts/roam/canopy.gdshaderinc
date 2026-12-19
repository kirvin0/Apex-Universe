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

// Backlighting is attenuated by the actual light and shadow maps.
vec3 leaf_bounce(vec3 base,float tissue){
	return base*vec3(.39,.48,.28)*tissue;
}
