shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 rest;
void vertex(){rest=VERTEX;}
void fragment(){
	// Staggered pressed cells in millimetres. Fade subpixel ligaments to
	// their average coverage before they can shimmer in the mirrors.
	vec2 p=rest.xy*vec2(54.,81.);
	vec2 stride=vec2(1.,1.73205);
	vec2 a=mod(p,stride)-stride*.5;
	vec2 b=mod(p+stride*.5,stride)-stride*.5;
	vec2 cell=dot(a,a)<dot(b,b)?a:b;
	vec2 q=abs(cell);
	float d=max(q.x,dot(q,vec2(.5,.866025)));
	float px=max(length(dFdx(p)),length(dFdy(p)));
	float blade=smoothstep(.415-px*.45,.45+px*.45,d);
	float coverage=mix(blade,.20,smoothstep(.25,.78,px));
	float light=mix(.54,1.,smoothstep(.15,.295,rest.y));
	ALBEDO=mix(vec3(.002,.002,.003),vec3(.039,.043,.045),coverage)*light;
	METALLIC=.48*coverage;
	SPECULAR=.12+.21*coverage;
	ROUGHNESS=.57-.15*coverage;
	AO=.48+.31*coverage;
	AO_LIGHT_AFFECT=.7;
}
