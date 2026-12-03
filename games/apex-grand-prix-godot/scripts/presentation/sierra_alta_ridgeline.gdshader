shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 shale : source_color = vec4(0.32, 0.38, 0.40, 1.0);
uniform vec4 limestone : source_color = vec4(0.53, 0.54, 0.50, 1.0);
uniform vec4 alpine_snow : source_color = vec4(0.66, 0.76, 0.80, 1.0);
uniform float snowline = 128.0;
uniform bool close_strata = false;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 p = world_position;
	float elevation = p.y;
	float facing = abs(normalize(world_normal).y);
	// A folded rock band and the lee-side drift run diagonally across the
	// massif. Use metres, not imported UVs, so both existing ridges keep depth.
	float contour = elevation + p.x * 0.16 - p.z * 0.09
		+ 17.0 * sin(p.x * 0.018) * sin(p.z * 0.023);
	float bands = smoothstep(-0.18, 0.58, sin(contour * 0.118));
	float rock_split = clamp(0.31 + 0.33 * bands + 0.16 * sin(contour * 0.043 + 1.2), 0.0, 1.0);
	if (close_strata) {
		float seam = sin(contour * 0.43 + sin(p.z * 0.087));
		float seam_mask = 1.0 - smoothstep(0.4, 2.8, fwidth(contour * 0.43));
		rock_split -= smoothstep(0.85, 0.99, seam) * 0.12 * seam_mask;
	}
	float drift = 11.0 * sin(p.x * 0.034 - p.z * 0.019) + 10.0 * sin(p.z * 0.047 + 0.7);
	float exposed = elevation + drift - (1.0 - facing) * 147.0;
	float snow = smoothstep(snowline - 18.0, snowline + 31.0, exposed);
	vec3 stone = mix(shale.rgb, limestone.rgb, rock_split);
	ALBEDO = mix(stone, alpine_snow.rgb * (0.90 + 0.10 * bands), snow);
	ROUGHNESS = 0.95;
}
