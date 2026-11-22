shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(200.0, 56.0);
uniform bool filled = false;
uniform float emphasis : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	p.x += p.y * 0.44;
	const float bevel = 5.0;
	vec2 edge = abs(p) - vec2(extent.x * 0.5 - extent.y * 0.22 - 1.0, extent.y * 0.5 - 1.0) + bevel;
	float line = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - bevel;
	float mask = 1.0 - smoothstep(-1.0, 0.65, line);
	float rim = smoothstep(-2.5, -0.5, line) * mask;
	float highlight = exp(-abs(UV.x - 0.58) * 9.0) * (exp(-UV.y * 5.0) + exp((UV.y-1.0)*15.0)*0.4);
	vec3 glass = mix(vec3(0.046, 0.105, 0.15), vec3(0.12, 0.20, 0.27), emphasis);
	vec3 gold = mix(vec3(0.72, 0.54, 0.34), vec3(0.99, 0.88, 0.70), 0.63 + 0.16 * emphasis + 0.15 * pow(abs(UV.y*2.0-1.0),2.0));
	gold = mix(gold, vec3(1.0, 0.97, 0.89), highlight * 0.62);
	vec3 color = filled ? gold : glass;
	color = mix(color, filled ? vec3(1.0, 0.91, 0.76) : vec3(0.47, 0.58, 0.66), rim * (filled ? 0.81 : 0.42 + 0.28 * emphasis));
	COLOR = vec4(color, max(mask * (filled ? 1.0 : 0.28 + 0.37 * emphasis), rim * 0.66) * opacity);
}
