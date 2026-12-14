shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Grain is tied to authored metric UVs. Mipmaps filter the grain before it
// becomes smaller than a pixel on the driver camera or in the mirrors.
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color;
uniform float metal;
uniform float rough;
uniform float relief;
uniform float weave;
uniform float coat;
uniform bool brushed;
varying vec3 part_space;

void vertex() {
	part_space = VERTEX;
}

void fragment() {
	vec2 uv = UV;
	if (brushed) {
		// Lathe lines on the shift ball and fine brushing on the flat spokes.
		uv = vec2(part_space.x + part_space.z, part_space.y + 0.18 * part_space.z) * vec2(0.57, 6.7);
	}
	vec2 thread = texture(grain, uv).rg * 2.0 - 1.0;
	float contrast = clamp(thread.x + thread.y * 0.57, -0.75, 0.75);
	vec3 surface = tint * (1.0 + contrast * weave);
	float edge = pow(1.0 - max(dot(VIEW, NORMAL), 0.0), 3.0);
	ALBEDO = surface * (1.0 + (1.0 - metal) * edge * 0.48);
	METALLIC = metal;
	ROUGHNESS = clamp(rough - contrast * 0.15, 0.1, 0.99);
	SPECULAR = mix(0.34, 0.55, metal);
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.28;
	if (brushed) {
		NORMAL = normalize(NORMAL + (mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX))[1] * thread.y * relief);
	} else {
		NORMAL_MAP = vec3(thread * 0.5 + 0.5, 1.0);
		NORMAL_MAP_DEPTH = relief;
	}
}
