shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D estuary : filter_linear_mipmap, repeat_disable;
varying vec3 world;
varying vec3 side;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Blender stores sun and material tint per face. UV.x selects masonry,
	// curtain wall, corrugated siding or freight. Zero is unpatterned steel.
	vec3 paint = COLOR.rgb;
	float distance_m = length(world-CAMERA_POSITION_WORLD);
	float u = abs(side.x) > abs(side.z) ? world.z : world.x;
	vec2 bay = vec2(u,world.y)/vec2(3.2,3.8);
	vec2 aa = max(fwidth(bay),vec2(.001));
	float resolve = 1.-smoothstep(.28,.92,max(aa.x,aa.y));
	if (UV.x>.5 && UV.x<2.5 && abs(side.y)<.2) {
		bool glass = UV.x>1.5;
		vec2 half_size = glass ? vec2(.45,.391) : vec2(.30,.26);
		vec2 pane = 1.-smoothstep(half_size-aa*.47,half_size+aa*.47,abs(fract(bay)-.5));
		float lit = fract(52.982*fract(dot(floor(bay),vec2(.06711,.00584))));
		vec3 room = mix(vec3(.026,.053,.08),vec3(.11,.205,.26),smoothstep(8.,147.,world.y));
		room += vec3(.56,.29,.097)*smoothstep(.89,.99,lit)*resolve;
		paint = mix(paint,room,mix(glass?.69:.31,pane.x*pane.y,resolve));
	} else if (UV.x>2.5 && abs(side.y)<.2) {
		paint *= .94+.12*cos(u*3.5)*resolve;
	}
	if (UV.x>4.5 && side.y>.95) {
		vec2 chart = world.xz/3072.+.5;
		vec3 baked = texture(estuary,chart).rgb;
		paint *= (.85+.31*baked.b)*(1.-.49*baked.r);
	}
	paint *= .72+.28*smoothstep(-1.,10.,world.y);
	float haze = 1.-exp(-distance_m*.000315);
	vec3 mist = mix(vec3(.445,.401,.367),vec3(.32,.371,.449),smoothstep(0.,133.,world.y));
	vec3 result = mix(paint,mist,haze);
	ALBEDO = OUTPUT_IS_SRGB ? pow(result,vec3(.455)) : result;
}
