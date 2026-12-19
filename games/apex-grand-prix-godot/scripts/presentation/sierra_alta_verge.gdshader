shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, specular_disabled;

// The Blackstone grass scan provides structure only. Its dry colours never
// enter the palette, even where the high mountain meadow meets the kerbs.
uniform sampler2D turf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool fine_grain = false;
varying vec3 world_p;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	// Both imported banks use one transverse coordinate, in units of 11 m.
	float offset = abs(UV.x * 11. - 13.);
	vec2 p = world_p.xz;
	vec2 cut = mat2(vec2(.84,.543),vec2(-.543,.84)) * p;
	float broad = texture(turf, cut * .046).g;
	float grain = texture(turf, p * .287).g;
	float fibre = fine_grain ? texture(turf, cut * .85).g : grain;
	float cover = smoothstep(.29,.47,.54*broad+.46*grain);
	float edge = smoothstep(5.78,6.52,offset);
	float outer = smoothstep(8.7,12.95,offset);
	// A strip cut parallel to the kerb gives way to a deeper, uneven sward.
	float pass = cos((offset + (broad-.38)*.43)*3.95);
	float comb = .055*pass*(1.-outer)*edge;
	vec3 leaf = mix(vec3(.148,.284,.142),vec3(.304,.429,.2),cover);
	leaf += vec3(-.013,.002,.023)*smoothstep(42.,94.,world_p.y);
	leaf *= (1.+comb+(grain-.38)*.93+(fibre-.38)*1.12);
	leaf *= (.82+.18*edge)*(1.-outer*.087-.26*smoothstep(12.32,13.,offset));
	ALBEDO = art_to_scene(clamp(leaf,vec3(.055,.122,.048),vec3(.41,.59,.29)));
	ROUGHNESS = 1.;
}
