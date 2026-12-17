shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D finish_data : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 finish_tint : source_color = vec3(1.0);
uniform bool vertex_paint = true;
uniform bool mineral_ground = false;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	// Dominant-face mapping keeps poles, fascia and concrete at the same
	// physical texel size without extra texture reads or UV authoring.
	vec2 side = mix(world_position.xy, world_position.zy, step(n.z, n.x));
	vec2 coord = mix(side, world_position.xz, step(max(n.x,n.z), n.y));
	// Use a single world-space LOD on each face, including bevel junctions.
	vec3 pattern = textureLod(finish_data, coord * (mineral_ground ? .54 : .39),
		clamp(log2(max(.001, length(fwidth(world_position))) * 192.0), 0.0, 9.0)).rgb;
	vec3 pigment = finish_tint;
	if (vertex_paint) {
		pigment *= COLOR.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		pigment = pow(max(pigment,vec3(0.0)), vec3(.4545));
#endif
	}
	float blue = smoothstep(.014,.13,pigment.b-pigment.r) * (1.0 - smoothstep(.49,.74,pigment.b));
	float graphite = 1.0 - smoothstep(.19,.42,max(pigment.r,max(pigment.g,pigment.b)));
	float dust = smoothstep(.44,.67,pattern.b) * (1.0-blue*.90) * (.36+n.y*.64);
	float grain = mix(pattern.r, pattern.g, graphite);
	float finish = .89 + grain * .23 - .085 * dust;
	if (mineral_ground) {
		finish = .64 + .48*pattern.r + .25*pattern.b;
	}
	ALBEDO = pigment * finish;
	if (!mineral_ground) {
		// Cool sky sheen on vertical blue glazing, leaving white lettering intact.
		float glass = blue * (1.0 - n.y);
		float edge = 1.0 - abs(dot(VIEW, NORMAL));
		ALBEDO = mix(ALBEDO, vec3(.48,.65,.76), glass * (.045 + .21 * edge * edge));
		ALBEDO *= 1.0 + .045 * smoothstep(.6,.9,pigment.r) * (1.0 - dust);
	}
	ROUGHNESS = mineral_ground ? .96 : clamp(.84 - .47*blue - .17*graphite + .20*(grain-.5), .29, .96);
	SPECULAR = .19 + .15*blue;
	METALLIC = mineral_ground ? 0.0 : .18*graphite*(1.0-blue);
}
