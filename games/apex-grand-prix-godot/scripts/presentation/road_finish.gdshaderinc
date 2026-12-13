// Graded aggregate in track metres, shared by the four dry surfaces. The
// shoulder dust and polished rubber are material wear, below paint/live marks.
uniform sampler2D road_grain : filter_linear_mipmap, repeat_enable;

void road_finish(vec2 road, float half_width, float offset, float braking,
		float grazing, bool strip, inout vec3 albedo, inout float roughness,
		inout float specular) {
	// No hard paired skid lines on circuits. Rubber builds up over a broad
	// band around the driving line. Launch lanes have distinct contact paths.
	vec2 streak_uv = road * vec2(.93, .052);
	float grain = texture(road_grain, streak_uv).r;
	float fines = texture(road_grain, road * .37).r;
	float shoulder = smoothstep(half_width - 1.65, half_width, abs(road.x));
	float lane = 1.0 - smoothstep(.44, 2.45, abs(offset) + (grain - .48) * 1.35);
	float worn = lane * mix(.46, 1.0, braking);
	if (strip) {
		float launch = abs(abs(road.x) - 2.6);
		float wheel = 1.0 - smoothstep(.09, .54, abs(launch - .80) + (grain - .48) * .52);
		worn = .27 * (1.0 - smoothstep(.94, 1.63, launch)) + wheel * .69;
	}
	float aggregate = clamp((fines - .5) * 1.55 + (grain - .5) * .95, -.34, .33);
	float polish = clamp(worn * (1.08 - aggregate * 1.5), 0.0, 1.0);
	vec3 dust = mix(vec3(1.0), vec3(1.24, 1.13, .99), shoulder);
	albedo *= dust * (1.0 + aggregate - .34 * polish);
	// A soft, broken reflection at a shallow angle, never a wet mirror.
	roughness = clamp(roughness - .20 * polish + .13 * aggregate, .55, .97);
	specular = mix(specular, .41, polish * grazing);
}
