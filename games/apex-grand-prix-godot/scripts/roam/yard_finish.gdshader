shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// A linear, metric projection for instanced slabs. Local board direction
// stays fixed on a pitched ramp and on both faces of the same column.
uniform sampler2D finish_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float span = 3.0;
uniform float metal = 0.0;
uniform float matte = 0.8;
uniform float concrete = 1.0;
varying vec2 tile;
varying vec2 local;
varying float seed;
varying float up;
varying float elevation;
void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 sz = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec3 m = VERTEX * sz;
	vec3 face = abs(NORMAL);
	vec2 surface = face.x > .7 ? m.zy : (face.y > .7 ? m.xz : m.xy);
	seed = fract(dot(pos,vec3(.31747,.4193,.13315)));
	vec3 wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	tile = (face.y > .7 ? wpos.xz : surface + vec2(seed,seed*.56)*span) / span;
	up = NORMAL.y;
	local = UV;
	elevation = m.y+sz.y*.5;
}
void fragment() {
	vec4 tex = texture(finish_map, tile);
	vec2 border = min(local,1.-local)/max(fwidth(local),vec2(.0001));
	float lip = 1.-smoothstep(.0,1.25,min(border.x,border.y));
	float dust = tex.b * .44 + (1.-smoothstep(.05,.87,elevation))*(1.-abs(up))*.26;
	float stain = smoothstep(.47,.92,tex.a) * (.09+concrete*.13);
	vec3 tint = COLOR.rgb * (.94+.12*seed);
	float tone=clamp(.65+.68*tex.r+lip*.13-stain,.38,1.32);
	ALBEDO = tint * tone * (1.-dust*vec3(.52,.61,.68));
	ROUGHNESS = clamp(matte+tex.b*.16+.12*(tex.a-.5),.22,.96);
	METALLIC = metal*(1.-dust);
	// Screen derivatives are bounded when the pattern reaches its last mip.
	vec3 dpdx=dFdx(VERTEX), dpdy=dFdy(VERTEX);
	vec3 a=cross(dpdy,NORMAL), b=cross(NORMAL,dpdx);
	float det=dot(dpdx,a);
	vec3 slope=(dFdx(tex.g)*a+dFdy(tex.g)*b)*sign(det)/max(abs(det),.0000001);
	NORMAL=normalize(NORMAL-clamp(slope*.007,vec3(-.29),vec3(.29)));
}
