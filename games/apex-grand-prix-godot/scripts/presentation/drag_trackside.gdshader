shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 grid;
uniform float finish_offset;
uniform vec2 heading = vec2(1.,0.);
// 0 runway shoulder, 1 concrete safety wall, 2 stage stripe, 3 finish, 4 lines
uniform int surface = 0;
varying vec3 loc;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	vec2 p = world.xz-grid;
	loc = vec3(dot(p,heading),world.y,dot(p,vec2(-heading.y,heading.x)));
}
float line(float x,float half_span,float dx) {
	return clamp((min(x+dx*.5,half_span)-max(x-dx*.5,-half_span))/dx,0.,1.);
}
void fragment() {
	float s = loc.x;
	float a = abs(loc.z);
	float dx = max(fwidth(a),.002);
	float ds = max(fwidth(s),.002);
	vec2 uv = vec2(s, surface==1 ? loc.y : loc.z);
	float chip = texture(aggregate,uv*.68).r-.48;
	float dirt = texture(aggregate,uv*vec2(.085,.45)).r-.48;
	float mottled = clamp(1.+chip*1.72+dirt*1.48,.29,1.34);
	vec3 cream = vec3(.71,.727,.69);
	vec3 orange = vec3(.96,.174,.022);
	vec3 blue = vec3(.014,.067,.177);
	vec3 ink = vec3(.016,.022,.028);
	vec3 color;
	if(surface==0) {
		float joint = max(line(mod(s+3.,6.)-3.,.024,ds),line(a-10.62,.023,dx));
		float slabs = fract(sin(floor(s/6.)*25.4 + step(10.62,a)*56.)*312.46);
		color = vec3(.134,.14,.148)*(.88+slabs*.2-.46*joint);
		float kerb = line(a-7.38,.67,dx);
		float diag = s - a*.72;
		float tick = line(mod(diag,4.)-2.,.15,ds+.72*dx);
		color = mix(color,blue,kerb*.82);
		color = mix(color,cream,kerb*tick*.85);
		color = mix(color,orange,max(line(a-8.16,.098,dx),line(a-14.17,.085,dx)));
		// Inset cable drains and darkening where the barriers meet the ground.
		float drain = line(a-13.72,.16,dx);
		color = mix(color,ink,drain*(.65+.35*line(mod(s,.13)-.065,.038,ds)));
		color *= 1.-.55*smoothstep(13.9,15.,a);
	} else if(surface==1) {
		float h = loc.y;
		float panel = mod(s,24.);
		color = mix(blue,cream,step(11.,panel));
		float slash = mod(s + (1.-h)*.59,24.);
		if (slash < 3.8) color = mix(ink,orange,step(.34,fract(slash/.88)));
		if (h>.98) color = orange;
		if (h<.21) color = vec3(.074,.086,.093);
		float joint = line(mod(s+1.5,3.)-1.5,.025,ds);
		color *= (.62+.38*smoothstep(0.,.61,h))*(1.-joint*.55);
	} else if (surface==2) {
		// Keep the existing staging plane and show rubber through the paint.
		float y = abs(s);
		color = mix(blue,cream,line(s,.137,ds));
		color = mix(color,orange,line(y-.98,.092,ds));
		color *= .94-.58*(1.-smoothstep(.07,.55,abs(abs(a-2.6)-.81)));
	} else if (surface==3) {
		float t = s-finish_offset;
		float checker = mod(floor((t+1.1)/.55)+floor((loc.z+6.5)/.542),2.);
		checker = mix(checker,.5,smoothstep(.22,.91,max(ds,dx)));
		color = mix(ink,cream,checker);
	} else {
		color = mix(cream, vec3(.94,.52,.057),1.-smoothstep(.15,.26,a));
	}
	ALBEDO = color*mottled;
	ROUGHNESS = clamp(.888 + chip*.29,.73,.975);
	SPECULAR = .215;
}
