// Retained for rock cut faces only. Foliage coverage follows the plant,
// never the screen grid.
float needle_rank(vec2 px) {
	return fract(52.982*.9993*fract(dot(floor(px),vec2(.06711056,.00583715))));
}

// Bands include the 5 m CPU repack stride in forest.gd. On low settings
// all three meshes can overlap. Keep the solid core through the swap.
float crown_mix(float d,float limit,float seed){
	return smoothstep(.715,1.072,d/(limit*(.85+.15*seed)));
}

float branch_mix(float d,float seed){
	float start=20.+4.*seed;
	return smoothstep(start,start+11.,d);
}

// Peel away the thin tips first, then the woody core. Pigment separates
// dense sprays on the same branch even at the last mip. Both captures
// are linear premultiplied atlases, so no unstable divide at their edges.
float canopy_cut(vec4 ink,float threshold,float presence){
	float fade=clamp(1.-presence,.0,1.);
	return ink.a-threshold-fade*fade*(1.025-threshold+.21*(1.-ink.r));
}

// At grazing angles a single projected texel can span a neighbouring
// species. Keep the mip footprint within 1/8 of a 256 px profile cell.
vec4 canopy_sample(sampler2D page,vec2 uv,float bias){
	vec2 dx=dFdx(uv);
	vec2 dy=dFdy(uv);
	float major=max(dot(dx,dx),dot(dy,dy));
	float minor=min(dot(dx,dx),dot(dy,dy));
	float footprint=min(.015625,max(3.*sqrt(minor)*exp2(bias),.5*sqrt(major)));
	float scale=min(exp2(bias),max(.00025,footprint)*inversesqrt(max(major,1.e-12)));
	return textureGrad(page,uv,dx*scale,dy*scale);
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
