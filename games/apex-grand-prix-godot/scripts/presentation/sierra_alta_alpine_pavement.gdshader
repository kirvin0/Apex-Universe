shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://scripts/presentation/road_edge_paint.gdshaderinc"
#include "res://scripts/presentation/road_finish.gdshaderinc"
uniform sampler2D aggregate_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D line_map : filter_linear, repeat_enable;
uniform float lap_length = 2935.0;
uniform float half_width = 5.8;
uniform vec4 surface_tint : source_color = vec4(1.0);
uniform bool matte_track_finish = true;
void fragment() {
	float across = UV.x * 6.0 - half_width;
	float station = UV.y * 6.0;
	float phase = TAU * fract(station / lap_length);
	vec2 datum = texture(line_map, vec2(fract(station / lap_length),0.5)).rg;
	float offset = across - (datum.r*2.0-1.0)*half_width;
	float lane = 1.0-smoothstep(.72,2.4,abs(offset));
	vec2 sample_at = vec2(across,station);
	float grit = texture(aggregate_map,sample_at*vec2(.58,.69)).r;
	float grain = texture(aggregate_map,sample_at*vec2(1.39,.047)).r;
	float repairs = .055*sin(phase*6.0)+.036*sin(phase*17.0+.9);
	float shoulder = smoothstep(half_width-.72,half_width-.07,abs(across));
	float seam = exp(-abs(abs(across)-half_width+.88)*14.0) * smoothstep(.5,.8,sin(phase*11.0+step(0.0,across)*1.24));
	float rubber = lane * mix(.08,.16,datum.g);
	float tone = .151*(1.0 + repairs + 1.9*(grit-.30) + 1.08*(grain-.30)
		+ .15*shoulder - .12*seam - rubber);
	ALBEDO = clamp(tone,.083,.218)*vec3(.99,1.015,1.038)*surface_tint.rgb;
	ROUGHNESS = clamp(.93-.13*lane+grit*.06,.58,.98);
	SPECULAR = .19;
	if (use_bump) {
		NORMAL_MAP = texture(normal_map, sample_at*.64).rgb;
		NORMAL_MAP_DEPTH = .32;
	}
	if (use_bump) {
		float grazing = 1.0 - abs(dot(VIEW, NORMAL));
		road_finish(sample_at, half_width, offset, datum.g, grazing, false,
			ALBEDO, ROUGHNESS, SPECULAR);
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Recover the modulation of the authored aggregate without changing
	// the coverage or colour of the analytically filtered edge lines.
	float binder=clamp(tone,.083,.218);
	ALBEDO*=.91*clamp(binder/.157,.52,1.35);
#endif
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	IRRADIANCE=verge_light;
	RADIANCE=binder_response(UV.y*6.,datum,offset,NORMAL,VIEW,mat3(INV_VIEW_MATRIX),ALBEDO,ROUGHNESS,SPECULAR);
#endif
	if (paint_edges) {
		vec4 paint = road_edge(UV * 6.0, half_width);
		ALBEDO = mix(ALBEDO, mix(vec3(.26,.292,.302), paint.rgb * vec3(.78,.83,.88), .42), paint.a);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		RADIANCE.a*=1.-paint.a;
#endif
		ROUGHNESS = mix(ROUGHNESS, .9, paint.a);
	}
}
