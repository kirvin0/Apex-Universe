shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 valley_grass : source_color = vec4(.32,.43,.22,1.0);
uniform vec4 dry_grass : source_color = vec4(.49,.50,.29,1.0);
uniform vec4 scree : source_color = vec4(.45,.44,.38,1.0);
uniform vec4 snow : source_color = vec4(.79,.86,.89,1.0);
uniform sampler2D gravel_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool fine_grain = false;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_position;
	float high_pass = smoothstep(46.0, 94.0, p.y);
	float wind = .49 + sin(p.x*.109 + p.z*.146)*.27 + sin(p.z*.228-p.x*.081)*.17;
	float rubbly = smoothstep(.33, .71, wind*.63 + high_pass*.44);
	vec3 ground = mix(valley_grass.rgb, dry_grass.rgb, clamp(wind*.67 + high_pass*.38, 0.0, 1.0));
	ground = mix(ground, scree.rgb, rubbly*.72);
	float edge = smoothstep(.20, .92, UV.x);
	float drifting = smoothstep(.48, .82, high_pass*.66 + wind*.42);
	vec3 color = mix(ground, snow.rgb, edge * drifting*.90);
	if (fine_grain) {
		float grit = texture(gravel_grain, p.xz * .38).r;
		color *= .96 + .09 * grit;
	}
	ALBEDO = color;
	ROUGHNESS = .98;
}
