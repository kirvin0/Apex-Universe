shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D finish_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	vec3 paint = texture(finish_map,UV).rgb;
	// Follow the two bevels of the existing 1.67 m section. Subpixel
	// details fade to the mip-filtered paint instead of flickering.
	float inner = 1.0-smoothstep(.145,.168,UV.x);
	float outer = smoothstep(.842,.88,UV.x);
	float scale = 1.0-smoothstep(.012,.065,fwidth(UV.x));
	float lip = 1.0-smoothstep(.001,.016,abs(UV.x-.163));
	float pad = fract(UV.y*4.0);
	float seam = min(pad,1.0-pad);
	float groove = (1.0-smoothstep(.003,.018,seam))*(1.0-smoothstep(.012,.11,fwidth(UV.y)*4.0));
	float polish = 1.0-smoothstep(.035,.21,abs(UV.x-.25));
	float exposed = smoothstep(.77,1.0,UV.x);
	vec3 dust = vec3(.28,.225,.15);
	ALBEDO = mix(paint,dust,.24*exposed)*(.99-.11*inner-.26*outer+.13*lip*scale-.23*groove);
	ROUGHNESS = .87-.18*polish+.085*outer;
	SPECULAR = .19+.08*polish;
}
