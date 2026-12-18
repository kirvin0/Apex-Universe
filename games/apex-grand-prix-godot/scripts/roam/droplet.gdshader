shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform vec3 wind=vec3(.0);
uniform float sim_clock = 1.;
uniform vec3 sun_vector = vec3(.6,.7,.35);
varying vec2 coord;
varying flat vec4 tint;
varying flat vec3 glint;

void vertex(){
	float t=max(0.,sim_clock-MODEL_MATRIX[0].x);
	float life=MODEL_MATRIX[1].y;
	float size=MODEL_MATRIX[2].z;
	float age=t/max(.015,life);
	vec3 start=MODEL_MATRIX[3].xyz;
	vec3 velocity=INSTANCE_CUSTOM.xyz;
	float damping=1.5+clamp(.015/max(.002,size),.0,2.);
	float travel=(1.-exp(-damping*t))/damping;
	vec3 p=start+velocity*travel+wind*(t-travel)*(.76-46.*size);
	float dy=velocity.y*travel-4.905*t*t;
	p.y=start.y+dy+INSTANCE_CUSTOM.w*travel;
	vec3 view=(VIEW_MATRIX*vec4(p,1.)).xyz;
	vec3 v=velocity*exp(-damping*t);
	v.y-=9.81*t;
	vec2 motion=(mat3(VIEW_MATRIX)*v).xy;
	vec2 axis=normalize(motion+vec2(.0001));
	vec2 perp=vec2(-axis.y,axis.x);
	float stretch=clamp(length(motion)*.0053,.0,.041);
	float active=(1.-smoothstep(.65,1.,age))*smoothstep(-.032,.02,dy)*smoothstep(.11,.76,-view.z);
	coord=VERTEX.xy;
	view.xy+=(axis*coord.x*(size+stretch)+perp*coord.y*size)*step(.001,active);
	glint=mat3(VIEW_MATRIX)*sun_vector;
	tint=vec4(COLOR.rgb,COLOR.a*active);
	VERTEX=view;
}
void fragment(){
	float r=coord.x*coord.x+coord.y*coord.y*(1.59-.67*coord.x);
	if(r>=1.) discard;
	vec3 n=vec3(coord,sqrt(1.-r));
	float light=pow(max(0.,dot(n,normalize(glint+vec3(0.,0.,1.)))),12.);
	ALBEDO=tint.rgb*(.84+.19*n.y)+vec3(.85,.89,.97)*(light+.06*r);
	ALPHA=tint.a*(.61+.38*light)*(1.-smoothstep(.72,1.,r));
}
