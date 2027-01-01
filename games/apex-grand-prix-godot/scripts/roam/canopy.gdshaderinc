// The caller chooses the coordinate frame. Tree ranks must stay on the
// foliage through camera motion, unlike the rock pass's screen pattern.
float needle_rank(vec2 px) {
	return fract(52.982*.9993*fract(dot(floor(px),vec2(.06711056,.00583715))));
}

// The near layer only adds fine sprays. Its support, sockets and tips
// remain in the base layer all the way to the projected crown.
float crown_mix(float d,float limit,float seed){
	// Keep the density change almost linear over distance. Nesting two
	// smoothsteps compressed most of the transition into a few metres.
	float t=clamp((d/(limit*(.85+.15*seed))-.635)/.437,0.,1.);
	return mix(t,smoothstep(0.,1.,t),.13);
}

float branch_mix(float d,float seed){
	return smoothstep(20.+3.*seed,35.+3.*seed,d);
}

// Most interior texels of a captured crown are fully opaque. Eroding just
// the alpha cutout switches entire limbs at the same distance. Spread the
// handoff across two scales, fixed to the atlas, with thinner tips first.
// No transparency pass, time-dependent noise or dependency on TAA.
float canopy_cover(vec4 ink,float threshold,float presence,vec2 cell){
	float edge=ink.a-threshold;
	if(edge<0. || presence>=1.)return edge;
	float tip=1.-clamp(edge/(1.-threshold),0.,1.);
	vec2 local=cell*.212+ink.rg*.71;
	float patch=needle_rank(local);
	float fine=needle_rank(local*2.7+vec2(13.,31.));
	float rank=.89*patch+.11*fine;
	return presence-(.008+.79*rank+.41*tip*(1.-rank));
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
