// World coordinates of the cut-and-cover sections. Each knot spans four
// survey intervals or one bank of lamps. The header records the bound,
// chord projection and two extension points for a continuous tangent.
uniform vec4 bore_spline[48];
struct Bore {
	vec3 local; // offset from axis, elevation, longitudinal station (m)
	vec3 side;
	vec3 course;
	vec2 ends;
	float radius;
	float depth;
};

Bore line_at(vec3 p) {
	Bore b;
	b.depth=0.;
	b.local=vec3(0.);
	b.side=vec3(1.,0.,0.);
	b.course=vec3(0.,0.,1.);
	b.ends=vec2(0.);
	b.radius=7.;
	vec4 box=bore_spline[0];
	bool second=any(lessThan(p.xz,box.xy))||any(greaterThan(p.xz,box.zw));
	if (second) {
		box=bore_spline[3];
		if(any(lessThan(p.xz,box.xy))||any(greaterThan(p.xz,box.zw)))return b;
	}
	int slot=second?3:0;
	vec4 orient=bore_spline[slot+1];
	vec4 meta=bore_spline[slot+2];
	if(meta.y<=.1)return b;
	float u=dot(p.xz-orient.xy,orient.zw);
	// The hairpin half of the pass bends through ~95 degrees. Reproject
	// onto the local segment before evaluating the continuous spline.
	for (int i=0;i<3;i++) {
		float k=clamp(floor(u),0.,meta.y-1.);
		int j=int(meta.x+k);
		vec2 knot=bore_spline[j].xz;
		vec2 edge=bore_spline[j+1].xz-knot;
		u=k+dot(p.xz-knot,edge)/max(.01,dot(edge,edge));
	}
	if(u<-.51||u>meta.z+.51)return b;
	float k=clamp(floor(u),0.,meta.y-1.);
	int j=int(meta.x+k);
	vec3 o=bore_spline[j].xyz;
	vec3 e=bore_spline[j+1].xyz;
	vec3 m=.5*(e-bore_spline[j-1].xyz);
	vec3 n=.5*(bore_spline[j+2].xyz-o);
	vec3 c=3.*(e-o)-2.*m-n;
	vec3 d=2.*(o-e)+m+n;
	float t=u-k;
	vec3 deriv=m+t*(2.*c+t*3.*d);
	vec3 delta=p-o-t*(m+t*(c+t*d));
	float add=dot(delta.xz,deriv.xz)/max(.01,dot(deriv.xz,deriv.xz));
	delta-=deriv*add;
	u+=add;
	b.course=deriv/max(.01,length(deriv.xz));
	b.side=vec3(-b.course.z,0.,b.course.x);
	b.radius=meta.w;
	b.local=vec3(dot(b.side,delta),delta.y,u*10.);
	b.ends=vec2(u,meta.z-u)*10.;
	float inside=min(min(b.ends.x,b.ends.y),1.43+(b.radius-abs(b.local.x))*4.);
	b.depth=smoothstep(-.32,1.35,inside)*(1.-smoothstep(7.12,8.3,delta.y))*smoothstep(-2.,-.3,delta.y);
	return b;
}

// Low bounce in the unlit bays. Distant lamps have a baked diffuse pool,
// with live attenuation and specular response near the driving camera.
vec3 liner_light(Bore b, float distance_m) {
	float q=abs(fract(b.local.z*.1-.125+.5)-.5);
	float tail=.5+.5*cos(q*TAU);
	float exit_light=1.-smoothstep(0.,26.,min(b.ends.x,b.ends.y));
	float lamp=smoothstep(22.,36.,distance_m)*pow(tail,1.38);
	return mix(vec3(1.),vec3(.743,.748,.764) + .122*exit_light + lamp*vec3(.365,.36,.33),b.depth);
}
