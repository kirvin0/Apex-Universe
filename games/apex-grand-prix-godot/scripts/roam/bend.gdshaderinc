// Signed world-space air, lower-body overlap, and wheel contact are
// independent. There is no previous-frame camera or screen-space state.
uniform sampler2D downwash : filter_linear,repeat_enable;
uniform sampler2D press_field : filter_linear,repeat_disable;
uniform vec3 press_rect;
uniform vec4 bends[8];
uniform vec4 bounds_m[8];
uniform vec4 bonnet;
uniform int bend_count = 0;
vec2 stem_air(vec3 anchor,float d,float height,float cover,float stamp){
	vec2 wind=breeze_at(anchor,.07+height*.09,stamp);
	if(d<8.5){
		vec2 cell=anchor.xz/1.5;
		vec4 local=textureLod(downwash,(cell+.5)/12.,0.);
		float valid=1.-smoothstep(.15,1.65,length(local.ba-cell));
		wind=mix(wind,local.rg,valid*(1.-smoothstep(5.2,8.5,d)));
	}
	return elastic(wind)*cover;
}

vec3 bend_at(vec3 point,vec3 root,float branch) {
	float h=max(0.,point.y-root.y);
	if(h<.005)return point;
	vec2 best=vec2(0.);
	float force=0.;
	// Interpolate the pressure-weighted direction and age without pulling
	// a fresh contact towards t=0 at the edge of a tyre.
	vec2 coord=(root.xz-press_rect.xy)*press_rect.z;
	if(branch<.5 && min(coord.x,coord.y)>.002 && max(coord.x,coord.y)<.998) {
		vec4 sample_p=textureLod(press_field,coord,0.);
		float age=breeze_frame.z-sample_p.b/max(sample_p.a,.0001);
		best=sample_p.rg/max(.001,length(sample_p.rg));
		force=sample_p.a*(1.-smoothstep(.72,19.,age));
	}
	vec2 middle=mix(root.xz,point.xz,.41);
	for(int i=0;i<8;i++){
		if(i>=bend_count)break;
		vec4 stamp=bends[i];
		vec4 body=bounds_m[i];
		if(root.y>body.z+1.36 || point.y<body.z+.089)continue;
		vec2 f=stamp.zw;
		vec2 s=vec2(f.y,-f.x);
		mat2 basis=mat2(s,f);
		vec2 near=(middle-stamp.xy)*basis;
		vec2 gap=min(abs(near),abs((root.xz-stamp.xy)*basis))-body.xy;
		float penetration=1.-smoothstep(-.04,.38,max(gap.x,gap.y));
		if(penetration>force){
			float lateral=smoothstep(.22,body.x,abs(near.x));
			best=normalize(s*sign(near.x+.00001)*(.27+lateral)+f*body.w*(1.13-.84*lateral));
			force=penetration;
		}
	}
	float scale=1.-force*(.956-.67*branch);
	float reach=sqrt(max(0.,1.-scale*scale))*min(h,mix(1.54,.95,branch));
	point.y-=h*(1.-scale);
	point.xz+=best*reach;
	return point;
}
bool into_cabin(vec3 p){
	if(bend_count==0 || p.y>bonnet.z+1.66 || p.y<bonnet.z+.04)return false;
	vec2 f=bends[0].zw;
	vec2 r=p.xz-bends[0].xy;
	return abs(dot(r,f))<bonnet.y*.94 && abs(dot(r,vec2(f.y,-f.x)))<bonnet.x*.98;
}
