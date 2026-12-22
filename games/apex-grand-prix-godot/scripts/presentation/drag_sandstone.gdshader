shader_type spatial;
render_mode cull_disabled, unshaded;
uniform sampler2D stone : filter_linear_mipmap,repeat_enable;
varying vec3 world;
varying vec3 slope;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	slope = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec3 n = normalize(slope);
	if (n.y<0.) n=-n;
	vec2 p = world.xz + world.y * vec2(.15,.43);
	float scree = texture(stone,p*.017).r;
	float cuts = texture(stone,p*.0049).r;
	float veins = texture(stone,p*.097).r;
	float shelf = smoothstep(.34,.58,sin(world.y*.27+cuts*4.5+world.z*.009)+.07*veins);
	float sand = smoothstep(.43,.88,n.y + .6*(cuts-.5));
	vec3 hue = mix(vec3(.17,.089,.058),vec3(.326,.216,.12),sand);
	float light = max(0.,dot(n,normalize(vec3(.81,.30,.51))));
	hue *= (.46+.88*light) * clamp(.11+scree*1.14+cuts*.29+.38*veins-.12*shelf,.34,1.41);
	float haze = smoothstep(128.,1660.,length(world - CAMERA_POSITION_WORLD));
	hue = mix(hue,vec3(.321,.324,.36),.05+.67*haze);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	hue = pow(hue,vec3(.4545));
#endif
	ALBEDO = hue;
}
