uniform vec4 paint_color : source_color = vec4(1.0);
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_base_map = false;
uniform bool detailed = true;
uniform float local_specular = 1.0;
// Metallic base, clear coat roughness, shoulder curvature, belt height (m).
uniform vec4 finish_profile = vec4(.48, .21, .14, .75);
uniform vec4 ground_plane = vec4(0.0,1.0,0.0,0.0);
varying vec3 world_position;
varying float panel;

void vertex() {
	vec4 point = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world_position = point.xyz;
	panel = dot(point, ground_plane) / finish_profile.w;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	vec3 up = mat3(VIEW_MATRIX) * ground_plane.xyz;
	float flank = 1.0 - abs(dot(n,up));
	// Carry a soft roll from the rocker to the shoulder across separate
	// painted panels. Follow body pitch/bank and preserve hard crease normals.
	float shoulder = smoothstep(.52, 1.08, panel);
	float rocker = 1.0 - smoothstep(.14, .59, panel);
	if (detailed) {
		n = normalize(n + up * (shoulder - rocker * .77 - .25) * flank * finish_profile.z);
	}
	NORMAL = n;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float coat = .103 + .66 * edge * edge * edge;
	vec3 base = paint_color.rgb;
	if (has_base_map) { base *= texture(base_map, UV).rgb; }
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	vec3 radiance = reflected_venue(ray, world_position, detailed ? .58 : 2.8);
	// The underside receives less sky light. Keep broad coloured metallic
	// reflections separate from the sharp, colourless dielectric finish.
	float occlusion = 1.0 - .44 * rocker - .16 * (1.0 - shoulder) * flank;
	if (studio) {
		ALBEDO = base * (1.0 - coat) * occlusion;
		METALLIC = finish_profile.x;
		ROUGHNESS = detailed ? finish_profile.y : .32;
		SPECULAR = .46;
		EMISSION = radiance * (coat + base * (.14 + .14 * shoulder)) * occlusion;
	} else {
		// Supply incident energy to the renderer's split-sum GGX evaluation.
		// The dielectric topcoat shares its Fresnel between base and reflection.
		vec3 incident = OUTPUT_IS_SRGB ? pow(max(radiance,vec3(.0)),vec3(2.2)) : radiance;
		float fresnel=.042+.958*edge*edge*edge*edge*edge;
		float variance = min(.085,.29*dot(fwidth(n),fwidth(n)));
		float width = detailed ? finish_profile.y : .32;
		float clarity=clamp(1.-variance*5.2,.37,1.);
		float luminance=dot(incident,vec3(.2126,.7152,.0722));
		// Compress bright skies before the clear layer; preserve the hue of
		// the base and headroom for direct highlights on light liveries.
		incident*=1.35/(1.+.84*luminance);
		float value=dot(base,vec3(.2126,.7152,.0722));
		float pale=smoothstep(.61,.91,OUTPUT_IS_SRGB?value:sqrt(max(value,0.)));
		incident*=1.-.26*pale;
		incident*=mix(.45,1.,smoothstep(-.85,.04,dot(n,up)));
		RADIANCE=vec4(incident,local_specular*(.965));
		ALBEDO=base*(1.-.46*fresnel)*mix(1.,OUTPUT_IS_SRGB?.78:.58,pale);
		METALLIC=finish_profile.x*.71;
		ROUGHNESS=sqrt(width*width+variance);
		SPECULAR=.47;
		CLEARCOAT=.66*clarity;
		CLEARCOAT_ROUGHNESS=sqrt(.038+variance);
		AO=occlusion;
#ifdef LOCAL_BORE
		vec4 cell=irradiance_cell(world_position,length(VERTEX));
		Bore bay=line_at(world_position);
		float opening=1.-smoothstep(.0,22.,min(bay.ends.x,bay.ends.y));
		IRRADIANCE=valley_fill(world_position,mat3(INV_VIEW_MATRIX)*n,cell,bay.depth,opening);
#endif
	}
}
