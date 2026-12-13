shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Front and rear half track, then signed axle stations in body metres.
uniform vec4 axles = vec4(.82, .82, 1.28, -1.28);
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	vec2 offset = abs(UV * 2.0 - 1.0);
	vec2 squared = offset * offset;
	float footprint = dot(squared, squared);
	float floor_shadow = (1.0 - smoothstep(.18, 1.22, footprint)) * .68;
	vec2 hub = ground.y > .0 ? axles.xz : axles.yw;
	vec2 delta = (vec2(abs(ground.x),ground.y) - hub) / vec2(.23,.36);
	float patch = 1.0 - smoothstep(.08,1.0,dot(delta,delta));
	ALBEDO = vec3(.003, .005, .008);
	ALPHA = mix(floor_shadow,.94,patch);
}
