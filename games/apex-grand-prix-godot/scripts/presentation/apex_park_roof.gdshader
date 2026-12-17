shader_type spatial;
render_mode cull_disabled;
uniform sampler2D coating : filter_linear_mipmap,repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 bay = world.xz*vec2(.82,.22);
	vec2 seam = abs(fract(bay)-.5);
	vec2 width = fwidth(bay);
	vec2 joint = smoothstep(vec2(.48)-width,vec2(.50)+width,seam)*(1.0-smoothstep(vec2(.045),vec2(.29),width));
	float fleck = texture(coating,world.xz*.08).g;
	float fascia = 1.0-smoothstep(4.62,4.81,world.y);
	ALBEDO = mix(vec3(.38,.435,.46),vec3(.52,.028,.058),fascia)*(.94+.13*fleck-.35*max(joint.x,joint.y));
	METALLIC = .27;
	ROUGHNESS = .59+.15*fleck;
}
