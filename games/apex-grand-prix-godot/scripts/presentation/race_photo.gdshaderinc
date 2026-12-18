// The top half is the stock photograph. The nine repaints only store
// the centre third of the frame, where the car is. Camera and lighting
// are locked during capture. See tools/godot-assets/venue_gallery.gd.
uniform int swatch = 0;

vec3 race_photo(sampler2D atlas, vec2 uv, float lod) {
	vec2 stock = vec2(uv.x, uv.y * 0.5);
	vec3 base = textureLod(atlas, stock, lod).rgb;
	vec2 cell = uv * 3.0 - 1.0;
	vec2 edge = min(cell, vec2(1.0) - cell);
	float margin = min(edge.x, edge.y);
	if (swatch > 0 && margin > 0.0) {
		int slot = swatch - 1;
		vec2 origin = vec2(float(slot % 3), 3.0 + float(slot / 3));
		vec2 painted = (origin + cell) / vec2(3.0, 6.0);
		vec3 finish = textureLod(atlas, painted, lod).rgb;
		return mix(base, finish, smoothstep(0.0, 0.018, margin));
	}
	return base;
}
