// Both upper hemispheres share one linear radiance atlas. Point the two
// photographed discs (19.11 and 43.05 deg) and all actual sunlight and
// glints at the same late afternoon heading. The blend keeps the clear
// horizon and washes out the cumulus only inside the solar aureole.
uniform sampler2D sundome : repeat_enable,filter_linear_mipmap;
vec3 day_radiance(vec3 d,float spread){
	float turn=(atan(d.x+.00001,d.z)-.82030475)/TAU;
	float elev=asin(clamp(d.y,-1.,1.));
	float level=clamp(spread,0.,6.);
	float edge=.00082*exp2(level);
	float beta=atan(2.694*d.y,sqrt(max(.0,1.-d.y*d.y)));
	vec2 clear=vec2(2458.69/4096.+turn,clamp(.5-elev/PI,edge,.5-edge));
	vec2 broken=vec2(2458.59/4096.+turn,clamp(.5-beta/PI,edge,.5-edge)+.5);
	vec3 sky=textureLod(sundome,clear,level).rgb;
	vec3 bright=textureLod(sundome,broken,level).rgb*vec3(.923,.999,1.144);
	float mu=clamp(dot(d,normalize(vec3(.690841,.328207,.644220))),0.,1.);
	float falloff=pow(mu,39.);
	float ratio=(.64-.32*falloff)*smoothstep(.0,.073,d.y);
	vec3 c=mix(sky,bright,ratio);
	// Mask both photographed solar cores. Only the eye ray sees the
	// physical 0.53 degree disc. IBL retains the surrounding aureole.
	float hot=smoothstep(.994,.99965,mu);
	c=mix(c,min(c,vec3(1.63,1.43,1.13)),hot);
	vec3 hills=mix(vec3(.082,.099,.123),vec3(.37,.431,.505),smoothstep(-.10,.01,d.y));
	c=mix(hills,min(c,vec3(9.)),smoothstep(-.008,.074,d.y));
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The vault, glass, damp surfaces and the lake share this response.
	// Retain cloud whites and the warm low solar quadrant.
	float clear_air=smoothstep(.015,.39,d.y)*(1.-smoothstep(.59,.97,mu));
	float blue=clamp(2.4*(c.b-c.r),0.,1.);
	c*=mix(vec3(1.),vec3(.59,.82,1.083),clear_air*blue);
#endif
	return c;
}
