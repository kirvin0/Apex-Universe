shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D canopy_mask : filter_linear_mipmap, repeat_disable;
uniform float canopy_extent;
uniform bool detailed = true;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 p = world_p;
	vec3 n = normalize(world_n);
	float coarse = texture(grain_map, p.xz * 0.012).r;
	float mid = detailed ? texture(grain_map, p.xz * 0.075).r : 0.5;
	float fine = detailed ? texture(grain_map, p.xz * 0.47).r : 0.5;
	float slope = 1.0 - smoothstep(0.35, 0.91, abs(n.y));
	float contour = p.y + 13.0 * sin(p.x * 0.021 + p.z * 0.016) + (coarse - 0.5) * 32.0;
	float high_alpine = smoothstep(78.0, 133.0, contour);
	float talus = clamp(slope * 0.58 + smoothstep(0.47, 0.88, 1.0 - abs(mid - 0.5) * 2.0) * high_alpine * 0.18, 0.0, 0.72);
	float fissure = smoothstep(0.61, 0.91, sin(p.x * 0.073 - p.z * 0.047 + coarse * 2.2));
	float paint_luma = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	float painted_snow = smoothstep(0.71, 0.92, paint_luma);
	vec3 paint = mix(COLOR.rgb, vec3(0.60, 0.68, 0.70), painted_snow * 0.37);
	vec3 meadow = paint * (0.81 + coarse * 0.29 + (mid - 0.5) * 0.20 + (fine - 0.5) * 0.08);
	meadow *= vec3(0.98 + (coarse - 0.5) * 0.06, 1.0, 0.96 + (mid - 0.5) * 0.07);
	vec3 rock = mix(vec3(0.245, 0.258, 0.245), vec3(0.43, 0.425, 0.37), coarse);
	rock *= 0.92 + 0.12 * fissure;
	vec3 base = mix(meadow, rock, talus);
	float snow_patch = smoothstep(0.24, 0.76, mid * 0.63 + fine * 0.37);
	float snow = high_alpine * (1.0 - slope * 0.70) * mix(0.20, 0.66, snow_patch);
	vec3 snow_tint = vec3(0.57, 0.65, 0.68) * (0.97 + fine * 0.06);
	base = mix(base, snow_tint, snow);
	float micro = detailed ? ((fine - 0.5) * 0.09 + (mid - 0.5) * 0.12) : (coarse - 0.5) * 0.10;
	ALBEDO = clamp(base * (0.97 + 0.07 * sin(p.x * 0.018 + p.z * 0.022)) + micro, vec3(0.0), vec3(1.0));
	ALBEDO = art_to_scene(ALBEDO);
	// Keep the painted altitude and snow transitions. Blackstone supplies the
	// shorter grass, needle litter and rock grain at driving distances.
	vec2 turf_uv = mat2(vec2(.86,.51),vec2(-.51,.86)) * p.xz * .19;
	vec3 turf = texture(meadow_map,turf_uv).rgb;
	float canopy = texture(canopy_mask,p.xz/canopy_extent+.5).r;
	vec3 ground = turf * vec3(.42,.80,.69);
	if (detailed) {
		vec3 litter = texture(floor_map,p.xz*.124).rgb;
		float woodland = max(canopy,smoothstep(.45,.76,coarse*.7+mid*.3)*.65) * (1.-high_alpine);
		ground = mix(ground,litter*vec3(.53,.86,.72),woodland*.54);
		vec2 rock_uv = vec2(abs(n.x)>abs(n.z) ? p.z : p.x,p.y);
		vec3 strata = texture(stone_map,rock_uv*.135).rgb;
		ground = mix(ground,strata*vec3(.83,.91,.96),slope);
	}
	ALBEDO = mix(ALBEDO,ground,(1.-snow)*mix(.53,.19,high_alpine)*(1.-.6*painted_snow));
	ALBEDO *= 1.-canopy*.55;
	ROUGHNESS = 0.96;
}
