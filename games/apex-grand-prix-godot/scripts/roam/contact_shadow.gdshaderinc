// A soft underfloor penumbra plus the imprint of each actual contact.
// Shared by paint, bridge deck, terrain and water, even on shadowless
// hardware. Track the sprung plane, not the height of the nearest road.
uniform vec4 shadow_centre;
uniform vec4 shadow_axes;
uniform vec4 shadow_pitch;
uniform vec4 heels[4];

float contact_shadow(vec3 p) {
	vec2 dist=p.xz-shadow_centre.xy;
	if(dot(dist,dist)>18.||shadow_axes.z<.1)return 1.;
	vec2 at=vec2(dot(dist,vec2(-shadow_axes.y,shadow_axes.x)),dot(dist,shadow_axes.xy));
	float space=shadow_centre.z-shadow_pitch.x*at.x-shadow_pitch.y*at.y-p.y;
	float reach=1.-smoothstep(.15,.83,space);
	float depth=1.-smoothstep(.34,1.,-space);
	float feather=.135+.77*clamp(space,0.,.9);
	vec2 edge=abs(at)-shadow_axes.zw;
	float body=(1.-smoothstep(-.19,feather,edge.x))*(1.-smoothstep(-.296,feather+.06,edge.y));
	float local=0.;
	for(int i=0;i<4;i++){
		vec2 delta=at-heels[i].xy;
		if(i<2)delta=mat2(vec2(shadow_pitch.w,-shadow_pitch.z),vec2(shadow_pitch.z,shadow_pitch.w))*delta;
		vec2 uv=delta/vec2(.127+.72*heels[i].z,.429);
		float falloff=dot(uv,uv);
		local=max(local,heels[i].w*exp2(-2.2*falloff));
	}
	float base=1.-body*(.637-.113*smoothstep(.094,.19,shadow_centre.w))*reach;
	return mix(1.,min(base,1.-.824*local),depth);
}
