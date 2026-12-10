shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D aggregate_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D line_map : filter_linear, repeat_enable;
uniform float lap_length = 2935.0;
uniform float half_width = 5.8;
uniform bool use_bump = true;
uniform vec4 surface_tint : source_color = vec4(1.0);
uniform bool matte_track_finish = true;
void fragment() {
	float across = UV.x * 6.0 - half_width;
	float station = UV.y * 6.0;
	float phase = TAU * fract(station / lap_length);
	vec2 datum = texture(line_map, vec2(fract(station / lap_length),0.5)).rg;
	float offset = across - (datum.r*2.0-1.0)*half_width;
	float lane = 1.0-smoothstep(.72,2.4,abs(offset));
	float pair = 1.0-smoothstep(.13,.41,abs(abs(offset)-.77));
	vec2 sample_at = vec2(across,station);
	float grit = texture(aggregate_map,sample_at*vec2(.58,.69)).r;
	float grain = texture(aggregate_map,sample_at*vec2(1.39,.047)).r;
	float repairs = .055*sin(phase*6.0)+.036*sin(phase*17.0+.9);
	float shoulder = smoothstep(half_width-.72,half_width-.07,abs(across));
	float seam = exp(-abs(abs(across)-half_width+.88)*14.0) * smoothstep(.5,.8,sin(phase*11.0+step(0.0,across)*1.24));
	float braking = datum.g * pair * mix(.16,.29,smoothstep(.16,.47,grain));
	// Twin wheel paths retain a subtle rubber sheen on straights; braking
	// zones accumulate a little more rubber without painting a uniform stripe.
	float rubber = pair * (.10 + datum.g * .12);
	float tone = .151*(1.0 + repairs + 1.9*(grit-.30) + 1.08*(grain-.30)
		+ .15*shoulder - .10*lane - .12*seam - braking - rubber);
	ALBEDO = clamp(tone,.083,.218)*vec3(.99,1.015,1.038)*surface_tint.rgb;
	ROUGHNESS = clamp(.93-.17*lane-.12*pair+grit*.06,.58,.98);
	SPECULAR = .19;
	if (use_bump) {
		NORMAL_MAP = texture(normal_map, sample_at*.64).rgb;
		NORMAL_MAP_DEPTH = .32;
	}
}
