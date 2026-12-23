shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D cliff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D scree : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 slope;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	slope = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(slope);
	if (n.y<0.) n=-n;
	vec3 blend = pow(abs(n),vec3(3.));
	blend /= max(.001,blend.x+blend.y+blend.z);
	vec2 uv = world.xz*.011;
	// Project cliff faces vertically. The low-frequency sample shifts
	// bedding across faults while the detail stays locked to the rock.
	vec3 chips = texture(scree,uv*.29).rgb;
	vec3 top = texture(scree,uv*.88).rgb;
	vec3 panel = texture(cliff,world.zy*vec2(.009,-.013)).rgb*blend.x
		+ texture(cliff,world.xy*vec2(.009,-.013)).rgb*blend.z + top*blend.y;
	float stone = dot(panel,vec3(.31,.53,.16));
	float weather = dot(chips,vec3(.31,.53,.16));
	float bed = world.y+.045*world.z+.029*world.x+weather*31.+stone*6.;
	float strata = smoothstep(.44,.9,sin(bed*.39)+.37*sin(bed*1.2));
	float outcrop = smoothstep(.31,.87,1.-n.y+.42*COLOR.g+.36*(weather-.2));
	vec3 flats = mix(vec3(.109,.079,.049),vec3(.217,.128,.077),smoothstep(.064,.236,weather));
	vec3 rock = mix(vec3(.172,.084,.057),vec3(.344,.212,.133),strata*.51+stone);
	vec3 albedo = mix(flats,rock,outcrop);
	albedo *= clamp(.34+stone*3.1+weather*.78,.48,1.66);
	// Same low sun as the runway. With the valley in backlight, retain
	// cool skylight in the ravines instead of tinting the whole range brown.
	vec3 sun = normalize(vec3(.811,.292,.507));
	float lambert = max(0.,dot(n,sun));
	float occlusion = .23+.77*COLOR.r;
	vec3 bounce = mix(vec3(.24,.205,.18),vec3(.36,.43,.58),.38+.62*n.y);
	vec3 lit = albedo*(bounce*occlusion + vec3(1.48,1.045,.64)*lambert*occlusion);
	float d = distance(world,CAMERA_POSITION_WORLD);
	float haze = 1.-exp(-d*.00043);
	haze = clamp(haze+.116*COLOR.b+.051*(1.-smoothstep(12.,164.,world.y)),.025,.84);
	float into_sun = max(dot(normalize(world-CAMERA_POSITION_WORLD),sun),0.);
	vec3 air = mix(vec3(.227,.259,.329),vec3(.46,.376,.306),pow(into_sun,6.));
	vec3 result = mix(lit,air,haze);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	result = pow(result,vec3(.4545));
#endif
	ALBEDO = result;
}
