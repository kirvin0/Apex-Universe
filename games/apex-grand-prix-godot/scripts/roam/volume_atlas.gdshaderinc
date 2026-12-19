// Linear incident light. Blend overlapping boxes by their distance from
// all six walls. Where there is no coverage, preserve the heightfield ray.
uniform sampler2DArray venue_atlas : filter_linear_mipmap,repeat_enable;
uniform vec4 venue_centres[16];
uniform vec4 venue_bounds[16];
uniform vec4 venue_sectors[64];
uniform float volume_weight=0.;

vec3 box_environment(vec3 origin,vec3 ray,float lod,vec3 fallback,float tube) {
	if(volume_weight<.001)return fallback;
	ivec2 cell=ivec2(clamp(floor(origin.xz/256.)+8.,vec2(.0),vec2(15.)));
	int candidates=int(venue_sectors[4*cell.y+cell.x/4][cell.x%4]);
	if(candidates==0)return fallback;
	vec3 reciprocal=mix(vec3(-1.),vec3(1.),step(vec3(0.),ray))/max(vec3(.0001),abs(ray));
	vec3 sum=vec3(.0);
	float weights=0.;
	float confidence=.0;
	int end_index=candidates%32;
	for(int i=candidates/32;i<end_index;i++){
		vec3 offset=origin-venue_centres[i].xyz;
		vec3 extent=venue_bounds[i].xyz;
		if(any(greaterThanEqual(abs(offset),extent)))continue;
		vec3 side=abs(offset)/extent;
		float w=1.-smoothstep(.38,1.,max(side.y,max(side.x,side.z)));
		w*=mix(1.-tube,tube,venue_centres[i].w);
		vec3 lengths=extent*abs(reciprocal)-offset*reciprocal;
		vec3 dir=normalize(offset+ray*min(lengths.x,min(lengths.y,lengths.z)));
		// Walls need parallax. Do not bend the far sky with the box.
		dir=normalize(mix(dir,ray,.64*smoothstep(.15,.83,ray.y)*(1.-tube)));
		float level=clamp(lod*.81,.0,5.);
		float guard=.5*exp2(ceil(level))/256.;
		vec2 uv=vec2(.5+atan(dir.z,dir.x+.00001)/TAU,clamp(.5-asin(clamp(dir.y,-1.,1.))/PI,guard,1.-guard));
		vec3 capture=textureLod(venue_atlas,vec3(uv,float(i)),level).rgb;
		vec3 hdr=pow(max(vec3(.0),capture),vec3(2.2))/.54;
		// Do not replicate the sun in the native GGX lobe.
		float spot=smoothstep(.993,.9999,dot(ray,vec3(.690841,.328207,.644220)));
		hdr=mix(hdr,min(hdr,vec3(.76,.67,.55)),spot);
		sum+=hdr*w*venue_bounds[i].w;
		weights+=w;
		confidence=max(w,confidence);
	}
	vec3 local=sum/max(.0001,weights);
	if(OUTPUT_IS_SRGB)local=pow(local,vec3(1./2.2));
	return mix(fallback,local,confidence*volume_weight*mix(.86,.57,tube));
}
