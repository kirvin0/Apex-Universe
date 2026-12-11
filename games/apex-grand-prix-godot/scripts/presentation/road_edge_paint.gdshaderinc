uniform sampler2D edge_paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool paint_edges = false;

// Integrate the authored 22 cm stripe over the pixel footprint. Both the paint
// and asphalt now use the same triangle and depth, including at a mesh LOD change.
vec4 road_edge(vec2 road, float half_width) {
	float across = road.x - half_width;
	float offset = abs(across) - (half_width - 0.42);
	float footprint = max(fwidth(across), 0.001);
	float left = max(-0.11, offset - 0.5 * footprint);
	float right = min(0.11, offset + 0.5 * footprint);
	float coverage = max(right - left, 0.0) / footprint;
	vec2 paint_uv = vec2(0.5 + sign(across) * offset / 0.22, road.y / 8.0);
	vec2 dx = dFdx(paint_uv);
	vec2 dy = dFdy(paint_uv);
	vec3 paint = vec3(0.0);
	if (coverage > 0.0) {
		paint = textureGrad(edge_paint, paint_uv, dx, dy).rgb;
	}
	return vec4(paint, coverage);
}
