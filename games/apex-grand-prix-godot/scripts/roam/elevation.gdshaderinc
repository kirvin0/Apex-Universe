uniform sampler2D massif : filter_linear,repeat_disable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
vec2 data_uv(vec2 p) { return p*grid_uv.z+grid_uv.xy; }
vec2 ridge_uv(vec2 p) { return p*(1./20480.)+vec2(.5+.5/2048.); }
// Keep the full guard band. Rocks and tree roots are surveyed as far as
// 2033 m. Blending towards the low-frequency relief inside the belt opened
// gaps of up to seventeen metres at the crest above the summit lay-by.
float foothills(vec2 p) {return smoothstep(2046.,2094.,max(abs(p.x),abs(p.y))); }
float ground_height(vec2 p) {
	float h=textureLod(relief_map,data_uv(p),0.).r;
	float edge=foothills(p);
	if(edge>0.) {
		vec2 topo=textureLod(massif,ridge_uv(p),0.).rg;
		h=mix(h,dot(topo,vec2(255./25.,65280./25.)),edge);
	}
	return h;
}
