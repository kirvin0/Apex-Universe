shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

float grit_mask(vec2 uv) {
	float x = sin(uv.x*147.0 + sin(uv.y*483.0)*.71);
	float y = sin(uv.y*163.8 - uv.x*74.0);
	return mix(.5+.5*x*y, .0, smoothstep(.005,.022,fwidth(uv.y)));
}

void fragment() {
	vec3 paint = texture(finish_map, UV).rgb;
	// Mould joints stay crisp nearby and fade when smaller than a pixel.
	float joints = smoothstep(.44, .49, abs(fract(UV.y * 4.0) - .5));
	joints *= 1.0 - smoothstep(.11, .26, fwidth(UV.y * 4.0));
	float shoulder = smoothstep(.59, 1.0, UV.x);
	float scuffs = smoothstep(.61,.95,grit_mask(UV));
	float trapped_rubber = (1.0 - smoothstep(.025,.10,abs(UV.x-.24))) * .14;
	float grit = .5 + .5 * sin(UV.y * 57.23 + UV.x * 23.0) * sin(UV.y * 119.17 - UV.x * 79.0);
	grit = mix(grit,.5,smoothstep(.02,.085,fwidth(UV.y)));
	vec3 coating = paint * (1.01 - .22*joints - .22*shoulder - trapped_rubber + (grit-.5)*.14);
	float paint_loss = (.13 + .21*shoulder + .17*joints) * scuffs * (.66+.34*grit);
	ALBEDO = mix(coating, vec3(.43,.412,.373), paint_loss);
	ROUGHNESS = clamp(.84 + .10*shoulder + .08*joints + .10*scuffs, .81, 1.0);
	SPECULAR = .13;
}