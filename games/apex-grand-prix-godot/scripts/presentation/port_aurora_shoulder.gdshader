shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool detailed = true;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Filter fine cuts against the pixel footprint, including the lap UV wrap.
float strip(float d, float half_width, float aa) {
	return (1.0 - smoothstep(half_width-aa, half_width+aa, abs(d))) * min(1.0, half_width/aa);
}

float repeat_cut(float t, float pitch) {
	return mod(t + pitch*.5, pitch) - pitch*.5;
}

void fragment() {
	// Both original strips use the course's 11 m UV grid, with centre at 16 m.
	float x = abs(11.0*UV.x - 16.0) - 8.3;
	float s = UV.y * 11.0;
	float dx = max(.002, .54*fwidth(x));
	float ds = max(.002, .54*fwidth(s));
	float fine = 1.0-smoothstep(.12, 1.25, ds);
	float grain = texture(grain_map, world*.47).r - .28;
	float wash = texture(grain_map, world*.061).r - .28;
	float grit = detailed ? texture(grain_map, world*2.7).r - .28 : 0.;
	float tone = clamp(1.0 + grain*.72 + wash*.88 + grit*.65, .71, 1.25);

	// Three cast lanes. Stagger the transverse cuts and give their edges a bevel.
	float lane = floor(x / 2.45);
	float cut = repeat_cut(s + lane*1.72, 6.77);
	float joint = repeat_cut(x, 2.45);
	float gap = max(strip(joint,.018,dx), strip(cut,.019,ds));
	float lip = max(strip(joint+.029,.013,dx), strip(cut+.03,.014,ds));
	vec3 base = vec3(.213,.234,.247);
	float slab = fract(sin(dot(vec2(lane,floor((s+lane*1.72)/6.77+.5)), vec2(37.1,13.2))) * 417.9);
	base *= 1.0 + (slab-.5)*.084*fine;
	base *= .82 + .18*smoothstep(.0,.48,x);

	// Marine enamel outside the clear runoff. A pair of narrow keylines
	// and broken angled marks leave the braking boards visually dominant.
	float paint = smoothstep(4.91-dx,4.91+dx,x);
	float mark = repeat_cut(s - x*.88, 6.77);
	float slash = strip(mark,.53,ds+dx) * smoothstep(5.25,5.29,x);
	vec3 teal = mix(vec3(.019,.186,.216), vec3(.038,.345,.357), slash);
	base = mix(base, teal, paint);
	float lines = max(strip(x-5.06,.049,dx),strip(x-7.12,.035,dx));
	base = mix(base, vec3(.65,.73,.705), lines*.92);
	base *= 1.0 - .41*gap + .105*lip;

	// Recessed channel and periodic galvanized grates along the fence footing.
	float gutter = x - 7.39;
	float grate = strip(gutter,.146,dx);
	float drain = strip(repeat_cut(s,13.54),.65,ds);
	float slots = strip(repeat_cut(s,.0677),.018,ds)*strip(gutter,.10,dx);
	vec3 steel = vec3(.118,.144,.158)*(1.0-.76*slots);
	base = mix(base, mix(vec3(.053,.068,.074),steel,drain),grate);
	base += vec3(.155)*strip(abs(gutter)-.139,.014,dx);
	base *= .34 + .66*smoothstep(0.,.66,7.7-x);
	base *= tone;
	ALBEDO = OUTPUT_IS_SRGB ? pow(base,vec3(.455)) : base;
	ROUGHNESS = .96;
}
