shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(200.0, 56.0);
uniform bool filled = false;
uniform float emphasis : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	p.x += p.y * 0.23;
	const float bevel = 3.0;
	vec2 edge = abs(p) - vec2(extent.x * 0.5 - extent.y * 0.115 - 1.0, extent.y * 0.5 - 1.0) + bevel;
	float line = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - bevel;
	float mask = 1.0 - smoothstep(-1.0, 0.65, line);
	float rim = smoothstep(-2.5, -0.5, line) * mask;
	vec3 glass = mix(vec3(0.064, 0.105, 0.137), vec3(0.16, 0.22, 0.26), emphasis);
	vec3 gold = mix(vec3(0.94, 0.82, 0.64), vec3(0.84, 0.68, 0.48), UV.y * 0.67);
	gold = mix(gold, vec3(1.0, 0.92, 0.79), emphasis * 0.7);
	vec3 color = filled ? gold : glass;
	color = mix(color, filled ? vec3(0.99, 0.88, 0.72) : vec3(0.45, 0.55, 0.60), rim * (0.50 + emphasis * 0.28));
	COLOR = vec4(color, mask * (filled ? 1.0 : 0.82 + emphasis * 0.18) * opacity);
}
