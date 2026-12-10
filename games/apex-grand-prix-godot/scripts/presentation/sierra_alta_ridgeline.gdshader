shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D alpine_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 shale : source_color = vec4(0.30, 0.35, 0.38, 1.0);
uniform vec4 limestone : source_color = vec4(0.47, 0.51, 0.50, 1.0);
uniform vec4 alpine_snow : source_color = vec4(0.68, 0.75, 0.77, 1.0);
uniform float snowline = 128.0;
uniform bool close_strata = false;
uniform bool vertex_paint = false;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 p = world_position;
	vec3 n = normalize(world_normal);
	float facing = abs(n.y);
	float coarse = texture(alpine_grain, p.xz * 0.008).r;
	float grit = texture(alpine_grain, p.xz * 0.105).r;
	float micro = texture(alpine_grain, p.xz * 0.31).r;
	float contour = p.y + p.x * 0.13 - p.z * 0.07
		+ 5.5 * sin(p.x * 0.018 + coarse * 1.4) * sin(p.z * 0.023 + grit);
	float bands = smoothstep(-0.28, 0.72, sin(contour * 0.105 + grit * 0.42));
	float rock_split = clamp(0.40 + 0.19 * bands + 0.11 * sin(contour * 0.031 + coarse * 1.8), 0.0, 1.0);
	if (close_strata) {
		float seam = sin(contour * 0.31 + sin(p.z * 0.052 + coarse));
		float seam_mask = 1.0 - smoothstep(0.4, 2.8, fwidth(contour * 0.31));
		rock_split -= smoothstep(0.87, 0.995, seam) * 0.075 * seam_mask;
	}
	vec3 rock = mix(shale.rgb, limestone.rgb, rock_split);
	vec3 stone = vertex_paint ? COLOR.rgb : rock;
	float patch = clamp(0.93 + (coarse - 0.5) * 0.28 + (grit - 0.5) * 0.10, 0.77, 1.10);
	stone *= patch;
	stone += (grit - 0.5) * 0.036 + (micro - 0.5) * 0.013;
	float drift = 11.0 * sin(p.x * 0.034 - p.z * 0.019) + 10.0 * sin(p.z * 0.047 + 0.7);
	float exposed = p.y + drift - (1.0 - facing) * 147.0;
	float snow_noise = coarse * 0.52 + grit * 0.32 + micro * 0.16;
	float snow = smoothstep(snowline - 21.0, snowline + 35.0, exposed + (snow_noise - 0.5) * 21.0);
	snow *= 0.68 + 0.20 * smoothstep(0.20, 0.78, snow_noise);
	if (vertex_paint) {
		// Blender vertex paint already carries the main snowfields; this adds
		// only a light weathering layer above the existing seasonal line.
		snow *= 0.34;
	}
	vec3 frost = alpine_snow.rgb * (0.91 + 0.05 * bands + 0.03 * coarse);
	ALBEDO = clamp(mix(stone, frost, snow), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
}
