shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D aggregate_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D park_atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D line_map : filter_linear, repeat_enable;
uniform float lap_length = 2658.0;
uniform float half_width = 7.4;
uniform vec4 surface_tint : source_color = vec4(1.0);
uniform bool use_bump = true;
uniform bool dry_park_finish = false;
uniform bool matte_track_finish = false;

void fragment() {
	float across = UV.x * 6.0 - half_width;
	float station = 6.0 * UV.y;
	vec2 path = vec2(across, station);
	vec2 datum = texture(line_map, vec2(fract(station / lap_length), 0.5)).rg;
	float distance_to_line = across - (datum.r * 2.0 - 1.0) * half_width;
	vec2 aggregate_uv = path * vec2(.39, .45);
	// The native Park bake carries both aggregate and tangent gradients, so
	// at High we can save two texture reads instead of adding another layer.
	vec3 park = vec3(.5);
	float mineral;
	float stone;
	if (dry_park_finish) {
		park = texture(park_atlas, path * .61).rgb;
		mineral = .283 + (park.r - .50) * .155;
		stone = .283 + (park.r - .50) * .081;
	} else {
		mineral = texture(aggregate_map, aggregate_uv).r;
		stone = texture(aggregate_map, path * .94).r;
	}
	float streak = texture(aggregate_map, path * vec2(2.07, .039) + vec2(.3, 0.0)).r;
	float coarse = texture(aggregate_map, path * vec2(.19, .024)).r;
	float lane = 1.0 - smoothstep(.62, 2.3, abs(distance_to_line));
	float paired = 1.0 - smoothstep(.095, .50, abs(abs(distance_to_line) - .77));
	float rubber = (lane * .11 + paired * .24) * mix(.74, 1.28, datum.g);
	float margin = smoothstep(5.1, 7.5, abs(across)) * .075;
	float weather = (mineral - .283) * 4.35 + (stone - .283) * 1.72 + (coarse - .283) * 1.40;
	weather += (streak - .283) * (1.40 + lane * 1.20);
	// Occasional narrow resurfaced seams along the shoulder leave stronger
	// asphalt variation without changing the surface used by vehicle physics.
	float outer_patch = smoothstep(5.6, 5.69, abs(across)) * (1.0 - smoothstep(6.53, 6.61, abs(across)));
	float segment = fract(station * .014 + step(0.0, across) * .39);
	float patch = smoothstep(.52, .57, segment) * (1.0 - smoothstep(.78, .82, segment));
	float tone = .089 * clamp(1.0 + weather + margin - rubber - outer_patch * patch * .12, .40, 1.60);
	vec3 mineral_tint = dry_park_finish ? vec3(1.073, 1.018, .956) : vec3(1.01, 1.02, 1.07);
	if (dry_park_finish) {
		// Different paving lots use the same filtered stone scan; joints fade
		// across the racing line and are never bright guide marks.
		float wearing_course = smoothstep(.31, .56, coarse) * .12;
		float break_up = sin(station * .028) * .046 + sin(station * .011) * .067;
		float seam = 1.0 - smoothstep(.026, .112, abs(across - 4.65 - break_up));
		seam *= smoothstep(.47, .55, segment) * (1.0 - smoothstep(.81, .92, segment));
		float repaired_shoulder = outer_patch * patch * (.13 + .24 * mineral);
		float braking_rubber = paired * datum.g * mix(.18, .34, clamp(streak, 0.0, 1.0));
		// Paving lots change gradually, with continuous wear through the lap seam.
		float position = TAU * fract(station / lap_length);
		float repave = .027*sin(3.0*position-.6) + .048*sin(5.0*position+1.24);
		tone *= 1.21 + repave + wearing_course - repaired_shoulder - .16 * seam - braking_rubber;
	}
	ALBEDO = tone * mineral_tint * surface_tint.rgb;
	// Rubber and sealed repairs catch the sun at a low viewing angle.
	float polished = max(lane * mix(.58, 1.0, datum.g), outer_patch * patch * .88);
	ROUGHNESS = clamp(.88 - .40 * polished + weather * .13, .46, .96);
	SPECULAR = mix(.30, .54, polished);
	if (dry_park_finish) {
		// Retain the dark, rubbered-in line without a wet-look highlight.
		ROUGHNESS = clamp(.93 - .19 * polished + weather * .11, .71, .98);
		SPECULAR = mix(.16, .24, polished);
	}
	if (matte_track_finish) {
		// Low-angle coastal and alpine light should not bleach the apex.
		ROUGHNESS = clamp(.91 - .22 * polished + weather * .11, .68, .97);
		SPECULAR = mix(.18, .28, polished);
	}
	if (use_bump) {
		NORMAL_MAP = dry_park_finish ? vec3(park.gb,1.0) : texture(normal_map, aggregate_uv).rgb;
		NORMAL_MAP_DEPTH = dry_park_finish ? .47 : .31;
	}
}
