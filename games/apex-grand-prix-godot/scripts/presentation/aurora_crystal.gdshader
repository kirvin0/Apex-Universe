shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

// Anti-reflective instrument crystal. Single transparent pass, no screen
// copy or refraction. Camera movement slides the reflection over the dial.
void fragment() {
	vec2 p = UV * 2. - 1.;
	float square = step(.5, COLOR.r);
	float radius = mix(length(p),max(abs(p.x),abs(p.y)),square);
	float edge = smoothstep(.75,1.,radius);
	vec2 eye = vec2(dot(VIEW,TANGENT), dot(VIEW,BINORMAL));
	vec2 ray = p + eye*1.35;
	float window = smoothstep(.15,.83,ray.y + .34*ray.x);
	float strip = 1.-smoothstep(.0,.11,abs(ray.x*.36+ray.y-.79));
	float bevel = smoothstep(.89,.99,radius);
	ALBEDO = mix(vec3(.47,.59,.72),vec3(.08,.095,.105),bevel);
	ALPHA = (.022 + .109*window + .045*strip + .18*bevel + .029*edge) * (1.-.56*square);
}
