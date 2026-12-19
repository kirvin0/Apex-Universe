shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://scripts/presentation/road_edge_paint.gdshaderinc"
#include "res://scripts/presentation/road_finish.gdshaderinc"

uniform sampler2D aggregate_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D park_atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D line_map : filter_linear, repeat_enable;
uniform float lap_length = 2658.0;
uniform float half_width = 7.4;
uniform vec4 surface_tint : source_color = vec4(1.0);
uniform bool dry_park_finish = false;
uniform bool matte_track_finish = false;

// Road UVs carry metre-scale longitudinal and lateral coordinates. Keep the
// braking map a continuous function of the existing driving line and radius.
void park_course(vec2 road, vec2 datum, float distance_to_line, out vec3 color,
		out float roughness, out vec3 tangent_normal) {
	vec3 mineral = texture(park_atlas, road * vec2(.76, .76)).rgb;
	vec2 cross_axis = vec2(road.x * .135 + road.y * .013, road.y * .057);
	vec3 paving = texture(park_atlas, cross_axis).rgb;
	float polish = exp(-.36 * distance_to_line * distance_to_line);
	// Repeated passes polish a broad lane. Distinct tyre prints come from racing cars.
	// Feather paired wear bands into the broader racing line at distance.
	float tread = 1.0 - smoothstep(.075, .38, abs(abs(distance_to_line) - .81));
	tread *= (1.0 - smoothstep(.12, .48, fwidth(distance_to_line))) * mix(.25, 1.0, datum.g);
	float rubber = polish * mix(.08, .15, datum.g) + tread * (.045 + .075 * smoothstep(.33, .61, paving.r));
	float phase = TAU * road.y / lap_length;
	float paving_lot = .040 * sin(phase * 3.0 - .65) + .065 * sin(phase * 7.0 + .84);
	float f = smoothstep(4.4, 6.7, abs(road.x));
	float shoulder = f * (.08 + .18 * smoothstep(.33, .61, paving.r));
	float seam_x = 5.34 + sin(phase * 19.0) * .057;
	float seam_width = max(.035, fwidth(road.x));
	float seam = 1.0 - smoothstep(seam_width, .095 + seam_width, abs(abs(road.x) - seam_x));
	float repairs = smoothstep(.40, .52, paving.r);
	float tone = .118 * clamp(1.0 + (mineral.r - .48) * 1.63
		+ (paving.r - .48) * .83 + paving_lot + shoulder - rubber - seam * repairs * .17, .50, 1.46);
	// Cool mineral chips, warmer dust outside the wheel tracks.
	vec3 tint = mix(vec3(.94, 1.0, 1.04), vec3(1.13, 1.02, .87), f * .62);
	// Directional, broken binder streaks using the existing packed atlas.
	float dragged = texture(park_atlas, road * vec2(1.72,.046)).r - .48;
	float edge_dust = smoothstep(6.65,7.4,abs(road.x)) * smoothstep(.36,.63,paving.r);
	color = tint * tone * (1.0 + dragged * (.36 + .64 * polish));
	color = mix(color, vec3(.24,.205,.157), edge_dust*.34);
	roughness = clamp(.965 - .105 * polish - .045 * tread + .13 * (mineral.r-.48), .79, .99);
	vec2 slope = mineral.gb * 2.0 - 1.0;
	tangent_normal = vec3(mineral.gb, sqrt(max(.05, 1.0 - dot(slope, slope)))*.5+.5);
}

void fragment() {
	float across = UV.x * 6.0 - half_width;
	float station = 6.0 * UV.y;
	vec2 path = vec2(across, station);
	vec2 datum = texture(line_map, vec2(fract(station / lap_length), 0.5)).rg;
	float distance_to_line = across - (datum.r * 2.0 - 1.0) * half_width;
	vec2 aggregate_uv = path * vec2(.39, .45);
	if (dry_park_finish) {
		vec3 color;
		float roughness;
		vec3 tangent_normal;
		park_course(path, datum, distance_to_line, color, roughness, tangent_normal);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		ALBEDO = color;
#else
		ALBEDO = color * surface_tint.rgb;
#endif
		ROUGHNESS = roughness;
		SPECULAR = .155;
		if (use_bump) {
			NORMAL_MAP = tangent_normal;
			NORMAL_MAP_DEPTH = .73;
		}
	} else {
		float mineral = texture(aggregate_map, aggregate_uv).r;
		float stone = texture(aggregate_map, path * .94).r;
		float streak = texture(aggregate_map, path * vec2(2.07, .039) + vec2(.3, 0.0)).r;
		float coarse = texture(aggregate_map, path * vec2(.19, .024)).r;
		float lane = 1.0 - smoothstep(.62, 2.3, abs(distance_to_line));
		float rubber = lane * mix(.08, .15, datum.g);
		float margin = smoothstep(5.1, 7.5, abs(across)) * .075;
		float weather = (mineral - .283) * 4.35 + (stone - .283) * 1.72 + (coarse - .283) * 1.40;
		weather += (streak - .283) * (1.40 + lane * 1.20);
		// Occasional narrow resurfaced seams along the shoulder leave stronger
		// asphalt variation without changing the surface used by vehicle physics.
		float outer_patch = smoothstep(5.6, 5.69, abs(across)) * (1.0 - smoothstep(6.53, 6.61, abs(across)));
		float segment = fract(station * .014 + step(0.0, across) * .39);
		float patch = smoothstep(.52, .57, segment) * (1.0 - smoothstep(.78, .82, segment));
		float tone = .089 * clamp(1.0 + weather + margin - rubber - outer_patch * patch * .12, .40, 1.60);
		vec3 mineral_tint = vec3(1.01, 1.02, 1.07);
		ALBEDO = tone * mineral_tint * surface_tint.rgb;
		// Rubber and sealed repairs catch the sun at a low viewing angle.
		float polished = max(lane * mix(.58, 1.0, datum.g), outer_patch * patch * .88);
		ROUGHNESS = clamp(.88 - .40 * polished + weather * .13, .46, .96);
		SPECULAR = mix(.30, .54, polished);
		if (matte_track_finish) {
			// Low-angle coastal and alpine light should not bleach the apex.
			ROUGHNESS = clamp(.91 - .22 * polished + weather * .11, .68, .97);
			SPECULAR = mix(.18, .28, polished);
		}
		if (use_bump) {
			NORMAL_MAP = texture(normal_map, aggregate_uv).rgb;
			NORMAL_MAP_DEPTH = .31;
		}
	}
	if (use_bump) {
		float grazing = 1.0 - abs(dot(VIEW, NORMAL));
		road_finish(path, half_width, distance_to_line, datum.g, grazing, !dry_park_finish,
			ALBEDO, ROUGHNESS, SPECULAR);
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The aggregate and rubber masks were authored as display contrast.
	// Restore their modulation around the asphalt midtone in linear light.
	// Paint is applied below, with its own coverage and roughness.
	if (dry_park_finish) {
		float grain = dot(ALBEDO, vec3(.2126,.7152,.0722));
		ALBEDO *= surface_tint.rgb * clamp(grain / .135, .48, 1.5);
	}
	IRRADIANCE=verge_light;
	RADIANCE=binder_response(UV.y*6.,datum,distance_to_line,NORMAL,VIEW,mat3(INV_VIEW_MATRIX),ALBEDO,ROUGHNESS,SPECULAR);
#endif
	if (paint_edges) {
		vec4 paint = road_edge(UV * 6.0, half_width);
		if (dry_park_finish) {
			// Keep the integrated stripe coverage, lift the clean paint only.
			paint.rgb = min(paint.rgb * 1.09, vec3(.96));
			SPECULAR = mix(SPECULAR, .21, paint.a);
		}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		RADIANCE.a*=1.-paint.a;
#endif
		ALBEDO = mix(ALBEDO, paint.rgb, paint.a);
		ROUGHNESS = mix(ROUGHNESS, .9, paint.a);
	}
}
