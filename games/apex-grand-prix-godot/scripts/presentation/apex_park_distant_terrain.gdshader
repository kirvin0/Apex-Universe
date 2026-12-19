shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, fog_disabled;

uniform vec3 haze_tint : source_color = vec3(0.39, 0.51, 0.65);
uniform float haze_density = 0.00018;

varying float horizon_depth;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform bool summit = false;
uniform sampler2D mineral : filter_linear_mipmap, repeat_enable;
varying vec3 ridge;
varying vec3 flank;
#endif

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	horizon_depth = length(world_position.xz);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	ridge = world_position;
	flank = MODEL_NORMAL_MATRIX * NORMAL;
#endif
}

void fragment() {
	float haze = clamp(1.0 - exp(-haze_density * horizon_depth), 0.0, 0.42);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The range carries the finished, distance-graded palette. Using it
	// directly as diffuse reflectance gave ice-white rock in the linear
	// scene. Split out the scattered sky radiance, once, in scene space.
	vec3 paint = art_to_scene(COLOR.rgb);
	if (summit) {
		// Irregular snow line follows height, slope and the material grain.
		// Keep the coarse massifs' outline and use only world-fixed detail.
		vec2 chart = ridge.xz + ridge.y * vec2(.37,-.53);
		float grain = texture(mineral,chart * .0035).r;
		float scree = texture(mineral,chart * .016).r;
		float ledge = .59 * grain + .41 * scree - .5;
		float altitude = ridge.y + ledge * 119. - 86.*(1.-abs(normalize(flank).y));
		float cap = smoothstep(328.,439.,altitude);
		paint = mix(paint * clamp(1.0+.54*ledge,.65,1.22),vec3(.39,.50,.61),cap*.62);
	}
	ALBEDO = paint*(1.-haze);
	EMISSION = haze_tint*vec3(.59,.83,1.08)*haze;
#else
	ALBEDO = mix(COLOR.rgb, haze_tint, haze);
#endif
	ROUGHNESS = 1.0;
}
