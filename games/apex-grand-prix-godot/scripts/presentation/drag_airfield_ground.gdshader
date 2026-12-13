shader_type spatial;
render_mode cull_disabled, unshaded;

uniform vec4 dry_earth : source_color = vec4(0.52, 0.46, 0.36, 1.0);
uniform vec4 short_scrub : source_color = vec4(0.43, 0.46, 0.34, 1.0);
uniform vec4 chalk : source_color = vec4(0.55, 0.56, 0.50, 1.0);
uniform sampler2D gravel : filter_linear_mipmap, repeat_enable;
uniform bool fine_gravel = false;
uniform vec2 strip_origin = vec2(-22.0, 0.0);
uniform vec2 strip_forward = vec2(1.0, 0.0);
varying vec3 world_position;
varying vec3 terrain_normal;

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_normal = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec2 p = world_position.xz;
	float sweep = sin(p.x * 0.038 + p.y * 0.081 + sin(p.y * 0.021));
	float mottling = sin(p.x * 0.012 - p.y * 0.017) * sin(p.y * 0.042);
	float seed = smoothstep(-0.49, 0.58, mottling + sweep * 0.26);
	vec3 ground = mix(dry_earth.rgb, short_scrub.rgb, seed);
	float bedrock = smoothstep(5.0, 60.0, world_position.y + 9.0 * sin(p.x * 0.015 - p.y * 0.008));
	float strata = texture(gravel, p * .007 + world_position.y * .009).r;
	float sand = texture(gravel, p * .075).r;
	vec3 sandstone = mix(vec3(.29,.144,.069), chalk.rgb, strata * .79);
	ground = mix(ground, sandstone, bedrock);
	ground *= clamp(.86 + .58 * (strata - .5) + .47 * (sand - .5),.51,1.21);
	ground *= 0.96 + 0.07 * sin(p.x * 0.044 + p.y * 0.056 + world_position.y * 0.15);
	if (fine_gravel) {
		vec2 grain = p * 3.9;
		float fade = 1.0 - smoothstep(0.24, 1.1, max(fwidth(grain.x), fwidth(grain.y)));
		ground *= 1.0 + (variation(floor(grain)) - 0.5) * 0.20 * fade;
	}
	// A separate taxi apron and its worn paint stay outside the race
	// fences. They are scenery only and do not read as another racing lane.
	vec2 delta = p - strip_origin;
	float along = dot(delta, strip_forward);
	float cross_track = dot(delta, vec2(-strip_forward.y, strip_forward.x));
	float endcap = smoothstep(-30.0,-15.0, along) * (1.0-smoothstep(480.0,503.0,along));
	float ground_plane = 1.0-smoothstep(.35,2.1,abs(world_position.y));
	float taxi = (1.0-smoothstep(5.2,6.45,abs(cross_track-30.5))) * endcap * ground_plane;
	vec3 service = mix(dry_earth.rgb, chalk.rgb, .46) * (.77 + .07*sweep);
	ground = mix(ground, service, taxi);
	float paint_width = max(fwidth(cross_track),.02);
	float stripe = (1.0-smoothstep(.08,.14+paint_width,abs(cross_track-30.5)));
	float dashes = smoothstep(.16,.27,fract(along*.038)) * (1.0-smoothstep(.70,.80,fract(along*.038)));
	ground = mix(ground, chalk.rgb*1.14, stripe*dashes*taxi*.60);
	float lit = 0.75 + 0.25 * max(0.0, dot(normalize(terrain_normal), normalize(vec3(-0.15, 0.91, 0.39))));
	ALBEDO = ground * lit;
}
