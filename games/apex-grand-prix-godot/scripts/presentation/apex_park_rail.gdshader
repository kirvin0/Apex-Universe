shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://scripts/presentation/apex_park_landscape.gdshaderinc"

uniform sampler2D rail_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arena_vinyl : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 rail_position;

void vertex() {
	rail_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 painted = texture(rail_atlas, UV).rgb;
	vec3 districts = park_landscape_weights(rail_position);
	float safety_paint = smoothstep(.13, .33, painted.r - painted.b);
	// Keep the familiar amber safety stripe but reduce the fluorescent glare
	// at low angles. Graphite steel, joints and scratches in the atlas remain.
	vec3 tint = mix(vec3(.58, .54, .69), vec3(.72, .68, .64), districts.x);
	tint = mix(tint, vec3(.57, .51, .88), districts.y);
	tint = mix(tint, vec3(.49, .56, .74), districts.z);
	vec3 galvanised = painted * vec3(.90, .96, 1.0);
	float reflector_luma = dot(painted, vec3(.2126,.7152,.0722));
	vec3 reflectors = mix(painted * tint, vec3(reflector_luma*.87,reflector_luma*.67,reflector_luma*.43),.57);
	ALBEDO = mix(galvanised, reflectors*.71, safety_paint);
	float arena_area = step(-174.0, rail_position.x) * (1.0-step(171.0,rail_position.x))
		* step(205.0,rail_position.y) * (1.0-step(284.0,rail_position.y));
	if (arena_area > .5) {
		// The paint lives on the existing guardrail. No extra mesh or
		// transparency pass, no geometry or checkpoint changes.
		float rail_side = step(257.0,rail_position.y);
		float u = fract(rail_position.x * mix(-.047,.047,rail_side) + .21);
		vec3 vinyl = texture(arena_vinyl,vec2(1.0-u, clamp(1.0-fract(UV.y),.004,.996))).rgb;
		float texture_wear = .78 + .26 * dot(painted,vec3(.2126,.7152,.0722));
		ALBEDO = vinyl * texture_wear;
	}
	float flange = smoothstep(.68,.77,abs(fract(UV.y)-.5)*2.0);
	ALBEDO *= 1.0 - .12*flange;
	METALLIC = mix(.40, .05, max(safety_paint,arena_area));
	ROUGHNESS = mix(.62, .83, max(safety_paint,arena_area)) + .07*flange;
	SPECULAR = .21;
}
