shader_type spatial;
render_mode world_vertex_coords,cull_disabled,diffuse_burley;
uniform sampler2D letters: source_color,filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grains: filter_linear_mipmap,repeat_enable;
varying vec4 enamel;
varying vec3 point;

void vertex() {
	enamel=vec4(floor(UV2/256.),mod(UV2,256.))/255.;
	point=VERTEX;
}
void fragment() {
	vec3 base=enamel.rgb;
	int slot=int(round(enamel.w*255.));
	float gloss=.25;
	float metal=.074;
	float d=distance(point,CAMERA_POSITION_WORLD);
	float shimmer=.0;
	if(slot==5) {
		// Subpixel chain link. Gradually drop strands that can no longer be
		// resolved. This stays in the opaque pass; no transparent sorting.
		vec2 repeat=vec2(UV.y*.79+UV.x,UV.y*.79-UV.x)*6.67;
		vec2 cell=abs(fract(repeat)-.5);
		vec2 width=fwidth(repeat);
		float m=min(cell.x,cell.y);
		float footprint=.5*(width.x+width.y);
		float rise=smoothstep(.15,.55,footprint);
		if(footprint>.80 || m>.052*(1.-rise)+min(.025,.25*footprint))discard;
		metal=.47;
		base=mix(base,vec3(.439,.461,.465),smoothstep(.0,.053,m));
		gloss=.43;
	} else {
		// 128px icons in the bottom row. Circular speed signs are reflective
		// on the front and unpainted metal on the reverse side.
		if(slot==1 && length(fract(UV*16.)-.5)>.457)discard;
		base=texture(letters,UV).rgb;
		float grain=texture(grains,point.xy*.381).g;
		gloss=.32+.18*grain;
		base*=.85+.22*grain;
		shimmer=.24+.13*(1.-smoothstep(5.,64.,d));
		if(slot==3)shimmer=.029;
		if(slot==4)shimmer=.68+.28*(1.-smoothstep(8.,135.,d));
		if(!FRONT_FACING){
			base=vec3(.27,.29,.317);
			shimmer=.0;
			metal=.45;
		}
	}
	ALBEDO=base;
	METALLIC=metal;
	ROUGHNESS=gloss;
	EMISSION=shimmer*base;
}
