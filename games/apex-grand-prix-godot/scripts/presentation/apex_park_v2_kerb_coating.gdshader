shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	vec3 paint = texture(finish_map, UV).rgb;
	// Mould joints stay crisp nearby and fade when smaller than a pixel.
	float joints = smoothstep(.44, .49, abs(fract(UV.y * 4.0) - .5));
	joints *= 1.0 - smoothstep(.11, .26, fwidth(UV.y * 4.0));
	float shoulder = smoothstep(.64, 1.0, UV.x);
	float trapped_rubber = (1.0 - smoothstep(.025,.10,abs(UV.x-.24))) * .14;
	float grit = .5 + .5 * sin(UV.y * 57.23 + UV.x * 23.0) * sin(UV.y * 119.17 - UV.x * 79.0);
	grit = mix(grit,.5,smoothstep(.02,.085,fwidth(UV.y)));
	ALBEDO = paint * (1.04 - .15*joints - .18*shoulder - trapped_rubber + (grit-.5)*.11);
	ROUGHNESS = clamp(.78 + .14*shoulder + .11*joints + .09*grit,.7,1.0);
	SPECULAR = .22;
}