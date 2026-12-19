shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"

uniform sampler2D concrete : source_color, filter_linear_mipmap, repeat_enable;
// This is the SDR output of the separate planar camera, including its
// Filmic transform. Decode before compositing into the floor's HDR light.
#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform sampler2D reflected_car : source_color, filter_linear, repeat_disable;
uniform float reflection_strength = 0.0;
uniform bool workbench = false;
uniform float display_radius = 3.35;
varying vec2 floor_point;

void vertex() {
	floor_point = VERTEX.xz;
}

void fragment() {
	vec2 p = floor_point;
	vec2 tile = abs(fract((p + vec2(0.6, 0.0)) / 1.2) - 0.5);
	float joint = smoothstep(0.488, 0.500, max(tile.x, tile.y));
	float radius = length(p);
	float recess = 1.0 - smoothstep(display_radius - 0.01, display_radius + 0.04, radius);
	float rail = abs(radius - display_radius);
	float outline = 1.0 - smoothstep(0.01, 0.032, rail);
	float angle = atan(p.x, p.y);
	float segments = smoothstep(0.49, 0.75, cos((angle - 0.59) * 2.0));
	float lamp = (1.0 - smoothstep(0.011, 0.024, rail)) * segments;
	float lamp_bleed = exp(-rail * 9.5) * segments;
	float noise = texture(concrete, p / 2.7).r;
	float stretched = texture(concrete, vec2(p.x * 1.6, p.y * 0.12)).r;
	float gloss = 0.55 + 0.28 * noise + 0.17 * stretched;
	float windows = exp(-abs(p.y-2.9)*0.19) * exp(-pow(abs(p.x-0.9)*0.14,2.0));
	float bars = 0.42 + 0.58 * smoothstep(0.04,0.24,abs(fract((p.x + p.y*0.24) / 1.62)-0.5));
	float lamp_streak = exp(-pow(abs(p.x+2.3+p.y*0.31)*1.6,2.0)) * exp(-abs(p.y+1.1)*0.32);
	vec3 concrete_color = mix(vec3(0.013,0.030,0.046),vec3(0.046,0.085,0.115),noise);
	ALBEDO = concrete_color * (1.0 - joint*0.24 - recess*0.17 - outline*0.38);
	METALLIC = 0.16;
	ROUGHNESS = mix(0.43, 0.57, noise);
	SPECULAR = 0.25;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The separate camera owns the reflected car. A second broad studio
	// highlight in the same polished area would hide both wheels and seams.
	RADIANCE = vec4(0.,0.,0., .925);
#endif
	EMISSION = (vec3(0.15,0.37,0.54) * windows * bars * 0.59
		+ vec3(0.61,0.36,0.16) * lamp_streak * 0.12) * gloss * (1.0-joint*0.4)
		+ vec3(1.0,0.74,0.43) * (lamp*1.55 + lamp_bleed*0.095 + outline*0.11);
	if (workbench) {
		float ticks = smoothstep(.91,.995,cos(angle*96.0)) * (1.-smoothstep(.043,.047,rail));
		ALBEDO = vec3(.022, .033, .048) * (.85 + .15*noise);
		EMISSION = vec3(.042, .076, .114) * (1.-smoothstep(.15, 2.45, radius / display_radius))
			+ vec3(.29, .49, .62) * (.34*ticks+.15*outline+.13*lamp + .075*lamp_bleed);
	}
	if(!OUTPUT_IS_SRGB) {
		// Floor dye and reflected window streaks were painted in display
		// space. Keep the actual strip radiance linear, including its peak.
		vec3 fixture = workbench ? vec3(0.) : vec3(1.,.74,.43)*lamp*1.55;
		ALBEDO = art_to_scene(ALBEDO);
		EMISSION = art_to_scene(max(EMISSION-fixture,vec3(0.)))+fixture;
	}
	if (reflection_strength > 0.0) {
		float blur = 0.0038 + 0.0022 * noise;
		vec2 uv = vec2(1.0-SCREEN_UV.x, SCREEN_UV.y);
		vec3 reflected = texture(reflected_car, uv).rgb * 0.40;
		reflected += texture(reflected_car, uv + vec2(blur,blur)).rgb * 0.15;
		reflected += texture(reflected_car, uv + vec2(-blur,blur)).rgb * 0.15;
		reflected += texture(reflected_car, uv + vec2(blur,-blur)).rgb * 0.15;
		reflected += texture(reflected_car, uv - vec2(blur,blur)).rgb * 0.15;
		vec3 weight = vec3(.57,.78,.97)*reflection_strength*(.72+.28*noise);
		EMISSION += OUTPUT_IS_SRGB ? reflected*weight : recover_display(reflected)*mix(art_to_scene(weight),weight,0.28);
	}
}
