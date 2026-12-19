// WakeField.ambient, horizontal component of the two resolved scales.
// xz in metres. Only the tiny parcel curl is omitted for large crowns.
uniform vec4 breeze_frame = vec4(.783,1.063,0.,0.);
vec2 breeze_at(vec3 p,float lag) {
	vec2 wind=breeze_frame.xy;
	if(breeze_frame.w>.5) return wind;
	float t=breeze_frame.z-lag;
	vec2 q=p.xz-wind*t;
	float gust=.94+.23*sin(dot(q,vec2(.033,.056))-t*.28)+.11*cos(q.y*.107-t*.63);
	float bend=.48*cos(dot(q,vec2(.47,.33))+t*.49);
	return wind*gust+vec2(.33,-.47)*bend+vec2(0.,.19*cos(q.y*.52-p.y*.61-t*.74));
}
vec2 elastic(vec2 flow) {
	return flow*inversesqrt(1.+dot(flow,flow)*.049);
}
