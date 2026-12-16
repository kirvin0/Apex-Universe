shader_type spatial;
render_mode cull_disabled;
uniform float fill_light = 0.0;
varying vec2 metric;
void vertex() {
	metric = VERTEX.xy * (VERTEX.z > 0.0 ? 56.0 : 79.0);
}
void fragment() {
	vec2 step_cell = vec2(1.,1.73205);
	vec2 a = mod(metric,step_cell)-.5*step_cell;
	vec2 b = mod(metric+.5*step_cell,step_cell)-.5*step_cell;
	vec2 p = abs(dot(a,a)<dot(b,b)?a:b);
	float dist = max(p.x,dot(p,vec2(.5,.866025)));
	float width = max(.012,length(fwidth(metric))*.39);
	float wire = mix(smoothstep(.424-width,.424+width,dist),.19,smoothstep(.18,.6,width));
	ALBEDO = mix(vec3(.019,.018,.021), vec3(.23,.24,.25), wire);
	EMISSION = ALBEDO * fill_light;
	METALLIC = .68*wire;
	ROUGHNESS = .65-.28*wire;
	SPECULAR = .43*wire;
}
