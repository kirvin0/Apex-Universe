// The batch records birth time, lifetime and plume scale on the diagonal.
// Positions are world-space contacts, independent of the current wheel pose.
uniform float sim_clock = 1.0;
uniform vec3 sun_vector = vec3(.6,.7,.35);
uniform vec3 sun_tint : source_color = vec3(1.);
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
#ifdef SOFT_DEPTH
uniform sampler2D scene_z : hint_depth_texture, filter_nearest, repeat_disable;
#endif
varying vec4 cloud;
varying vec4 roll;
varying vec3 scatter;
varying float soft_range;
varying float above_road;

void vertex() {
	float t = max(0., sim_clock - MODEL_MATRIX[0].x);
	float life = max(.01, MODEL_MATRIX[1].y);
	float a = min(1.,t/life);
	float seed = INSTANCE_CUSTOM.w;
	vec3 v = INSTANCE_CUSTOM.xyz;
	vec3 center = MODEL_MATRIX[3].xyz;
	// Wake carries the hot gas forward first, then the lighter plume rises
	// and a shared crosswind takes over. Phase follows the race, including pause.
	float wake = (1.-exp(-3.75*t))*.267;
	center.xz += v.xz*wake + vec2(.52,-.30)*(t-wake);
	float height = .065 + v.y*(t*.52 + .72*wake);
	center.y += height;
	float width = MODEL_MATRIX[2].z*(.40 + 1.12*(1.-exp(-4.3*t)) + 1.08*a);
	float spin = seed*6.28318 + t*(seed-.5)*1.92;
	float cs = cos(spin);
	float sn = sin(spin);
	roll = vec4(cs, sn, seed, a);
	vec3 eye = (VIEW_MATRIX*vec4(center, 1.)).xyz;
	vec3 sun = mat3(VIEW_MATRIX)*sun_vector;
	float back = pow(max(0.,dot(sun,normalize(eye))),4.);
	scatter = vec3(sun.xy,back);
	vec2 bill = VERTEX.xy * vec2(width*1.14,width*.86);
	vec2 motion = (mat3(VIEW_MATRIX)*v).xy;
	bill += motion*dot(bill,motion)*(.046*exp(-6.*t)/(1.+length(motion)));
	// Fade close to the camera instead of filling the driver's view with a quad.
	float clear = smoothstep(.60,1.42+width*.24,-eye.z);
	soft_range = clamp(width*.26,.08,.56);
	above_road = height + (mat3(INV_VIEW_MATRIX)*vec3(bill,0.)).y;
	cloud.rgb = COLOR.rgb * mix(vec3(1.),sun_tint,.46);
	cloud.a = COLOR.a * clear * smoothstep(0.,.04,t+.014) * (1.-smoothstep(.06,1.,a));
	VERTEX = eye + vec3(bill*step(.0001,cloud.a),0.);
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r2 = dot(p,p);
	if (r2>1.) discard;
	float age = roll.w;
	vec2 q = mat2(roll.xy,vec2(-roll.y,roll.x))*p;
	vec2 offset = roll.z*vec2(4.713,2.117);
	vec2 uv = q*.26 + offset + vec2(age*.093,-age*.12);
	float large = texture(eddies,uv).r;
	float fine = texture(eddies,q*.63 - offset + vec2(-age*.18,large*.22)).r;
	float field = (large-.5)*1.65 + (fine-.5)*.81;
#ifdef SOFT_DEPTH
	float whorl = texture(eddies,q*1.76 + offset + vec2(fine,-large)*.22).r;
	field += (whorl-.5)*.32;
#endif
	// Break up both the envelope and the core. Gradual extinction keeps
	// neighbouring puffs connected without a line of identical discs.
	float body = (1.-smoothstep(.02,1.,r2)) * smoothstep(-.25,.78,.70 - r2*.61 + field*.82);
	float alpha = cloud.a * body;
#ifdef SOFT_DEPTH
	float z = mix(CLIP_SPACE_FAR,1.,textureLod(scene_z,SCREEN_UV,0.).x);
	vec4 at = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1., z, 1.);
	alpha *= smoothstep(0.,soft_range,VERTEX.z - at.z/max(.000001,at.w));
#else
	alpha *= smoothstep(-.012,.12,above_road);
#endif
	float rim = .17*dot(vec2(p.x,-p.y),scatter.xy) + .09*field;
	ALBEDO = cloud.rgb * (.95 + rim + .28*scatter.z - .09*body);
	ALPHA = alpha;
}
