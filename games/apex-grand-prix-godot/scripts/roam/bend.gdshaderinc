// Time-continuous pressure response of reeds, grass and pliable twigs.
// Footprints start in world space so the centre of a tall cluster and
// an individual spray at the edge can fold by different amounts.
uniform vec4 bends[12];
uniform vec4 bonnet; // width and length radii, ground datum, travel speed
uniform int bend_count = 0;
vec3 bend_at(vec3 point,vec3 root,float branch) {
	if (bend_count==0 || abs(root.y-bonnet.z)>2.45) return point;
	vec2 best=vec2(0.);
	float force=0.;
	// Test the leaning stem as well as its root. Only the free end can
	// travel far enough to touch the body from outside the wheel track.
	vec2 end=point.xz;
	vec2 middle=mix(root.xz,end,.57);
	for(int i=0;i<12;i++){
		if(i>=bend_count)break;
		vec4 stamp=bends[i];
		float energy=length(stamp.zw);
		vec2 f=stamp.zw/max(energy,.001);
		vec2 s=vec2(f.y,-f.x);
		mat2 basis=mat2(s,f);
		vec2 near=(middle-stamp.xy)*basis;
		vec2 far_tip=(end-stamp.xy)*basis;
		vec2 hit=(root.xz-stamp.xy)*basis;
		vec2 gap=min(abs(near),min(abs(far_tip),abs(hit)))-bonnet.xy;
		float penetration=1.-smoothstep(.0,.57,max(gap.x,gap.y));
		float power=energy*penetration;
		if(power>force){
			float lateral=smoothstep(.22,bonnet.x,abs(near.x));
			float side=near.x<.0?-1.:1.;
			best=normalize(s*side*(.42+.96*lateral)+f*bonnet.w*(1.13-.84*lateral));
			force=power;
		}
	}
	float h=max(.0,point.y-root.y);
	float scale=1.-force*(.981-.67*branch);
	float reach=sqrt(max(0.,1.-scale*scale))*min(h,mix(1.54,.95,branch));
	point.y-=h*(1.-scale);
	point.xz+=best*reach;
	return point;
}
// Last-resort interior mask on steep banks. A reed leaning from a higher
// bank may otherwise pierce the side window even at full deflection.
bool into_cabin(vec3 p){
	if(bend_count==0||p.y>bonnet.z+1.66||p.y<bonnet.z+.04)return false;
	vec2 f=bends[0].zw;
	vec2 r=p.xz-bends[0].xy;
	return abs(dot(r,f))<bonnet.y*.94 && abs(dot(r,vec2(f.y,-f.x)))<bonnet.x*.98;
}