shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(200.0, 56.0);
uniform bool filled = false;
uniform float emphasis : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	p.x += p.y * 0.245;
	const float bevel = 5.0;
	vec2 edge = abs(p) - vec2(extent.x * 0.5 - extent.y * 0.1225 - 1.0, extent.y * 0.5 - 1.0) + bevel;
	float line = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - bevel;
	float mask = 1.0 - smoothstep(-1.0, 0.65, line);
	float rim = smoothstep(-2.5, -0.5, line) * mask;
	vec3 glass = mix(vec3(.943,.951,.975), vec3(.90,.93,1.), emphasis);
	vec3 blue = mix(vec3(.035,.18,.99), vec3(.00,.09,.82), UV.y * .64 + emphasis * .36);
	vec3 color = filled ? blue : mix(glass, vec3(.69,.73,.81), rim);
	// A single pass of reflected light follows focus. Both end states are still.
	float sweep = smoothstep(0.,.26,emphasis) * (1.-smoothstep(.76,1.,emphasis));
	float highlight = 1.-smoothstep(.0,.27,abs(p.x/extent.x - mix(-.74,.74,emphasis)));
	color = mix(color, vec3(1.), sweep * highlight * (filled ? .18 : .08));
	COLOR = vec4(color, mask * (filled ? 1.0 : 0.82 + emphasis * 0.18) * opacity);
}
