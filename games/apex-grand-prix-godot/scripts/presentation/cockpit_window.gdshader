shader_type spatial;
render_mode blend_mix, cull_disabled, shadows_disabled;

uniform vec3 glass_tint : source_color = vec3(.69, .79, .84);
uniform float tint_strength : hint_range(0.0, 0.35) = .09;
uniform bool cabin_view = false;
uniform bool studio = false;
uniform bool moving_window = false;
uniform vec3 track_offset = vec3(0.0);
uniform vec4 cassette_plane = vec4(0.0,1.0,0.0,0.0);
varying vec3 glass_world;

void vertex() {
	VERTEX += track_offset;
	glass_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (moving_window && dot(cassette_plane, vec4(glass_world, 1.0)) < 0.0) {
		discard;
	}
	vec3 normal = normalize(NORMAL);
	vec3 view = normalize(VIEW);
	if (dot(normal, view) < 0.0) {
		normal = -normal;
	}
	float edge = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float fresnel = edge * edge * edge * edge * edge;
	// Let the environment and local probes supply the reflected image.
	NORMAL = normal;
	ALBEDO = glass_tint * .28;
	ROUGHNESS = studio ? .065 : .085;
	METALLIC = cabin_view ? .18 : .68;
	SPECULAR = .58;
	ALPHA = cabin_view ? .019 + .075 * fresnel : tint_strength + .43 * fresnel;
}
