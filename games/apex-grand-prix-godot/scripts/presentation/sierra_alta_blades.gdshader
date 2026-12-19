shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, specular_disabled;

uniform float fade_end = 48.;

void vertex() {
	// Sink tips into the turf before a group leaves its visibility range.
	float distance_m = length((MODELVIEW_MATRIX * vec4(VERTEX,1.)).xyz);
	VERTEX.y = mix(VERTEX.y,-.038,smoothstep(.43*fade_end,fade_end,distance_m));
}

void fragment() {
	// The thin two-sided leaves receive light like the ground under them.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 tip = mix(vec3(.244,.42,.201),vec3(.371,.523,.253),COLOR.r);
	ALBEDO = art_to_scene(mix(vec3(.106,.212,.088),tip,COLOR.g));
	ROUGHNESS = 1.;
}
