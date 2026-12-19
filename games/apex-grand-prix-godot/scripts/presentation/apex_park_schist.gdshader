shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n = MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment() {
	vec3 n = normalize(world_n);
	vec3 w = pow(abs(n),vec3(4.));
	w /= max(.001,w.x+w.y+w.z);
	vec3 p = world_p*.23;
	vec3 face = texture(rock,p.zy).rgb*w.x + texture(rock,p.xz).rgb*w.y + texture(rock,p.xy).rgb*w.z;
	vec3 lichen = texture(moss,p.xz*.78+p.y*.23).rgb;
	float cover = smoothstep(.28,.92,n.y+(lichen.g-.24)*.46);
	ALBEDO = mix(face*vec3(.87,.94,.98),lichen,cover*.88);
	ROUGHNESS = .97;
}
