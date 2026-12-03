shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://scripts/presentation/apex_park_landscape.gdshaderinc"

uniform sampler2D rail_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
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
	ALBEDO = painted * mix(vec3(.86, .94, 1.0), tint, safety_paint);
	ROUGHNESS = .87;
}
