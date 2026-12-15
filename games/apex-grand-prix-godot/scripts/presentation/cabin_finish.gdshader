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
uniform vec4 boot_axis = vec4(0.0);
uniform vec3 boot_offset = vec3(0.0);
uniform mat4 rest_to_car;
uniform sampler2D cavity : filter_linear, repeat_disable;
varying vec3 sample_pos;
varying vec3 part_space;

// The volume follows the cabin through steering, roll and bank. Sample
// a little outside the skin to reject self-occlusion on thin panels.
float ambient_visibility(vec3 p) {
	vec3 v = clamp(p * 64.0 + vec3(72.,0.,88.), vec3(.5), vec3(143.5,95.5,143.5));
	float layer = v.z - .5;
	vec2 slices = vec2(floor(layer), min(143.,floor(layer)+1.));
	vec2 rows = floor(slices / 12.);
	vec4 tile = vec4(slices - rows * 12., rows).xzyw;
	vec4 uv = (tile + v.xyxy / vec4(144.,96.,144.,96.)) / 12.;
	float open = mix(texture(cavity, uv.xy).r, texture(cavity, uv.zw).r, fract(layer));
	return mix(.26, 1.07, smoothstep(.10,.71,open));
}

void vertex() {
	part_space = VERTEX;
	sample_pos = (rest_to_car * vec4(VERTEX + .013 * NORMAL, 1.0)).xyz;
	VERTEX += boot_offset * smoothstep(0.0, 1.0, dot(vec4(VERTEX, 1.0), boot_axis));
}

void fragment() {
	vec2 uv = UV;
	if (brushed) {
		// Lathe lines on the shift ball and fine brushing on the flat spokes.
		uv = vec2(part_space.x + part_space.z, part_space.y + 0.18 * part_space.z) * vec2(0.57, 6.7);
	}
	vec2 thread = texture(grain, uv).rg * 2.0 - 1.0;
	float contrast = clamp(thread.x + thread.y * 0.57, -0.75, 0.75);
	float light = ambient_visibility(sample_pos);
	vec3 surface = tint * (1.0 + contrast * weave) * light;
	float edge = pow(1.0 - max(dot(VIEW, NORMAL), 0.0), 3.0);
	ALBEDO = surface * (1.0 + (1.0 - metal) * edge * 0.48);
	METALLIC = metal;
	ROUGHNESS = clamp(rough - contrast * 0.15, 0.1, 0.99);
	SPECULAR = mix(0.31, 0.49, metal) * light;
	CLEARCOAT = coat * light;
	CLEARCOAT_ROUGHNESS = 0.28;
	if (brushed) {
		NORMAL = normalize(NORMAL + (mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX))[1] * thread.y * relief);
	} else if (relief > .0) {
		NORMAL_MAP = vec3(thread * 0.5 + 0.5, 1.0);
		NORMAL_MAP_DEPTH = relief;
	}
}
