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
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-view, normal);
	float sky = smoothstep(-.06, .6, ray.y);
	vec3 reflection = mix(vec3(.13,.18,.23), vec3(.56,.73,.92), sky);
	if (studio) {
		// World-space softboxes follow the viewing angle without a screen copy.
		float strip = smoothstep(.921, .971, dot(ray, normalize(vec3(.37,.9,.28))));
		float rim = smoothstep(.942, .984, dot(ray, normalize(vec3(-.6,.73,-.3))));
		reflection = mix(vec3(.12,.18,.24), vec3(.91,.87,.78), max(strip, rim*.77));
	}
	ALBEDO = glass_tint * .65;
	ROUGHNESS = .075;
	METALLIC = 0.0;
	SPECULAR = .45;
	EMISSION = reflection * (cabin_view ? .16 + .10 * fresnel : .21 + .26 * fresnel);
	ALPHA = cabin_view ? .024 + .095 * fresnel : tint_strength + .26 * fresnel;
}
